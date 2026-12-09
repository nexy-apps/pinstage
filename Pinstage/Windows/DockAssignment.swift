import AppKit
import ApplicationServices
import PinstageCore

/// ほかのデスクトップにあるアプリのウインドウを、いま見ているデスクトップへ連れてくる（Dock の「割り当て先」を使う）
///
/// ほかのアプリのウインドウをデスクトップへ移す API はない（非公開の関数も、ほかのアプリのウインドウには効かない）。
/// そこで、行き先のデスクトップで、Dock の項目の右クリック →「オプション」→「割り当て先」の行き先のデスクトップ
/// （ディスプレイが 1 つなら「このデスクトップ」、複数なら行き先のディスプレイの「ディスプレイ N のデスクトップ」）を押し、
/// ウインドウが移ってきたら「なし」に戻す（戻してもウインドウはそのまま残る）。そのアプリのウインドウは全部移る。
/// 2026-12-03 に実機（macOS 27。ディスプレイ 1 つと 2 つ）で確かめた形をそのまま使う。項目の見分け方は PinstageCore の DockAssignmentMenu。
///
/// - Dock の項目は、アプリの場所（AXURL）で探す（名前は言語で変わるため）
/// - いまの割り当ては、メニューの ✓ ではなく macOS の設定（com.apple.spaces の app-bindings）で見る
///   （ディスプレイが複数あると、割り当てたあとも「なし」に ✓ が付いたままのことがあった）
/// - もう割り当て先を決めてあるアプリは、元に戻せないので触らない
/// - 押している間、Dock のメニューが一瞬見える
enum DockAssignment {
    enum Result: Equatable {
        /// 連れてきて、割り当て先を「なし」に戻した
        case moved
        /// Dock に項目がない（Dock に出ないアプリ）・メニューの形が違う・移ってこなかった
        case failed
        /// もう割り当て先を決めてあるので、触らなかった（どの割り当てか）
        case alreadyAssigned(DockAssignmentMenu.Binding)
        /// 連れてきたが、割り当て先を「なし」に戻せなかった（このデスクトップに割り当てたまま）
        case stillAssigned
    }

    /// メニューが開くのを待つ上限
    private static let menuLimit: Duration = .seconds(1)
    /// ウインドウが移ってくるのを待つ上限
    private static let arrivalLimit: Duration = .seconds(2)
    /// メニューの項目を押してから、次にメニューを開く・設定を読むまでの間（閉じる途中のメニューに触らないように。設定に書かれるのを待つ）
    private static let settleTime: Duration = .milliseconds(600)
    /// 「なし」に戻すのを試す回数
    private static let retryCount = 3

    /// そのアプリのウインドウを、いま見ているデスクトップ（desktop）へ連れてくる
    @MainActor
    static func bring(_ app: NSRunningApplication, to desktop: UInt64) async -> Result {
        guard let bundleID = app.bundleIdentifier, let bundleURL = app.bundleURL,
              let displays = SkyLight.displays(),
              let displayIndex = displays.firstIndex(where: { $0.current == desktop }),
              let item = dockItem(for: bundleURL)
        else { return .failed }
        if let binding = binding(of: bundleID) { return .alreadyAssigned(binding) }
        // Dock の項目は、開いたときに指定したデスクトップではなく、押した時点で表示中のデスクトップを指す。
        // メニューを待つ間に表示先やディスプレイの並びが変わったら、違う場所へ動かさずに中止する。
        guard let opened = await openAssignment(item, displayCount: displays.count),
              let target = opened.found.desktop(forDisplayAt: displayIndex),
              !Task.isCancelled,
              let currentDisplays = SkyLight.displays(),
              currentDisplays.map(\.identifier) == displays.map(\.identifier),
              currentDisplays[displayIndex].current == desktop,
              press(opened.items[target])
        else {
            closeMenu(of: item)
            return .failed
        }
        let arrived = await Waiting.until(limit: arrivalLimit, interval: .milliseconds(100)) {
            hasWindow(of: app, on: desktop)
        }
        // 割り当てを書き換えたあとは、待機を中止しても「なし」に戻す。
        // 呼び出し元のキャンセルを引き継がない仕事にして、後始末が済むまでここで待つ。
        let unassigned = await Task { @MainActor in
            await unassign(item, bundleID: bundleID, displayCount: displays.count)
        }.value
        if !unassigned { return .stillAssigned }
        return arrived ? .moved : .failed
    }

    /// 割り当て先を「なし」に戻し、戻ったことを macOS の設定で確かめる。戻せたら true
    ///
    /// 押した直後のメニューは閉じる途中で、すぐ開き直すと、閉じかけのメニューに触って失敗する（実機で確かめた）。
    /// 少し待ってから開き直す。割り当てた直後は設定にまだ書かれていないことがあるので、1 回目は設定を見ずに「なし」を押す
    @MainActor
    private static func unassign(_ item: AXUIElement, bundleID: String, displayCount: Int) async -> Bool {
        for _ in 0..<retryCount {
            do { try await Task.sleep(for: settleTime) } catch { return false }
            if let opened = await openAssignment(item, displayCount: displayCount), press(opened.items[opened.found.none]) {
                do { try await Task.sleep(for: settleTime) } catch { return false }
                if binding(of: bundleID) == nil { return true }
            } else {
                closeMenu(of: item)
            }
        }
        return binding(of: bundleID) == nil
    }

    /// そのアプリの、Dock の「割り当て先」での割り当て（macOS の設定を読み直して見る。割り当てていなければ nil）
    private static func binding(of bundleID: String) -> DockAssignmentMenu.Binding? {
        let domain = "com.apple.spaces" as CFString
        CFPreferencesAppSynchronize(domain)
        let bindings = CFPreferencesCopyAppValue("app-bindings" as CFString, domain) as? [String: Any] ?? [:]
        return DockAssignmentMenu.binding(of: bundleID, in: bindings)
    }

    // MARK: - Dock の項目とメニュー

    private struct OpenedSection {
        let items: [AXUIElement]
        let found: DockAssignmentMenu.Section
    }

    /// そのアプリの Dock の項目（アプリの場所で探す。末尾の「/」の有無は見ない）
    private static func dockItem(for bundleURL: URL) -> AXUIElement? {
        let wanted = bundleURL.standardizedFileURL.pathComponents
        return DockItems.applications().first { $0.bundleURL.standardizedFileURL.pathComponents == wanted }?.element
    }

    /// 項目のメニューを開き、「オプション」の中の「割り当て先」を見つける（見つからなければ nil。メニューは開いたまま）
    @MainActor
    private static func openAssignment(_ item: AXUIElement, displayCount: Int) async -> OpenedSection? {
        guard AXUIElementPerformAction(item, kAXShowMenuAction as CFString) == .success else { return nil }
        var menu: AXUIElement?
        _ = await Waiting.until(limit: menuLimit, interval: .milliseconds(50)) {
            menu = children(of: item).first { role(of: $0) == kAXMenuRole }
            return menu != nil
        }
        // 「オプション」は、メニューの中で、子のメニューを持つ項目
        guard let menu,
              let options = children(of: menu).lazy.compactMap({ entry in children(of: entry).first { role(of: $0) == kAXMenuRole } }).first
        else { return nil }
        let items = children(of: options).filter { role(of: $0) == kAXMenuItemRole }
        let described = items.map { element in
            DockAssignmentMenu.Item(
                title: string(element, kAXTitleAttribute),
                isEnabled: AXWindow.attribute(element, kAXEnabledAttribute) ?? false
            )
        }
        return DockAssignmentMenu.section(in: described, displayCount: displayCount).map { OpenedSection(items: items, found: $0) }
    }

    /// 開いたままのメニューを閉じる
    private static func closeMenu(of item: AXUIElement) {
        for menu in children(of: item) where role(of: menu) == kAXMenuRole {
            AXUIElementPerformAction(menu, kAXCancelAction as CFString)
        }
    }

    private static func press(_ element: AXUIElement) -> Bool {
        AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
    }

    // MARK: - ウインドウ

    /// そのアプリのふつうのウインドウが、そのデスクトップにあるか
    private static func hasWindow(of app: NSRunningApplication, on desktop: UInt64) -> Bool {
        let pid = app.processIdentifier
        return WindowListEntry.all().contains { entry in
            entry.pid == pid && entry.layer == 0 && SkyLight.spaces(ofWindow: CGWindowID(entry.number)).contains(desktop)
        }
    }

    // MARK: - アクセシビリティ

    private static func string(_ element: AXUIElement, _ attribute: String) -> String {
        AXWindow.attribute(element, attribute) ?? ""
    }

    private static func role(of element: AXUIElement) -> String {
        string(element, kAXRoleAttribute)
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        AXWindow.attribute(element, kAXChildrenAttribute) ?? []
    }
}
