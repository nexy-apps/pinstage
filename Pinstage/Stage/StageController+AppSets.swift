import AppKit
import PinstageCore

/// アプリの一覧（あるデスクトップのウインドウバーに並んでいたアプリ）の登録・呼び出し
///
/// 呼び出すと、一覧のアプリを、呼び出したデスクトップに揃える（何をするかは PinstageCore の AppSetRecall が決める）。
/// - 起動していないアプリは起動する（ウインドウは、いまのデスクトップに出る）
/// - 起動しているのにウインドウがないアプリには、ウインドウを開き直すよう頼む
/// - ほかのデスクトップにだけウインドウがあるアプリは、Dock の「割り当て先」で連れてくる（DockAssignment。アプリのウインドウは全部移る）。
///   行き先のディスプレイからはみ出たウインドウは、ステージの中へ入れる
/// - 揃えられなかったアプリ（見つからない・連れてこられない・Dock で割り当て先を決めてある）は、あとでまとめて知らせる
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
    /// （移り方は DesktopSwitch。移れなかったときは、いま見ているデスクトップに呼び出す）。呼び出している途中なら何もしない
    /// - Parameters:
    ///   - desktop: 呼び出すデスクトップ（nil なら、いま見ているデスクトップ）
    ///   - screen: 呼び出すディスプレイ（右クリックしたウインドウバーのディスプレイ。メニューバー・自動化からは、ポインタのあるディスプレイ）
    /// - Returns: 呼び出す仕事（終わるまで待つときに使う。呼び出している途中で何もしなかったときは nil）
    @discardableResult
    func recallAppSet(_ set: AppSet, onDesktop desktop: UInt64?, screen: NSScreen) -> Task<Void, Never>? {
        guard !AppSetRecallProgress.isRecalling else { return nil }
        AppSetRecallProgress.isRecalling = true
        return Task { @MainActor in
            defer { AppSetRecallProgress.isRecalling = false }
            if let desktop, !SkyLight.currentSpaces().contains(desktop), let target = self.screen(showing: desktop) {
                let arrived = await DesktopSwitch.show(desktop, on: target)
                DesktopTrace.log("アプリの一覧の呼び出しでデスクトップへ", arrived ? "移れた: \(desktop)" : "移れなかった（いまのデスクトップに呼び出す）: \(desktop)")
                DesktopSwitch.finish()
                await bringApps(of: set, toDesktop: arrived ? desktop : nil, screen: target)
            } else {
                await bringApps(of: set, toDesktop: desktop, screen: screen)
            }
        }
    }

    /// 一覧のアプリを、そのデスクトップに揃える（揃えられなかったアプリは、まとめて知らせる）
    @MainActor
    private func bringApps(of set: AppSet, toDesktop desktop: UInt64?, screen: NSScreen) async {
        refresh()
        let running = NSWorkspace.shared.runningBundleIDs
        let here = Set(windowBarItems(onDesktop: desktop, screen: screen).compactMap(\.bundleID))
        let anywhere = Set(windows.lazy.filter { !self.hiddenWindowIDs.contains($0.id) }.compactMap(\.bundleID))
        var report = AppSetReport()
        var elsewhere: [AppSet.App] = []
        for app in set.apps {
            let action = AppSetRecall.action(
                isRunning: running.contains(app.bundleID),
                hasWindowHere: here.contains(app.bundleID),
                hasWindowAnywhere: anywhere.contains(app.bundleID)
            )
            switch action {
            case .launch, .reopen:
                if !launchApp(bundleID: app.bundleID) { report.missing.append(app) }
            case .present:
                break
            case .elsewhere:
                elsewhere.append(app)
            }
        }
        // ほかのデスクトップにだけウインドウがあるアプリは、Dock の「割り当て先」で連れてくる（1 つずつ）
        let target = desktop ?? currentDesktop(of: screen)
        var brought = Set<String>()
        for app in elsewhere {
            guard let target, let process = NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).first else {
                report.failed.append(app)
                continue
            }
            let result = await DockAssignment.bring(process, to: target)
            DesktopTrace.log("アプリの一覧で連れてくる", "\(app.bundleID): \(result)")
            switch result {
            case .moved: brought.insert(app.bundleID)
            case .failed: report.failed.append(app)
            case .alreadyAssigned(.allDesktops): report.allDesktops.append(app)
            case .alreadyAssigned(.desktop): report.assigned.append(app)
            case .stillAssigned:
                brought.insert(app.bundleID)
                report.stillAssigned.append(app)
            }
        }
        if !elsewhere.isEmpty { refresh() }
        if let target, !brought.isEmpty, fitWindows(of: brought, onDesktop: target, screen: screen) { refresh() }
        report.showIfNeeded()
    }

    /// 連れてきたアプリのウインドウが、行き先のディスプレイのステージからはみ出ていたら、はみ出た分だけ中へ入れる（入りきらなければ縮める）。
    /// 動かしたら true
    ///
    /// ほかのディスプレイのデスクトップから連れてくると、ウインドウが元の位置のまま、行き先のディスプレイからはみ出て着くことがある。
    /// ウインドウバーは、枠がいちばん大きく重なるディスプレイに並べるので、はみ出たままだと、どちらのウインドウバーにも出ない
    private func fitWindows(of bundleIDs: Set<String>, onDesktop desktop: UInt64, screen: NSScreen) -> Bool {
        let area = stageArea(on: screen)
        var moved = false
        for item in windows where item.bundleID.map(bundleIDs.contains) == true && !item.isMinimized
            && windowSpaces?[item.id]?.contains(desktop) != false {
            guard let frame = AXWindow.frame(of: item.id) else { continue }
            let fitted = StageLayout.fit(frame, into: area)
            guard fitted != frame else { continue }
            AXWindow.setFrame(item.id, pid: item.pid, to: fitted)
            moved = true
        }
        return moved
    }

    /// そのディスプレイで、いま表に出ているデスクトップ（非公開の API が使えなければ nil）
    private func currentDesktop(of screen: NSScreen) -> UInt64? {
        SkyLight.displays().flatMap { SkyLight.display(forKey: Self.displayKey(screen), in: $0) }?.current
    }
}

/// アプリの一覧を呼び出している途中か（続けて押したとき、二重に連れてこないように）
@MainActor
private enum AppSetRecallProgress {
    static var isRecalling = false
}

/// アプリの一覧を呼び出したとき、揃えられなかったアプリを知らせるダイアログ
private struct AppSetReport {
    /// 見つからなかった（消したアプリ）
    var missing: [AppSet.App] = []
    /// 連れてこられなかった（Dock に出ないアプリ・Dock のメニューの形が違う・移ってこなかった）
    var failed: [AppSet.App] = []
    /// Dock で「すべてのデスクトップ」に割り当ててあり、ウインドウがほかのディスプレイにある
    /// （「すべてのデスクトップ」のウインドウは、そのディスプレイのデスクトップにだけ出る。連れてくると、元の割り当てに戻せないため触らない）
    var allDesktops: [AppSet.App] = []
    /// Dock で決まったデスクトップに割り当ててあるので、触らなかった（連れてくると、元の割り当てに戻せないため）
    var assigned: [AppSet.App] = []
    /// 連れてきたが、割り当て先を「なし」に戻せなかった
    var stillAssigned: [AppSet.App] = []

    @MainActor
    func showIfNeeded() {
        var lines: [String] = []
        if !failed.isEmpty {
            lines.append(String(localized: "ほかのデスクトップから連れてこられなかったアプリ: \(AppSet.joinedNames(failed))"))
        }
        if !allDesktops.isEmpty {
            lines.append(String(localized: "Dock で「すべてのデスクトップ」に割り当ててあり、ウインドウがほかのディスプレイにあるアプリ（割り当てを変えないよう、そのままにしました）: \(AppSet.joinedNames(allDesktops))"))
        }
        if !assigned.isEmpty {
            lines.append(String(localized: "Dock でほかのデスクトップに割り当ててあるアプリ（割り当てを変えないよう、そのままにしました）: \(AppSet.joinedNames(assigned))"))
        }
        if !stillAssigned.isEmpty {
            lines.append(String(localized: "割り当て先を「なし」に戻せなかったアプリ（Dock の「オプション」で戻せます）: \(AppSet.joinedNames(stillAssigned))"))
        }
        if !missing.isEmpty {
            lines.append(String(localized: "見つからなかったアプリ: \(AppSet.joinedNames(missing))"))
        }
        guard !lines.isEmpty else { return }
        // メニューバーだけに常駐しているので、前面に出してから見せる
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = String(localized: "一部のアプリを、このデスクトップに出せませんでした")
        alert.informativeText = lines.joined(separator: "\n")
        alert.addButton(withTitle: String(localized: "OK"))
        alert.runModal()
    }
}

extension AppSet {
    /// 入っているアプリの名前（登録したときの名前）を、画面の言語の並べ方でつないだもの（「Safari、メール」）
    var appNames: String { Self.joinedNames(apps) }

    static func joinedNames(_ apps: [App]) -> String {
        ListFormatter.localizedString(byJoining: apps.map(\.name))
    }
}
