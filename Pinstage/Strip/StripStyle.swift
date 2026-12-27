import PinstageCore
import SwiftUI

// ウインドウバーの見た目の共通の部品（大きさ・色・ポインタを乗せたときの見え方をそろえる）

/// ウインドウバーの見た目の決まり
enum StripStyle {
    /// 行・ボタンの角の丸み
    static let cornerRadius: CGFloat = 8
    /// 欄（ウインドウ・グループ・ステージ）どうしの間
    static let sectionSpacing: CGFloat = 14
    /// 行の地の色（ふだん・ポインタを乗せたとき）
    static let rowFill = Color.primary.opacity(0.045)
    static let rowHoverFill = Color.primary.opacity(0.09)
    /// ステージに出しているものの地の色
    static let selectedFill = Color.accentColor.opacity(0.16)
    /// ドラッグしているものを落とせる先の、ポインタの下の地（ウインドウバーのグループの行・スイッチャーの下の帯で同じ）
    static let dropTargetFill = Color.accentColor.opacity(0.12)
}

/// 小さなアイコンのボタンの中身（大きさをそろえ、ポインタを乗せたら背景を出す。isActive なら色を付ける）
struct StripIconLabel: View {
    let systemName: String
    var isActive = false
    @State private var isHovering = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(isActive ? Color.accentColor : .secondary)
            .frame(width: 26, height: 24)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isHovering ? Color.primary.opacity(0.1) : .clear)
            )
            .contentShape(Rectangle())
            .onHover { isHovering = $0 }
    }
}

/// 欄の見出し（名前と数）
struct SectionHeader: View {
    let title: LocalizedStringResource
    var count: Int?

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
            if let count, count > 0 {
                Text("\(count)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
            }
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 2)
    }
}

extension View {
    /// メニューを、ボタンと同じ見た目で出す（枠と ▾ を出さない。中身のラベルがそのまま見える）
    func stripMenuButton() -> some View {
        menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
    }

    /// 欄の形（検索の欄・並べ方の欄）の地。ポインタを乗せたら少し濃くする
    func stripPill(isHovering: Bool) -> some View {
        padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 24)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(isHovering ? 0.1 : 0.06))
            )
            .contentShape(Rectangle())
    }
}

/// ウインドウバーのいちばん上の帯（検索・並べ方・見た目・ピン）
struct StripToolbar: View {
    let stage: StageController
    let shortcuts: ShortcutCenter
    let actions: AppActions
    /// このウインドウバーのディスプレイ（並べ方は、ディスプレイごとのステージにかける）
    let screen: NSScreen
    /// アイコンだけの細い帯で出しているか（アイコンの並びを狭めたとき）
    let compact: Bool
    /// 横長の帯（上下のウインドウバー）に並べるか
    var horizontal = false

    var body: some View {
        if compact, !horizontal {
            // 細い帯: アイコンを縦に並べる（検索もアイコンだけ）
            VStack(spacing: 2) {
                Button { actions.openSearch() } label: { StripIconLabel(systemName: "magnifyingglass") }
                    .buttonStyle(.plain)
                    .help("ウインドウ・ウインドウセットを検索")
                    .accessibilityLabel(Text("検索"))
                buttons
            }
            .frame(maxWidth: .infinity)
        } else {
            HStack(spacing: 2) {
                // 横長の帯では、ウインドウの並びに場所を譲るよう、検索の欄の幅を決める
                if horizontal {
                    searchField.frame(width: 110)
                } else {
                    searchField
                }
                buttons
            }
        }
    }

    private var searchField: some View {
        SearchField(shortcut: shortcuts.shortcut(for: .search)?.displayString, action: actions.openSearch)
    }

    /// 並べ方・見た目・ピンのボタン
    @ViewBuilder
    private var buttons: some View {
        StripLayoutButton(stage: stage, screen: screen, actions: actions)
        StripLookButton(stage: stage)
        StripModeButton(stage: stage)
    }
}

/// 検索の欄の形のボタン（押すと検索の欄を出す。幅が狭いときは虫めがねだけ）
private struct SearchField: View {
    let shortcut: String?
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                    Text("検索")
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let shortcut {
                        Text(shortcut)
                            .font(.system(size: 10).monospaced())
                            .lineLimit(1)
                    }
                }
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                    Text("検索").lineLimit(1)
                    Spacer(minLength: 0)
                }
                Image(systemName: "magnifyingglass")
                    .frame(maxWidth: .infinity)
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .stripPill(isHovering: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("ウインドウ・ウインドウセットを検索")
    }
}

/// ウインドウバーの見た目（形式・大きさ・位置）を選ぶボタン
struct StripLookButton: View {
    let stage: StageController

    private var look: StripItemSize { stage.stripSettings.itemSize }

    var body: some View {
        Menu {
            Picker("表示形式", selection: Binding(get: { look }, set: { stage.stripSettings.itemSize = $0 })) {
                ForEach(StripItemSize.allCases) { size in
                    Label { Text(size.title) } icon: { Image(systemName: size.symbolName) }.tag(size)
                }
            }
            .pickerStyle(.inline)
            Section("大きさ") {
                Picker("大きさ", selection: Binding(
                    get: { stage.stripSettings.iconSize },
                    set: { stage.stripSettings.iconSize = $0 }
                )) {
                    ForEach(StripIconSize.allCases) { size in
                        Text(size.title).tag(size)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            Section("位置") {
                Picker("ウインドウバーの位置", selection: Binding(
                    get: { stage.stripSettings.edge },
                    set: { stage.stripSettings.edge = $0 }
                )) {
                    ForEach(StripEdge.allCases) { edge in
                        Label { Text(edge.title) } icon: { Image(systemName: edge.symbolName) }.tag(edge)
                    }
                }
            }
        } label: {
            StripIconLabel(systemName: look.symbolName)
        }
        .stripMenuButton()
        .fixedSize()
        .help("見た目: \(String(localized: look.title))・\(String(localized: stage.stripSettings.iconSize.title))")
        .accessibilityLabel(Text("見た目"))
    }
}

/// ウインドウバーの出し方を切り替えるボタン（押すたびに「常に出す」と「自動で隠す」が入れ替わる。「常に隠す」のときは「常に出す」にする）
struct StripModeButton: View {
    let stage: StageController

    private var mode: StripMode { stage.stripSettings.mode }

    var body: some View {
        Button {
            stage.stripSettings.mode = mode == .alwaysShown ? .autoHide : .alwaysShown
        } label: {
            StripIconLabel(systemName: symbol, isActive: mode == .alwaysShown)
        }
        .buttonStyle(.plain)
        .help(Text(help))
        .accessibilityLabel(Text(mode.title))
    }

    private var symbol: String {
        switch mode {
        case .alwaysShown: "pin.fill"
        case .autoHide: "pin.slash"
        case .alwaysHidden: "eye.slash"
        }
    }

    /// ボタンの説明（英語では辺の名前の位置が変わるので、辺ごとに文で書く）
    private var help: LocalizedStringResource {
        switch (mode, stage.stripSettings.edge) {
        // 常に隠すときは、どの辺でも同じ（辺の名前を使わない）
        case (.alwaysHidden, _): "常に隠しています（ショートカット・メニューから一時表示）。クリックすると常に出します"
        case (.alwaysShown, .left): "常に出しています。クリックすると、ポインタを画面の左端に寄せたときだけ出します"
        case (.alwaysShown, .right): "常に出しています。クリックすると、ポインタを画面の右端に寄せたときだけ出します"
        case (.alwaysShown, .top): "常に出しています。クリックすると、ポインタを画面の上端に寄せたときだけ出します"
        case (.alwaysShown, .bottom): "常に出しています。クリックすると、ポインタを画面の下端に寄せたときだけ出します"
        case (.autoHide, .left): "ポインタを画面の左端に寄せたときだけ出します。クリックすると常に出します"
        case (.autoHide, .right): "ポインタを画面の右端に寄せたときだけ出します。クリックすると常に出します"
        case (.autoHide, .top): "ポインタを画面の上端に寄せたときだけ出します。クリックすると常に出します"
        case (.autoHide, .bottom): "ポインタを画面の下端に寄せたときだけ出します。クリックすると常に出します"
        }
    }
}
