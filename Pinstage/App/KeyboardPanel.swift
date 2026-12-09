import AppKit
import SwiftUI

/// 前面アプリを変えず、検索や一覧を開いている間だけキー入力を受けられるパネル。
final class KeyboardPanel: NSPanel {
    var keyHandler: ((NSEvent) -> Bool)?
    /// 修飾キー（⌥ など）を押した・離したとき
    var flagsHandler: ((NSEvent.ModifierFlags) -> Void)?

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .modalPanel
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        // 日本語入力で変換している途中は、↩・↑↓を日本語入力に任せる。
        let isComposing = (firstResponder as? NSTextView)?.hasMarkedText() ?? false
        if event.type == .keyDown, !isComposing, keyHandler?(event) == true { return }
        if event.type == .flagsChanged { flagsHandler?(event.modifierFlags) }
        super.sendEvent(event)
    }

    /// パネルを閉じてハンドラと中身を手放す（クリックやキー処理の途中でも安全に呼べるよう次の実行で解放）
    func detach() {
        delegate = nil
        orderOut(nil)
        DispatchQueue.main.async {
            self.contentView = nil
            self.keyHandler = nil
            self.flagsHandler = nil
        }
    }
}

extension View {
    /// 検索・スイッチャー・アプリ一覧などのフローティングパネル共通の外装
    func floatingPanelSurface() -> some View {
        background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.separator).allowsHitTesting(false))
    }
}
