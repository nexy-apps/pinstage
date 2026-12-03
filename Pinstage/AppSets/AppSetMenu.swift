import AppKit
import PinstageCore
import SwiftUI

/// ウインドウバーのデスクトップのボタン（まとめボタンも）の右クリックに出す、アプリの一覧のメニュー
///
/// - 登録: そのデスクトップのウインドウバーに並ぶアプリを、名前を付けて一覧にする
/// - 呼び出す: 一覧のアプリを、そのデスクトップに揃える（いま見ていないデスクトップなら、先に移る）。一覧の名前の下に、入っているアプリの名前を出す
/// - 開く: アプリの一覧の画面（AppSetPanelController。中身をアイコンで見て選べる）
/// - 編集: そのデスクトップのアプリ一覧で上書き・名前の変更・削除
struct AppSetMenu: View {
    let stage: StageController
    let actions: AppActions
    /// 相手のデスクトップ（nil なら、いま見ているデスクトップ）
    let desktop: UInt64?
    /// 相手のデスクトップの名前（「デスクトップ 2」。いま見ているデスクトップなら nil で、「このデスクトップ」と書く）
    let desktopTitle: String?
    /// 右クリックしたウインドウバーのディスプレイ
    let screen: NSScreen

    var body: some View {
        let sets = stage.library.appSets
        Button(registerTitle) { register() }
        if !sets.isEmpty {
            Section("アプリ一覧を呼び出す") {
                ForEach(sets) { set in
                    Button {
                        stage.recallAppSet(set, onDesktop: desktop, screen: screen)
                    } label: {
                        Text(set.name)
                        Text(set.appNames)
                    }
                }
            }
            Button("アプリ一覧を開く…") { actions.openAppSets(desktop, desktopTitle, screen) }
            Menu("アプリ一覧を編集") {
                ForEach(sets) { set in
                    Menu(set.name) {
                        Button(overwriteTitle) { overwrite(set) }
                        Button("名前を変更…") {
                            if let name = TextPrompt.ask(title: "アプリ一覧の名前", defaultValue: set.name) {
                                stage.renameAppSet(set.id, to: name)
                            }
                        }
                        Divider()
                        Button("削除", role: .destructive) { stage.deleteAppSet(set.id) }
                    }
                }
            }
        }
    }

    private var registerTitle: LocalizedStringKey {
        guard let desktopTitle else { return "このデスクトップのアプリ一覧を登録…" }
        return "\(desktopTitle)のアプリ一覧を登録…"
    }

    private var overwriteTitle: LocalizedStringKey {
        guard let desktopTitle else { return "このデスクトップのアプリ一覧で上書き" }
        return "\(desktopTitle)のアプリ一覧で上書き"
    }

    /// 名前を聞いてから登録する（ウインドウバーにアプリがなければ、警告音だけ）
    private func register() {
        guard hasApps(),
              let name = TextPrompt.ask(title: "アプリ一覧の名前", defaultValue: stage.library.nextAppSetName(prefix: .appSet))
        else { return }
        stage.saveAppSet(onDesktop: desktop, screen: screen, name: name)
    }

    /// ウインドウバーに並ぶアプリで上書きする（アプリがなければ、警告音だけ）
    private func overwrite(_ set: AppSet) {
        guard hasApps() else { return }
        stage.overwriteAppSet(set.id, onDesktop: desktop, screen: screen)
    }

    /// そのデスクトップのウインドウバーにアプリが並んでいるか（なければ警告音を鳴らす）
    private func hasApps() -> Bool {
        guard stage.appSetApps(onDesktop: desktop, screen: screen).isEmpty else { return true }
        NSSound.beep()
        return false
    }
}
