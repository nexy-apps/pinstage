import AppKit
import PinstageCore
import SwiftUI

/// アプリの一覧を呼び出したとき、揃えられなかったアプリを知らせるダイアログ
///
/// 理由ごとに、見出し・アプリ（アイコンと名前を 1 行ずつ）・説明の順に分けて並べる（文の中にアプリの名前を埋め込むと読みにくいため）
struct AppSetReport {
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

    /// 理由ごとのまとまり（アプリのないものは入れない）
    fileprivate var sections: [AppSetReportSection] {
        [
            AppSetReportSection(
                title: "ほかのデスクトップから移動できませんでした",
                detail: "Dock に出ないアプリか、ウインドウが移ってこなかったアプリです。",
                apps: failed
            ),
            AppSetReportSection(
                title: "「すべてのデスクトップ」に割り当て済み",
                detail: "ウインドウがほかのディスプレイにあります。Dock の割り当てを変えないよう、そのままにしました。",
                apps: allDesktops
            ),
            AppSetReportSection(
                title: "ほかのデスクトップに割り当て済み",
                detail: "Dock の割り当てを変えないよう、そのままにしました。",
                apps: assigned
            ),
            AppSetReportSection(
                title: "割り当てを「なし」に戻せませんでした",
                detail: "このデスクトップへの割り当てが残っています。Dock アイコンを右クリック →「オプション」の「割り当て先」で「なし」に戻せます。",
                apps: stillAssigned
            ),
            AppSetReportSection(
                title: "見つかりませんでした",
                detail: "削除したか、場所を移したアプリです。",
                apps: missing
            ),
        ].filter { !$0.apps.isEmpty }
    }

    @MainActor
    func showIfNeeded() {
        let sections = self.sections
        guard !sections.isEmpty else { return }
        // メニューバーだけに常駐しているので、前面に出してから見せる
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = String(localized: "揃えられなかったアプリがあります")
        let content = NSHostingView(rootView: AppSetReportView(sections: sections))
        content.frame = CGRect(origin: .zero, size: content.fittingSize)
        alert.accessoryView = content
        alert.addButton(withTitle: String(localized: "OK"))
        alert.runModal()
    }
}

/// 理由 1 つ分（見出し・アプリ・説明）
fileprivate struct AppSetReportSection: Identifiable {
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    let apps: [AppSet.App]

    var id: String { title.key }
}

/// ダイアログの中身（理由ごとのまとまりを、区切り線で分けて縦に並べる）
private struct AppSetReportView: View {
    let sections: [AppSetReportSection]

    /// ダイアログの幅に合わせる
    private static let width: CGFloat = 260

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                if index > 0 { Divider() }
                VStack(alignment: .leading, spacing: 6) {
                    Text(section.title)
                        .font(.headline)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(section.apps, id: \.bundleID) { app in
                            HStack(spacing: 8) {
                                MemberIcon(bundleID: app.bundleID, size: 20)
                                Text(verbatim: app.name)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(.leading, 2)
                    Text(section.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(width: Self.width, alignment: .leading)
        .padding(.vertical, 4)
    }
}
