import AppKit
import PinstageCore
import SwiftUI

/// あるデスクトップを相手に、アプリの一覧を登録する・呼び出す・直す（右クリックのメニューとアプリの一覧の画面で共通）
///
/// 登録・上書きするのは、相手のデスクトップのウインドウバーに並ぶアプリ。呼び出すと、一覧のアプリを相手のデスクトップに揃える
struct AppSetEditor {
    let stage: StageController
    /// 相手のデスクトップ（nil なら、いま見ているデスクトップ）
    let desktop: UInt64?
    /// 相手のデスクトップの名前（「デスクトップ 2」。いま見ているデスクトップなら nil で、「このデスクトップ」と書く）
    let desktopTitle: String?
    /// 相手のディスプレイ
    let screen: NSScreen

    /// 相手のデスクトップのウインドウバーに並ぶアプリ（登録すると一覧になるもの）
    var currentApps: [AppSet.App] {
        stage.appSetApps(onDesktop: desktop, screen: screen)
    }

    // MARK: - 文言

    /// 「このデスクトップのアプリ一覧」「デスクトップ 2のアプリ一覧」
    var appsHeading: LocalizedStringKey {
        guard let desktopTitle else { return "このデスクトップのアプリ一覧" }
        return "\(desktopTitle)のアプリ一覧"
    }

    var registerTitle: LocalizedStringKey {
        guard let desktopTitle else { return "このデスクトップのアプリ一覧を登録…" }
        return "\(desktopTitle)のアプリ一覧を登録…"
    }

    var overwriteTitle: LocalizedStringKey {
        guard let desktopTitle else { return "このデスクトップのアプリ一覧で上書き" }
        return "\(desktopTitle)のアプリ一覧で上書き"
    }

    // MARK: - 操作

    func recall(_ set: AppSet) {
        stage.recallAppSet(set, onDesktop: desktop, screen: screen)
    }

    /// 名前を聞いてから、ウインドウバーに並ぶアプリを一覧として登録する（アプリがなければ、警告音だけ）。登録した一覧を返す
    /// - Parameter whilePrompting: 名前を聞くダイアログを出す間にすること（パネルを下げておくなど）
    @discardableResult
    func register(whilePrompting: (() -> Void) -> Void = { $0() }) -> AppSet? {
        guard hasApps() else { return nil }
        let defaultName = stage.library.nextAppSetName(prefix: .appSet)
        guard let name = askName(defaultValue: defaultName, whilePrompting: whilePrompting) else { return nil }
        return stage.saveAppSet(onDesktop: desktop, screen: screen, name: name)
    }

    /// 一覧のアプリを、ウインドウバーに並ぶアプリで上書きする（アプリがなければ、警告音だけ）
    func overwrite(_ set: AppSet) {
        guard hasApps() else { return }
        stage.overwriteAppSet(set.id, onDesktop: desktop, screen: screen)
    }

    func rename(_ set: AppSet, whilePrompting: (() -> Void) -> Void = { $0() }) {
        if let name = askName(defaultValue: set.name, whilePrompting: whilePrompting) {
            stage.renameAppSet(set.id, to: name)
        }
    }

    func delete(_ set: AppSet) {
        stage.deleteAppSet(set.id)
    }

    /// ウインドウバーにアプリが並んでいるか（なければ警告音を鳴らす）
    private func hasApps() -> Bool {
        guard currentApps.isEmpty else { return true }
        NSSound.beep()
        return false
    }

    private func askName(defaultValue: String, whilePrompting: (() -> Void) -> Void) -> String? {
        var name: String?
        whilePrompting {
            name = TextPrompt.ask(title: "アプリ一覧の名前", defaultValue: defaultValue)
        }
        return name
    }
}

extension AppSet {
    /// 入っているアプリの名前（登録したときの名前）を、画面の言語の並べ方でつないだもの（「Safari、メール」）
    var appNames: String {
        ListFormatter.localizedString(byJoining: apps.map(\.name))
    }
}
