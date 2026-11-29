import AppKit
import PinstageCore
import SwiftUI

/// 「一般」のタブ: 言語・起動・ステージ・macOS の設定・アップデートとバージョン（ウインドウバー・ウインドウスイッチャーの設定は、それぞれのタブ）
struct GeneralSettingsView: View {
    let stage: StageController
    let thumbnails: ThumbnailStore
    let launchAtLogin: LaunchAtLogin
    let updates: AppUpdates
    @State private var language = InterfaceLanguage.setting.value

    var body: some View {
        SettingsPane {
            Section("言語") {
                OptionPicker(
                    "言語",
                    info: "Pinstage の画面の言語です。「自動」なら、Mac の言語（システム設定の「一般」→「言語と地域」のいちばん上の言語）が日本語のときは日本語、それ以外のときは English で出ます。",
                    selection: $language
                )
                // macOS は起動したときに言語を決めるので、開き直すまでは変わらない。
                // 案内とボタンは、選んだ言語（自動なら、開き直したあとに出る言語）で出す
                if Self.needsRelaunch(for: language) {
                    let next = InterfaceLanguage.next(for: language)
                    HStack(alignment: .firstTextBaseline) {
                        Label(InterfaceLanguage.localized("Pinstage を開き直すと、選んだ言語になります。", in: next),
                              systemImage: "arrow.clockwise.circle.fill")
                            .font(.callout)
                        Spacer()
                        Button(InterfaceLanguage.localized("開き直す", in: next)) {
                            AppRelaunch.relaunch()
                        }
                    }
                }
            }
            .onChange(of: language) { _, newValue in
                InterfaceLanguage.setting.value = newValue
            }

            Section("起動") {
                Toggle(isOn: Binding(
                    get: { launchAtLogin.isRegistered },
                    set: { launchAtLogin.setEnabled($0) }
                )) {
                    SettingTitle(
                        "ログイン時に起動",
                        info: "Mac にログインしたときに、Pinstage を起動してウインドウバーを出します。システム設定の「一般」→「ログイン項目」でも切り替えられます。"
                    )
                }
                if launchAtLogin.needsApproval {
                    NoticeRow(
                        text: "システム設定の「ログイン項目」で許可すると、ログイン時に起動します。",
                        button: "ログイン項目を開く",
                        action: launchAtLogin.openSystemSettings
                    )
                }
                if let message = launchAtLogin.errorMessage {
                    Label(message, systemImage: "xmark.octagon.fill")
                        .symbolRenderingMode(.multicolor)
                        .font(.callout)
                }
            }

            Section("ステージ") {
                OptionPicker(
                    "1 枚だけ出すときの大きさ",
                    info: "ウインドウバーでウインドウを 1 つだけクリックしたときの大きさです（登録した型・記録した配置のときは、型の大きさになります）。ダブルクリックすると、いつもステージいっぱいに広げます。",
                    selection: Binding(get: { stage.singleWindowSize }, set: { stage.singleWindowSize = $0 })
                )
            }

            Section("グループ") {
                Toggle(isOn: Binding(
                    get: { stage.confirmsGroupDissolution },
                    set: { stage.confirmsGroupDissolution = $0 }
                )) {
                    SettingTitle(
                        "グループを解消する前に確かめる",
                        info: "グループからウインドウを外して、ウインドウが 1 つ以下になると、グループを解消します（ウインドウは閉じません）。オンなら、その前に確かめます。確かめのダイアログで「次回からこの確認を出さない」を選んだあとでも、ここでオンに戻せます。"
                    )
                }
            }

            Section("macOS の設定") {
                SystemStatusRow(
                    title: "アクセシビリティ",
                    note: "ほかのアプリのウインドウを動かす・前に出すために使います。",
                    isOK: stage.isTrusted,
                    okLabel: "許可しています",
                    button: "システム設定を開く",
                    action: AccessibilityPermission.openSettings
                )
                SystemStatusRow(
                    title: "画面収録",
                    note: "ウインドウバー・ウインドウスイッチャーをサムネイルで表示するときだけ、ウインドウの中身を映すために使います。",
                    isOK: thumbnails.hasPermission,
                    okLabel: "許可しています",
                    button: "システム設定を開く",
                    action: ThumbnailStore.openSettings
                )
                SystemStatusRow(
                    title: "ステージマネージャ",
                    note: "オンだと、macOS がウインドウの位置と大きさを抑えるので、Pinstage で並べたとおりになりません。",
                    isOK: !stage.isSystemStageManagerOn,
                    okLabel: "オフです",
                    button: "オフにする（システム設定を開く）",
                    action: SystemStageManager.openSettings
                )
            }

            Section {
                // 更新の機能を使えるビルドだけ（公開鍵の入っていないビルドでは、版だけを出す）
                if updates.isAvailable {
                    Toggle(isOn: Binding(
                        get: { updates.checksAutomatically },
                        set: { updates.setChecksAutomatically($0) }
                    )) {
                        SettingTitle(
                            "新しい版を自動で確かめる",
                            info: "1 時間に 1 回、GitHub に新しい版がないかを確かめます。見つかると、メニューバーのアイコンの右下に下向きの矢印の印が付き、メニューのいちばん上から更新できます（画面には割り込みません）。オフにしても、メニューの「アップデートを確認…」でいつでも確かめられます。"
                        )
                    }
                }
                LabeledContent("バージョン") {
                    HStack(spacing: 10) {
                        Text(Self.version)
                        if updates.isAvailable {
                            Button("アップデートを確認…") { updates.check() }
                                .disabled(!updates.canCheck)
                        }
                    }
                }
            } header: {
                Text("アップデート")
            } footer: {
                if updates.isAvailable {
                    SettingsNote(Self.lastCheckNote(updates.lastCheckDate))
                } else {
                    SettingsNote("このビルドには、更新ファイルを確かめる鍵が入っていないので、アップデートの確認は使えません。")
                }
            }
        }
        // システム設定で変えられることがあるので、開いたとき・戻ってきたときに問い合わせ直す
        .onAppear(perform: refreshSystemState)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            thumbnails.captureNow()
            stage.refresh()
            refreshSystemState()
        }
    }

    /// macOS と更新の仕組みに、今の状態を聞き直す（ログイン項目・自動で確かめるか・最後に確かめた日時。Pinshelf と同じ）
    private func refreshSystemState() {
        launchAtLogin.refresh()
        updates.refresh()
    }

    /// 選んだ言語が、いま出ている言語と違うか（違えば、開き直すと切り替わる）
    private static func needsRelaunch(for language: AppLanguage) -> Bool {
        InterfaceLanguage.next(for: language) != InterfaceLanguage.current
    }

    /// 最後に確かめた日時の説明
    private static func lastCheckNote(_ date: Date?) -> LocalizedStringResource {
        guard let date else { return "まだ確かめていません。" }
        return "最後に確かめた日時：\(date.formatted(date: .abbreviated, time: .shortened))"
    }

    /// 版（1.0.0 より前は「（β 版）」を付ける。β 版かは PinstageCore の AppVersion で見分ける）
    private static var version: String {
        Bundle.main.displayVersion
    }
}

/// macOS の設定の状態の 1 行（項目名の下に、何に使うかを小さく添える。右に、よければ緑の印、よくなければシステム設定を開くボタン）
private struct SystemStatusRow: View {
    let title: LocalizedStringResource
    let note: LocalizedStringResource
    let isOK: Bool
    let okLabel: LocalizedStringResource
    let button: LocalizedStringResource
    let action: () -> Void

    var body: some View {
        LabeledContent {
            if isOK {
                Label { Text(okLabel) } icon: { Image(systemName: "checkmark.circle.fill") }
                    .foregroundStyle(.green)
            } else {
                Button(action: action) { Text(button) }
            }
        } label: {
            Text(title)
            Text(note)
        }
    }
}
