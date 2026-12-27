import AppKit
import PinstageCore
import SwiftUI

/// 「自動化」のタブ: 「ショートカット」アプリでの使い方と、操作の URL（グループ・アプリ一覧ごとの URL をコピーできる）
struct AutomationSettingsView: View {
    let stage: StageController

    /// 動いているアプリの URL スキーム（配る版は pinstage、開発のビルドは pinstage-dev）
    private static let scheme = Bundle.main.urlScheme

    /// グループ以外の操作の URL（URL の操作の名前は訳さない。配ったあとに変えないもの。説明と、名前の見本だけを訳す）
    private static let commands: [(title: LocalizedStringResource, path: String)] = [
        ("ウインドウバーを切り替える", "strip/toggle"),
        ("ウインドウバーを出す", "strip/show"),
        ("ウインドウバーを隠す", "strip/hide"),
        ("検索欄を開く", "search"),
        ("次のウインドウセットを呼び出す", "group/next"),
        ("前のウインドウセットを呼び出す", "group/previous"),
        ("ウインドウセットとして保存", "save?name=\(String(localized: "名前"))"),
    ]

    var body: some View {
        SettingsPane {
            Section {
                SettingsNote("「ショートカット」アプリで、Pinstage の操作（ウインドウセットを呼び出す・アプリ一覧を呼び出す・ウインドウバーを出す／隠す・ウインドウセットとして保存・検索）を使えます。「オートメーション」と組み合わせると、時刻・アプリの起動・ディスプレイの接続・集中モードなどをきっかけに、自動で動かせます。Siri・Spotlight からも呼び出せます。")
                HStack {
                    Spacer()
                    Button("「ショートカット」アプリを開く") {
                        NSWorkspace.shared.open(urlString: "shortcuts://")
                    }
                }
            } header: {
                SettingTitle("「ショートカット」アプリ", info: "例: オートメーションで「Xcode を開いたとき」を選び、Pinstage の「ウインドウセットを呼び出す」で「開発」を選ぶと、Xcode を開くたびに「開発」ウインドウセットが並びます。")
            }

            Section {
                ForEach(stage.library.windowSets) { windowSet in
                    URLRow(title: windowSet.name, url: PinstageURL.windowSetURL(name: windowSet.name, scheme: Self.scheme)?.absoluteString ?? "")
                }
                if stage.library.windowSets.isEmpty {
                    SettingsNote("ウインドウセットを保存すると、ここにウインドウセットを呼び出す URL が並びます。")
                }
            } header: {
                SettingTitle("ウインドウセットを呼び出す URL", info: "ランチャーアプリ・ショートカットキー付きデバイス・ターミナルの open コマンドなどから開くと、そのウインドウセットを呼び出します。ウインドウセットの名前を変えたら、URL も変わります。")
            }

            Section {
                ForEach(stage.library.appSets) { set in
                    URLRow(title: set.name, url: PinstageURL.appSetURL(name: set.name, scheme: Self.scheme)?.absoluteString ?? "")
                }
                if stage.library.appSets.isEmpty {
                    SettingsNote("アプリ一覧を登録すると、ここにアプリ一覧を呼び出す URL が並びます（ウインドウバーのデスクトップのボタンの右クリックで登録します）。")
                }
            } header: {
                SettingTitle("アプリ一覧を呼び出す URL", info: "開くと、ポインタのあるディスプレイの、いま見ているデスクトップにアプリを揃えます。アプリ一覧の名前を変えたら、URL も変わります。")
            }

            Section("そのほかの操作の URL") {
                ForEach(Self.commands, id: \.path) { command in
                    URLRow(title: String(localized: command.title), url: "\(Self.scheme)://\(command.path)")
                }
            }
        }
    }
}

/// URL の 1 行（コピーのボタンつき）
private struct URLRow: View {
    let title: String
    let url: String
    @State private var copied = false

    var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                // URL に使えない文字（日本語など）は、そのまま読める形で見せる
                Text(url.removingPercentEncoding ?? url)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url, forType: .string)
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .help("URL をコピー")
            }
        } label: {
            Text(title)
        }
    }
}
