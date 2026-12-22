import AppKit
import PinstageCore
import SwiftUI

struct WindowSection: View {
    /// 一覧の両端（縦なら上下、横長の帯なら左右）の余白。いちばん上・下へドラッグしたときの線を、行に重ねずに、ここに引く
    private static let dropMargin: CGFloat = 4

    let stage: StageController
    let thumbnails: ThumbnailStore
    let strip: StripController
    /// 並べ替えの状態はウインドウバーが持つ（別のディスプレイのウインドウバーから持ってきたときも、同じ線を出すため）
    private var reorder: ReorderState { strip.windowReorder }
    /// アプリグループごとの並べ替え状態
    private var groupReorder: GroupReorderState { strip.appGroupReorder }
    /// 左右のアイコンの並びで、列数を決めるための幅。
    @State private var columnWidth: CGFloat = 0
    /// 「視差効果を減らす」がオンなら、動きを付けない
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// ウインドウが増えた・減った・並びが変わったときの動き（ほかの行がすべるように詰まる）
    private var listAnimation: Animation? {
        reduceMotion ? nil : .snappy(duration: 0.25)
    }

    var body: some View {
        if strip.isHorizontal {
            bar
        } else {
            column
        }
    }

    /// 行が現れる・消えるときの動き（縦に並べるときは上から、横に並べるときは左から広がる）
    private static func rowTransition(horizontal: Bool) -> AnyTransition {
        let anchor: UnitPoint = horizontal ? .leading : .top
        return .asymmetric(
            insertion: .scale(scale: 0.85, anchor: anchor).combined(with: .opacity),
            removal: .scale(scale: 0.85, anchor: anchor).combined(with: .opacity)
        )
    }

    private var emptyMessage: some View {
        Text("ウインドウがありません")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    /// 上下に出したとき: ウインドウを横に並べる（多いときは横にスクロール）
    @ViewBuilder
    private var bar: some View {
        let content = WindowStripSections(strip.windowSections)
        let rows = content.rows
        let kind = strip.rowKind
        let spacing = StripRowSizing.spacing(kind: kind)
        let height = StripRowSizing.barRowHeight(kind: kind)
        let trayTargets = trayTargets(in: content)
        HStack(spacing: 6) {
            GeometryReader { geometry in
                // 見えている幅をこのレイアウトで使う。前回測った幅で置くと、描画とドロップの枠がずれる。
                let itemWidth = StripRowSizing.barItemWidth(
                    kind: kind, available: geometry.size.width - Self.dropMargin * 2, count: rows.count
                )
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(content.sections) { section in
                            boundary(before: section, horizontal: true)
                            if case .group(let id) = section.id,
                               let group = stage.stripAppOrder.groups.first(where: { $0.id == id }) {
                                horizontalGroupCard(
                                    group, section: section, content: content, rowHeight: max(22, height - 6), itemWidth: itemWidth, spacing: spacing
                                )
                            } else {
                                HStack(spacing: 0) {
                                    rowViews(content, in: section.range, rowHeight: height, width: itemWidth,
                                             arrangement: .horizontal, spacing: spacing)
                                }
                            }
                        }
                        endBoundary(content, horizontal: true)
                        if rows.isEmpty, stage.isTrusted {
                            emptyMessage.padding(.horizontal, 6)
                        }
                    }
                    .modifier(reorderList(content, layout: .columns))
                    .animation(listAnimation, value: rows.map(\.id))
                }
                .scrollIndicators(.never)
                .selectsActiveWindowOnEmptyClick(stage: stage, screen: strip.screen)
                .contentMargins(.horizontal, Self.dropMargin, for: .scrollContent)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WindowSetDropTargets.space)) } action: {
                    strip.appGroupTargets.viewport = $0
                }
            }
            .frame(height: height)
            .frame(maxWidth: .infinity, alignment: .leading)
            if reorder.draggedIndex != nil, !trayTargets.isEmpty {
                dropTray(trayTargets, horizontal: true)
            }
        }
    }

    /// 左右に出したとき: ウインドウを縦に並べる
    @ViewBuilder
    private var column: some View {
        // このウインドウバーが置かれたデスクトップの一覧で並べる（ほかのデスクトップに切り替えている間も、この一覧のまま。数で区切らず、多いときはスクロール）
        let content = WindowStripSections(strip.windowSections)
        let rows = content.rows
        let isIconOnly = strip.isCompact
        let trayTargets = trayTargets(in: content)
        VStack(alignment: .leading, spacing: 6) {
            if !isIconOnly {
                SectionHeader(title: "ウインドウ", count: rows.count)
                    .contentShape(Rectangle())
                    .desktopListContextMenu(stage: stage)
            }
            // どの形式も、大きさで決まった高さ（ウインドウが少なくても縦いっぱいには広げない。多ければスクロール）
            let kind = strip.rowKind
            let spacing = StripRowSizing.spacing(kind: kind)
            let rowHeight = StripRowSizing.rowHeight(kind: kind)
            let tiles = kind.showsIconOnly
            // アイコンだけのときの格子（ストリップの幅に入るだけ並べる。狭めると 1 列になる）。
            // 同じアプリのアイコンを枠でつなぐのに折り返しの位置が要るので、列の数は自分で決める（決まりは PinstageCore の StripRowSizing.gridLayout）
            let grid = StripRowSizing.gridLayout(width: columnWidth, tileWidth: kind.size.tileWidth, spacing: spacing, sideMargin: Self.dropMargin)
            let arrangement: RowJoin.Arrangement = tiles ? .grid(columns: grid.columns) : .vertical
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(content.sections) { section in
                        boundary(before: section, horizontal: false)
                        if case .group(let id) = section.id,
                           let group = stage.stripAppOrder.groups.first(where: { $0.id == id }) {
                            verticalGroupCard(
                                group, section: section, content: content, tiles: tiles, gridColumns: grid.columns,
                                rowHeight: rowHeight, arrangement: arrangement, spacing: spacing
                            )
                        } else {
                            sectionRows(content, in: section.range, tiles: tiles, gridColumns: grid.columns,
                                        rowHeight: rowHeight, arrangement: arrangement, spacing: spacing)
                        }
                    }
                    endBoundary(content, horizontal: false)
                    if rows.isEmpty, stage.isTrusted, !isIconOnly {
                        emptyMessage
                    }
                }
                .modifier(reorderList(content, layout: ReorderLayout(arrangement)))
                .animation(listAnimation, value: rows.map(\.id))
            }
            .scrollIndicators(.never)
            // 一覧の余白（行の外）のクリックで、複数の選択を解く（スクロールの中は、ウインドウバーの地まで届かないため、ここでも拾う）
            .selectsActiveWindowOnEmptyClick(stage: stage, screen: strip.screen)
            // いちばん上・下へドラッグしたときの線を引く余白（アイコンが複数の列のときは、左右の端の線のために、左右も空ける）
            .contentMargins(.vertical, Self.dropMargin, for: .scrollContent)
            .contentMargins(.horizontal, tiles ? grid.sideMargin : 0, for: .scrollContent)
            // アイコンの格子の列の数を決めるのに使う
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { columnWidth = $0 }
            // スクロールで隠れたグループ見出しには落とさないよう、見えている範囲を覚える
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WindowSetDropTargets.space)) } action: {
                strip.appGroupTargets.viewport = $0
            }
            if reorder.draggedIndex != nil, !trayTargets.isEmpty {
                dropTray(trayTargets, horizontal: false)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func sectionRows(
        _ content: WindowStripSections, in range: Range<Int>, tiles: Bool, gridColumns: Int,
        rowHeight: CGFloat, arrangement: RowJoin.Arrangement, spacing: CGFloat
    ) -> some View {
        if tiles {
            TileGrid(columns: gridColumns, spacing: spacing) {
                rowViews(content, in: range, rowHeight: rowHeight, arrangement: arrangement, spacing: spacing)
            }
        } else {
            VStack(spacing: 0) {
                rowViews(content, in: range, rowHeight: rowHeight, arrangement: arrangement, spacing: spacing)
            }
        }
    }

    /// ドラッグ中だけ下の帯に出す行き先。一覧に見えていないものだけにする
    /// （グループか単独で固定したアプリが見えていれば、その前後の、枠の外に落とせば単独で固定できる）
    private func trayTargets(in content: WindowStripSections) -> [StripAppOrder.Section] {
        let visible = Set(content.sections.map(\.id))
        var targets = stage.stripAppOrder.groups.filter { !visible.contains(.group($0.id)) }.map { StripAppOrder.Section.group($0.id) }
        if !visible.contains(where: \.isFixed) { targets.append(.solo) }
        if !visible.contains(.unregistered) { targets.append(.unregistered) }
        return targets
    }

    /// まとまりのすぐ前の境目。先頭のグループの前は、見た目を変えずに落とす場所だけを置く
    @ViewBuilder
    private func boundary(before section: WindowStripSections.Span, horizontal: Bool) -> some View {
        let id = StripBoundaryID.before(section.id)
        let index = section.range.lowerBound
        switch WindowStripSections.boundaryKind(before: section) {
        case .divider: sectionDivider(id, index: index, horizontal: horizontal)
        // 隙間と先頭は、同じビューのまま幅だけを変える（別のビューにすると、上にアプリを足して先頭でなくなったときに作り直される）
        case .some(let kind):
            boundarySpacer(id, index: index, length: kind == .gap ? 7 : 0, lineOffset: kind == .gap ? 0 : -1.5, horizontal: horizontal)
        case nil: EmptyView()
        }
    }

    /// 末尾がグループのときの、その後ろの境目
    @ViewBuilder
    private func endBoundary(_ content: WindowStripSections, horizontal: Bool) -> some View {
        if content.endsWithGroup {
            boundarySpacer(.end, index: content.rows.count, length: 0, lineOffset: 1.5, horizontal: horizontal)
        }
    }

    /// 固定したまとまり同士の隙間。ここへ落とすと、その位置に単独で固定する。
    private func boundarySpacer(
        _ id: StripBoundaryID, index: Int, length: CGFloat, lineOffset: CGFloat = 0, horizontal: Bool
    ) -> some View {
        boundarySlot(id, index: index, horizontal: horizontal, lineAlignment: .center, lineOffset: lineOffset, hitTestable: false) {
            Color.clear.frame(width: horizontal ? length : nil, height: horizontal ? nil : length)
        }
    }

    /// 縦バーのアプリグループカード。ひとまとまりの枠で囲み、見出しのドラッグでグループごと移動できる。
    private func verticalGroupCard(
        _ group: StripAppOrder.Group, section: WindowStripSections.Span, content: WindowStripSections,
        tiles: Bool, gridColumns: Int, rowHeight: CGFloat, arrangement: RowJoin.Arrangement, spacing: CGFloat
    ) -> some View {
        let compact = strip.isCompact
        let groupWindows = Array(content.rows[section.range])
        return groupCard(group, section: section, visibleItems: content.fixedItems.map(\.id), horizontal: false, radius: compact ? 9 : 10, shadowRadius: 8, shadowY: 4) { isHovered in
            VStack(alignment: .leading, spacing: compact ? 3 : 4) {
                groupDragHandle(group, groupWindows: groupWindows, visibleItems: content.fixedItems.map(\.id), horizontal: false, compact: compact, isHovered: isHovered)
                sectionRows(content, in: section.range, tiles: tiles, gridColumns: gridColumns,
                            rowHeight: rowHeight, arrangement: arrangement, spacing: spacing)
            }
            .padding(compact ? 3 : 5)
        }
    }

    /// 横バーのアプリグループカード。左端の見出しをドラッグしてグループごと左右へ移動できる。
    private func horizontalGroupCard(
        _ group: StripAppOrder.Group, section: WindowStripSections.Span, content: WindowStripSections,
        rowHeight: CGFloat, itemWidth: CGFloat, spacing: CGFloat
    ) -> some View {
        let groupWindows = Array(content.rows[section.range])
        return groupCard(group, section: section, visibleItems: content.fixedItems.map(\.id), horizontal: true, radius: 9, shadowRadius: 6, shadowY: 2) { isHovered in
            HStack(spacing: 4) {
                groupDragHandle(group, groupWindows: groupWindows, visibleItems: content.fixedItems.map(\.id), horizontal: true, compact: false, isHovered: isHovered)
                HStack(spacing: 0) {
                    rowViews(content, in: section.range, rowHeight: rowHeight, width: itemWidth,
                             arrangement: .horizontal, spacing: spacing)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
        }
    }

    /// アプリグループカードの共通装飾・ドラッグオフセット・ドロップ枠計測。
    private func groupCard<Content: View>(
        _ group: StripAppOrder.Group, section: WindowStripSections.Span, visibleItems: [StripAppOrder.ItemID], horizontal: Bool,
        radius: CGFloat, shadowRadius: CGFloat, shadowY: CGFloat,
        @ViewBuilder content: (Bool) -> Content
    ) -> some View {
        let isHovered = strip.appGroupTargets.hovered == .group(group.id)
        let isDraggingThisGroup = groupReorder.draggedGroupID == group.id
        return content(isHovered)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(isHovered ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        isHovered ? Color.accentColor.opacity(0.85)
                            : (isDraggingThisGroup ? Color.accentColor.opacity(0.75) : Color.primary.opacity(0.15)),
                        lineWidth: isHovered || isDraggingThisGroup ? 1.5 : 1
                    )
            )
            // 行のドラッグで、枠の中（このグループに入る位置）に線が出ている間は、枠も光らせて、枠の外（単独で固定）と見分けられるようにする
            .overlay { GroupInsertionHighlight(reorder: reorder, range: section.range, radius: radius) }
            .shadow(color: isDraggingThisGroup ? .black.opacity(0.28) : .clear, radius: shadowRadius, y: shadowY)
            .opacity(isDraggingThisGroup ? 0.88 : 1)
            .offset(isDraggingThisGroup ? groupReorder.dragOffset : .zero)
            .overlay { groupReorderDropOverlay(for: group.id, visibleItems: visibleItems, horizontal: horizontal) }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(ReorderState.windowSpace)) } action: {
                groupReorder.frames[group.id] = $0
            }
            .onDisappear { groupReorder.frames[group.id] = nil }
            .zIndex(isDraggingThisGroup ? 2 : 0)
    }

    /// グループ見出し兼ドラッグハンドル。ドラッグでグループごとの並べ替え・別ディスプレイのウインドウバーへの移動・ステージやウインドウセットへの追加ができ、アプリを重ねるとそのグループに追加。
    private func groupDragHandle(
        _ group: StripAppOrder.Group, groupWindows: [WindowItem], visibleItems: [StripAppOrder.ItemID],
        horizontal: Bool, compact: Bool, isHovered: Bool
    ) -> some View {
        let dragInfo = groupWindowDragInfo(for: group, windows: groupWindows)
        return Group {
            if compact {
                HStack(spacing: 2) {
                    Image(systemName: "folder")
                        .font(.system(size: 9))
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 1)
                .help(group.name)
            } else if horizontal {
                HStack(spacing: 3) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    Image(systemName: "folder")
                        .font(.caption2)
                    Text(group.name)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: 72, alignment: .leading)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .help(group.name)
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "folder")
                        .font(.caption2)
                    Text(group.name)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)
                    Spacer(minLength: 4)
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 3)
                .padding(.vertical, 2)
            }
        }
        .foregroundStyle(isHovered ? Color.accentColor : Color.secondary)
        .contentShape(Rectangle())
        .modifier(TapOrDrag(
            space: ReorderState.windowSpace,
            onTap: {},
            onBegan: { _ in strip.isDragging = true },
            onChanged: { value in
                let pointer = NSEvent.mouseLocation
                strip.windowDragFeedback?.update(from: strip, pointer: pointer, drag: dragInfo)
                let windowSet = hoveredWindowSet(at: pointer)
                strip.windowSetTargets.hovered = windowSet
                let allowsDrop = windowSet == nil && isGroupPointerInStrip(pointer, horizontal: horizontal)
                groupReorder.update(
                    dragging: group.id, offset: value.translation,
                    dropIndex: allowsDrop ? strip.groupDropIndex(at: value.location, dragging: group.id) : nil
                )
            },
            onEnded: { _ in
                let pointer = NSEvent.mouseLocation
                let windowSet = hoveredWindowSet(at: pointer)
                let destination = strip.windowDragFeedback?.destination(from: strip)
                let drop = groupReorder.finish()
                strip.isDragging = false
                strip.windowSetTargets.hovered = nil
                strip.windowDragFeedback?.finish(from: strip)
                let items = currentGroupWindows(for: group.id, fallback: groupWindows)
                if let windowSet {
                    _ = stage.addWindows(items, toWindowSet: windowSet)
                } else if let destination {
                    withAnimation(.snappy(duration: 0.2)) {
                        dragInfo.onDropOnOtherStrip(destination.strip, destination.position, destination.groupDropIndex)
                    }
                } else if !isGroupPointerInStrip(pointer, horizontal: horizontal) {
                    stage.add(items, on: StageController.screenUnderPointer ?? strip.screen)
                } else if let drop {
                    withAnimation(.snappy(duration: 0.2)) {
                        stage.stripAppOrder.moveItem(.group(group.id), toDropIndex: drop, visible: visibleItems)
                    }
                }
            },
            onCancelled: {
                _ = groupReorder.finish()
                strip.isDragging = false
                strip.windowSetTargets.hovered = nil
                strip.windowDragFeedback?.finish(from: strip)
            }
        ))
        .contextMenu {
            AppGroupContextMenu(
                stage: stage, groupID: group.id, groupName: group.name,
                visibleItems: visibleItems, animated: true
            )
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WindowSetDropTargets.space)) } action: {
            strip.appGroupTargets.frames[group.id] = $0
        }
        .onDisappear { strip.appGroupTargets.frames[group.id] = nil }
    }

    private func groupWindowDragInfo(for group: StripAppOrder.Group, windows: [WindowItem]) -> WindowDragInfo {
        WindowDragInfo(
            preview: { _ in StripWindowDragPreview(title: group.name, icon: nil, count: windows.count, symbolName: "folder") },
            canDropOnOtherStrip: { _, _ in false },
            draggedGroupID: group.id,
            onDropOnOtherStrip: { target, _, groupDropIndex in
                let items = currentGroupWindows(for: group.id, fallback: windows)
                if let groupDropIndex {
                    stage.stripAppOrder.moveItem(.group(group.id), toDropIndex: groupDropIndex, visible: target.fixedItems.map(\.id))
                }
                guard !items.isEmpty else { return }
                stage.move(items, to: target.screen, dropIndex: nil, visible: [])
            }
        )
    }

    private func currentGroupWindows(for groupID: UUID, fallback: [WindowItem]) -> [WindowItem] {
        strip.windowSections.first(where: { $0.id == .group(groupID) })?.windows ?? fallback
    }

    private func isGroupPointerInStrip(_ pointer: CGPoint, horizontal: Bool) -> Bool {
        StripDragGeometry.isInReorderArea(
            pointer: pointer, strip: strip.frame, display: strip.screen.frame,
            horizontal: horizontal, tolerance: ReorderDrag.outsideTolerance
        )
    }

    private func hoveredWindowSet(at pointer: CGPoint) -> UUID? {
        guard strip.frame.contains(pointer), let point = strip.pointerInContent(at: pointer) else { return nil }
        return strip.windowSetTargets.windowSet(at: point)
    }

    /// グループごとのドラッグ並べ替え中に、移動先を示す挿入線。
    @ViewBuilder
    private func groupReorderDropOverlay(for groupID: UUID, visibleItems: [StripAppOrder.ItemID], horizontal: Bool) -> some View {
        if let drop = groupReorder.dropIndex, let idx = visibleItems.firstIndex(of: .group(groupID)) {
            let showLeading = drop == idx
            let showTrailing = idx == visibleItems.count - 1 && drop == visibleItems.count
            if showLeading || showTrailing {
                if horizontal {
                    Capsule().fill(Color.accentColor)
                        .frame(width: 3)
                        .padding(.vertical, 2)
                        .offset(x: showLeading ? -5 : 5)
                        .frame(maxWidth: .infinity, alignment: showLeading ? .leading : .trailing)
                        .allowsHitTesting(false)
                } else {
                    Capsule().fill(Color.accentColor)
                        .frame(height: 3)
                        .offset(y: showLeading ? -5 : 5)
                        .frame(maxHeight: .infinity, alignment: showLeading ? .top : .bottom)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    /// ドラッグ中だけ出す、一覧に見えていない行き先（空グループ・単独で固定・固定なし）へのドロップ先。
    @ViewBuilder
    private func dropTray(_ targets: [StripAppOrder.Section], horizontal: Bool) -> some View {
        if horizontal {
            HStack(spacing: 4) {
                ForEach(targets, id: \.self) { target in
                    dropTrayChip(target, compact: false)
                }
            }
            .padding(.horizontal, 4)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                // 狭い帯でも、落とす場所だと分かるように、短い見出しを付ける
                Text(strip.isCompact ? "ここへ" : "ここに落として入れる")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 2)
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(targets, id: \.self) { target in
                        dropTrayChip(target, compact: strip.isCompact)
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    private func dropTrayChip(_ target: StripAppOrder.Section, compact: Bool) -> some View {
        let isHovered = strip.appGroupTargets.hovered == target
        let label = stage.stripAppOrder.label(for: target)
        // 狭い帯では、名前が長く見えるように、絵を省いて文字を縮める。
        // 決まった名前（単独で固定・固定なし）は、途中で切れないところまで縮める。グループの名前は少しだけ縮め、入らなければ末尾を省く
        let minimumScale: CGFloat = compact ? (label.isGroup ? 0.8 : 0.6) : 1
        return HStack(spacing: 4) {
            if !compact {
                Image(systemName: label.symbol)
                    .font(.caption2)
            }
            Text(label.name)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
                .truncationMode(.tail)
                .minimumScaleFactor(minimumScale)
        }
        .foregroundStyle(isHovered ? Color.accentColor : Color.secondary)
        .padding(.horizontal, compact ? 4 : 6)
        .padding(.vertical, 4)
        .frame(maxWidth: compact ? .infinity : nil, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHovered ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    isHovered ? Color.accentColor.opacity(0.9) : Color.secondary.opacity(0.35),
                    style: StrokeStyle(lineWidth: 1, dash: isHovered ? [] : [3, 2])
                )
        )
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WindowSetDropTargets.space)) } action: {
            strip.appGroupTargets.trayFrames[target] = $0
        }
        .onDisappear { strip.appGroupTargets.trayFrames[target] = nil }
    }

    /// 行を並べたビューを、並べ替えられる一覧にする（一覧の座標・落とす位置の線）
    private func reorderList(_ content: WindowStripSections, layout: ReorderLayout) -> ReorderList {
        ReorderList(reorder: reorder, space: ReorderState.windowSpace, keys: content.rows.map(\.appKey),
                           layout: layout, margin: Self.dropMargin, boundarySpecs: content.boundarySpecs,
                           onScroll: { strip.windowDragFeedback?.refreshDropTarget(over: strip) })
    }

    private func sectionDivider(_ id: StripBoundaryID, index: Int, horizontal: Bool) -> some View {
        let isDragging = reorder.draggedIndex != nil
        let lineColor = DashedDividerLine.color(highlighted: isDragging)
        // 点線の手前に線を引く（そこまでが、単独で固定する範囲）
        return boundarySlot(id, index: index, horizontal: horizontal, lineAlignment: horizontal ? .leading : .top, hitTestable: !isDragging) {
            Group {
                if horizontal {
                    DashedDividerLine(horizontal: false)
                        .stroke(lineColor, style: DashedDividerLine.strokeStyle)
                        .frame(width: 2)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 5)
                } else if strip.isCompact {
                    DashedDividerLine(horizontal: true)
                        .stroke(lineColor, style: DashedDividerLine.strokeStyle)
                        .frame(height: 2)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 5)
                } else {
                    HStack(spacing: 5) {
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
                    .frame(minHeight: 13)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 3)
                }
            }
            .contentShape(Rectangle())
            .help("固定なしのアプリ（並び順を決めていないアプリ）")
        }
    }

    /// まとまりの境目に共通の、枠の外（単独で固定）に落とすときの挿入線と、座標の計測を付ける。
    private func boundarySlot<Content: View>(
        _ id: StripBoundaryID, index: Int, horizontal: Bool, lineAlignment: Alignment, lineOffset: CGFloat = 0, hitTestable: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            // 境目の線は区切りのビューに直接重ね、スクロールや横のタブ幅が変わっても一緒に動かす。
            .overlay(alignment: lineAlignment) {
                if reorder.target == StripDropTarget(index: index, boundarySide: .between) {
                    Capsule().fill(Color.accentColor)
                        .frame(width: horizontal ? 3 : nil, height: horizontal ? nil : 3)
                        .padding(horizontal ? .vertical : .horizontal, horizontal ? 4 : 0)
                        .offset(x: horizontal ? lineOffset : 0, y: horizontal ? 0 : lineOffset)
                        .allowsHitTesting(false)
                }
            }
            .allowsHitTesting(hitTestable)
            // 消えるときに枠を消さない（同じ境目が作り直されると、新しいほうが測った枠を、古いほうが後から消してしまう）。
            // いまある境目は boundarySpecs が決めるので、なくなった境目の枠が残っていても使われない
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(ReorderState.windowSpace)) } action: {
                reorder.boundaryFrames[id] = $0
                reorder.refreshLocalTarget?()
                strip.windowDragFeedback?.refreshDropTarget(over: strip)
            }
    }

    /// ウインドウの行（アイコンの並びでも、一覧でも同じ行。rowHeight が 0 なら、中身の高さのまま）
    /// - Parameters:
    ///   - width: 横長の帯に並べるときの、1 つ分の幅（縦に並べるときは nil で、幅いっぱい）
    ///   - arrangement: 並べ方（となり合った同じアプリのウインドウを、1 つの枠につなぐ向きが決まる）
    ///   - spacing: 行の間（一覧・帯では、つながない行の間はこの幅、つなぐ行の間は RowJoin.spacing。格子では、タイルの間）
    private func rowViews(_ content: WindowStripSections, in range: Range<Int>, rowHeight: CGFloat, width: CGFloat? = nil, arrangement: RowJoin.Arrangement, spacing: CGFloat) -> some View {
        let rows = content.rows
        let apps = rows.map(\.appKey)
        // 格子は、行の間を格子が空ける（行ごとには空けない）
        let isGrid = if case .grid = arrangement { true } else { false }
        return ForEach(Array(rows.enumerated())[range], id: \.element.id) { index, item in
            let join = RowJoin(index: index, apps: apps, arrangement: arrangement, gap: spacing, gridStart: range.lowerBound)
            WindowRow(
                item: item, index: index, count: rows.count, rowHeight: rowHeight, fixedWidth: width, join: join,
                reorderLayout: ReorderLayout(arrangement), reorder: reorder, stage: stage, thumbnails: thumbnails, strip: strip
            )
            .overlay {
                if let edges = content.edges(at: index, in: range) {
                    RowEdgeLine(edges: edges, index: index, reorder: reorder, groupReorder: groupReorder,
                                drawsVerticalLine: ReorderLayout(arrangement) != .rows)
                }
            }
            // 行の前の間（最初の行は空けない。同じアプリの前の行との間は、まとまりの枠の中で空ける）
            .padding(join.axis == .horizontal ? .leading : .top, index == range.lowerBound || isGrid || join.previous ? 0 : spacing)
            // 開いたウインドウは、その位置で広がって現れ、閉じたウインドウは縮んで消える
            .transition(Self.rowTransition(horizontal: arrangement == .horizontal))
            // ドラッグで動いている行は、ほかの行より手前に描く（いちばん外側に付ける。内側に付けると効かない）
            .zIndex(reorder.isMoving(index) ? 1 : 0)
        }
    }
}

/// 行のドラッグで、グループの枠の中に線が出ている間、その枠を光らせる（線の位置が変わるたびに、枠の中身まで描き直さないよう、分けておく）
private struct GroupInsertionHighlight: View {
    let reorder: ReorderState
    let range: Range<Int>
    let radius: CGFloat

    private var isTargeted: Bool {
        guard let target = reorder.target else { return false }
        return switch target.boundarySide {
        case .previous: target.index == range.upperBound
        case .following: target.index == range.lowerBound
        case .between: false
        case nil: range.lowerBound < target.index && target.index < range.upperBound
        }
    }

    var body: some View {
        if isTargeted {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1.5)
                .allowsHitTesting(false)
        }
    }
}

/// まとまりの端の行に重ねる挿入線（まとまりの先頭・末尾に入るとき。グループごとのドラッグで、単独で固定したアプリの前後に入るとき）
private struct RowEdgeLine: View {
    /// その行が、どの端か
    struct Edges {
        /// まとまりの最初・最後の行か
        var isFirst = false
        var isLast = false
        /// 単独で固定したアプリの最初の行なら、固定した並びでの番号
        var itemIndex: Int?
        /// 固定した並びの最後が単独で固定したアプリで、その最後の行なら、固定した並びの数
        var endIndex: Int?
    }

    let edges: Edges
    let index: Int
    let reorder: ReorderState
    let groupReorder: GroupReorderState
    let drawsVerticalLine: Bool

    /// 行の外側に引く線の、行の端からの距離
    private static let offset: CGFloat = 4

    var body: some View {
        let target = reorder.target
        let drop = groupReorder.dropIndex
        if edges.isFirst && target == StripDropTarget(index: index, boundarySide: .following) || drop != nil && drop == edges.itemIndex {
            line(leading: true)
        }
        if edges.isLast && target == StripDropTarget(index: index + 1, boundarySide: .previous) || drop != nil && drop == edges.endIndex {
            line(leading: false)
        }
    }

    @ViewBuilder
    private func line(leading: Bool) -> some View {
        let offset = leading ? -Self.offset : Self.offset
        if drawsVerticalLine {
            Capsule().fill(Color.accentColor)
                .frame(width: 3)
                .offset(x: offset)
                .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
                .allowsHitTesting(false)
        } else {
            Capsule().fill(Color.accentColor)
                .frame(height: 3)
                .offset(y: offset)
                .frame(maxHeight: .infinity, alignment: leading ? .top : .bottom)
                .allowsHitTesting(false)
        }
    }
}

/// 表示上のまとまりと、ドラッグで使う一覧全体の行番号を対応づける。
private struct WindowStripSections {
    struct Span: Identifiable {
        let id: StripAppOrder.SpanID
        let range: Range<Int>

        var isGroup: Bool { if case .group = id { true } else { false } }
    }

    private(set) var rows: [WindowItem] = []
    private(set) var sections: [Span] = []
    /// 固定した並び（グループと、単独で固定したアプリ）
    let fixedItems: [StripFixedItem]

    init(_ source: [(id: StripAppOrder.SpanID, windows: [WindowItem])]) {
        fixedItems = StripFixedItem.items(in: source)
        for (id, windows) in source {
            let start = rows.count
            rows.append(contentsOf: windows)
            sections.append(Span(id: id, range: start..<rows.count))
        }
    }

    var endsWithGroup: Bool { sections.last?.isGroup == true }

    /// そのまとまりのすぐ前の境目の種類（先頭がグループでなければ、先頭の前は境目にしない）
    static func boundaryKind(before section: Span) -> StripBoundary.Kind? {
        if section.range.lowerBound == 0 { return section.isGroup ? .leading : nil }
        return section.id == .unregistered ? .divider : .gap
    }

    /// 落とす位置の判定に使う境目
    var boundarySpecs: [StripBoundaryID: StripBoundarySpec] {
        var specs: [StripBoundaryID: StripBoundarySpec] = [:]
        for section in sections {
            specs[.before(section.id)] = Self.boundaryKind(before: section).map { StripBoundarySpec(index: section.range.lowerBound, kind: $0) }
        }
        if endsWithGroup { specs[.end] = StripBoundarySpec(index: rows.count, kind: .trailing) }
        return specs
    }

    /// まとまりや、単独で固定したアプリの端の行なら、挿入線を引く端（ほかの行は nil）
    func edges(at index: Int, in range: Range<Int>) -> RowEdgeLine.Edges? {
        var edges = RowEdgeLine.Edges(isFirst: index == range.lowerBound, isLast: index == range.upperBound - 1)
        if let item = fixedItems.firstIndex(where: { $0.rows.contains(index) }), case .app = fixedItems[item].id {
            if fixedItems[item].rows.lowerBound == index { edges.itemIndex = item }
            if item == fixedItems.count - 1, fixedItems[item].rows.upperBound == index + 1 { edges.endIndex = fixedItems.count }
        }
        return edges.isFirst || edges.isLast || edges.itemIndex != nil || edges.endIndex != nil ? edges : nil
    }
}

/// ウインドウ 1 つ分の行
///
/// - クリック: そのウインドウだけを出す
/// - ⌘＋クリック: 足す・外す
/// - ストリップの外（ステージ）へドラッグ: 足す
/// - 別のディスプレイのウインドウバーへドラッグ: そのディスプレイへ移して、それだけを出す
private struct WindowRow: View {
    let item: WindowItem
    let index: Int
    let count: Int
    /// 行のいちばん低い高さ（形式と大きさで決まる。0 なら中身の高さのまま）。横長の帯では、決まった高さ
    let rowHeight: CGFloat
    /// 横長の帯に並べるときの幅（縦に並べるときは nil で、幅いっぱい）
    var fixedWidth: CGFloat?
    /// となり合った同じアプリのウインドウとのつながり（つながる側の角を小さくする）
    var join = RowJoin()
    /// 並べ替えのときの並べ方（落とす位置の決め方と、線の向き）
    let reorderLayout: ReorderLayout
    let reorder: ReorderState
    let stage: StageController
    let thumbnails: ThumbnailStore
    let strip: StripController

    @State private var isHovering = false

    private var isOnStage: Bool { stage.stage(on: strip.screen).selection.contains(item.id) }
    /// 行の描き方（形式と大きさから決まる）
    private var kind: StripRowKind { strip.rowKind }
    private var showsThumbnail: Bool { kind.isThumbnail }
    /// アイコンだけを描くか（アイコンの並び（タイル）のとき）
    private var showsIconOnly: Bool { kind.showsIconOnly }

    /// サムネイルの下の、名前の文字
    private var thumbnailFont: Font {
        kind.size.thumbnailFontSize.map { .system(size: $0) } ?? .caption
    }

    var body: some View {
        content
            .padding(.horizontal, showsIconOnly ? 4 : 8)
            .padding(.vertical, kind.isList || showsIconOnly ? 4 : 6)
            // 横長の帯では、まとまりの枠の分だけ低くする（帯の高さに収める）
            .modifier(RowFrame(width: fixedWidth, height: join.isInCluster && join.axis == .horizontal ? rowHeight - ClusterTray.inset * 2 : rowHeight))
            .background(
                join.shape
                    .fill(isOnStage ? StripStyle.selectedFill : (isHovering ? StripStyle.rowHoverFill : StripStyle.rowFill))
            )
            .overlay(
                join.shape
                    .strokeBorder(isOnStage ? Color.accentColor.opacity(0.9) : .clear, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
            .onHover { isHovering = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovering)
            // 同じアプリのウインドウを、うすい枠（トレイ）で囲む
            .modifier(ClusterTray(join: join))
            .modifier(ReorderDrag(
                index: index,
                count: count,
                space: ReorderState.windowSpace,
                layout: reorderLayout,
                // 同じアプリをまとめているとき、ほかのアプリの間へドラッグしている間は、同じアプリの行も一緒に動かす
                cluster: stage.stripSettings.groupsSameApp ? join.cluster : nil,
                evaluateDrop: evaluateDrop,
                groupDragFollowers: multiSelectionFollowers,
                reorder: reorder,
                strip: strip,
                onTap: handleClick,
                onMove: moveWithinStrip,
                // ウインドウバーの外（ステージ）で離したら、ステージに足す（まとめて動かしているときは、まとまりのウインドウをすべて）
                onDropOutside: { stage.add(draggedItems, on: StageController.screenUnderPointer ?? strip.screen) },
                // ウインドウセットの行の上で離したら、そのウインドウセットに足す（同じく、まとまりのウインドウをすべて）
                onDropOnWindowSet: { windowSet in draggedItems.forEach { stage.addWindow($0, toWindowSet: windowSet) } },
                // アプリグループの見出し・ドロップ帯の上で離したら、選択中のアプリの所属をまとめて変える
                onDropOnAppGroup: { stage.stripAppOrder.assign(targetAppsOnStrip, to: $0) },
                windowDrag: WindowDragInfo(
                    preview: { StripWindowDragPreview(title: item.displayTitle, icon: item.icon, count: $0 ? 1 : draggedItems.count) },
                    canDropOnOtherStrip: canDropOnOtherStrip,
                    // 別のディスプレイのウインドウバーで離したら、そのディスプレイへ移して、持ってきたウインドウだけを出す（足さない）。
                    // 同じアプリをまとめているときも、つかんだウインドウ 1 つだけを移す（残りは元のディスプレイに置いたまま）
                    onDropOnOtherStrip: { target, position, _ in
                        let rows = target.rows
                        let destination = position.map { insertionInOtherStrip(at: $0, rows: rows) }
                        stage.move([item], to: target.screen, dropIndex: destination?.index,
                                   visible: destination?.rows.map(\.id) ?? [])
                    }
                )
            ))
            // スクロールして見えているかを覚える（サムネイルは見えている行だけ撮る）。
            // 見えてきた行のサムネイルがまだなければ、すぐ撮る
            .onScrollVisibilityChange(threshold: 0.05) { visible in
                strip.setRowVisible(item.id, visible)
                if visible, showsThumbnail, thumbnails.images[item.id] == nil { thumbnails.captureNow() }
            }
            .contextMenu {
                let targetApps = targetAppsOnStrip
                if !targetApps.isEmpty {
                    WindowAppGroupContextMenu(stage: stage, apps: targetApps)
                    Divider()
                }
                if isOnStage {
                    Button("ステージから外す") { stage.remove(item, on: strip.screen) }
                    // 複数を ⌘＋クリックで選んだあと、そのまま右クリックで保存できるように
                    Button("ウインドウセットとして保存…") { stage.promptAndSaveStageAsWindowSet(on: strip.screen) }
                    Divider()
                }
                Button("ウインドウを閉じる") { stage.close(item) }
                Button("「\(item.appName)」を終了") { stage.quitApp(of: item) }
            }
            .help(helpText)
    }

    /// 右クリック・ドラッグした行が選択されている場合は、同じバーの選択中のアプリをまとめて対象にする。
    private var targetAppsOnStrip: [String] {
        let selection = stage.stage(on: strip.screen).selection
        let selectedWindows = strip.rows.compactMap { row -> (id: AXUIElement, app: String?)? in
            selection.contains(row.id) ? (row.id, row.bundleID) : nil
        }
        return StripAppOrder.targetApps(for: item.id, app: item.bundleID, in: selectedWindows)
    }

    /// ほかのデスクトップのウインドウなら、そのデスクトップの名前（しまってあるウインドウなど、いまのデスクトップ以外のものが並んだとき）
    private var desktopName: DesktopName? {
        stage.desktopName(of: item, except: strip.spaceID)
    }

    /// すべてのデスクトップに割り当てたウインドウか（どのデスクトップのウインドウバーにも並ぶ）
    private var isOnAllDesktops: Bool {
        stage.isOnAllDesktops(item)
    }

    /// アイコンだけで「すべて」と最小化が重なる場合は、矢印の代わりにアイコンを薄くする。
    private var dimsMinimizedIcon: Bool { showsIconOnly && isOnAllDesktops && item.isMinimized }

    /// ポインタを乗せたときの説明（名前は行に収まらないことがあるので、ここにすべて出す。アプリの名前も添える）
    private var helpText: String {
        var operations = String(localized: "クリックで出す・ダブルクリックで画面いっぱいに広げる（もう一度ダブルクリックで元の大きさ）・⌘＋クリックで足す/外す・ステージへドラッグで足す・別のディスプレイのウインドウバーへドラッグで移す・ウインドウセットの上へドラッグでウインドウセットに入れる")
        if let desktopName { operations = String(localized: "\(desktopName.title)のウインドウです（クリックで、そのデスクトップへ移って出す）") + "\n" + operations }
        if isOnAllDesktops { operations = String(localized: "すべてのデスクトップに割り当てたウインドウです（どのデスクトップのウインドウバーにも並びます）") + "\n" + operations }
        if item.isMinimized { operations = String(localized: "しまってあるウインドウです") + "\n" + operations }
        let name = item.title.isEmpty ? item.appName : String(localized: "\(item.title)（\(item.appName)）")
        return ([name] + stage.badges(for: item).map(\.description) + [operations]).joined(separator: "\n")
    }

    @ViewBuilder
    private var content: some View {
        if showsIconOnly {
            appIcon(size: kind.iconSize, showsAllDesktops: isOnAllDesktops)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottomTrailing) {
                    if !dimsMinimizedIcon { minimizedMark }
                }
        } else if showsThumbnail {
            VStack(alignment: .leading, spacing: 4) {
                thumbnail
                HStack(spacing: 4) {
                    Text(item.displayTitle)
                        .font(thumbnailFont)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                    desktopMark
                    minimizedMark
                }
            }
        } else {
            HStack(spacing: 8) {
                appIcon(size: kind.iconSize)
                // ブラウザの縦のタブと同じく、アイコンと名前を 1 行で（アプリの名前は、ポインタを乗せると出る）
                Text(item.displayTitle)
                    .font(.system(size: kind.size.listFontSize))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                desktopMark
                minimizedMark
            }
        }
    }

    /// ウインドウの中身（まだ撮っていなければ、アプリのアイコン）。左下にアプリのアイコンを添える
    private var thumbnail: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let image = thumbnails.images[item.id] {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .shadow(radius: 1, y: 1)
                } else {
                    appIcon(size: kind.iconSize * 1.4)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: kind.size.thumbnailHeight)
            // サムネイルを撮れたときだけ、左下にアプリのアイコンを添える（撮れていないときは、真ん中のアイコンだけ）
            if thumbnails.images[item.id] != nil {
                appIcon(size: kind.size.thumbnailBadgeSize)
                    .offset(x: -2, y: 2)
            }
        }
    }

    /// アプリのアイコン（公開されたバッジ、または右上に標準の Dock バッジを添える）
    private func appIcon(size: CGFloat, showsAllDesktops: Bool = false) -> some View {
        WindowAppIcon(image: item.icon, size: size, badges: stage.badges(for: item),
                      isDimmed: dimsMinimizedIcon, showsAllDesktops: showsAllDesktops)
    }

    /// デスクトップの印（ほかのデスクトップのウインドウなら、その番号。すべてのデスクトップに割り当てたウインドウなら「すべて」）
    @ViewBuilder
    private var desktopMark: some View {
        if isOnAllDesktops {
            // 横長の帯は行の幅が決まっていて、名前を押しのけてしまうので、絵だけにする（説明はポインタを乗せると出る）
            DesktopBadge.allDesktops(fixedWidth == nil ? String(localized: "すべて") : nil)
        } else if let desktopName {
            DesktopBadge.otherDesktop(desktopName.shortLabel)
        }
    }

    @ViewBuilder
    private var minimizedMark: some View {
        if item.isMinimized {
            Image(systemName: "arrow.down.right.and.arrow.up.left")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .help("しまってあるウインドウ")
        }
    }

    /// ステージ・ウインドウセットへドラッグしたときに、一緒に足すウインドウ（同じアプリをまとめているときは、まとまりのウインドウすべて。ほかは、この行だけ）
    private var draggedItems: [WindowItem] {
        guard stage.stripSettings.groupsSameApp, let cluster = join.cluster else { return [item] }
        let rows = strip.rows
        return cluster.compactMap { rows.indices.contains($0) ? rows[$0] : nil }
    }

    /// グループ移動のドラッグ中に、一緒について動かす行番号
    private var multiSelectionFollowers: Set<Int> {
        let apps = targetAppsOnStrip
        if apps.count > 1 {
            let appSet = Set(apps)
            return Set(strip.rows.enumerated().compactMap { row in
                guard let id = row.element.bundleID, appSet.contains(id) else { return nil }
                return row.offset
            })
        }
        return join.cluster.map(Set.init) ?? []
    }

    private func dropAction(for target: StripDropTarget, rows: [WindowItem]) -> StripAppOrder.DropAction? {
        guard let source = rows.firstIndex(where: { $0.id == item.id }),
              let action = stage.stripAppOrder.dropAction(
                from: source, to: target, visibleApps: rows.map(\.bundleID), movingApps: targetAppsOnStrip
              ) else { return nil }
        // 固定をやめるときも、固定なしの欄の、ほかのアプリのまとまりの中には落とさない
        if action == .unregister, stage.stripSettings.groupsSameApp,
           !ListReorder.canDrop(at: target.index, keys: rows.map(\.appKey), cluster: nil) { return nil }
        if action == .window, stage.stripSettings.groupsSameApp,
           !ListReorder.canDrop(at: target.index, keys: rows.map(\.appKey), cluster: join.cluster) { return nil }
        return action
    }

    private func evaluateDrop(_ target: StripDropTarget) -> (allowed: Bool, followers: Set<Int>) {
        let action = dropAction(for: target, rows: strip.rows)
        return switch action {
        case .app, .unregister: (true, multiSelectionFollowers)
        case .windowInApp: (true, [])
        case .window, nil: (action != nil, stage.stripSettings.groupsSameApp ? (join.cluster.map(Set.init) ?? []) : [])
        }
    }

    private func moveWithinStrip(to target: StripDropTarget) {
        let rows = strip.rows
        let action = dropAction(for: target, rows: rows)
        switch action {
        case .app(let id, let section, let position):
            let apps = targetAppsOnStrip
            stage.stripAppOrder.move(apps.isEmpty ? [id] : apps, to: section, at: position)
        case .window, .windowInApp:
            let withinApp = action == .windowInApp
            let predicate: (WindowItem) -> Bool = withinApp ? { $0.appKey == item.appKey } : { appSection(of: $0) == .unregistered }
            let subset = rows.filter(predicate)
            guard let source = subset.firstIndex(where: { $0.id == item.id }) else { return }
            let drop = rows.prefix(target.index).filter(predicate).count
            stage.moveWindow(from: source, dropIndex: drop, visible: subset.map(\.id))
        case .unregister:
            // 固定をやめたアプリのウインドウを、固定なしの欄の、線の位置に並べる
            let apps = Set(targetAppsOnStrip)
            let isMoving: (WindowItem) -> Bool = { $0.bundleID.map(apps.contains) ?? false }
            let isStaying: (WindowItem) -> Bool = { appSection(of: $0) == .unregistered && !isMoving($0) }
            let staying = rows.filter(isStaying)
            let drop = rows.prefix(target.index).filter(isStaying).count
            stage.stripAppOrder.remove(Array(apps))
            stage.insertWindows(rows.filter(isMoving).map(\.id), on: StageController.displayKey(strip.screen), dropIndex: drop, visible: staying.map(\.id))
        case nil: break
        }
    }

    private func appSection(of window: WindowItem) -> StripAppOrder.Section {
        window.bundleID.map(stage.stripAppOrder.section(of:)) ?? .unregistered
    }

    /// 別のディスプレイでは、ウインドウを移してもアプリの固定順と所属は変えない。
    private func insertionInOtherStrip(at target: StripDropTarget, rows: [WindowItem]) -> (index: Int, rows: [WindowItem]) {
        let section = appSection(of: item)
        let predicate: (WindowItem) -> Bool = section == .unregistered ? { appSection(of: $0) == .unregistered } : { $0.appKey == item.appKey }
        return (rows.prefix(target.index).filter(predicate).count, rows.filter(predicate))
    }

    private func canDropOnOtherStrip(_ target: StripDropTarget, in strip: StripController) -> Bool {
        let rows = strip.rows
        let anchor = target.boundarySide == .previous || target.index == rows.count ? target.index - 1 : target.index
        guard rows.indices.contains(anchor) else { return false }
        let section = appSection(of: item)
        // グループの枠の外に並ぶのは、単独で固定したアプリだけ
        guard target.boundarySide == .between ? section == .solo : section == appSection(of: rows[anchor]) else { return false }
        if section != .unregistered {
            let matches = rows.indices.filter { rows[$0].appKey == item.appKey }
            guard let first = matches.first, let last = matches.last else { return false }
            return (first...(last + 1)).contains(target.index)
        }
        let insertion = insertionInOtherStrip(at: target, rows: rows)
        return !stage.stripSettings.groupsSameApp ||
            ListReorder.canInsert(at: insertion.index, keys: insertion.rows.map(\.appKey), key: item.appKey)
    }

    /// クリック（1 回目でそのウインドウだけを出し、2 回目＝ダブルクリックでステージいっぱいに広げる。もう一度ダブルクリックすると元の大きさ。⌘ なら足す・外す）。
    /// ダブルクリックを続けたときは、2 回ごとに 1 回だけ切り替える（決まりは PinstageCore の RowClick）
    private func handleClick() {
        switch RowClick.action(clickCount: NSApp.currentEvent?.clickCount ?? 1, command: NSEvent.modifierFlags.contains(.command)) {
        case .toggleOnStage: stage.toggle(item, on: strip.screen)
        case .showOnly: stage.showOnly(item, on: strip.screen)
        case .toggleMaximized: stage.toggleMaximized(item, on: strip.screen)
        case .none: break
        }
    }
}

/// 固定したアプリと固定なしのアプリの境目に引く 1 本の点線（ウインドウバーとウインドウスイッチャーで共有）
nonisolated struct DashedDividerLine: Shape {
    static let strokeStyle = StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 3])
    let horizontal: Bool

    static func color(highlighted: Bool) -> Color {
        highlighted ? Color.accentColor.opacity(0.75) : Color.secondary.opacity(0.45)
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if horizontal {
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        } else {
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
        return path
    }
}

extension StripAppOrder {
    /// 行き先の名前と絵（下の帯の落とし先に出す。ウインドウバーとウインドウスイッチャーで共有）
    func label(for section: Section) -> (name: String, symbol: String, isGroup: Bool) {
        switch section {
        case .group(let id): (groups.first { $0.id == id }?.name ?? "", "folder", true)
        case .solo: (String(localized: "単独で固定"), "pin", false)
        case .unregistered: (String(localized: "固定なし"), "pin.slash", false)
        }
    }
}

/// アプリグループ名の入力ダイアログを出し、正規化した名前を返す（空またはキャンセルなら nil）。
private func promptAppGroupName(defaultValue: String, whilePrompting: (() -> Void) -> Void) -> String? {
    var input: String?
    whilePrompting {
        input = TextPrompt.ask(title: "アプリグループ名", defaultValue: defaultValue)
    }
    return input.flatMap(SavedItemNaming.normalized)
}

/// ウインドウ行の右クリックメニューに出す、アプリグループと固定順の操作（ウインドウバーとウインドウスイッチャーで共有）
struct WindowAppGroupContextMenu: View {
    let stage: StageController
    /// 操作対象のアプリ ID（重複なし。複数選択時は選択中の全アプリ）
    let apps: [String]
    /// ダイアログを出す間の包み（スイッチャーではパネルを一時的に下げる）
    var whilePrompting: (() -> Void) -> Void = { $0() }
    var onChanged: () -> Void = {}

    var body: some View {
        if !apps.isEmpty {
            let groups = stage.stripAppOrder.groups
            let hasGroupedApp = apps.contains {
                if case .group = stage.stripAppOrder.section(of: $0) { return true }
                return false
            }
            let unregistered = apps.filter { stage.stripAppOrder.section(of: $0) == .unregistered }
            let registered = apps.filter { stage.stripAppOrder.section(of: $0) != .unregistered }
            Menu(menuTitle) {
                Button("新しいアプリグループ…") {
                    guard let name = promptAppGroupName(defaultValue: "", whilePrompting: whilePrompting) else { return }
                    stage.stripAppOrder.addGroup(name: name, apps: apps)
                    onChanged()
                }
                if !groups.isEmpty {
                    Divider()
                    ForEach(groups) { group in
                        let isAllInGroup = apps.allSatisfy { group.apps.contains($0) }
                        Toggle(isOn: Binding(
                            get: { isAllInGroup },
                            set: { _ in
                                guard !isAllInGroup else { return }
                                stage.stripAppOrder.addApps(apps, toGroup: group.id)
                                onChanged()
                            }
                        )) {
                            Text(group.name)
                        }
                    }
                }
                if hasGroupedApp {
                    Divider()
                    Button("グループから外す") {
                        stage.stripAppOrder.ungroup(apps)
                        onChanged()
                    }
                }
            }
            if !unregistered.isEmpty {
                Button("単独で固定") {
                    stage.stripAppOrder.move(unregistered, to: .solo, at: .last)
                    onChanged()
                }
            }
            if !registered.isEmpty {
                Button("固定を解除") {
                    stage.stripAppOrder.remove(registered)
                    onChanged()
                }
            }
        }
    }

    private var menuTitle: LocalizedStringResource {
        if apps.count > 1 {
            "アプリグループに入れる（\(apps.count) 個）"
        } else {
            "アプリグループに入れる"
        }
    }
}

/// アプリグループ見出しの右クリックメニュー（ウインドウバーとウインドウスイッチャーで共有）
struct AppGroupContextMenu: View {
    let stage: StageController
    let groupID: UUID
    let groupName: String
    /// 表示中の固定した並び（グループと単独で固定したアプリ）
    let visibleItems: [StripAppOrder.ItemID]
    var animated: Bool = false
    /// ダイアログを出す間の包み（スイッチャーではパネルを一時的に下げる）
    var whilePrompting: (() -> Void) -> Void = { $0() }
    var onChanged: () -> Void = {}

    private var index: Int? { visibleItems.firstIndex(of: .group(groupID)) }

    var body: some View {
        Button("名前を変更…") {
            guard let name = promptAppGroupName(defaultValue: groupName, whilePrompting: whilePrompting) else { return }
            stage.stripAppOrder.renameGroup(groupID, to: name)
            onChanged()
        }
        if let idx = index, visibleItems.count > 1 {
            Divider()
            if idx > 0 {
                Button("前へ移動") { move(toDropIndex: idx - 1) }
            }
            if idx + 1 < visibleItems.count {
                Button("後ろへ移動") { move(toDropIndex: idx + 2) }
            }
        }
        Divider()
        Button("アプリグループを削除", role: .destructive) {
            stage.stripAppOrder.removeGroup(groupID)
            onChanged()
        }
    }

    private func move(toDropIndex dropIndex: Int) {
        let apply = {
            stage.stripAppOrder.moveItem(.group(groupID), toDropIndex: dropIndex, visible: visibleItems)
            onChanged()
        }
        if animated {
            withAnimation(.snappy(duration: 0.2), apply)
        } else {
            apply()
        }
    }
}

/// 行の大きさ。縦に並べるときは幅いっぱい（高さは、いちばん低い高さだけ決める）、横長の帯に並べるときは決まった幅と高さ
private struct RowFrame: ViewModifier {
    let width: CGFloat?
    let height: CGFloat

    func body(content: Content) -> some View {
        if let width {
            content.frame(width: width, height: height, alignment: .leading)
        } else {
            content.frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        }
    }
}

/// アイコンの格子（決まった列の数で、左上から右へ、上から下へ並べる。列の数は StripRowSizing.gridLayout で決める）
///
/// LazyVGrid・LazyVStack は、閉じた・開いたウインドウの出入りの動き（transition）や並べ替えの動きの途中のタイルが残ることがあり、
/// 間が大きく空いたり、同じアプリのまとまりの枠が途中で欠けたりした（2026-11-30）。上下の帯（HStack）では起きないので、
/// 縦に並べるときも中身をすべて並べる入れ物にする（ウインドウの数は多くないので、すべて並べても重くない）。
/// 並べ方は LazyVGrid の .flexible() の列と同じ（列の幅を等分し、行の高さはその行でいちばん高いタイル。タイルは行の中で上下の真ん中）
private struct TileGrid: Layout {
    let columns: Int
    let spacing: CGFloat

    /// 測った行の高さ（sizeThatFits と placeSubviews で同じ測りをくり返さないように、幅ごとに覚える。中身が変わったら捨てる）
    struct Cache {
        var width: CGFloat?
        var lineHeights: [CGFloat] = []
    }

    /// 1 行に並べる数（0 以下を渡されても 1 列にする）
    private var step: Int { max(columns, 1) }

    /// 1 列の幅
    private func cellWidth(_ width: CGFloat) -> CGFloat {
        max(0, (width - spacing * CGFloat(step - 1)) / CGFloat(step))
    }

    /// 行ごとの高さ（その行でいちばん高いタイル）。同じ幅で測ったものがあれば、それを使う
    private func lineHeights(_ subviews: Subviews, width: CGFloat, cache: inout Cache) -> [CGFloat] {
        if cache.width == width { return cache.lineHeights }
        let proposal = ProposedViewSize(width: cellWidth(width), height: nil)
        let heights = stride(from: 0, to: subviews.count, by: step).map { start in
            subviews[start..<min(start + step, subviews.count)].reduce(0) { max($0, $1.sizeThatFits(proposal).height) }
        }
        cache = Cache(width: width, lineHeights: heights)
        return heights
    }

    func makeCache(subviews: Subviews) -> Cache {
        Cache()
    }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache = Cache()
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let heights = lineHeights(subviews, width: width, cache: &cache)
        let height = heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let cell = cellWidth(bounds.width)
        var y = bounds.minY
        for (line, height) in lineHeights(subviews, width: bounds.width, cache: &cache).enumerated() {
            for column in 0..<step {
                let index = line * step + column
                guard index < subviews.count else { break }
                let x = bounds.minX + CGFloat(column) * (cell + spacing) + cell / 2
                subviews[index].place(at: CGPoint(x: x, y: y + height / 2), anchor: .center,
                                      proposal: ProposedViewSize(width: cell, height: nil))
            }
            y += height + spacing
        }
    }
}
