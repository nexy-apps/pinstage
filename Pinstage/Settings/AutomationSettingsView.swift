import AppKit
import PinstageCore
import SwiftUI

/// 「自動化」のタブ: 「ショートカット」アプリでの使い方と、操作の URL（グループごとの URL をコピーできる）
struct AutomationSettingsView: View {
    let stage: StageController

    /// 動いているアプリの URL スキーム（配る版は pinstage、開発のビルドは pinstage-dev）
    private static let scheme = Bundle.main.urlScheme

    /// グループ以外の操作の URL（URL の操作の名前は訳さない。配ったあとに変えないもの。説明と、名前の見本だけを訳す）
    private static let commandURLs: [(title: String, url: String)] = ([
        ("ウインドウバーを切り替える", "strip/toggle"),
        ("ウインドウバーを出す", "strip/show"),
        ("ウインドウバーを隠す", "strip/hide"),
        ("検索の欄を出す", "search"),
        ("次のグループを呼び出す", "group/next"),
        ("前のグループを呼び出す", "group/previous"),
        ("ステージをグループとして保存", "save?name=\(String(localized: "名前"))"),
    ] as [(LocalizedStringResource, String)]).map { (title: String(localized: $0.0), url: "\(scheme)://\($0.1)") }

    var body: some View {
        SettingsPane {
            Section {
                SettingsNote("「ショートカット」アプリで、Pinstage の操作（グループを呼び出す・ウインドウバーを出す／隠す・ステージをグループとして保存・検索）を使えます。「オートメーション」と組み合わせると、時刻・アプリの起動・ディスプレイの接続・集中モードなどをきっかけに、自動で動かせます。Siri・Spotlight からも呼び出せます。")
                HStack {
                    Spacer()
                    Button("「ショートカット」アプリを開く") {
                        NSWorkspace.shared.open(urlString: "shortcuts://")
                    }
                }
            } header: {
                SettingTitle("「ショートカット」アプリ", info: "例: オートメーションで「Xcode を開いたとき」を選び、Pinstage の「グループを呼び出す」で「開発」を選ぶと、Xcode を開くたびに「開発」グループが並びます。")
            }

            Section {
                ForEach(stage.library.groups) { group in
                    URLRow(title: group.name, url: PinstageURL.groupURL(name: group.name, scheme: Self.scheme)?.absoluteString ?? "")
                }
                if stage.library.groups.isEmpty {
                    SettingsNote("グループを保存すると、ここにグループを呼び出す URL が並びます。")
                }
            } header: {
                SettingTitle("グループを呼び出す URL", info: "ランチャーのアプリ・ボタン操作のデバイス・ターミナルの open コマンドなどから開くと、そのグループを呼び出します。グループの名前を変えたら、URL も変わります。")
            }

            Section("そのほかの操作の URL") {
                ForEach(Self.commandURLs, id: \.url) { command in
                    URLRow(title: command.title, url: command.url)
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
