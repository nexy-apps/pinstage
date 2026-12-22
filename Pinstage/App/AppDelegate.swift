import AppKit
import os
import PinstageCore

/// アプリの入口
///
/// メニューバーに常駐し、ふだんは Dock には出さない（Info.plist の LSUIElement。設定・型の編集を開いている間だけ出す。DockIcon）。
/// ディスプレイの端（左・右・上・下から選ぶ）にストリップを出し、そこからステージ（最前面に出すウインドウの組み合わせ）を操作する。
@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let logger = Logger(pinstage: "app")

    private let stage = StageController()
    private let thumbnails = ThumbnailStore()
    private let shortcuts = ShortcutCenter()
    private let actions = AppActions()
    private lazy var strips = StripManager(stage: stage, thumbnails: thumbnails, shortcuts: shortcuts, actions: actions)
    private lazy var editor = LayoutEditorWindowController(stage: stage)
    private lazy var windowSetEditor = WindowSetEditorWindowController(stage: stage)
    private lazy var search = SearchController(stage: stage)
    private lazy var appSetPanel = AppSetPanelController(stage: stage)
    private lazy var desktopPicker = DesktopPickerController(stage: stage, thumbnails: thumbnails)
    private lazy var stripAvoider = StripAvoider(stage: stage, shownStripScreens: { [weak self] in self?.strips.shownScreens ?? [] })
    /// ログイン時に起動（設定の「一般」で切り替える。起動の記録にも状態を残す）
    private let launchAtLogin = LaunchAtLogin()
    /// 更新の状態（メニューバーのメニューと、設定の「一般」に出す）
    private let updates = AppUpdates(defaults: .standard, currentBuild: Bundle.main.buildNumber)
    /// 更新の仕組み（公開鍵の入っていないビルドでは nil。SparkleUpdater）
    private var updater: SparkleUpdater?
    private lazy var settingsWindow = SettingsWindowController(stage: stage, thumbnails: thumbnails, shortcuts: shortcuts, editor: editor,
                                                               launchAtLogin: launchAtLogin, updates: updates)
    private lazy var automation = AutomationCenter(stage: stage, strips: strips, search: search)
    private var statusItem: StatusItemController?
    /// 終了の合図（killall など）を受けて、ふつうに終了する
    private var terminateSignal: (any DispatchSourceSignal)?
    /// 動き始める前に届いた URL（グループを読み込んでから行う）
    private var pendingURLs: [URL] = []
    /// ステージ・ウインドウバーなどを動かし始めたか（開き直したときは、前の Pinstage を待ってから動き始める）
    private var isStarted = false

    static func main() {
        // 画面の言葉を読む前に、画面の言語を決める
        InterfaceLanguage.apply()
        #if DEBUG
        // 開発用: ストリップの見た目を、見本のデータで画像に描き出して終わる（--render-strip-preview 書き出す場所 [見た目] [幅] [場面] [辺]）
        if let index = CommandLine.arguments.firstIndex(of: "--render-strip-preview"), CommandLine.arguments.count > index + 1 {
            _ = NSApplication.shared
            let arguments = CommandLine.arguments
            let look = arguments.count > index + 2 ? StripPreview.Look(rawValue: arguments[index + 2]) : nil
            let width = arguments.count > index + 3 ? Double(arguments[index + 3]).map { CGFloat($0) } : nil
            let scenario = arguments.count > index + 4 ? StripPreview.Scenario(rawValue: arguments[index + 4]) : nil
            let edge = arguments.count > index + 5 ? StripEdge(rawValue: arguments[index + 5]) : nil
            // 挿入線の見本: --preview-drop 行の番号 [previous・between・following]（ドラッグ中の見た目は --preview-dragging、グループの落とす位置は --preview-group-drop 番号）
            func value(after flag: String, offset: Int = 1) -> String? {
                arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + offset) ? arguments[$0 + offset] : nil }
            }
            let sides: [String: StripDropTarget.BoundarySide] = ["previous": .previous, "between": .between, "following": .following]
            let target = value(after: "--preview-drop").flatMap { Int($0) }.map {
                StripDropTarget(index: $0, boundarySide: value(after: "--preview-drop", offset: 2).flatMap { sides[$0] })
            }
            StripPreview.render(
                to: URL(fileURLWithPath: arguments[index + 1]),
                look: look ?? .list, width: width, scenario: scenario ?? .normal, edge: edge ?? .left,
                appearance: arguments.contains("--light-preview") ? .aqua : .darkAqua, insertionTarget: target,
                dragsRow: arguments.contains("--preview-dragging"), groupDropIndex: value(after: "--preview-group-drop").flatMap { Int($0) }
            )
            exit(0)
        }
        // 開発用: ストリップのほかの画面を描き出して終わる（--render-view-preview 書き出す場所 画面）
        if let index = CommandLine.arguments.firstIndex(of: "--render-view-preview"), CommandLine.arguments.count > index + 2,
           let screen = StripPreview.Screen(rawValue: CommandLine.arguments[index + 2]) {
            _ = NSApplication.shared
            StripPreview.render(screen, to: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
            exit(0)
        }
        // 開発用: README に載せる見本の画像を作って終わる（--render-readme-images 書き出すフォルダ）
        if let index = CommandLine.arguments.firstIndex(of: "--render-readme-images"), CommandLine.arguments.count > index + 1 {
            _ = NSApplication.shared
            ReadmeImages.render(to: URL(fileURLWithPath: CommandLine.arguments[index + 1], isDirectory: true))
            exit(0)
        }
        #endif
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    /// Dock のアイコンを押したとき（設定・型の編集を開いている間だけ Dock に出る）。開いているウインドウを前に出す
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        DockIcon.bringWindowsToFront()
        return false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 確認の画面などに出すアイコンを、作ったアイコンにする（Dock に出すときは、DockIcon がもう一度設定する）
        AppIcon.applyToApp()
        handleTerminateSignal()
        // 言語を変えて開き直したときは、前の Pinstage がウインドウの並び順を保存して終わるのを待ってから動き始める
        Task { @MainActor in
            await AppRelaunch.waitForPreviousInstance()
            self.start()
        }
    }

    /// ステージ・ウインドウバー・ショートカット・メニューバーのアイコン・更新の仕組みを動かし始める
    private func start() {
        isStarted = true
        actions.openSettings = { [weak self] tab in self?.settingsWindow.show(tab: tab) }
        actions.createLayout = { [weak self] slots in self?.editor.createNew(from: slots) }
        actions.createLayoutForWindowSet = { [weak self] windowSet, screen in
            self?.editor.createNew { layout in
                self?.stage.setLayout(.custom(layout.id), ofWindowSet: windowSet, fallback: screen)
            }
        }
        actions.openSearch = { [weak self] in self?.search.show() }
        actions.openWindowSwitcher = { [weak self] desktop, strip in
            self?.desktopPicker.show(desktop: desktop, from: strip)
        }
        actions.closeWindowSwitcher = { [weak self] strip in self?.desktopPicker.close(openedFrom: strip) }
        actions.editWindowSet = { [weak self] windowSet in self?.windowSetEditor.edit(windowSet) }
        actions.openAppSets = { [weak self] desktop, title, screen in
            // メニューの項目から開くので、メニューが閉じ終わってから出す
            // （閉じる途中に出すと、メニューが閉じたときにキーウインドウでなくなり、すぐ閉じてしまう）
            DispatchQueue.main.async {
                self?.appSetPanel.show(desktop: desktop, desktopTitle: title, screen: screen)
            }
        }
        // 自動化（URL・「ショートカット」アプリ）から操作できるようにする
        AutomationCenter.shared = automation
        stage.onLibraryChanged = { PinstageShortcuts.updateAppShortcutParameters() }

        stage.start()
        strips.start()
        thumbnails.start()
        // 常に出しているウインドウバーの後ろに、ウインドウを入り込ませない。
        // ウインドウが開いた・閉じたなどの知らせも受け取り、1.5 秒ごとの読み直しを待たずに、すぐ一覧を変える
        stripAvoider.onWindowsChanged = { [weak self] in self?.stage.refresh() }
        stripAvoider.onFocusChanged = { [weak self] in self?.stage.scheduleFocusSync() }
        stripAvoider.start()
        shortcuts.perform = { [weak self] action in self?.perform(action) }
        shortcuts.start()
        updater = SparkleUpdater.start(updates: updates)
        statusItem = StatusItemController(stage: stage, strips: strips, shortcuts: shortcuts, actions: actions, updates: updates)
        // 不具合の報告・改善の依頼（中継の URL の入ったビルドだけ、メニューに出す）
        if let endpoint = Bundle.main.feedbackEndpoint {
            let reporter = FeedbackReporter(endpoint: endpoint, stage: stage, thumbnails: thumbnails, shortcuts: shortcuts,
                                            launchAtLogin: launchAtLogin, updates: updates)
            statusItem?.onReportFeedback = { reporter.show() }
        }
        logLaunch()
        pendingURLs.forEach(automation.open)
        pendingURLs = []
    }

    /// 起動したことを記録に残す（更新のあと、どの版が動いているか、許可と「ログイン時に起動」が引き継がれたかを、あとから確かめられるように）
    private func logLaunch() {
        let version = Bundle.main.shortVersion ?? "?"
        let build = Bundle.main.buildNumber ?? "?"
        // 許可は、設定の「一般」と同じ値を残す（起動のときに stage・thumbnails が問い合わせたもの）
        let accessibility = stage.isTrusted ? "許可あり" : "許可なし"
        let screenRecording = thumbnails.hasPermission ? "許可あり" : "許可なし"
        let loginItem = String(describing: launchAtLogin.status)
        Self.logger.notice("起動しました: 版 \(version, privacy: .public)（ビルド \(build, privacy: .public)）、アクセシビリティ: \(accessibility, privacy: .public)、画面収録: \(screenRecording, privacy: .public)、ログイン時に起動: \(loginItem, privacy: .public)")
    }

    /// pinstage://… の URL で開かれた（ランチャーのアプリ・ボタン操作のデバイス・ターミナルの open などから）
    func application(_ application: NSApplication, open urls: [URL]) {
        guard isStarted else {
            pendingURLs += urls
            return
        }
        urls.forEach(automation.open)
    }

    func applicationWillTerminate(_ notification: Notification) {
        // 動き始める前（前の Pinstage を待っている間）に終わるときは、何もしない（読み込む前の空の並び順で上書きしないように）
        guard isStarted else { return }
        thumbnails.stop()
        stripAvoider.stop()
        desktopPicker.close()
        strips.stop()
        stage.stop()
    }

    /// ショートカットが押された
    private func perform(_ action: ShortcutAction) {
        switch action {
        case .search:
            search.toggle()
        case .desktopList:
            if let shortcut = shortcuts.shortcut(for: .desktopList) {
                desktopPicker.openFromShortcut(modifiers: shortcut.menuModifierMask)
            }
        case .toggleStrip:
            strips.toggle()
        case .saveStageAsWindowSet:
            if let screen = StageController.screenUnderPointer { stage.saveStageAsWindowSet(on: screen) }
        case .recordScreenAsWindowSet:
            if let screen = StageController.screenUnderPointer { stage.recordScreenAsWindowSet(on: screen) }
        case .nextWindowSet:
            stage.recallAdjacentWindowSet(forward: true)
        case .previousWindowSet:
            stage.recallAdjacentWindowSet(forward: false)
        case .nextWindow:
            stage.showAdjacentWindow(forward: true)
        case .previousWindow:
            stage.showAdjacentWindow(forward: false)
        default:
            if let index = action.windowSetIndex { stage.recallWindowSet(at: index) }
        }
    }

    /// killall（make run・make stop）で送られる終了の合図でも、すぐには止まらず、ふつうに終了する
    private func handleTerminateSignal() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            MainActor.assumeIsolated {
                NSApp.terminate(nil)
            }
        }
        source.resume()
        terminateSignal = source
    }
}
