import AppKit
import PinstageCore
import SwiftUI

/// 「ウインドウバー」のタブ: 置き方・見た目・並べるウインドウ・デスクトップボタン（ウインドウスイッチャーは別のタブ）
struct StripSettingsView: View {
    @Bindable var stage: StageController
    let thumbnails: ThumbnailStore
    /// ストリップと同じ辺で重なる、自動で隠れる Dock・メニューバー（タブを開いたとき・戻ってきたとき・位置を変えたときに読み直す）
    @State private var edgeConflict: StripEdgeConflict?

    var body: some View {
        SettingsPane {
            Section("置き方") {
                OptionPicker(
                    "位置",
                    info: "ウインドウバーを出す辺です。「左」「右」は縦長の帯で、内側の縁をドラッグして幅を変えられます。「上」「下」は横長の帯で、ウインドウを横に並べます（高さは表示形式と大きさで決まります）。常に表示している Dock・メニューバーと同じ辺では、その内側に並びます。ウインドウバー上部の「見た目」ボタンでも切り替えられます。",
                    selection: $stage.stripSettings.edge,
                    segmented: true
                )
                if let conflict = edgeConflict {
                    NoticeRow(
                        text: conflict.message,
                        button: conflict == .autoHidingDock ? "Dock の設定を開く" : "メニューバーの設定を開く",
                        action: conflict == .autoHidingDock ? SystemBars.openDockSettings : SystemBars.openMenuBarSettings
                    )
                }
                OptionPicker(
                    "出すディスプレイ",
                    info: "「すべてのディスプレイ」では、ディスプレイごとにウインドウバーとステージを持ち、クリックしたウインドウバーのあるディスプレイに並べます。「メインのディスプレイだけ」では、すべてのウインドウを 1 つのウインドウバーにまとめて並べます。",
                    selection: $stage.stripSettings.displays
                )
                OptionPicker(
                    "出し方",
                    info: "「常に出す」はいつも画面の端に出し、ステージはウインドウバーを除いた残りになります。「自動で隠す」は、ウインドウバーのある端にポインタを寄せたときだけ出し、ステージは画面いっぱいになります。「常に隠す」は端に寄せても出さず、ショートカット・メニューで出したときだけ出します（ステージは画面いっぱい）。",
                    selection: $stage.stripSettings.mode,
                    segmented: true
                )
                // ここから 2 つは「常に出す」のときだけ使うので、出し方のすぐ下にまとめる
                Toggle(isOn: $stage.stripSettings.keepsWindowsOffStrip) {
                    SettingTitle(
                        "ウインドウバーの後ろにウインドウを入り込ませない",
                        info: "「常に出す」のときに、ウインドウを広げる（タイトルバーのダブルクリック・緑のボタン・「フィル」など）か動かして、ウインドウバーの後ろに入り込んだら、ステージ（ウインドウバーを除いた残り）に戻します。広げたウインドウはステージいっぱいに収め、もう一度ダブルクリックすると元の大きさに戻ります。ドラッグしている間は動かさず、離してから戻します。"
                    )
                }
                .disabled(stage.stripSettings.mode != .alwaysShown)
                LabeledContent {
                    // 数を左、増やす・減らすボタンを右に（macOS の設定と同じ並び）
                    HStack(spacing: 6) {
                        Text("\(Int(stage.stripSettings.stageGap)) pt")
                            .monospacedDigit()
                        Stepper("ステージとのすき間", value: $stage.stripSettings.stageGap, in: StripGeometry.stageGapRange, step: 2)
                            .labelsHidden()
                    }
                } label: {
                    SettingTitle("ステージとのすき間", info: "「常に出す」のときの、ウインドウバーと、並べたウインドウ（ステージ）とのすき間です。0 にすると、ウインドウバーのすぐ内側にすき間なく並べます。ウインドウバーは、画面の端にはすき間なく付けます。")
                }
                .disabled(stage.stripSettings.mode != .alwaysShown)
            }

            Section("見た目") {
                OptionPicker(
                    "表示形式",
                    info: "ウインドウバーでの、ウインドウの見せ方です。「アイコンの並び」はアイコンだけを、幅に入るだけ並べます（名前はポインタを乗せると出ます。幅を狭めると 1 列になります）。「一覧」は、ブラウザの縦のタブのように、アイコンと名前を 1 行で並べます。「サムネイル」はウインドウの中身を映します（画面収録の許可が要ります。映した画像は Mac の中だけで使い、保存も送信もしません）。ウインドウバー上部の「見た目」ボタンでも切り替えられます。",
                    selection: $stage.stripSettings.itemSize,
                    segmented: true
                )
                if stage.stripSettings.itemSize.showsThumbnails, !thumbnails.hasPermission {
                    ScreenCapturePermissionNotice(text: "画面収録の許可がないため、サムネイルの代わりにアイコンで表示しています。許可したあとは Pinstage を開き直してください。")
                }
                OptionPicker(
                    "大きさ",
                    info: "どの表示形式にも使う大きさです。「一覧」では行の高さ・アイコン・文字（「小」はブラウザの縦のタブと同じくらい）、「サムネイル」ではサムネイルのいちばん小さい高さ、「アイコンの並び」ではアイコンの大きさが変わります。アイコンの並びは、内側の縁をドラッグして、アイコンが 1 列になる幅（細い帯）まで狭められます。アイコンの並びの幅は、一覧・サムネイルの幅とは別に覚えます。ウインドウバー上部の「見た目」ボタンでも切り替えられます。",
                    selection: $stage.stripSettings.iconSize,
                    segmented: true
                )
            }

            Section("並べるウインドウ") {
                Toggle(isOn: $stage.stripSettings.groupsSameApp) {
                    SettingTitle(
                        "同じアプリのウインドウをまとめる",
                        info: "オンのときは、同じアプリのウインドウを、いつもとなりに並べて 1 つの枠でつなぎます。ウインドウバーの中でドラッグすると、同じアプリのウインドウがまとまったまま動きます（ステージやウインドウセットの上で離すと、まとまりのウインドウをすべて足します）。別のディスプレイのウインドウバーへドラッグしたときは、つかんだウインドウ 1 枚だけを移します。オフのときは、新しく開いたウインドウを同じアプリのウインドウのすぐ後ろに入れるだけで、ドラッグで 1 枚ずつ離して置けます。"
                    )
                }
            }

            Section("デスクトップボタン") {
                Toggle(isOn: $stage.stripSettings.showsDesktopList) {
                    SettingTitle(
                        "表示する",
                        info: "ウインドウバーにデスクトップのボタンを並べます。クリックするとウインドウスイッチャーが開き、そのデスクトップの最初のウインドウが選ばれています（表示は「ウインドウスイッチャー」のタブで変えられます）。オフでも、ショートカットから開けます。ウインドウバーの見出し・余白の右クリックでも切り替えられます。"
                    )
                }
                OptionPicker(
                    "ボタンの種類",
                    info: "「まとめボタン」は、すべてのデスクトップのウインドウを一覧で開くボタンです。「自動」は、細い帯ではまとめボタンを、それ以外ではデスクトップごとの番号のボタンを並べます。「まとめボタンのみ」はまとめボタンだけを、「まとめ＋個別ボタン」はまとめボタンとデスクトップごとのボタンを、一緒に並べます。",
                    selection: $stage.stripSettings.desktopButtons
                )
                .disabled(!stage.stripSettings.showsDesktopList)
            }
        }
        .onAppear { checkEdgeConflict() }
        .onChange(of: stage.stripSettings.edge) { checkEdgeConflict() }
        // 画面収録の許可・Dock とメニューバーの設定を、システム設定で変えて戻ってきたときに読み直す
        .refreshesScreenCapturePermission(thumbnails) { checkEdgeConflict() }
    }

    private func checkEdgeConflict() {
        edgeConflict = SystemBars.conflict(for: stage.stripSettings.edge)
    }

}
