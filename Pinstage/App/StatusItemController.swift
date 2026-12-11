import AppKit
import PinstageCore

/// メニューバーのアイコンとメニュー（ストリップの出し入れ・アプリの一覧の呼び出し・出し方・型・設定・アップデートを確認・不具合の報告・終了）
///
/// 新しい版を見つけたら、アイコンを右下に下向きの矢印の丸が入ったものに替え、メニューのいちばん上で知らせる（Pinshelf と同じ）
final class StatusItemController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let stage: StageController
    private let strips: StripManager
    private let shortcuts: ShortcutCenter
    private let actions: AppActions
    /// 更新の状態（新しい版の知らせ・「アップデートを確認…」）
    private let updates: AppUpdates
    /// ふだんのアイコン
    private let normalIcon = AppIcon.symbol(accessibilityDescription: "Pinstage")
    /// 新しい版があるときのアイコン（右下に下向きの矢印の丸）
    private let updateIcon = AppIcon.symbolWithUpdateBadge(accessibilityDescription: String(localized: "Pinstage（新しいバージョンがあります）"))

    private static let toolTip = "Pinstage"

    /// 「不具合の報告・改善の依頼…」を選んだ。nil のとき（中継の URL のないビルド）は、メニューに出さない
    var onReportFeedback: (() -> Void)?

    init(stage: StageController, strips: StripManager, shortcuts: ShortcutCenter, actions: AppActions, updates: AppUpdates) {
        self.stage = stage
        self.strips = strips
        self.shortcuts = shortcuts
        self.actions = actions
        self.updates = updates
        super.init()
        if let button = statusItem.button {
            // アプリのアイコンと同じ絵の、1 色の印（テンプレート画像）
            button.image = normalIcon
            button.toolTip = Self.toolTip
        }
        updates.onPendingVersionChange = { [weak self] version in
            self?.showPendingUpdate(version)
        }
        showPendingUpdate(updates.pendingVersion)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    /// メニューの項目に、その操作のショートカットを出す。
    /// メニューに出せるのは 1 文字のキーだけ（Space・F1 などは出さない。ショートカットそのものは効く）
    private func showShortcut(for action: ShortcutAction, on item: NSMenuItem) {
        guard let shortcut = shortcuts.shortcut(for: action), shortcut.key.count == 1 else { return }
        item.keyEquivalent = shortcut.key.lowercased()
        item.keyEquivalentModifierMask = shortcut.menuModifierMask
    }

    /// メニューを開くたびに作り直す（設定のチェックとショートカットを今の値に合わせるため）
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        // 自動で見つけた新しい版は、いちばん上で知らせる（選ぶと、更新の画面が出る）
        if let version = updates.pendingVersion {
            let update = item("新しいバージョン \(version) があります…", action: #selector(checkForUpdates))
            update.image = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)
            menu.addItem(update)
            menu.addItem(.separator())
        }

        let search = item("検索…", action: #selector(openSearch))
        showShortcut(for: .search, on: search)
        menu.addItem(search)
        menu.addItem(.separator())

        // 登録したアプリの一覧（選ぶと、ポインタのあるディスプレイの、いま見ているデスクトップに揃える）
        if !stage.library.appSets.isEmpty {
            menu.addItem(.sectionHeader(title: String(localized: "アプリ一覧を呼び出す")))
            for set in stage.library.appSets {
                let setItem = NSMenuItem(title: set.name, action: #selector(recallAppSet(_:)), keyEquivalent: "")
                setItem.target = self
                setItem.representedObject = set.id
                setItem.subtitle = set.appNames
                menu.addItem(setItem)
            }
            menu.addItem(item("アプリ一覧を開く…", action: #selector(openAppSets)))
            menu.addItem(.separator())
        }

        menu.addItem(.sectionHeader(title: String(localized: "ウインドウバー")))
        for mode in StripMode.allCases {
            let modeItem = item(mode.title, action: #selector(selectMode(_:)))
            modeItem.representedObject = mode.rawValue
            modeItem.state = stage.stripSettings.mode == mode ? .on : .off
            menu.addItem(modeItem)
        }
        // 出す・隠すは、ふだん隠しておく出し方（自動で隠す・常に隠す）のときだけ（常に出すときは隠せないので出さない）
        if stage.stripSettings.mode.allowsManualToggle {
            menu.addItem(.separator())
            let toggle = item(strips.anyShown ? "ウインドウバーを隠す" : "ウインドウバーを出す", action: #selector(toggleStrip))
            showShortcut(for: .toggleStrip, on: toggle)
            menu.addItem(toggle)
        }

        menu.addItem(.separator())
        menu.addItem(item("並べ方の型を作る…", action: #selector(newLayout)))
        if !stage.isTrusted {
            menu.addItem(item("アクセシビリティの許可を設定…", action: #selector(openAccessibility)))
        }
        menu.addItem(.separator())
        let settings = item("設定…", action: #selector(openSettings))
        settings.keyEquivalent = ","
        menu.addItem(settings)
        // 更新の機能を使えるビルドだけ（公開鍵の入っていないビルドでは出さない）
        if updates.isAvailable {
            let check = item("アップデートを確認…", action: #selector(checkForUpdates))
            // 裏で確かめている途中・ダウンロードの途中は選べない
            check.isEnabled = updates.canCheck
            menu.addItem(check)
        }
        // 不具合の報告・改善の依頼（中継の URL の入ったビルドだけ）
        if onReportFeedback != nil {
            menu.addItem(item("不具合の報告・改善の依頼…", action: #selector(reportFeedback)))
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: String(localized: "Pinstage を終了"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func item(_ title: LocalizedStringResource, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: String(localized: title), action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func toggleStrip() { strips.toggle() }

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = StripMode(rawValue: raw) else { return }
        stage.stripSettings.mode = mode
    }

    @objc private func recallAppSet(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID, let set = stage.library.appSet(id: id),
              let screen = StageController.screenUnderPointer else { return }
        stage.recallAppSet(set, onDesktop: nil, screen: screen)
    }

    @objc private func openAppSets() {
        guard let screen = StageController.screenUnderPointer else { return }
        actions.openAppSets(nil, nil, screen)
    }

    @objc private func newLayout() { actions.createLayout([]) }
    @objc private func openSearch() { actions.openSearch() }
    @objc private func openSettings() { actions.openSettings(nil) }
    @objc private func openAccessibility() { AccessibilityPermission.openSettings() }
    @objc private func checkForUpdates() { updates.check() }
    @objc private func reportFeedback() { onReportFeedback?() }

    // MARK: - 新しい版の知らせ

    /// 知らせる新しい版があれば、矢印の入ったアイコンに替え、なければふだんのアイコンに戻す
    private func showPendingUpdate(_ version: String?) {
        statusItem.button?.image = version == nil ? normalIcon : updateIcon
        statusItem.button?.toolTip = version.map { String(localized: "Pinstage（新しいバージョン \($0) があります）") } ?? Self.toolTip
    }
}
