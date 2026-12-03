import AppKit
import PinstageCore
import SwiftUI

/// ウインドウバーのデスクトップのボタン（まとめボタンも）の右クリックに出す、アプリの一覧のメニュー
///
/// - 登録: そのデスクトップのウインドウバーに並ぶアプリを、名前を付けて一覧にする
/// - 呼び出す: 一覧のアプリを、そのデスクトップに揃える（いま見ていないデスクトップなら、先に移る）。一覧の名前の下に、入っているアプリの名前を出す
/// - 開く: アプリの一覧の画面（AppSetPanelController。中身をアイコンで見て選べる）
/// - 編集: そのデスクトップのアプリ一覧で上書き・名前の変更・削除
/// 登録・呼び出し・編集のしかたと文言は、アプリの一覧の画面と同じもの（AppSetEditor）を使う
struct AppSetMenu: View {
    let stage: StageController
    let actions: AppActions
    /// 相手のデスクトップ（nil なら、いま見ているデスクトップ）
    let desktop: UInt64?
    /// 相手のデスクトップの名前（「デスクトップ 2」。いま見ているデスクトップなら nil で、「このデスクトップ」と書く）
    let desktopTitle: String?
    /// 右クリックしたウインドウバーのディスプレイ
    let screen: NSScreen

    private var editor: AppSetEditor {
        AppSetEditor(stage: stage, desktop: desktop, desktopTitle: desktopTitle, screen: screen)
    }

    var body: some View {
        let sets = stage.library.appSets
        let editor = self.editor
        Button(editor.registerTitle) { editor.register() }
        if !sets.isEmpty {
            Section("アプリ一覧を呼び出す") {
                ForEach(sets) { set in
                    Button {
                        editor.recall(set)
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
                        Button(editor.overwriteTitle) { editor.overwrite(set) }
                        Button("名前を変更…") { editor.rename(set) }
                        Divider()
                        Button("削除", role: .destructive) { editor.delete(set) }
                    }
                }
            }
        }
    }
}
