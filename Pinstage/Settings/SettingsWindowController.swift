import AppKit
import PinstageCore
import SwiftUI

/// 設定のタブ
enum SettingsTab: Int {
    case general
    case strip
    case appOrder
    case switcher
    case layouts
    case shortcuts
    case automation
}

/// 設定のウインドウ。macOS の設定画面と同じく、上のツールバーのタブで項目を分ける（Pinshelf と同じ作り）
///
/// メニューバー常駐のアプリでは SwiftUI の Settings が後ろに隠れることがあるので、自前のウインドウで開き、前面に出す。
final class SettingsWindowController {
    private let stage: StageController
    private let thumbnails: ThumbnailStore
    private let shortcuts: ShortcutCenter
    private let editor: LayoutEditorWindowController
    private let launchAtLogin: LaunchAtLogin
    private let updates: AppUpdates
    private lazy var recorder = ShortcutRecorderModel(shortcuts: shortcuts)
    private var window: NSWindow?
    private var tabs: NSTabViewController?
    private var closeObserver: NSObjectProtocol?

    init(stage: StageController, thumbnails: ThumbnailStore, shortcuts: ShortcutCenter, editor: LayoutEditorWindowController,
         launchAtLogin: LaunchAtLogin, updates: AppUpdates) {
        self.stage = stage
        self.thumbnails = thumbnails
        self.shortcuts = shortcuts
        self.editor = editor
        self.launchAtLogin = launchAtLogin
        self.updates = updates
    }

    func show(tab: SettingsTab? = nil) {
        let window = self.window ?? makeWindow()
        self.window = window
        if let tab { tabs?.selectedTabViewItemIndex = tab.rawValue }
        // 開いている間は Dock にアイコンを出す（Dock と ⌘Tab から戻れるように。閉じたら消える）
        DockIcon.present(window)
    }

    private func makeWindow() -> NSWindow {
        let tabs = SettingsTabViewController()
        tabs.tabStyle = .toolbar
        let general = GeneralSettingsView(stage: stage, thumbnails: thumbnails, launchAtLogin: launchAtLogin, updates: updates)
        tabs.addTabViewItem(makeTab("一般", symbol: "gearshape", view: general))
        tabs.addTabViewItem(makeTab("ウインドウバー", symbol: "sidebar.left", view: StripSettingsView(stage: stage, thumbnails: thumbnails)))
        tabs.addTabViewItem(makeTab("アプリの並び順", symbol: "list.bullet.indent", view: StripAppOrderSettings(stage: stage)))
        tabs.addTabViewItem(makeTab(WindowSwitcherSettings.title, symbol: "square.grid.3x2",
                                    view: SwitcherSettingsView(stage: stage, thumbnails: thumbnails, shortcuts: shortcuts, recorder: recorder)))
        tabs.addTabViewItem(makeTab("並べ方の型", symbol: "rectangle.split.3x1", view: LayoutsSettingsView(stage: stage, editor: editor)))
        tabs.addTabViewItem(makeTab("ショートカット", symbol: "command", view: ShortcutSettingsView(shortcuts: shortcuts, recorder: recorder, stage: stage)))
        tabs.addTabViewItem(makeTab("自動化", symbol: "gearshape.2", view: AutomationSettingsView(stage: stage)))
        self.tabs = tabs

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        // 最初のタブの名前を、ウインドウの名前にする（何もしないと「Untitled」になる）
        window.title = tabs.tabViewItems.first?.label ?? String(localized: "設定")
        window.isReleasedWhenClosed = false
        window.center()
        recorder.window = window
        // ショートカットを記録したまま閉じたら、記録をやめる（記録している間は、すべてのショートカットを止めているため）
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.recorder.stop() }
        }
        return window
    }

    private func makeTab<Content: View>(_ title: LocalizedStringResource, symbol: String, view: Content) -> NSTabViewItem {
        let label = String(localized: title)
        let controller = NSHostingController(rootView: view)
        controller.title = label
        // タブごとの中身の大きさに合わせて、ウインドウの大きさを変える
        controller.sizingOptions = [.preferredContentSize]
        let item = NSTabViewItem(viewController: controller)
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        return item
    }
}

/// 設定のタブ。選んだタブの名前を、ウインドウの名前にする（macOS の設定画面と同じ）
private final class SettingsTabViewController: NSTabViewController {
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        if let label = tabViewItem?.label {
            view.window?.title = label
        }
    }
}

extension StripMode: SettingsOption {}
extension StripEdge: SettingsOption {}
extension StripItemSize: SettingsOption {}
extension StripIconSize: SettingsOption {}
extension StripDisplays: SettingsOption {}
extension StripDesktopButtons: SettingsOption {}
extension SingleWindowSize: SettingsOption {}
extension WindowSwitcherSettings.Grouping: SettingsOption {}
extension WindowSwitcherSettings.Appearance: SettingsOption {}
extension WindowSwitcherSettings.DisplaySize: SettingsOption {}
extension WindowSwitcherSettings.Confirmation: SettingsOption {}
extension AppLanguage: SettingsOption {}
