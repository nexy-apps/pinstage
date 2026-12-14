import AppKit
import PinstageCore
import SwiftUI

/// ウインドウバーのボタンとショートカットで、同じ一覧を別の場所に出す。
final class DesktopPickerController: NSObject, NSWindowDelegate {
    private let stage: StageController
    private let thumbnails: ThumbnailStore
    private var panel: KeyboardPanel?
    private var activeModel: DesktopPickerModel?
    private weak var sourceStrip: StripController?
    private var localClick: Any?
    private var globalClick: Any?
    /// ダイアログ（グループ名入力）を出している間（キーウインドウでなくなっても閉じない）
    private var isPrompting = false

    init(stage: StageController, thumbnails: ThumbnailStore) {
        self.stage = stage
        self.thumbnails = thumbnails
    }

    /// ショートカット（⌥Tab）で開く。ポインタのあるディスプレイの真ん中に出す。
    /// アクティブなウインドウを選んで開く。すでにショートカットで開いていれば、確定方法にかかわらず次へ進む。
    func openFromShortcut(modifiers: NSEvent.ModifierFlags) {
        if sourceStrip == nil, let model = activeModel {
            model.step(forward: true)
            return
        }
        guard let screen = StageController.screenUnderPointer else { return }
        // コールバックが届く前にキーを離しても確定できるよう、現在の状態でなく登録した修飾キーを渡す。
        show(on: screen, shortcutModifiers: modifiers)
    }

    /// ウインドウバーのデスクトップのボタンから開く。⌥Tab と同じ画面を、そのウインドウバーのディスプレイの真ん中に出す
    /// - Parameter desktop: 最初に選ぶデスクトップ（nil ならまとめボタン。アクティブなウインドウを選ぶ）
    func show(desktop: UInt64?, from strip: StripController) {
        guard stage.stripSettings.showsDesktopList, strip.isShown, strip.isOnActiveSpace else { return }
        show(on: strip.screen, focusing: desktop, from: strip)
    }

    /// 切り替え画面を、そのディスプレイの真ん中に出す（大きさは中身に合わせ、表示を変えたら合わせ直す）
    /// - Parameter strip: 開いたウインドウバー（開いている間、自動で隠さない）
    /// - Parameter shortcutModifiers: ショートカットで開いたときの修飾キー。ボタンから開く場合は nil。
    private func show(
        on screen: NSScreen, focusing desktop: UInt64? = nil, from strip: StripController? = nil,
        shortcutModifiers: NSEvent.ModifierFlags? = nil
    ) {
        let appearance = thumbnails.windowSwitcherAppearance(stage.windowSwitcherSettings.appearance)
        let model = DesktopPickerModel(stage: stage, screen: screen, thumbnails: thumbnails, appearance: appearance,
                                       focusing: desktop, shortcutModifiers: shortcutModifiers)
        let frame = model.panelFrame()
        guard frame.width > 0, frame.height > 0 else { return }
        close()
        let panel = KeyboardPanel()
        let hosting = StripHostingView(rootView: DesktopPickerView(model: model))
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.keyHandler = { model.handleKey($0) }
        panel.flagsHandler = { model.handleFlagsChanged($0) }
        panel.setFrame(frame, display: true)
        panel.delegate = self
        model.onClose = { [weak self] in self?.close() }
        model.whilePrompting = { [weak self] body in self?.prompting(body) }
        // 画面の中で表示を変えたら、パネルを中身に合う大きさにする（画面の真ん中のまま）
        model.onLayoutChange = { [weak self, weak model] in
            guard let self, let model, let panel = self.panel, self.activeModel === model else { return }
            panel.setFrame(model.panelFrame(), display: true, animate: true)
        }
        sourceStrip = strip
        strip?.windowSwitcherIsOpen = true
        activeModel = model
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
        watchOutsideClicks()
        // 出すまでの間に修飾キーを離していたら（すばやく ⌥Tab を押して離したとき）、すぐ決める（1 つ前のウインドウに戻る）
        if model.isWaitingForModifierRelease {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak model] in
                model?.handleQuickRelease(NSEvent.modifierFlags)
            }
        }
    }

    /// 一覧をキーにしないウインドウ（ウインドウバーなど）を押した場合も、一覧の外なら閉じる。
    private func watchOutsideClicks() {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localClick = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            guard let self, !self.isPrompting else { return event }
            if event.window === panel {
                activeModel?.noteMouseDown()
            } else if event.window.map({ $0.level.rawValue >= NSWindow.Level.popUpMenu.rawValue }) == true {
                // コンテキストメニューなどのポップアップ上のクリックでは閉じない
            } else {
                close()
            }
            return event
        }
        globalClick = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isPrompting else { return }
                self.close()
            }
        }
    }

    /// ダイアログを出す間はパネルを下げ（ダイアログが隠れないように）、閉じたら戻す
    private func prompting(_ body: () -> Void) {
        isPrompting = true
        panel?.orderOut(nil)
        body()
        isPrompting = false
        panel?.makeKeyAndOrderFront(nil)
    }

    func close(openedFrom strip: StripController? = nil) {
        if let strip, sourceStrip !== strip { return }
        guard let panel else { return }
        self.panel = nil
        activeModel?.finish()
        activeModel = nil
        sourceStrip?.windowSwitcherIsOpen = false
        sourceStrip = nil
        if let localClick { NSEvent.removeMonitor(localClick) }
        if let globalClick { NSEvent.removeMonitor(globalClick) }
        localClick = nil
        globalClick = nil
        panel.detach()
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !isPrompting else { return }
        if notification.object as? NSWindow === panel { close() }
    }

    #if DEBUG
    /// 見本に描く一覧と、その大きさ（本物と同じく中身に合わせる）。model にキーを送ると、選択・印が本物と同じく変わる（README の画像で使う）
    /// - Parameters:
    ///   - desktop: 最初に選ぶデスクトップ（ウインドウバーのボタンから開いたとき）
    ///   - visible: 開くディスプレイの使える範囲（本物と同じく、この中に収まるように並べる）
    static func preview(
        stage: StageController, screen: NSScreen, focusing desktop: UInt64? = nil,
        appearance: WindowSwitcherSettings.Appearance = .icons, fitting visible: CGRect = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    ) -> (model: DesktopPickerModel, view: some View, size: CGSize) {
        let model = DesktopPickerModel(stage: stage, screen: screen, thumbnails: ThumbnailStore(),
                                       appearance: appearance, focusing: desktop)
        let size = model.fitOverview(in: visible)
        // 見本に実際の画面は撮らない。撮れないときのアイコンと名前を描く。
        model.finish()
        return (model, DesktopPickerView(model: model), size)
    }
    #endif
}
