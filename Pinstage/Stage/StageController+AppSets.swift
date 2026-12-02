import AppKit
import PinstageCore

/// アプリの一覧（あるデスクトップのウインドウバーに並んでいたアプリ）の登録・呼び出し
///
/// 呼び出すと、一覧のアプリを、呼び出したデスクトップに揃える（何をするかは PinstageCore の AppSetRecall が決める）。
/// - 起動していないアプリは起動する（ウインドウは、いまのデスクトップに出る）
/// - 起動しているのにウインドウがないアプリには、ウインドウを開き直すよう頼む
/// - ほかのデスクトップにだけウインドウがあるアプリは、連れてこられないので、あとでまとめて知らせる
/// 一覧にないアプリのウインドウは、そのまま残す。並べ方も変えない
extension StageController {
    /// そのデスクトップのウインドウバーに並ぶウインドウ（そのディスプレイの。ウインドウバーと同じ並び順）
    /// - Parameter desktop: デスクトップ（nil なら、いま見ているデスクトップ）
    func windowBarItems(onDesktop desktop: UInt64?, screen: NSScreen) -> [WindowItem] {
        guard let desktop, let windowSpaces else {
            return spaceWindows(on: screen, spaceIDs: currentSpaceIDs)
        }
        let ids = Set(windows.lazy.filter { windowSpaces[$0.id]?.contains(desktop) == true }.map(\.id))
        return spaceWindows(on: screen, spaceIDs: ids)
    }

    /// そのデスクトップのウインドウバーに並ぶアプリ（登録するアプリ。Pinstage 自身は入れない）
    func appSetApps(onDesktop desktop: UInt64?, screen: NSScreen) -> [AppSet.App] {
        let items = windowBarItems(onDesktop: desktop, screen: screen)
        return AppSet.apps(
            from: items.map { (bundleID: $0.bundleID, appName: $0.appName) },
            excluding: Set([Bundle.main.bundleIdentifier].compactMap { $0 })
        )
    }

    // MARK: - 登録する・直す

    /// そのデスクトップのウインドウバーに並ぶアプリを、一覧として登録する（名前がなければ仮の名前）。登録した一覧を返す
    @discardableResult
    func saveAppSet(onDesktop desktop: UInt64?, screen: NSScreen, name: String?) -> AppSet? {
        let apps = appSetApps(onDesktop: desktop, screen: screen)
        guard !apps.isEmpty else { return nil }
        return editLibrary { $0.addAppSet(name: name, defaultPrefix: .appSet, apps: apps) }
    }

    /// 一覧のアプリを、そのデスクトップのウインドウバーに並ぶアプリで上書きする（名前と並び順はそのまま）
    func overwriteAppSet(_ id: UUID, onDesktop desktop: UInt64?, screen: NSScreen) {
        let apps = appSetApps(onDesktop: desktop, screen: screen)
        guard !apps.isEmpty else { return }
        editLibrary { $0.setApps(apps, ofAppSet: id) }
    }

    func renameAppSet(_ id: UUID, to name: String) {
        editLibrary { $0.renameAppSet(id, to: name) }
    }

    func deleteAppSet(_ id: UUID) {
        editLibrary { $0.removeAppSet(id) }
    }

    // MARK: - 呼び出す

    /// 一覧を、そのデスクトップに呼び出す。いま見ていないデスクトップなら、先にそのデスクトップへ移る
    /// （移り方は DesktopSwitch。移れなかったときは、いま見ているデスクトップに呼び出す）
    /// - Parameters:
    ///   - desktop: 呼び出すデスクトップ（nil なら、いま見ているデスクトップ）
    ///   - screen: 右クリックしたウインドウバーのディスプレイ
    func recallAppSet(_ set: AppSet, onDesktop desktop: UInt64?, screen: NSScreen) {
        Task { @MainActor in
            if let desktop, !SkyLight.currentSpaces().contains(desktop), let target = self.screen(showing: desktop) {
                let arrived = await DesktopSwitch.show(desktop, on: target)
                DesktopTrace.log("アプリの一覧の呼び出しでデスクトップへ", arrived ? "移れた: \(desktop)" : "移れなかった（いまのデスクトップに呼び出す）: \(desktop)")
                bringApps(of: set, toDesktop: arrived ? desktop : nil, screen: target)
                DesktopSwitch.finish()
            } else {
                bringApps(of: set, toDesktop: desktop, screen: screen)
            }
        }
    }

    /// 一覧のアプリを、そのデスクトップに揃える（揃えられなかったアプリは、まとめて知らせる）
    private func bringApps(of set: AppSet, toDesktop desktop: UInt64?, screen: NSScreen) {
        refresh()
        let running = NSWorkspace.shared.runningBundleIDs
        let here = Set(windowBarItems(onDesktop: desktop, screen: screen).compactMap(\.bundleID))
        let anywhere = Set(windows.lazy.filter { !self.hiddenWindowIDs.contains($0.id) }.compactMap(\.bundleID))
        var missing: [AppSet.App] = []
        var elsewhere: [AppSet.App] = []
        for app in set.apps {
            let action = AppSetRecall.action(
                isRunning: running.contains(app.bundleID),
                hasWindowHere: here.contains(app.bundleID),
                hasWindowAnywhere: anywhere.contains(app.bundleID)
            )
            switch action {
            case .launch, .reopen:
                if !launchApp(bundleID: app.bundleID) { missing.append(app) }
            case .present:
                break
            case .elsewhere:
                elsewhere.append(app)
            }
        }
        if !missing.isEmpty || !elsewhere.isEmpty {
            AppSetReport.show(missing: missing, elsewhere: elsewhere)
        }
    }
}

/// アプリの一覧を呼び出したとき、揃えられなかったアプリを知らせるダイアログ
private enum AppSetReport {
    static func show(missing: [AppSet.App], elsewhere: [AppSet.App]) {
        var lines: [String] = []
        if !elsewhere.isEmpty {
            lines.append(String(localized: "ほかのデスクトップで起動しているアプリ: \(names(elsewhere))"))
        }
        if !missing.isEmpty {
            lines.append(String(localized: "見つからなかったアプリ: \(names(missing))"))
        }
        // メニューバーだけに常駐しているので、前面に出してから見せる
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = String(localized: "一部のアプリを、このデスクトップに出せませんでした")
        alert.informativeText = lines.joined(separator: "\n")
        alert.addButton(withTitle: String(localized: "OK"))
        alert.runModal()
    }

    /// アプリの名前（登録したときの名前）を、画面の言語の並べ方でつなぐ（「Safari、メール」）
    private static func names(_ apps: [AppSet.App]) -> String {
        ListFormatter.localizedString(byJoining: apps.map(\.name))
    }
}
