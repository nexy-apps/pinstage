import AppKit
import PinstageCore
import SwiftUI

struct WindowSetSection: View {
    let stage: StageController
    let shortcuts: ShortcutCenter
    let strip: StripController
    let actions: AppActions
    @State private var reorder = ReorderState()
    /// ウインドウセットの一覧の中身の高さ（多いときは、この欄だけスクロールさせる）
    @State private var contentHeight: CGFloat = 0

    /// 横長の帯で、ウインドウセットの一覧の中身の幅（多いときは、この欄だけ横にスクロールさせる）
    @State private var contentWidth: CGFloat = 0

    /// このウインドウバーに並べるウインドウセット（このディスプレイ・デスクトップのもの。並び順は全体のまま）
    private var visibleWindowSets: [WindowSet] {
        stage.windowSets(on: strip.screen, desktop: strip.spaceID)
    }

    /// ウインドウセットの欄の高さの上限（ウインドウバーの高さに対する割合）。超えたらスクロールする
    private static let maximumShare: CGFloat = 0.4
    /// 横長の帯で、ウインドウセットの欄の幅の上限（ウインドウバーの幅に対する割合）
    private static let maximumBarShare: CGFloat = 0.3

    var body: some View {
        if strip.isHorizontal {
            bar
        } else {
            column
        }
    }

    /// ウインドウセットの行
    private func rows(_ visible: [WindowSet]) -> some View {
        ForEach(Array(visible.enumerated()), id: \.element.id) { position, windowSet in
            WindowSetRow(
                windowSet: windowSet,
                index: stage.library.windowSetIndex(id: windowSet.id) ?? position,
                position: position,
                visibleCount: visible.count,
                reorder: reorder, stage: stage, shortcuts: shortcuts, strip: strip, actions: actions
            )
            // ドラッグで動いている行は、ほかの行より手前に描く（いちばん外側に付ける。内側に付けると効かない）
            .zIndex(reorder.isMoving(position) ? 1 : 0)
        }
    }

    /// 上下に出したとき: ウインドウセットを作る ＋ と、ウインドウセットを横に並べる（多いときは、この欄だけ横にスクロール）
    @ViewBuilder
    private var bar: some View {
        let visible = visibleWindowSets
        BarDivider()
        WindowSetAddButton(stage: stage, screen: strip.screen)
        if !visible.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    rows(visible)
                }
                .coordinateSpace(.named(ReorderState.windowSetSpace))
                .overlay(alignment: .topLeading) { DropLine(reorder: reorder, count: visible.count, layout: .columns) }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { contentWidth = $0 }
            }
            .scrollIndicators(.never)
            // 一覧の余白（行の外）のクリックで、ウインドウの複数の選択を解く
            .selectsActiveWindowOnEmptyClick(stage: stage, screen: strip.screen)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            // 少ないときは中身の幅、多いときは上限まで（ウインドウの一覧を潰さないように）
            .frame(width: min(contentWidth, strip.visibleFrame.width * Self.maximumBarShare))
            // スクロールで隠れたウインドウセットには落とさないよう、見えている範囲を覚える
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WindowSetDropTargets.space)) } action: { strip.windowSetTargets.viewport = $0 }
        }
    }

    /// 左右に出したとき: ウインドウセットを縦に並べる
    @ViewBuilder
    private var column: some View {
        let isIconOnly = strip.isCompact
        let maximum = strip.visibleFrame.height * Self.maximumShare
        VStack(alignment: .leading, spacing: 6) {
            let visible = visibleWindowSets
            if !isIconOnly {
                // 見出しの右の ＋ で、ウインドウセットを作る（ステージを保存・見えている画面を記録）
                HStack(spacing: 0) {
                    SectionHeader(title: "ウインドウセット", count: visible.count)
                        .contentShape(Rectangle())
                        .desktopListContextMenu(stage: stage)
                    WindowSetAddButton(stage: stage, screen: strip.screen)
                }
            } else {
                Divider().padding(.horizontal, 6)
                WindowSetAddButton(stage: stage, screen: strip.screen)
                    .frame(maxWidth: .infinity)
            }
            if visible.isEmpty, !isIconOnly {
                Text(stage.library.windowSets.isEmpty
                    ? String(localized: "ステージに出したウインドウは、見出しの ＋ の「ウインドウセットとして保存…」から保存すると、ここに並びます")
                    : String(localized: "このデスクトップのウインドウセットはありません。ここで ＋ から保存すると、このデスクトップのウインドウセットになります"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    rows(visible)
                }
                .coordinateSpace(.named(ReorderState.windowSetSpace))
                .overlay(alignment: .topLeading) { DropLine(reorder: reorder, count: visible.count) }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollIndicators(.never)
            // 一覧の余白（行の外）のクリックで、ウインドウの複数の選択を解く
            .selectsActiveWindowOnEmptyClick(stage: stage, screen: strip.screen)
            .scrollBounceBehavior(.basedOnSize)
            // 少ないときは中身の高さ、多いときは上限まで（ウインドウの一覧を潰さないように）
            .frame(height: min(contentHeight, maximum))
            // スクロールで隠れた行には落とさないよう、見えている範囲を覚える
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WindowSetDropTargets.space)) } action: { strip.windowSetTargets.viewport = $0 }
        }
    }
}

private struct WindowSetRow: View {
    let windowSet: WindowSet
    /// 全体の並びでの番号（ショートカットの番号に使う）
    let index: Int
    /// このウインドウバーに並べている中での番号（ドラッグ・上へ下への並べ替えに使う）
    let position: Int
    /// このウインドウバーに並べているウインドウセットの数
    let visibleCount: Int
    let reorder: ReorderState
    let stage: StageController
    let shortcuts: ShortcutCenter
    let strip: StripController
    let actions: AppActions

    private var screen: NSScreen { strip.screen }

    /// このウインドウバーでの並びの、dropIndex の前へ移す（ショートカットの番号も変わる。ほかのディスプレイ・デスクトップのウインドウセットの並びは崩さない）
    private func move(to dropIndex: Int) {
        stage.moveWindowSet(from: position, dropIndex: dropIndex, on: screen, desktop: strip.spaceID)
    }

    private var size: StripItemSize { stage.stripSettings.itemSize }

    /// 見本の高さ（アイコンの並びでは見本を出さず、アイコンを並べるだけにする）
    private var mapHeight: CGFloat {
        switch size {
        case .grid: 0
        // サムネイルでも見本は大きくしない（ウインドウの欄を狭めないように）
        case .list, .thumbnail: 72
        }
    }

    var body: some View {
        // 起動していないアプリは、呼び出したときに起動し直すので、見本では薄く描く
        let running = stage.runningBundleIDs
        Group {
            if strip.isCompact {
                WindowSetIconTile(
                    windowSet: windowSet, running: running, shortcut: shortcutLabel, isRecalling: stage.recallingWindowSetID == windowSet.id,
                    isSmall: stage.stripSettings.iconSize == .small, splitBadge: desktopStatus.badge, memberDrag: memberDrag
                )
            } else if strip.isHorizontal {
                barRow(running: running)
            } else {
                columnRow(running: running)
            }
        }
        // ウインドウを重ねているときは、ここに入ることが分かるように光らせる
        .overlay(
            RoundedRectangle(cornerRadius: StripStyle.cornerRadius, style: .continuous)
                .strokeBorder(Color.accentColor, lineWidth: 2)
                .background(StripStyle.dropTargetFill, in: RoundedRectangle(cornerRadius: StripStyle.cornerRadius, style: .continuous))
                .opacity(isDropTarget ? 1 : 0)
                .allowsHitTesting(false)
        )
        .modifier(ReorderDrag(
            index: position,
            count: visibleCount,
            space: ReorderState.windowSetSpace,
            layout: strip.isHorizontal ? .columns : .rows,
            reorder: reorder,
            strip: strip,
            onTap: { Task { await stage.recall(windowSet, fallback: screen) } },
            onMove: { move(to: $0.index) }
        ))
        // ウインドウ・ほかのウインドウセットの中身を落とす先としての枠。並べ替えのドラッグのずらしの外側で測る（内側で測ると、ドラッグしている間、枠も一緒に動く）
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WindowSetDropTargets.space)) } action: { strip.windowSetTargets.frames[windowSet.id] = $0 }
        .onDisappear { strip.windowSetTargets.frames[windowSet.id] = nil }
        .help(helpText(running: running))
        .accessibilityLabel(Text(verbatim: windowSet.name))
        .accessibilityAddTraits(.isButton)
        .contextMenu {
            Button("編集…") { actions.editWindowSet(windowSet) }
            Button("名前を変更…") {
                if let name = TextPrompt.ask(title: "ウインドウセットの名前", defaultValue: windowSet.name) {
                    stage.renameWindowSet(windowSet.id, to: name)
                }
            }
            layoutMenu
            desktopMenu
            // メンバーが別のデスクトップに分かれているときだけ
            if desktopStatus.isSplit {
                Button("別のデスクトップのメンバーを外す") { stage.removeStrayMembers(ofWindowSet: windowSet.id) }
            }
            Button("いまのステージで上書き保存") { stage.overwriteWindowSet(windowSet.id, on: screen) }
                .disabled(stage.stage(on: screen).selection.isEmpty)
            Button("見えている画面で上書き記録") { stage.rerecordWindowSet(windowSet.id, on: screen) }
            Divider()
            Button(strip.isHorizontal ? String(localized: "左へ") : String(localized: "上へ")) { move(to: position - 1) }
                .disabled(position == 0)
            Button(strip.isHorizontal ? String(localized: "右へ") : String(localized: "下へ")) { move(to: position + 2) }
                .disabled(position == visibleCount - 1)
            Divider()
            Button("削除", role: .destructive) { stage.deleteWindowSet(windowSet.id) }
        }
    }

    /// 左右のウインドウバーでの行。名前の下に見本を出す（アイコンの並びでは、見本の代わりに中身のアイコンを名前の前に並べる）
    private func columnRow(running: Set<String>) -> some View {
        let showsMap = mapHeight > 0
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                leadingMark(running: running, showsMap: showsMap)
                nameText
                Spacer(minLength: 0)
                trailing
            }
            if showsMap {
                map(running: running)
                    // 行の幅いっぱいに、画面と同じ横長の形で描く（高さは上限まで）
                    .aspectRatio(WindowSetPreview.aspectRatio, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: mapHeight)
            }
            if let display = stage.displayName(for: windowSet) {
                Label(display, systemImage: "display")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(HoverRowBackground())
    }

    /// 横長の帯（上下のウインドウバー）での行。名前と中身のアイコンを 1 行で出し、サムネイルの形式では、見本も出す
    private func barRow(running: Set<String>) -> some View {
        let showsMap = size == .thumbnail
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                leadingMark(running: running, showsMap: showsMap)
                if showsMap {
                    // 見本を出す行は幅を決めているので、名前は収まるところで切る
                    nameText
                    Spacer(minLength: 0)
                } else {
                    // 名前の長さに合わせた幅にする（長い名前は、上限で切る）
                    nameText
                        .frame(maxWidth: Self.barNameWidth, alignment: .leading)
                        .fixedSize()
                }
                trailing
            }
            if showsMap {
                map(running: running)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, showsMap ? 7 : 0)
        .frame(width: showsMap ? Self.barMapWidth : nil, height: StripRowSizing.barRowHeight(kind: strip.rowKind))
        .modifier(HoverRowBackground())
    }

    /// 名前の前の印（見本を出すときはウインドウセットの印、出さないときは中身のアイコン）
    @ViewBuilder
    private func leadingMark(running: Set<String>, showsMap: Bool) -> some View {
        if showsMap {
            Image(systemName: "square.stack.3d.up.fill")
                .foregroundStyle(Color.accentColor)
        } else {
            MemberIcons(members: windowSet.members, running: running, memberDrag: memberDrag)
        }
    }

    private var nameText: some View {
        Text(windowSet.name)
            .font(.callout)
            .lineLimit(1)
    }

    /// ウインドウセットの見本（呼び出したときの並び）
    private func map(running: Set<String>) -> some View {
        WindowSetMap(
            slots: WindowSetPreview.slots(for: windowSet, customLayouts: stage.library.customLayouts),
            members: windowSet.members,
            running: running,
            memberDrag: memberDrag
        )
    }

    /// 横長の帯での、名前の幅の上限と、見本を出すときの行の幅
    private static let barNameWidth: CGFloat = 120
    private static let barMapWidth: CGFloat = 150

    /// 並べ方を選ぶメニュー（選ぶと、このウインドウセットの並べ方として保存し、すぐステージに映す。出したままなら並び直し、出していなければ呼び出す）
    private var layoutMenu: some View {
        Menu("並べ方") {
            LayoutChoiceItems(current: windowSet.layout, customLayouts: stage.library.customLayouts) { choice in
                stage.setLayout(choice, ofWindowSet: windowSet.id, fallback: screen)
            }
            Divider()
            // 保存したら、このウインドウセットの並べ方にする（上の帯の並べ方のメニューの「新しい型…」と同じ編集画面）
            Button("新しい型…") { actions.createLayoutForWindowSet(windowSet.id, screen) }
        }
    }

    /// 出すデスクトップを選ぶメニュー（このデスクトップだけ／すべてのデスクトップ）。デスクトップが分からないときは選べない
    private var desktopMenu: some View {
        let here = strip.spaceID
        let name = here.flatMap { stage.desktopNames[$0]?.title }
        return Menu("出すデスクトップ") {
            Toggle(name.map { String(localized: "このデスクトップだけ（\($0)）") } ?? String(localized: "このデスクトップだけ"), isOn: Binding(
                get: { stage.isWindowSet(windowSet, onlyOnDesktop: here) },
                set: { if $0 { stage.setDesktop(here, ofWindowSet: windowSet.id) } }
            ))
            Toggle("すべてのデスクトップ", isOn: Binding(
                get: { windowSet.desktopID == nil },
                set: { if $0 { stage.setDesktop(nil, ofWindowSet: windowSet.id) } }
            ))
        }
        .disabled(!stage.canAssignWindowSets(toDesktop: here))
    }

    /// ウインドウ・ほかのウインドウセットの中身を、このウインドウセットに重ねているか
    private var isDropTarget: Bool {
        strip.windowSetTargets.hovered == windowSet.id
    }

    /// 見本のアイコンをドラッグして、外す・ほかのウインドウセットへ移すための手がかり
    private var memberDrag: MemberDragContext {
        MemberDragContext(windowSetID: windowSet.id, strip: strip, stage: stage)
    }

    /// このウインドウセットのショートカット（割り当てていなければ nil）
    private var shortcutLabel: String? {
        ShortcutAction.windowSet(at: index).flatMap { shortcuts.shortcut(for: $0) }?.displayString
    }

    /// メンバーが、このウインドウセットを出すデスクトップにどれだけいるか（分かれた印）
    private var desktopStatus: WindowSetDesktopStatus {
        stage.desktopStatus(of: windowSet)
    }

    @ViewBuilder
    private var trailing: some View {
        if let badge = desktopStatus.badge {
            WindowSetSplitBadge(badge: badge, strays: strayLines) { stage.removeStrayMembers(ofWindowSet: windowSet.id) }
        }
        if stage.recallingWindowSetID == windowSet.id {
            ProgressView().controlSize(.small)
        } else if let action = ShortcutAction.windowSet(at: index), let shortcut = shortcuts.shortcut(for: action) {
            Text(shortcut.displayString)
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
        }
    }

    /// ポインタを乗せたときに出す中身の一覧（番号は並べる順番。大きい番号ほど前面）。
    /// メンバーが別のデスクトップに分かれているときは、どのメンバーがどのデスクトップにいるかも添える
    private func helpText(running: Set<String>) -> String {
        let status = desktopStatus
        let lines = windowSet.members.enumerated().map { index, member in
            let note = running.contains(member.bundleID) ? "" : String(localized: "（起動していません。呼び出すと起動します）")
            let isNotRunningUnknown = !running.contains(member.bundleID)
                && status.members.indices.contains(index)
                && status.members[index] == .unknown
            let desktop = status.isSplit && !isNotRunningUnknown
                ? desktopLabel(status, at: index).map { String(localized: "・\($0)") } ?? ""
                : ""
            return "\(index + 1). \(memberLabel(member))\(note)\(desktop)"
        }
        var header = [String(localized: "\(windowSet.name)・\(stage.layoutTitle(windowSet.layout))")]
        if let badge = status.badge {
            let here = status.desktopID.flatMap(stage.desktopName(forDesktopID:)) ?? String(localized: "このウインドウセットのデスクトップ")
            header.append(String(localized: "メンバーが別のデスクトップに分かれています（\(here)にいるのは \(badge)）。右クリックまたは数のバッジから、別のデスクトップのメンバーを外せます"))
        }
        return (header + lines).joined(separator: "\n")
    }

    /// メンバーの名前（「Safari「資料」」）
    private func memberLabel(_ member: WindowSignature) -> String {
        AppIcons.name(for: member.bundleID) + (member.title.isEmpty ? "" : String(localized: "「\(member.title)」"))
    }

    /// その番号のメンバーのいる所の名前（ポインタを乗せたときの説明・分かれた印のメニュー）。
    /// 状態は読み直したときに求めたものなので、番号が合わなければ nil
    private func desktopLabel(_ status: WindowSetDesktopStatus, at index: Int) -> String? {
        guard status.members.indices.contains(index) else { return nil }
        return switch status.members[index] {
        case .desktop(let id): stage.desktopName(forDesktopID: id) ?? String(localized: "別のデスクトップ")
        case .allDesktops: String(localized: "すべてのデスクトップ")
        case .unknown: String(localized: "開いていないか、デスクトップ不明")
        }
    }

    /// 別のデスクトップにいるメンバー（分かれた印のメニューに並べる）
    private var strayLines: [String] {
        let status = desktopStatus
        return status.strayIndices.compactMap { index in
            guard windowSet.members.indices.contains(index), let desktop = desktopLabel(status, at: index) else { return nil }
            return String(localized: "\(memberLabel(windowSet.members[index]))・\(desktop)")
        }
    }
}

/// 細い帯（アイコンの並びを狭めたとき）のウインドウセット（中身のアイコンを 2×2 で並べ、下にショートカットを添える）
private struct WindowSetIconTile: View {
    let windowSet: WindowSet
    let running: Set<String>
    let shortcut: String?
    let isRecalling: Bool
    /// アイコンの並びのアイコンが小さいか（細い帯の幅に合わせて、タイルも小さくする）
    var isSmall = false
    /// メンバーが別のデスクトップに分かれているときの印（「1/2」。分かれていなければ nil）
    var splitBadge: String?
    var memberDrag: MemberDragContext?

    /// タイルの一辺と、中のアイコンの一辺
    private var tileSize: CGFloat { isSmall ? 36 : 44 }
    private var iconSize: CGFloat { isSmall ? 13 : 17 }

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                RoundedRectangle(cornerRadius: StripStyle.cornerRadius, style: .continuous)
                    .fill(Color.accentColor.opacity(0.15))
                    .overlay(RoundedRectangle(cornerRadius: StripStyle.cornerRadius, style: .continuous).strokeBorder(Color.accentColor.opacity(0.6)))
                LazyVGrid(columns: [GridItem(.fixed(iconSize), spacing: 2), GridItem(.fixed(iconSize), spacing: 2)], spacing: 2) {
                    ForEach(Array(windowSet.members.prefix(4).enumerated()), id: \.offset) { index, member in
                        MemberIcon(bundleID: member.bundleID, size: iconSize, isRunning: running.contains(member.bundleID))
                            .modifier(MemberDrag(context: memberDrag, index: index, swaps: true))
                    }
                }
                if isRecalling {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(width: tileSize, height: tileSize)
            // 分かれた印は、タイルの右上の角に小さく重ねる（操作は右クリックから）
            .overlay(alignment: .topTrailing) {
                if let splitBadge {
                    Text(splitBadge)
                        .font(.system(size: 8, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 3)
                        .background(Capsule().fill(.orange.opacity(0.85)))
                        .foregroundStyle(.white)
                        .offset(x: 4, y: -4)
                        .allowsHitTesting(false)
                }
            }
            if let shortcut {
                Text(shortcut)
                    .font(.system(size: 9).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// ウインドウセットの中身のアプリのアイコンを、少し重ねて並べる（大きさが「小」のとき。スイッチャーの下の帯でも使う）
struct MemberIcons: View {
    let members: [WindowSignature]
    let running: Set<String>
    var memberDrag: MemberDragContext?
    /// 並べるアイコンの数（多いときは「+n」を添える）
    private static let limit = 4

    var body: some View {
        HStack(spacing: -6) {
            ForEach(Array(members.prefix(Self.limit).enumerated()), id: \.offset) { index, member in
                MemberIcon(bundleID: member.bundleID, size: 16, isRunning: running.contains(member.bundleID))
                    .modifier(MemberDrag(context: memberDrag, index: index, swaps: false))
            }
            if members.count > Self.limit {
                Text("+\(members.count - Self.limit)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 8)
            }
        }
    }
}

/// ウインドウセットの行の地（ポインタを乗せたら少し濃くする）
private struct HoverRowBackground: ViewModifier {
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .background(
                isHovering ? StripStyle.rowHoverFill : StripStyle.rowFill,
                in: RoundedRectangle(cornerRadius: StripStyle.cornerRadius, style: .continuous)
            )
            .contentShape(Rectangle())
            .onHover { isHovering = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}

/// メンバーが別のデスクトップに分かれているときの印（「1/2」= このウインドウセットを出すデスクトップにいる数 / 数えた数）。
/// 押すと、別のデスクトップにいるメンバーと「別のデスクトップのメンバーを外す」を出す（勝手には直さない）
private struct WindowSetSplitBadge: View {
    let badge: String
    /// 別のデスクトップにいるメンバー（「Safari「資料」・デスクトップ 2」）
    let strays: [String]
    let onRemove: () -> Void

    var body: some View {
        Menu {
            Section("別のデスクトップにいるメンバー") {
                ForEach(Array(strays.enumerated()), id: \.offset) { _, line in
                    Text(line)
                }
            }
            Button("別のデスクトップのメンバーを外す", action: onRemove)
        } label: {
            DesktopBadge.otherDesktop(badge)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("メンバーが別のデスクトップに分かれています（このデスクトップにいる数 / 開いている数）。クリックすると、別のデスクトップのメンバーを外せます")
    }
}
