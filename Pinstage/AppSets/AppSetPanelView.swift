import AppKit
import PinstageCore
import SwiftUI

/// アプリの一覧の画面（見出し・一覧のカード・登録の欄・操作の案内）
struct AppSetPanelView: View {
    let model: AppSetPanelModel

    static let width: CGFloat = 660
    private static let cardHeight: CGFloat = 116
    private static let spacing: CGFloat = 10
    /// スクロールせずに見せる行の数
    private static let visibleRows = 3
    private static let headerHeight: CGFloat = 58
    private static let footerHeight: CGFloat = 104
    private static let emptyHeight: CGFloat = 120

    /// 一覧の数に合わせた画面の大きさ
    static func size(setCount: Int) -> CGSize {
        let rows = min((setCount + AppSetPanelModel.columns - 1) / AppSetPanelModel.columns, visibleRows)
        let body = rows == 0 ? emptyHeight : CGFloat(rows) * (cardHeight + spacing) + spacing
        return CGSize(width: width, height: headerHeight + body + footerHeight)
    }

    var body: some View {
        let sets = model.sets
        let selected = model.selectedIndex
        let running = NSWorkspace.shared.runningBundleIDs
        VStack(spacing: 0) {
            header
            Divider()
            if sets.isEmpty {
                VStack(spacing: 6) {
                    Text("アプリ一覧はまだありません")
                        .font(.headline)
                    Text("下の「登録…」で、このデスクトップのウインドウバーに並ぶアプリを一覧にできます。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: Self.spacing), count: AppSetPanelModel.columns),
                            spacing: Self.spacing
                        ) {
                            ForEach(Array(sets.enumerated()), id: \.element.id) { index, set in
                                AppSetCard(set: set, running: running, isSelected: index == selected)
                                    .frame(height: Self.cardHeight)
                                    .id(set.id)
                                    .onTapGesture { model.recall(set) }
                                    .onHover { if $0 { model.selectedID = set.id } }
                                    .contextMenu { cardMenu(set) }
                            }
                        }
                        .padding(Self.spacing)
                    }
                    .scrollIndicators(.never)
                    // キーで選んだカードが見えるようにする
                    .onChange(of: model.selectedID) { _, id in
                        if let id { proxy.scrollTo(id) }
                    }
                }
            }
            Divider()
            footer
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.separator))
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "square.grid.2x2")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text("アプリ一覧")
                    .font(.headline)
                Text(destination)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(height: Self.headerHeight)
    }

    /// 呼び出す先の説明
    private var destination: LocalizedStringKey {
        guard let title = model.desktopTitle else { return "選ぶと、このデスクトップにアプリを揃えます" }
        return "選ぶと、\(title)に移ってアプリを揃えます"
    }

    /// 登録の欄（いま登録すると一覧になるアプリ）と、操作の案内
    private var footer: some View {
        let apps = model.currentApps
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(registerHeading)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if apps.isEmpty {
                        Text("ウインドウバーにアプリがありません")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .frame(height: 20)
                    } else {
                        AppSetIcons(apps: apps, running: nil, size: 20, limit: 12)
                    }
                }
                Spacer()
                Button("登録…") { model.register() }
                    .disabled(apps.isEmpty)
            }
            Text("←→↑↓ で選ぶ　↩ で呼び出す　⌘⌫ で削除　右クリックで上書き・名前の変更　esc で閉じる")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .frame(height: Self.footerHeight)
    }

    private var registerHeading: LocalizedStringKey {
        guard let title = model.desktopTitle else { return "このデスクトップのアプリ一覧" }
        return "\(title)のアプリ一覧"
    }

    @ViewBuilder
    private func cardMenu(_ set: AppSet) -> some View {
        Button("呼び出す") { model.recall(set) }
        Button(overwriteTitle) { model.overwrite(set) }
        Button("名前を変更…") { model.rename(set) }
        Divider()
        Button("削除", role: .destructive) { model.delete(set) }
    }

    private var overwriteTitle: LocalizedStringKey {
        guard let title = model.desktopTitle else { return "このデスクトップのアプリ一覧で上書き" }
        return "\(title)のアプリ一覧で上書き"
    }
}

/// 一覧のカード（名前・アプリのアイコン・アプリの名前）
private struct AppSetCard: View {
    let set: AppSet
    let running: Set<String>
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(set.name)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Text("\(set.apps.count) 個")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            AppSetIcons(apps: set.apps, running: running, size: 28, limit: 6)
            Text(set.appNames)
                .font(.caption)
                .foregroundStyle(isSelected ? .primary : .secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
        )
        .contentShape(Rectangle())
    }
}

/// アプリのアイコンを並べる（多いときは「+n」を添える。起動していないアプリは薄く）
struct AppSetIcons: View {
    let apps: [AppSet.App]
    /// 起動しているアプリ（nil なら、どれも濃く出す）
    let running: Set<String>?
    let size: CGFloat
    let limit: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(apps.prefix(limit), id: \.bundleID) { app in
                MemberIcon(bundleID: app.bundleID, size: size, isRunning: running?.contains(app.bundleID) ?? true)
                    .help(app.name)
            }
            if apps.count > limit {
                Text("+\(apps.count - limit)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: size)
    }
}
