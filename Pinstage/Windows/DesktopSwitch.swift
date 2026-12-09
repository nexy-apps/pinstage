import AppKit

/// 見ていないデスクトップへ移る（ウインドウスイッチャーで、すべてのデスクトップに割り当てたウインドウを、ほかのデスクトップの欄から選んだとき）
///
/// macOS には、デスクトップを切り替える公開の API がない。そこで、ほとんど見えない小さなウインドウを行き先のデスクトップに置き、
/// Pinstage を前面のアプリにして、そのウインドウをキーウインドウにする。macOS は、前面のアプリのキーウインドウがあるデスクトップへ移る
/// （いつものスライドで移り、Dock・メニューバーの表示もそのデスクトップになる）。行き先にほかのウインドウがなくても移れる。
///
/// 2026-11-30 に実機（macOS 27）で確かめた形をそのまま使う。
/// - 移れた: アプリを前面にして、ウインドウをキーウインドウにする（8×8・alpha 0.01。いまのデスクトップに前面にならないパネルがあっても移れた）
/// - 移れなかった: ウインドウを前に出すだけ（SkyLight.focus。ウインドウバーのような前面にならないパネルでも、キーウインドウになれるウインドウでも）
/// システム設定の「アプリケーションの切り替えで、アプリケーションのウインドウが開いている操作スペースに移動」がオフのときに移れるかは、確かめていない
/// （移れなければ false を返すので、呼ぶ側はいまのデスクトップで前に出す）
enum DesktopSwitch {
    /// キーウインドウになれる、足がかりのウインドウ
    private final class AnchorWindow: NSWindow {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { true }
    }

    /// 最新の切り替えの足がかり。切り替えが重なったとき、前の仕事から新しい足がかりを閉じないために見分ける
    private static var anchor: NSWindow?

    /// ウインドウを行き先のデスクトップへ移してから、前面にするまでの間（確かめたときの値）
    private static let settleTime: Duration = .milliseconds(200)
    /// 着くのを待つ長さの上限（確かめたときは 0.2〜0.4 秒で着いた）
    private static let arrivalLimit: Duration = .seconds(1.5)

    /// 足がかりを行き先に移し、着くまで待つ
    private static func show(_ window: NSWindow, on desktop: UInt64) async -> Bool {
        // いまのデスクトップに出してから、行き先へ移す（ウインドウバーをデスクトップごとに置くときと同じ）
        window.orderFrontRegardless()
        SkyLight.move(windowNumber: window.windowNumber, to: desktop)
        do { try await Task.sleep(for: settleTime) } catch { return false }
        guard anchor === window, SkyLight.spaces(ofWindow: CGWindowID(window.windowNumber)) == [desktop] else { return false }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        let reached = await Waiting.until(limit: arrivalLimit, interval: .milliseconds(50)) {
            anchor !== window || SkyLight.currentSpaces().contains(desktop)
        }
        return reached && anchor === window
    }

    /// 別のデスクトップへ移ってから処理を行い、終わったら足がかりのウインドウを必ず片付ける
    /// - Parameters:
    ///   - desktop: 行き先のデスクトップ
    ///   - screen: そのデスクトップのディスプレイ
    ///   - trace: 移動結果の記録名（開発用トレース）
    ///   - fallbackNote: 移れなかったときの補足
    ///   - finishBeforeWork: 処理を始める前に足がかりを片付けるか（Dock 操作などの邪魔にならないようにするとき）
    static func run(
        on desktop: UInt64,
        screen: NSScreen,
        trace: String,
        fallbackNote: String,
        finishBeforeWork: Bool = false,
        _ work: (Bool) async -> Void
    ) async {
        guard !Task.isCancelled else { return }
        if let anchor { finish(anchor) }
        let window = makeAnchor(on: screen)
        anchor = window
        defer { finish(window) }
        let arrived = await show(window, on: desktop)
        // 移動の失敗時だけ、いまのデスクトップで続ける。中止や後からの切り替えでは処理を実行しない。
        guard !Task.isCancelled, anchor === window else { return }
        DesktopTrace.log(trace, arrived ? "移れた: \(desktop)" : "移れなかった（\(fallbackNote)）: \(desktop)")
        if finishBeforeWork { finish(window) }
        await work(arrived)
    }

    /// 足がかりのウインドウを作る（ディスプレイの左下の隅に置く、ほとんど見えない 8×8 のウインドウ。クリックは素通りさせる）
    private static func makeAnchor(on screen: NSScreen) -> NSWindow {
        let window = AnchorWindow(
            contentRect: NSRect(x: screen.frame.minX + 2, y: screen.frame.minY + 2, width: 8, height: 8),
            styleMask: [.borderless], backing: .buffered, defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.alphaValue = 0.01
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.managed, .ignoresCycle]
        return window
    }

    /// 足がかりのウインドウを片付ける
    private static func finish(_ window: NSWindow) {
        guard anchor === window else { return }
        anchor = nil
        window.close()
    }
}
