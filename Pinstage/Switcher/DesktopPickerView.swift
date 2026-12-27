import AppKit
import PinstageCore
import SwiftUI

/// ウインドウの切り替え画面（⌥Tab・ウインドウバーのデスクトップのボタンで開く）
struct DesktopPickerView: View {
    let model: DesktopPickerModel

    private typealias Layout = WindowSwitcherLayout

    var body: some View {
        let windowSets = model.displayGroups
        let sections = windowSets.flatMap(\.items)
        let target = model.selectedTarget(in: sections)
        let selection = target?.rowID
        let desktopNumbers = Dictionary(
            model.numberedDesktops(in: sections).enumerated().map { ($1.id, $0 + 1) },
            uniquingKeysWith: { first, _ in first }
        )
        VStack(alignment: .leading, spacing: Layout.blockSpacing) {
            header
            if model.isMissingThumbnailPermission {
                Text("サムネイルは画面収録の許可が必要です。許可するまではアイコンだけで表示します。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(height: Layout.noticeHeight)
            }
            if !model.stage.isTrusted {
                Text("ウインドウを表示するには、アクセシビリティの許可が必要です。")
                    .foregroundStyle(.secondary)
            } else if sections.isEmpty || (sections.allSatisfy(\.isEmpty) && !model.query.isEmpty) {
                Text(model.query.isEmpty ? String(localized: "ウインドウの一覧を表示できません。") : String(localized: "「\(model.query)」に合うものはありません。"))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        // 枠の数はディスプレイの数だけ。別の枠にある行へもスクロールできるよう、
                        // 枠は先に並べ、枠の中のデスクトップと格子を必要な分だけ描く。
                        VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                            ForEach(windowSets) { windowSet in
                                displayGroup(windowSet, selection: selection, desktopNumbers: desktopNumbers)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // 一覧の何もない所（タイルの間・欄の余白）を押したら、✓ を外す（Finder と同じ。onEmptyAreaClick）
                        .onEmptyAreaClick { model.clearMarks() }
                    }
                    // スクロールバーを出すと、行の右端（デスクトップの印）がその下に隠れるので出さない（選んだ行へは自動でスクロールする）
                    .scrollIndicators(.never)
                    // スクロールで隠れたグループの項目には落とさないよう、見えている範囲を覚える
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(DesktopPickerDrop.space)) } action: { model.listViewport = $0 }
                    .onDisappear { model.listViewport = .null }
                    // いまのデスクトップの枠（欄の外へ少しはみ出して描く）が切れないよう、スクロールの範囲を枠の分だけ外へ広げ、
                    // 中身は同じだけ内へ戻す（パネルの寸法の計算 WindowSwitcherLayout は変えない）
                    .contentMargins(Self.currentOutset, for: .scrollContent)
                    .padding(-Self.currentOutset)
                    .onChange(of: model.selected) {
                        if let selected = model.selected { proxy.scrollTo(selected) }
                    }
                    .onChange(of: model.displaySize) {
                        if let selection { proxy.scrollTo(selection, anchor: .center) }
                    }
                    // ウインドウバーのデスクトップのボタンから開いたときは、選んだデスクトップのところを見せる
                    .onAppear {
                        if let selected = model.selected { proxy.scrollTo(selected) }
                    }
                }
                // ドラッグで落とす先（ステージ・グループ）。ウインドウの一覧を狭めないよう、下の帯に出す
                DesktopPickerDropBar(model: model)
                footer(target)
            }
            DesktopPickerHints(model: model)
        }
        .padding(Layout.inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .floatingPanelSurface()
        // すべてのキーの一覧（⌘/）。下の案内の右端のボタンのすぐ上に重ねる
        .overlay(alignment: .bottomTrailing) {
            if model.showsKeyList {
                DesktopPickerKeyList()
                    .padding(.trailing, Layout.inset)
                    .padding(.bottom, Layout.inset + Layout.hintsHeight + 6)
            }
        }
        // ドラッグしている間、ポインタについて動く見本（位置は、下の座標の名前で測る）
        .overlay(alignment: .topLeading) { DesktopPickerDragPreview(model: model) }
        .coordinateSpace(.named(DesktopPickerDrop.space))
    }

    @ViewBuilder
    private func displayGroup(
        _ windowSet: DesktopPickerDisplayGroup,
        selection: DesktopPickerRowID?, desktopNumbers: [DesktopPickerSection.ID: Int]
    ) -> some View {
        let content = LazyVStack(alignment: .leading, spacing: Layout.sectionSpacing) {
            ForEach(windowSet.items) { section in
                desktopSection(section, number: desktopNumbers[section.id], selection: selection)
            }
        }
        if let display = windowSet.id {
            VStack(alignment: .leading, spacing: Layout.displayTitleSpacing) {
                Label(display.title, systemImage: "display")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .frame(height: Layout.displayTitleHeight)
                    .accessibilityAddTraits(.isHeader)
                content
            }
            .padding(Layout.displayGroupInset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.primary.opacity(0.12))
                    .allowsHitTesting(false)
            }
        } else {
            content
        }
    }

    /// いまのデスクトップの枠を、欄の外へはみ出させる幅（欄の間 Layout.sectionSpacing の半分より小さくする）
    private static let currentOutset: CGFloat = 6

    private func desktopSection(
        _ section: DesktopPickerSection, number: Int?, selection: DesktopPickerRowID?
    ) -> some View {
        let isDisplayDropTarget = model.isDisplayDropTarget(section.id)
        return desktopSectionContent(section, number: number, selection: selection)
            .frame(maxWidth: .infinity, alignment: .leading)
            // いまのデスクトップは、欄ごと色の付いた枠で囲む（並び順は変えないので、どこにあっても一目で分かるように）
            .background {
                if section.isCurrent {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.accentColor.opacity(isDisplayDropTarget ? 0.22 : 0.12))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(
                                    Color.accentColor.opacity(isDisplayDropTarget ? 1.0 : 0.7),
                                    lineWidth: isDisplayDropTarget ? 2.5 : 1.5
                                )
                        }
                        .padding(-Self.currentOutset)
                        .allowsHitTesting(false)
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(DesktopPickerDrop.space)) } action: { frame in
                model.sectionDropFrames[section.id] = frame
            }
            .onDisappear { model.sectionDropFrames[section.id] = nil }
    }

    private func desktopSectionContent(
        _ section: DesktopPickerSection, number: Int?, selection: DesktopPickerRowID?
    ) -> some View {
        VStack(alignment: .leading, spacing: Layout.sectionTitleSpacing) {
            if !section.title.isEmpty {
                sectionTitle(section, number: number)
            }
            if section.windows.isEmpty {
                Text("ウインドウがありません")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(height: Layout.emptySectionHeight)
            } else if !section.appGroups.isEmpty {
                appGroupsContent(in: section, selection: selection)
            } else {
                windowItems(section.windows, in: section, selection: selection)
            }
            if !section.windowSets.isEmpty {
                groupsBlock(in: section, selection: selection)
                    // ウインドウとの間を、欄の中の間（sectionTitleSpacing）より広げる（WindowSwitcherLayout.windowSetsHeight と同じ寸法）
                    .padding(.top, Layout.windowSetBlockSpacing - Layout.sectionTitleSpacing)
            }
            if !section.appSets.isEmpty {
                appSetsRow(in: section)
                    // 上との間（WindowSwitcherLayout.appSetsHeight と同じ寸法）
                    .padding(.top, Layout.appSetBlockSpacing - Layout.sectionTitleSpacing)
            }
        }
    }

    /// 欄のいちばん下のアプリの一覧（一覧ごとに、中身のアプリのアイコンだけを小さな札にして 1 行に並べる。押すと、この欄のデスクトップに揃える）。
    /// キーでは選ばない（マウスだけ）。入りきらなければ横にスクロールする
    private func appSetsRow(in section: DesktopPickerSection) -> some View {
        let height = Layout.appSetRowHeight(for: model.displaySize)
        return HStack(spacing: 6) {
            Image(systemName: "square.grid.2x2")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .help("アプリ一覧（クリックすると、このデスクトップにアプリを揃えます）")
                .accessibilityLabel(Text("アプリ一覧"))
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(section.appSets) { set in
                        DesktopPickerAppSetChip(set: set, size: model.displaySize, running: model.stage.runningBundleIDs) {
                            model.activate(set, in: section)
                        }
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .frame(height: height)
    }

    /// 欄の最下部のグループ（ウインドウとは分けて、「グループ」の小見出しの下に格子で並べる。選ぶ・押すと、そのグループを呼び出す）
    private func groupsBlock(in section: DesktopPickerSection, selection: DesktopPickerRowID?) -> some View {
        let running = model.stage.runningBundleIDs
        let spacing = Layout.tileSpacing
        return VStack(alignment: .leading, spacing: Layout.windowSetTitleSpacing) {
            Label { Text("ウインドウセット") } icon: { Image(systemName: "square.stack.3d.up") }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(height: Layout.windowSetTitleHeight)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: model.windowSetColumns), spacing: spacing) {
                ForEach(section.windowSets) { windowSet in
                    let row = section.rowID(windowSet)
                    DesktopPickerWindowSetEntry(model: model, windowSet: windowSet, row: row, running: running, selected: selection == row) {
                        model.activate(windowSet, in: section)
                    }
                    .id(row)
                }
            }
        }
    }

    /// 上の見出し（題か、打った文字）と、表示・確定方法の切り替え
    private var header: some View {
        // 幅が足りないときは、題 → 確定方法の切り替えの順に省く（切り替えは縮まないので、入りきらないと中身全体がパネルより広くなり、左右が切れる）
        ViewThatFits(in: .horizontal) {
            headerRow(showsTitle: true, compactControls: false)
            headerRow(showsTitle: false, compactControls: false)
            headerRow(showsTitle: false, compactControls: true)
        }
        .frame(height: Layout.headerHeight)
    }

    private func headerRow(showsTitle: Bool, compactControls: Bool) -> some View {
        HStack(spacing: 10) {
            if !model.query.isEmpty || showsTitle {
                headerLeading
            }
            Spacer(minLength: 8)
            DesktopPickerControls(model: model, showsConfirmation: !compactControls)
                .layoutPriority(1)
        }
    }

    /// 題か、打った文字
    @ViewBuilder
    private var headerLeading: some View {
        Group {
            if model.query.isEmpty {
                Text(WindowSwitcherSettings.title)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                // 打った文字（esc で消す・⌫ で 1 文字戻す）
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                    Text(model.query)
                        .lineLimit(1)
                    Rectangle().fill(Color.accentColor).frame(width: 2, height: 18)
                }
                .font(.title3)
                .padding(.horizontal, 10)
                .frame(height: Layout.headerHeight)
                .background(Capsule().fill(Color.primary.opacity(0.08)))
                .accessibilityLabel("絞り込み: \(model.query)")
            }
        }
    }

    /// デスクトップの見出し（名前・いまのデスクトップの印・ウインドウの数。数字キーで移れる番号も添える）。
    /// いまのデスクトップは、名前に色を付け、塗りつぶした「現在」の印を添える。ほかのデスクトップの名前は控えめにする
    private func sectionTitle(_ section: DesktopPickerSection, number: Int?) -> some View {
        HStack(spacing: 6) {
            if section.isCurrent {
                Image(systemName: "eye.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
            }
            Text(section.title)
                .font(.headline)
                .foregroundStyle(section.isCurrent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
            if section.isCurrent {
                Text("現在")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7).padding(.vertical, 1)
                    .background(Capsule().fill(Color.accentColor))
            }
            if !section.windows.isEmpty {
                Text("\(section.windows.count)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
            }
            Spacer(minLength: 0)
            if let number {
                Text("\(number) で移動")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(height: Layout.sectionTitleHeight)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// 下の行。✓ を付けたものがあれば、その数と ↩ で並べること。なければ、選んでいるウインドウの名前（アプリ・デスクトップも添える）、
    /// またはグループの名前（ウインドウの数・並べ方も添える）
    @ViewBuilder
    private func footer(_ target: DesktopPickerTarget?) -> some View {
        VStack(spacing: Layout.footerSpacing) {
            Divider()
            HStack(spacing: 8) {
                if model.isBlockedDesktopDrop {
                    Image(systemName: "nosign").foregroundStyle(.secondary)
                    Text("別の仮想デスクトップへは移動できません").lineLimit(1)
                } else if let groupDrag = model.groupDrag {
                    Image(systemName: "folder").foregroundStyle(Color.accentColor)
                    Text("「\(groupDrag.groupName)」を移動しています")
                    Text("ほかのグループの前後で離すと並べ替えます・esc でキャンセル").foregroundStyle(.secondary).lineLimit(1)
                } else if model.isDragging {
                    Image(systemName: "hand.draw").foregroundStyle(Color.accentColor)
                    Text("\(model.drag?.items.count ?? 0) 枚を移動しています")
                    Text("グループやウインドウの上で並べ替え・ステージやウインドウセットへドロップ・esc でキャンセル").foregroundStyle(.secondary).lineLimit(1)
                } else if let notice = model.dragNotice {
                    Image(systemName: "info.circle").foregroundStyle(.secondary)
                    Text(notice).lineLimit(1)
                } else if !model.marked.isEmpty {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                    Text("\(model.marked.count) 枚に ✓ を付けています")
                    Text("↩ でステージに並べる・esc で選び直す").foregroundStyle(.secondary).lineLimit(1)
                } else if case .windowSet(let windowSet, _) = target {
                    Image(systemName: "square.stack.3d.up").foregroundStyle(.secondary)
                    Text(windowSet.name).lineLimit(1)
                    Text("\(windowSet.members.count) 枚のウインドウ・\(model.stage.layoutTitle(windowSet.layout))")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text("↩ で呼び出す")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if case .window(let window, let section) = target {
                    Text(window.displayTitle).lineLimit(1)
                    if !window.title.isEmpty {
                        Text(window.appName).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if model.stage.isOnAllDesktops(window) {
                        DesktopBadge.allDesktops(String(localized: "すべてのデスクトップ"), fontSize: 11)
                    } else if let badge = section.badges[window.id] {
                        DesktopBadge.otherDesktop(badge.title, fontSize: 11)
                    }
                    if model.isOnStage(window) {
                        Label("ステージに出ています", systemImage: "circle.fill")
                            .labelStyle(.titleAndIcon)
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
            .font(.callout)
            .frame(maxWidth: .infinity)
            .frame(height: Layout.footerContentHeight)
        }
    }

    @ViewBuilder
    private func appGroupsContent(in section: DesktopPickerSection, selection: DesktopPickerRowID?) -> some View {
        let visibleItems = section.fixedItems.map(\.id)
        if model.appearance == .list {
            VStack(alignment: .leading, spacing: Layout.appGroupSpacing) {
                ForEach(section.appGroups) { group in
                    appGroupBlock(
                        group, in: section, visibleItems: visibleItems,
                        selection: selection, flowMetrics: nil, alignsToGroupHeader: false
                    )
                }
            }
        } else {
            let available = model.availableWidth > 0 ? model.availableWidth : 640
            let layoutBlocks = section.appGroups.map {
                Layout.AppGroupBlock(count: $0.windows.count, isFramedGroup: $0.isFramedGroup, hasDivider: $0.hasDivider)
            }
            let placement = Layout.flowPlacement(blocks: layoutBlocks, columns: model.columns, availableWidth: available)
            let tileW = placement.tileWidth
            let aligned = Dictionary(uniqueKeysWithValues: zip(section.appGroups.map(\.id), placement.alignedBlocks))
            let tileH = Layout.tileHeight(for: model.appearance, size: model.displaySize)
            let inlineGroups = placement.inlineUnregistered
                ? section.appGroups
                : section.appGroups.filter { !$0.hasDivider }
            let wrappedUnregistered = placement.inlineUnregistered
                ? []
                : section.appGroups.filter(\.hasDivider)

            VStack(alignment: .leading, spacing: Layout.appGroupSpacing) {
                if !inlineGroups.isEmpty {
                    AppGroupFlowLayout(spacing: Layout.appGroupSpacing) {
                        ForEach(inlineGroups) { group in
                            let metrics = Layout.appGroupMetrics(
                                count: group.windows.count, tileWidth: tileW,
                                availableWidth: available, framed: group.isFramedGroup
                            )
                            if group.hasDivider {
                                verticalUnregisteredSeparator(
                                    tileHeight: tileH, alignsToGroupHeader: placement.alignsToGroupHeader
                                )
                            }
                            appGroupBlock(
                                group, in: section, visibleItems: visibleItems,
                                selection: selection, flowMetrics: (tileW, metrics.columns, metrics.width),
                                alignsToGroupHeader: aligned[group.id] ?? false
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(wrappedUnregistered) { group in
                    VStack(alignment: .leading, spacing: Layout.appGroupTitleSpacing) {
                        horizontalUnregisteredDivider
                        windowItems(group.windows, in: section, selection: selection)
                    }
                }
            }
        }
    }

    /// 横並びでグループ見出しとタイルの縦位置を揃えるための上余白
    private static var flowGroupHeaderOffset: CGFloat {
        Layout.appGroupInset + Layout.appGroupTitleHeight + Layout.appGroupTitleSpacing
    }

    /// 縦積み・改行時の、固定なしとの区切り（普段は静かな横点線のみ、ドラッグ中だけ「固定なし」ガイドを表示）
    private var horizontalUnregisteredDivider: some View {
        let isDragging = model.isDragging
        let lineColor = DashedDividerLine.color(highlighted: isDragging)
        return HStack(spacing: 6) {
            if isDragging {
                Text("固定なし")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
            }
            DashedDividerLine(horizontal: true)
                .stroke(lineColor, style: DashedDividerLine.strokeStyle)
                .frame(height: 2)
        }
        .frame(height: Layout.unregisteredDividerHeight)
        .contentShape(Rectangle())
        .help("固定なしのアプリ（並び順を決めていないアプリ）")
    }

    /// 横並びで同じ行に固定なしのアプリを置くときの、Dock 式の縦点線仕切り
    private func verticalUnregisteredSeparator(tileHeight: CGFloat, alignsToGroupHeader: Bool) -> some View {
        let isDragging = model.isDragging
        let lineColor = DashedDividerLine.color(highlighted: isDragging)
        let topOffset = alignsToGroupHeader ? Self.flowGroupHeaderOffset : 0
        let bottomOffset = alignsToGroupHeader ? Layout.appGroupInset : 0
        let totalHeight = topOffset + tileHeight + bottomOffset
        return VStack(spacing: 2) {
            if isDragging, alignsToGroupHeader {
                Text("固定なし")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(height: Layout.appGroupTitleHeight)
                    .padding(.top, Layout.appGroupInset)
            } else if alignsToGroupHeader {
                Color.clear.frame(height: topOffset)
            }
            DashedDividerLine(horizontal: false)
                .stroke(lineColor, style: DashedDividerLine.strokeStyle)
                .frame(width: 2)
                .padding(.vertical, 8)
                .frame(maxHeight: .infinity)
                .padding(.bottom, bottomOffset)
        }
        .frame(width: Layout.unregisteredSeparatorWidth, height: totalHeight)
        .contentShape(Rectangle())
        .help("固定なしのアプリ（並び順を決めていないアプリ）")
    }

    @ViewBuilder
    private func appGroupBlock(
        _ group: DesktopPickerAppGroup, in section: DesktopPickerSection, visibleItems: [StripAppOrder.ItemID],
        selection: DesktopPickerRowID?, flowMetrics: (tileWidth: CGFloat, columns: Int, width: CGFloat)?,
        alignsToGroupHeader: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: Layout.appGroupTitleSpacing) {
            if group.hasDivider, flowMetrics == nil {
                horizontalUnregisteredDivider
            }
            if group.isFramedGroup, case .group(let groupID) = group.id {
                let key = DesktopPickerAppGroupKey(section: section.id, groupID: groupID)
                let isDropHovered = model.drag?.reorderTarget == .assign(.group(groupID))
                let isBeingDragged = model.groupDrag?.groupID == groupID && model.groupDrag?.sectionID == section.id
                let title = group.title ?? ""
                VStack(alignment: .leading, spacing: Layout.appGroupTitleSpacing) {
                    HStack(spacing: 4) {
                        Image(systemName: "folder")
                            .font(.caption2)
                        Text(title)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .layoutPriority(1)
                        Spacer(minLength: 4)
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .foregroundStyle(isDropHovered ? Color.accentColor : Color.secondary)
                    .frame(height: Layout.appGroupTitleHeight)
                    .contentShape(Rectangle())
                    .modifier(TapOrDrag(
                        space: DesktopPickerDrop.space,
                        onTap: {},
                        onBegan: { value in
                            model.noteMouseDown()
                            model.beginGroupDrag(
                                groupID, name: title, items: group.windows, in: section.id,
                                visibleItems: visibleItems, at: value.location
                            )
                        },
                        onChanged: { value in model.moveGroupDrag(to: value.location) },
                        onEnded: { value in model.endGroupDrag(at: value.location) },
                        onCancelled: { model.cancelDrag() }
                    ))
                    .contextMenu {
                        AppGroupContextMenu(
                            stage: model.stage, groupID: groupID, groupName: title,
                            visibleItems: visibleItems, whilePrompting: model.whilePrompting,
                            onChanged: { model.onLayoutChange() }
                        )
                    }
                    .accessibilityAddTraits(.isHeader)

                    if let flowMetrics {
                        flowWindowGrid(group.windows, in: section, selection: selection, metrics: flowMetrics)
                    } else {
                        windowItems(group.windows, in: section, selection: selection)
                    }
                }
                .padding(Layout.appGroupInset)
                .frame(width: flowMetrics?.width, alignment: .leading)
                .frame(maxWidth: flowMetrics == nil ? .infinity : nil, alignment: .leading)
                .background(
                    (isDropHovered ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.05)),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isDropHovered ? Color.accentColor.opacity(0.85) : Color.primary.opacity(0.14),
                            lineWidth: isDropHovered ? 1.5 : 1
                        )
                        .allowsHitTesting(false)
                }
                .opacity(isBeingDragged ? 0.45 : 1)
                .overlay {
                    groupReorderOverlay(for: groupID, in: section.id, visibleItems: visibleItems)
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(DesktopPickerDrop.space)) } action: {
                    model.appGroupDropFrames[key] = $0
                }
                .onDisappear { model.appGroupDropFrames[key] = nil }
            } else if let flowMetrics {
                // 横並び時の単独で固定・固定なし。枠・文字を出さず、隣のグループ枠とアイコンの高さを揃えて並べる
                flowWindowGrid(group.windows, in: section, selection: selection, metrics: flowMetrics)
                    .padding(.top, alignsToGroupHeader ? Self.flowGroupHeaderOffset : 0)
                    .padding(.bottom, alignsToGroupHeader ? Layout.appGroupInset : 0)
                    .frame(width: flowMetrics.width, alignment: .leading)
            } else {
                windowItems(group.windows, in: section, selection: selection)
            }
        }
    }

    private func flowWindowGrid(
        _ windows: [WindowItem], in section: DesktopPickerSection, selection: DesktopPickerRowID?,
        metrics: (tileWidth: CGFloat, columns: Int, width: CGFloat)
    ) -> some View {
        let gridCols = Array(
            repeating: GridItem(.fixed(metrics.tileWidth), spacing: Layout.tileSpacing),
            count: metrics.columns
        )
        return LazyVGrid(columns: gridCols, spacing: Layout.tileSpacing) {
            rows(windows, in: section, selection: selection)
        }
    }

    /// グループ枠の外に引く挿入線の側（前なら true・後ろなら false・引かないなら nil）。
    /// グループごとの並べ替えと、ウインドウを枠の外に落として単独で固定するときに引く
    private func groupLineLeading(for groupID: UUID, in sectionID: DesktopPickerSection.ID, visibleItems: [StripAppOrder.ItemID]) -> Bool? {
        if case .besideGroup(let key, let before) = model.drag?.reorderTarget {
            return key == DesktopPickerAppGroupKey(section: sectionID, groupID: groupID) ? before : nil
        }
        guard let drag = model.groupDrag, drag.targetSectionID == sectionID, let drop = drag.dropIndex,
              let index = visibleItems.firstIndex(of: .group(groupID)) else { return nil }
        if drop == index { return true }
        return index == visibleItems.count - 1 && drop == visibleItems.count ? false : nil
    }

    @ViewBuilder
    private func groupReorderOverlay(
        for groupID: UUID, in sectionID: DesktopPickerSection.ID, visibleItems: [StripAppOrder.ItemID]
    ) -> some View {
        if let showLeading = groupLineLeading(for: groupID, in: sectionID, visibleItems: visibleItems) {
            Group {
                if model.appearance == .list {
                    Capsule().fill(Color.accentColor)
                        .frame(height: 3)
                        .offset(y: showLeading ? -5 : 5)
                        .frame(maxHeight: .infinity, alignment: showLeading ? .top : .bottom)
                        .allowsHitTesting(false)
                } else {
                    Capsule().fill(Color.accentColor)
                        .frame(width: 3)
                        .padding(.vertical, 2)
                        .offset(x: showLeading ? -5 : 5)
                        .frame(maxWidth: .infinity, alignment: showLeading ? .leading : .trailing)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    @ViewBuilder
    private func windowItems(
        _ windows: [WindowItem], in section: DesktopPickerSection, selection: DesktopPickerRowID?
    ) -> some View {
        if model.appearance == .list {
            VStack(spacing: Layout.listRowSpacing) {
                rows(windows, in: section, selection: selection)
            }
        } else {
            let spacing = Layout.tileSpacing
            let columns = Array(repeating: GridItem(.flexible(), spacing: spacing), count: model.columns)
            LazyVGrid(columns: columns, spacing: spacing) {
                rows(windows, in: section, selection: selection)
            }
        }
    }

    private func rows(_ windows: [WindowItem], in section: DesktopPickerSection, selection: DesktopPickerRowID?) -> some View {
        ForEach(windows) { window in
            let row = section.rowID(window)
            DesktopPickerEntry(
                window: window, badge: section.badges[window.id],
                isOnAllDesktops: model.stage.isOnAllDesktops(window),
                appBadges: model.stage.badges(for: window),
                isOnStage: model.isOnStage(window),
                isMarked: model.isMarked(window),
                isCarried: model.isCarried(window),
                appearance: model.appearance,
                displaySize: model.displaySize,
                thumbnail: model.appearance == .thumbnails ? model.thumbnails.images[window.id] : nil,
                selected: selection == row,
                drag: DesktopPickerDragActions(
                    began: { model.beginDrag(window, in: section, at: $0) },
                    moved: { model.moveDrag(to: $0) },
                    ended: { model.endDrag(at: $0) },
                    cancelled: { model.cancelDrag() }
                )
            ) {
                model.click(window, in: section)
            }
            .id(row)
            .contextMenu {
                let targetApps = model.contextMenuApps(for: window)
                if !targetApps.isEmpty {
                    WindowAppGroupContextMenu(
                        stage: model.stage, apps: targetApps,
                        whilePrompting: model.whilePrompting,
                        onChanged: { model.onLayoutChange() }
                    )
                }
            }
            .overlay { windowReorderOverlay(for: row) }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(DesktopPickerDrop.space)) } action: {
                model.windowDropFrames[row] = $0
            }
            .onDisappear {
                model.windowDropFrames[row] = nil
                model.setPreviewVisible(row, window: window, false)
            }
            .onScrollVisibilityChange(threshold: 0.15) { visible in
                model.setPreviewVisible(row, window: window, visible)
            }
        }
    }

    /// ウインドウの項目に引く挿入線の側（前なら true・後ろなら false・引かないなら nil）
    private func windowLineBefore(_ row: DesktopPickerRowID) -> Bool? {
        if case .window(let target, let before) = model.drag?.reorderTarget { return target == row ? before : nil }
        return model.groupDrag?.soloEdge.flatMap { $0.row == row ? $0.before : nil }
    }

    @ViewBuilder
    private func windowReorderOverlay(for row: DesktopPickerRowID) -> some View {
        if let before = windowLineBefore(row) {
            if model.appearance == .list {
                Capsule().fill(Color.accentColor)
                    .frame(height: 3)
                    .offset(y: before ? -3 : 3)
                    .frame(maxHeight: .infinity, alignment: before ? .top : .bottom)
                    .allowsHitTesting(false)
            } else {
                Capsule().fill(Color.accentColor)
                    .frame(width: 3)
                    .padding(.vertical, 4)
                    .offset(x: before ? -5 : 5)
                    .frame(maxWidth: .infinity, alignment: before ? .leading : .trailing)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// アイコン・サムネイル表示で、アプリグループ枠を中身に合わせた幅で横に並べて折り返すレイアウト。
private struct AppGroupFlowLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let placed = place(subviews: subviews, maxWidth: maxWidth)
        return CGSize(width: proposal.width ?? placed.width, height: placed.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let placed = place(subviews: subviews, maxWidth: bounds.width)
        for (subview, origin) in zip(subviews, placed.origins) {
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: nil, height: nil)
            )
        }
    }

    private func place(subviews: Subviews, maxWidth: CGFloat) -> (origins: [CGPoint], width: CGFloat, height: CGFloat) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + spacing + size.width > maxWidth + 0.5 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            let originX = x == 0 ? 0 : x + spacing
            origins.append(CGPoint(x: originX, y: y))
            x = originX + size.width
            usedWidth = max(usedWidth, x)
            rowHeight = max(rowHeight, size.height)
        }
        return (origins, usedWidth, y + rowHeight)
    }
}

/// 欄の最下部に並べるグループの項目（中身のアイコン・名前・ウインドウの数を 1 行に。選んでいるときは、ウインドウの項目と同じ青い枠）。
/// ウインドウをドラッグして落とすと、そのグループに足す（いまのデスクトップのウインドウバーに並ぶグループだけ。ドラッグの間は、落とせることを点線の枠で示す）
private struct DesktopPickerWindowSetEntry: View {
    let model: DesktopPickerModel
    let windowSet: WindowSet
    let row: DesktopPickerRowID
    let running: Set<String>
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let droppable = model.acceptsDrop(on: windowSet)
        let target = WindowSwitcherDropTarget.windowSet(windowSet.id)
        let accepts = droppable && model.drag?.accepts(target) == true
        let isLit = droppable && (model.drag?.target == target || model.flashingWindowSet == windowSet.id)
        let displaySize = model.displaySize
        HStack(spacing: 8) {
            MemberIcons(members: windowSet.members, running: running)
            Text(windowSet.name)
                .font(.callout)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text("\(windowSet.members.count)")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6).padding(.vertical, 1)
                .background(Capsule().fill(Color.primary.opacity(0.08)))
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: WindowSwitcherLayout.windowSetTileHeight(for: displaySize),
               maxHeight: WindowSwitcherLayout.windowSetTileHeight(for: displaySize), alignment: .leading)
        .dropHighlight(cornerRadius: 10, isLit: isLit, accepts: accepts, selected: selected, hovering: hovering)
        .animation(.easeOut(duration: 0.2), value: isLit)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: action)
        // 落とせる項目だけ、落とす先として枠を覚える
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(DesktopPickerDrop.space)) } action: { frame in
            if droppable { model.windowSetDropFrames[row] = frame } else { model.windowSetDropFrames[row] = nil }
        }
        .onDisappear { model.windowSetDropFrames[row] = nil }
        .help("「\(windowSet.name)」を呼び出す")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(windowSet.name)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, action)
    }
}

/// 切り替え画面の、下の操作の案内
private struct DesktopPickerHints: View {
    let model: DesktopPickerModel

    var body: some View {
        // ⌘/ の一覧と同じものから作る（PinstageCore の WindowSwitcherKeyGuide）
        let hints = WindowSwitcherKeyGuide.hints
        // 幅が足りないときは、右側（⌘ の操作）→ 左側の後ろから省く（案内は縮まないので、入りきらないと中身全体がパネルより広くなる）
        ViewThatFits(in: .horizontal) {
            row(hints.leading, hints.trailing)
            row(hints.leading, [])
            row(Array(hints.leading.prefix(3)), [])
            row(Array(hints.leading.prefix(2)), [])
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(height: WindowSwitcherLayout.hintsHeight)
    }

    private func row(_ leading: [WindowSwitcherKeyGuide.Entry], _ trailing: [WindowSwitcherKeyGuide.Entry]) -> some View {
        HStack(spacing: 12) {
            ForEach(leading, id: \.self) { hint($0.keys, $0.short) }
            Spacer(minLength: 0)
            ForEach(trailing, id: \.self) { hint($0.keys, $0.short) }
            // すべてのキーの一覧は、幅が足りなくても省かずに右端に出す（押せる形にして、ほかの案内と見分ける）
            let keyList = WindowSwitcherKeyGuide.Entry.keyList
            Button {
                model.showsKeyList.toggle()
            } label: {
                hint(keyList.keys, keyList.short)
                    .foregroundStyle(model.showsKeyList ? Color.accentColor : .secondary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.primary.opacity(0.18)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("使えるキーをすべて見る（⌘/）")
        }
    }

    private func hint(_ key: LocalizedStringResource, _ action: LocalizedStringResource) -> some View {
        HStack(spacing: 3) {
            DesktopPickerKeyCap(key: key, font: .caption2)
            Text(action)
        }
        .fixedSize()
    }
}

/// キーの表示（薄い地の角丸で囲む。下の案内と、すべてのキーの一覧で同じ見た目にする）
private struct DesktopPickerKeyCap: View {
    let key: LocalizedStringResource
    let font: Font

    var body: some View {
        Text(key)
            .font(font.weight(.semibold).monospaced())
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.08)))
    }
}

/// すべてのキーの一覧（⌘/ か、下の案内の右端のボタンで出す。もう一度押すか esc で閉じる）。
/// 設定の画面は変えるところなので、見るだけの一覧は、キーを使うこの画面に置く
private struct DesktopPickerKeyList: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("使えるキー")
                    .font(.headline)
                Spacer()
                Text("⌘/ か esc で閉じる")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            // 下の案内と同じものから作る（PinstageCore の WindowSwitcherKeyGuide）
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                ForEach(WindowSwitcherKeyGuide.Entry.allCases, id: \.self) { entry in
                    GridRow {
                        DesktopPickerKeyCap(key: entry.keys, font: .caption)
                        Text(entry.detail)
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Text("✓ は、もう一度押すか、何もない所をクリックすると外れます。ステージ・ウインドウセットへのドロップや別のディスプレイへの移動ができるのは、いまのデスクトップのウインドウだけです。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 460)
        .background(RoundedRectangle(cornerRadius: 12).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.25), radius: 14, y: 4)
        // 一覧の上のクリックを、下のウインドウの行へ通さない
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture {}
    }
}

private struct DesktopPickerControls: View {
    let model: DesktopPickerModel
    /// 確定方法の切り替えを出すか（幅が足りないときは省く。設定の「ウインドウスイッチャー」でも変えられる）
    var showsConfirmation = true

    var body: some View {
        HStack(spacing: 8) {
            Picker("グループ分け", selection: Binding(get: { model.grouping }, set: { model.setGrouping($0) })) {
                ForEach(WindowSwitcherSettings.Grouping.allCases, id: \.self) { grouping in
                    Text(grouping.title).tag(grouping)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("グループ分け（⌘G で切り替え）")
            // 各デスクトップの欄にグループを並べるか（設定の「グループを表示」と同じ）
            Toggle(isOn: Binding(get: { model.showsWindowSets }, set: { model.setShowsWindowSets($0) })) {
                Image(systemName: "square.stack.3d.up")
                    .accessibilityLabel(Text("ウインドウセットを表示"))
            }
            .toggleStyle(.button)
            .fixedSize()
            .help(model.showsWindowSets ? String(localized: "ウインドウセットを隠す") : String(localized: "ウインドウセットを表示"))
            Picker("見た目", selection: Binding(get: { model.preferredAppearance }, set: { model.setAppearance($0) })) {
                ForEach(Array(WindowSwitcherSettings.Appearance.allCases.enumerated()), id: \.element) { index, appearance in
                    Image(systemName: appearance.symbolName)
                        .help("\(String(localized: appearance.title))（⌘\(index + 1)）")
                        .accessibilityLabel(Text(appearance.title))
                        .tag(appearance)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("見た目（⌘1 一覧・⌘2 アイコンだけ・⌘3 サムネイル）")
            Picker("大きさ", selection: Binding(get: { model.displaySize }, set: { model.setDisplaySize($0) })) {
                ForEach(WindowSwitcherSettings.DisplaySize.allCases, id: \.self) { size in
                    Text(size.title)
                        .accessibilityLabel("大きさ：\(String(localized: size.title))")
                        .tag(size)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("ウインドウスイッチャーの大きさ")
            if showsConfirmation {
                HStack(spacing: 4) {
                    Text("確定")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Picker("確定のしかた", selection: Binding(get: { model.confirmation }, set: { model.setConfirmation($0) })) {
                        ForEach(WindowSwitcherSettings.Confirmation.allCases, id: \.self) { confirmation in
                            Text(confirmation == .onModifierRelease ? String(localized: "キーを離す") : String(localized: "Enter"))
                                .accessibilityLabel(Text(confirmation.title))
                                .tag(confirmation)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                .fixedSize()
                .help("ショートカットで開いたときの確定方法。修飾キー（⌥ など）を離して確定するか、Enter またはクリックで確定するかを選びます。")
            }
        }
        .controlSize(.small)
    }
}

private struct DesktopPickerEntry: View {
    let window: WindowItem
    let badge: DesktopPickerBadge?
    /// すべてのデスクトップに割り当てたウインドウか（ウインドウバーと同じ印を付ける）
    let isOnAllDesktops: Bool
    /// 公開されたアプリのバッジ、または Dock と同じ赤い数字・点
    let appBadges: [AppIconBadge]
    /// ステージに出しているか
    let isOnStage: Bool
    /// ✓ を付けているか（↩ でまとめてステージに並べる）
    let isMarked: Bool
    /// ドラッグで運んでいる途中か（薄く描く）
    let isCarried: Bool
    let appearance: WindowSwitcherSettings.Appearance
    let displaySize: WindowSwitcherSettings.DisplaySize
    let thumbnail: NSImage?
    let selected: Bool
    let drag: DesktopPickerDragActions
    let action: () -> Void
    @State private var hovering = false

    private typealias Layout = WindowSwitcherLayout

    var body: some View {
        Group {
            switch appearance {
            case .list: listRow
            case .icons, .thumbnails: tile
            }
        }
        .background(selected ? StripStyle.selectedFill : hovering ? StripStyle.rowHoverFill : StripStyle.rowFill,
                    in: RoundedRectangle(cornerRadius: 10))
        // 選んでいる項目は、ウインドウバーのステージに出ている行と同じく、青い枠で囲む
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(selected ? Color.accentColor.opacity(0.9) : .clear, lineWidth: 2)
        )
        .contentShape(Rectangle())
        .opacity(isCarried ? 0.45 : 1)
        .onHover { hovering = $0 }
        // クリックとドラッグは、少し動かしたかで見分ける（動かさずに離したらクリック。ウインドウバーの行と同じ部品）。
        // ほかのデスクトップのウインドウは、固定順・アプリグループの変更だけ運べる（ステージ帯・ウインドウセット・別ディスプレイへの移動はモデルが現在デスクトップのみ許可する）
        .modifier(TapOrDrag(
            space: DesktopPickerDrop.space,
            onTap: action,
            onBegan: { drag.began($0.location) },
            onChanged: { drag.moved($0.location) },
            onEnded: { drag.ended($0.location) },
            onCancelled: drag.cancelled
        ))
        .help(helpText)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, action)
    }

    private var listRow: some View {
        HStack(spacing: 10) {
            markCheck
            appIcon(size: Layout.listIconSize(for: displaySize))
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    stageDot
                    Text(window.displayTitle).lineLimit(1)
                }
                if !window.title.isEmpty {
                    Text(window.appName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            desktopMark(showsAllDesktops: true)
        }
        .padding(.horizontal, 10)
        .frame(height: Layout.listRowHeight(for: displaySize))
    }

    private var tile: some View {
        VStack(spacing: Layout.tileContentSpacing) {
            if appearance == .thumbnails {
                Group {
                    if let thumbnail {
                        Image(nsImage: thumbnail).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    } else {
                        // 撮影中・最小化・撮影できないウインドウも、同じ大きさのまま選べる。
                        appIcon(size: Layout.thumbnailFallbackIconSize(for: displaySize))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: Layout.thumbnailImageHeight(for: displaySize))
                HStack(spacing: 5) {
                    stageDot
                    appIcon(size: 16)
                    Text(window.displayTitle).font(.callout).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(height: Layout.tileCaptionHeight(for: appearance))
            } else {
                appIcon(size: Layout.iconSize(for: displaySize))
                    .frame(maxWidth: .infinity)
                    .frame(height: Layout.iconSize(for: displaySize))
                HStack(spacing: 4) {
                    stageDot
                    Text(window.displayTitle).font(.caption).lineLimit(1).truncationMode(.middle)
                }
                .frame(maxWidth: .infinity)
                .frame(height: Layout.tileCaptionHeight(for: appearance))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, Layout.tileVerticalPadding(for: appearance))
        .frame(height: Layout.tileHeight(for: appearance, size: displaySize))
        // 右上は、アイコンの右上のアプリのバッジと重ならないよう空ける。デスクトップの印は左上、選んだ印は右下
        .overlay(alignment: .topLeading) { desktopMark(showsAllDesktops: appearance == .thumbnails).padding(6) }
        .overlay(alignment: .bottomTrailing) { markCheck.padding(6) }
    }

    /// アプリアイコンの隅にバッジを付ける。右下はすべてのデスクトップの印。しまってあるウインドウは薄く
    private func appIcon(size: CGFloat) -> some View {
        WindowAppIcon(image: window.icon, size: size, badges: size >= 16 ? appBadges : [],
                      isDimmed: window.isMinimized, showsAllDesktops: isOnAllDesktops && size >= 30, showsFallback: true)
            .accessibilityHidden(true)
    }

    /// ステージに出しているウインドウの印（名前の前の小さな青い点）
    @ViewBuilder private var stageDot: some View {
        if isOnStage {
            Circle().fill(Color.accentColor).frame(width: 6, height: 6)
                .help("ステージに出ています")
        }
    }

    /// ✓ の印
    @ViewBuilder private var markCheck: some View {
        if isMarked {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(.white, Color.accentColor)
                .help("✓ を付けています（↩ でステージに並べる）")
        }
    }

    /// 一覧とサムネイルには「すべて」を添える。アイコンだけのときはアイコンの右下に任せる。
    @ViewBuilder private func desktopMark(showsAllDesktops: Bool) -> some View {
        if isOnAllDesktops {
            if showsAllDesktops { DesktopBadge.allDesktops(fontSize: 10) }
        } else if let badge {
            DesktopBadge.otherDesktop(badge.text, fontSize: 10)
                .help(badge.title)
        }
    }

    /// どのデスクトップのウインドウか・ステージ・しまってあるか（ポインタを乗せたとき・読み上げ）
    private var details: [String] {
        var details: [String] = []
        if let desktop = isOnAllDesktops ? DesktopBadge.allDesktopsDescription : badge?.title { details.append(desktop) }
        if isOnStage { details.append(String(localized: "ステージに出ています")) }
        if window.isMinimized { details.append(String(localized: "しまってあります")) }
        details.append(contentsOf: appBadges.map(\.description))
        return details
    }

    private var helpText: String {
        ([window.displayTitle] + details).joined(separator: " · ")
    }

    private var accessibilityTitle: String {
        let title = window.title.isEmpty ? window.displayTitle : "\(window.displayTitle)、\(window.appName)"
        return ([title] + details).joined(separator: "、")
    }
}

/// スイッチャーのドラッグ＆ドロップで使う値
enum DesktopPickerDrop {
    /// ドラッグの位置と、落とす先の枠を測る座標の名前（スイッチャー全体）
    nonisolated static let space = "DesktopPickerDrop"
}

/// 項目からのドラッグを、スイッチャーの中身に伝える（位置は DesktopPickerDrop.space の座標）
struct DesktopPickerDragActions {
    /// 少し動かした（つかめないウインドウなら、モデルが断る）
    let began: (CGPoint) -> Void
    let moved: (CGPoint) -> Void
    let ended: (CGPoint) -> Void
    /// ジェスチャーが途中で終わった・項目が消えた
    let cancelled: () -> Void
}

/// ドラッグで落とす先の帯（ステージ）。グループへは、各デスクトップの欄のグループの項目に落とす（DesktopPickerWindowSetEntry）。
/// ドラッグしていないときは控えめに出し、ドラッグを始めたら、落とせる所を目立たせる（ポインタの下は、さらに濃く）
private struct DesktopPickerDropBar: View {
    let model: DesktopPickerModel

    var body: some View {
        HStack(spacing: 8) {
            DesktopPickerDropTarget(model: model) {
                Label("ステージ", systemImage: "rectangle.inset.filled.and.person.filled")
                    .labelStyle(.titleAndIcon)
                    .font(.callout)
                    .padding(.horizontal, 10)
            }
            .help("ここにドロップすると ✓ が付きます。↩ で、✓ を付けたウインドウをまとめてステージに並べます")
            // ✓ を付けたウインドウ（ここに集めたもの。space・⌘＋クリックで付けたものも）を、並べる順にアイコンだけで並べる
            if !model.marked.isEmpty {
                DesktopPickerMarkedIcons(model: model)
            }
            // ウインドウのドラッグ中に、一覧に見えていない行き先（作成済みグループ・単独で固定・固定なし）があればドロップ先として並べる
            let targets = model.trayTargets
            if !targets.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(targets, id: \.self) { target in
                            let isLit = model.drag?.reorderTarget == .assign(target)
                            let label = model.stage.stripAppOrder.label(for: target)
                            Label(label.name, systemImage: label.symbol)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .frame(height: WindowSwitcherLayout.dropBarHeight - 4)
                                .dropHighlight(cornerRadius: StripStyle.cornerRadius, isLit: isLit, accepts: true)
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(DesktopPickerDrop.space)) } action: {
                                    model.dropTrayFrames[target] = $0
                                }
                                .onDisappear { model.dropTrayFrames[target] = nil }
                        }
                    }
                }
                .scrollIndicators(.never)
            } else {
                // 簡単な使い方。ドラッグしている間は、落としたらどうなるかだけを出す
                Text(usage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(usage)
            }
            Spacer(minLength: 0)
        }
        .frame(height: WindowSwitcherLayout.dropBarHeight)
        // ドラッグしていない・何も集めていないときは控えめに出す（✓ を付けたアイコンは、くすませない）
        .opacity(model.isDragging || !model.marked.isEmpty ? 1 : 0.7)
        .animation(.easeOut(duration: 0.15), value: model.isDragging)
    }

    private var usage: LocalizedStringKey {
        if model.isDragging { return "ここにドロップすると ✓ が付きます（↩ でまとめて並べる）" }
        if !model.marked.isEmpty { return "↩ でステージに並べる　ドラッグ・⌘＋クリック・スペースで追加" }
        return "ドラッグ・⌘＋クリック・スペースで ✓ を付けて、↩ でまとめてステージに並べる"
    }
}

/// ✓ を付けたウインドウのアイコンの並び（付けた順＝↩ で並べる順）。押すと、そのウインドウの ✓ を外す。
/// 帯の高さに収めるため、多いときは初めの何個かだけを出し、残りは数で示す
private struct DesktopPickerMarkedIcons: View {
    let model: DesktopPickerModel
    /// アイコンを出す数の上限（残りは「+3」のように数で出す）
    private static let maximumIcons = 8
    private static let iconSize: CGFloat = 22

    var body: some View {
        let items = model.markedItems
        HStack(spacing: 4) {
            ForEach(items.prefix(Self.maximumIcons), id: \.id) { item in
                Button {
                    model.unmark(item)
                } label: {
                    WindowAppIcon(image: item.icon, size: Self.iconSize, badges: [], showsFallback: true)
                }
                .buttonStyle(.plain)
                .help(String(localized: "\(item.displayTitle)（クリックで ✓ を外す）"))
                .transition(.scale.combined(with: .opacity))
            }
            if items.count > Self.maximumIcons {
                Text(verbatim: "+\(items.count - Self.maximumIcons)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: WindowSwitcherLayout.dropBarHeight - 4)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: StripStyle.cornerRadius, style: .continuous))
        .fixedSize()
        .animation(.easeOut(duration: 0.15), value: items.map(\.id))
    }
}

/// 下の帯の「ステージ」の落とす先（枠を覚え、ドラッグの間は光らせる）。
/// ポインタの下の先は、この中で読む（変わったときに、帯全体ではなく、この先だけを描き直すため）
private struct DesktopPickerDropTarget<Label: View>: View {
    let model: DesktopPickerModel
    @ViewBuilder let label: Label

    var body: some View {
        let target = WindowSwitcherDropTarget.stage
        let isLit = model.drag?.target == target
        let accepts = model.drag?.accepts(target) == true
        label
            .frame(height: WindowSwitcherLayout.dropBarHeight - 4)
            .dropHighlight(cornerRadius: StripStyle.cornerRadius, isLit: isLit, accepts: accepts)
            .fixedSize(horizontal: true, vertical: false)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(DesktopPickerDrop.space)) } action: { model.stageDropFrame = $0 }
            .onDisappear { model.stageDropFrame = nil }
    }
}

private extension View {
    /// 落とす先の塗りと枠（ステージとグループの項目で同じ見た目）。
    /// ポインタの下・光らせているときは濃く、ドラッグの間は落とせることを点線で、選んでいるときはウインドウの項目と同じ青い枠で示す
    func dropHighlight(cornerRadius: CGFloat, isLit: Bool, accepts: Bool, selected: Bool = false, hovering: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let fill = isLit ? StripStyle.dropTargetFill : selected ? StripStyle.selectedFill : hovering ? StripStyle.rowHoverFill
            : accepts ? Color.accentColor.opacity(0.06) : StripStyle.rowFill
        let stroke = isLit || selected ? Color.accentColor.opacity(0.9) : accepts ? Color.accentColor.opacity(0.6) : .clear
        let dashed = accepts && !isLit && !selected
        return background(fill, in: shape)
            .overlay(
                shape.strokeBorder(stroke, style: StrokeStyle(lineWidth: isLit || selected ? 2 : 1, dash: dashed ? [4, 3] : []))
                    .allowsHitTesting(false)
            )
    }
}

/// ドラッグしている間、ポインタについて動く見本（運んでいるウインドウのアイコンを重ね、2 つ以上なら数を添える）。
/// 位置は動かすたびに変わるので、ここでは位置だけを読み、アイコンの山は別の部品にする（動かしても組み立て直さない）
private struct DesktopPickerDragPreview: View {
    let model: DesktopPickerModel

    var body: some View {
        if let drag = model.drag {
            DesktopPickerDragStack(items: drag.items)
                .opacity(drag.isBlockedDesktopDrop ? 0.5 : 1)
                .offset(x: drag.location.x + 6, y: drag.location.y + 6)
                .allowsHitTesting(false)
        } else if let groupDrag = model.groupDrag {
            HStack(spacing: 6) {
                Label(groupDrag.groupName, systemImage: "folder")
                    .font(.callout.weight(.semibold))
                if groupDrag.items.count > 1 {
                    Text("\(groupDrag.items.count)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .background(Capsule().fill(Color.accentColor))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.8), lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
            .opacity(groupDrag.isBlockedDesktopDrop ? 0.5 : 1)
            .offset(x: groupDrag.location.x + 6, y: groupDrag.location.y + 6)
            .allowsHitTesting(false)
        }
    }
}

/// 運んでいるウインドウのアイコンの山
private struct DesktopPickerDragStack: View {
    let items: [WindowItem]

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                ForEach(Array(items.prefix(3).enumerated().reversed()), id: \.offset) { index, item in
                    WindowAppIcon(image: item.icon, size: 40, badges: [], isDimmed: false, showsAllDesktops: false, showsFallback: true)
                        .offset(x: CGFloat(index) * 6, y: CGFloat(index) * 6)
                }
            }
            .padding(6)
            if items.count > 1 {
                Text("\(items.count)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .background(Capsule().fill(Color.accentColor))
            }
        }
        .shadow(radius: 4)
    }
}

/// 欄のいちばん下の、アプリの一覧 1 つ分の札（中身のアプリのアイコンだけ。名前と中身は、ポインタを乗せると出る）
private struct DesktopPickerAppSetChip: View {
    let set: AppSet
    let size: WindowSwitcherSettings.DisplaySize
    let running: Set<String>
    let action: () -> Void
    @State private var hovering = false
    /// 札に並べるアイコンの数（多いときは「+n」を添える）
    private static let limit = 5

    var body: some View {
        AppSetIcons(
            apps: set.apps,
            running: running,
            size: WindowSwitcherLayout.appSetIconSize(for: size),
            limit: Self.limit,
            showsNames: false,
            overflowFont: .caption.monospacedDigit()
        )
        .padding(.horizontal, 10)
        .frame(height: WindowSwitcherLayout.appSetRowHeight(for: size))
        .background(Capsule().fill(Color.primary.opacity(hovering ? 0.16 : 0.07)))
        .overlay(Capsule().strokeBorder(Color.accentColor.opacity(hovering ? 0.8 : 0), lineWidth: 1.5))
        .contentShape(Capsule())
        .onHover { hovering = $0 }
        .onTapGesture(perform: action)
        .help("「\(set.name)」を、このデスクトップに揃える: \(set.appNames)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: set.name))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, action)
    }
}
