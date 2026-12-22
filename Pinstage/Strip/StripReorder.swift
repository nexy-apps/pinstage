import AppKit
import PinstageCore
import SwiftUI

/// ドラッグで所属を変えるときの、グループ見出しとドロップ帯の位置。
@Observable
final class AppGroupDropTargets {
    /// スクロール内のグループ見出しごとの枠（座標は WindowSetDropTargets.space）
    var frames: [UUID: CGRect] = [:]
    /// ウインドウ一覧の見えている範囲（スクロールで隠れた見出しには落とさない）
    var viewport: CGRect = .null
    /// ドラッグ中だけ表示する、一覧に見えていない行き先（グループ・単独で固定・固定なし）のドロップ帯の枠（スクロール外）
    var trayFrames: [StripAppOrder.Section: CGRect] = [:]
    /// いま重ねている行き先（光らせる）
    var hovered: StripAppOrder.Section?

    /// その位置にある行き先（ドロップ帯を優先し、見出しは見えている範囲だけ）
    func section(at point: CGPoint) -> StripAppOrder.Section? {
        if let tray = trayFrames.first(where: { $0.value.contains(point) })?.key { return tray }
        guard viewport.isNull || viewport.contains(point) else { return nil }
        return frames.first { $0.value.contains(point) }.map { .group($0.key) }
    }
}

/// ウインドウバーに見えている、固定した並びの 1 つ分（グループか、単独で固定したアプリ）と、その行の番号の範囲
struct StripFixedItem: Equatable {
    let id: StripAppOrder.ItemID
    let rows: Range<Int>

    static func items(in sections: [(id: StripAppOrder.SpanID, windows: [WindowItem])]) -> [StripFixedItem] {
        var items: [StripFixedItem] = []
        var start = 0
        for (id, windows) in sections {
            let end = start + windows.count
            switch id {
            case .group(let group):
                items.append(StripFixedItem(id: .group(group), rows: start..<end))
            case .solo:
                // 同じアプリのウインドウは続いて並ぶので、アプリが変わるところで区切る
                for (offset, window) in windows.enumerated() {
                    guard let app = window.bundleID else { continue }
                    let row = start + offset
                    if let last = items.last, last.id == .app(app) {
                        items[items.count - 1] = StripFixedItem(id: last.id, rows: last.rows.lowerBound..<(row + 1))
                    } else {
                        items.append(StripFixedItem(id: .app(app), rows: row..<(row + 1)))
                    }
                }
            case .unregistered: break
            }
            start = end
        }
        return items
    }
}

/// ドラッグでアプリグループごと並べ替えるときの状態。
@Observable
final class GroupReorderState {
    /// 各グループ枠の位置（座標は ReorderState.windowSpace。offset の外側で測る）
    @ObservationIgnored var frames: [UUID: CGRect] = [:]
    /// いまドラッグしているグループの ID
    var draggedGroupID: UUID?
    /// ドラッグしているグループのずらし量
    var dragOffset: CGSize = .zero
    /// 表示中の固定した並び（グループと単独で固定したアプリ）の上の挿入位置（0...数。動かない位置は nil）
    var dropIndex: Int?

    func targetDropIndex(
        for point: CGPoint, dragging id: UUID, items: [StripFixedItem], rowFrames: [Int: CGRect], layout: ReorderLayout
    ) -> Int? {
        var measured: [Int: CGRect] = [:]
        for (offset, item) in items.enumerated() {
            switch item.id {
            case .group(let group): measured[offset] = frames[group]
            case .app:
                let frame = item.rows.compactMap { rowFrames[$0] }.reduce(CGRect.null) { $0.union($1) }
                if !frame.isNull { measured[offset] = frame }
            }
        }
        guard !measured.isEmpty else { return nil }
        let index = switch layout {
        case .rows: ListReorder.dropIndex(forY: point.y, frames: measured, count: items.count)
        case .columns: ListReorder.dropIndex(forX: point.x, frames: measured, count: items.count)
        case .grid: ListReorder.blockDropIndex(for: point, frames: measured, count: items.count)
        }
        if let from = items.firstIndex(where: { $0.id == .group(id) }), ListReorder.isNoOp(from: from, dropIndex: index) {
            return nil
        }
        return index
    }

    func setDropIndex(_ index: Int?) {
        if dropIndex != index { dropIndex = index }
    }

    func update(dragging id: UUID, offset: CGSize, dropIndex next: Int?) {
        if draggedGroupID != id { draggedGroupID = id }
        if dragOffset != offset { dragOffset = offset }
        setDropIndex(next)
    }

    func finish() -> Int? {
        let drop = dropIndex
        draggedGroupID = nil
        dragOffset = .zero
        dropIndex = nil
        return drop
    }
}

/// まとまりの境目の見分け
enum StripBoundaryID: Hashable {
    /// そのまとまりのすぐ前
    case before(StripAppOrder.SpanID)
    /// 末尾のグループのすぐ後ろ
    case end
}

/// まとまりの境目の、行の番号と種類（枠は画面で測って足す）
struct StripBoundarySpec: Equatable {
    let index: Int
    let kind: StripBoundary.Kind
}

/// 一覧の並べ替えの途中の状態（行の枠と、どこへ落とそうとしているか）
@Observable
final class ReorderState {
    /// ウインドウの一覧・グループの一覧の座標の名前
    static let windowSpace = "strip.windows"
    static let windowSetSpace = "strip.groups"

    /// 行の番号ごとの枠（一覧の座標）
    var frames: [Int: CGRect] = [:]
    /// 落とす位置と、区切りがあればそのどちら側か。
    private(set) var target: StripDropTarget?
    /// ドラッグしている行の番号（ドラッグしていなければ nil）
    var draggedIndex: Int?
    /// ドラッグしている行について一緒に動く行の番号（同じアプリをまとめて動かしている間。ドラッグしている行は含まない）
    var followers: Set<Int> = []
    /// 一緒に動く行の、ずらす量（ドラッグしている行と同じ）
    var followOffset: CGSize = .zero
    /// 一覧の枠（ストリップの中身の座標。WindowSetDropTargets.space）と並べ方（ReorderList が覚える）。
    /// ほかのウインドウバーから持ってきたとき、ポインタの位置から落とす位置を決めるのに使う。描くのには使わないので、変わっても描き直さない
    @ObservationIgnored var listFrame: CGRect = .null
    @ObservationIgnored var layout: ReorderLayout = .rows
    /// 行ごとの鍵（ウインドウならアプリ。同じ鍵のとなり合った行がまとまりになる）。ReorderList が一覧を描くたびに覚える。
    /// 行の数と、落とせる位置の決まりに使う（ドラッグの途中で、行の一覧を作り直さずに済むように）
    @ObservationIgnored var keys: [String] = []
    @ObservationIgnored var boundarySpecs: [StripBoundaryID: StripBoundarySpec] = [:]
    @ObservationIgnored var boundaryFrames: [StripBoundaryID: CGRect] = [:]
    @ObservationIgnored var refreshLocalTarget: (() -> Void)?

    /// ドラッグで動いている行か（ドラッグしている行と、一緒に動く行）。
    /// 動いている行は、ほかの行より手前に描く。並べる側で、行のいちばん外側に `.zIndex(reorder.isMoving(index) ? 1 : 0)` を付けること
    /// （zIndex は、あとにほかの修飾が続くと効かないので、ReorderDrag の中では付けられない）
    func isMoving(_ index: Int) -> Bool {
        draggedIndex == index || followers.contains(index)
    }

    func drag(_ index: Int, followers next: Set<Int>, offset: CGSize) {
        if draggedIndex != index { draggedIndex = index }
        let adjusted = next.subtracting([index])
        if followers != adjusted { followers = adjusted }
        if !adjusted.isEmpty, followOffset != offset { followOffset = offset }
    }

    /// 落とす位置を変える（変わったときだけ。ポインタを動かすたびに描き直さないように）
    func setDropIndex(_ index: Int?) {
        setTarget(index.map { StripDropTarget(index: $0) })
    }

    func setTarget(_ next: StripDropTarget?) {
        if target != next { target = next }
    }

    /// ポインタの位置（一覧の座標）から、落とす位置を決める（線を出すかどうかは、呼ぶ側で決める）
    private func dropIndex(for point: CGPoint, layout: ReorderLayout, count: Int) -> Int {
        switch layout {
        case .rows: ListReorder.dropIndex(forY: point.y, frames: frames, count: count)
        case .columns: ListReorder.dropIndex(forX: point.x, frames: frames, count: count)
        case .grid: ListReorder.gridDropIndex(for: point, frames: frames, count: count)
        }
    }

    /// ストリップの中身の座標のポインタから、落とす位置を決める（ほかのウインドウバーから持ってきたとき。一覧をまだ描いていなければ nil）
    func dropTarget(atContentPoint point: CGPoint) -> StripDropTarget? {
        guard !listFrame.isNull, !keys.isEmpty else { return nil }
        let local = CGPoint(x: point.x - listFrame.minX, y: point.y - listFrame.minY)
        return dropTarget(for: local, layout: layout, count: keys.count)
    }

    func dropTarget(for point: CGPoint, layout: ReorderLayout, count: Int) -> StripDropTarget {
        let index = dropIndex(for: point, layout: layout, count: count)
        let boundaries = boundarySpecs.compactMap { key, spec in
            boundaryFrames[key].map { StripBoundary(index: spec.index, kind: spec.kind, frame: $0) }
        }
        return StripDragGeometry.dropTarget(at: point, index: index, boundaries: boundaries, horizontal: layout == .columns)
    }

    func finishDrag() {
        target = nil
        refreshLocalTarget = nil
        draggedIndex = nil
        followers = []
        followOffset = .zero
    }
}

/// 一覧の並べ方（落とす位置の決め方と、落とす位置に引く線の向きが変わる）
enum ReorderLayout {
    /// 縦に並べた行（左右のウインドウバーの一覧）
    case rows
    /// 横に並べたもの（上下のウインドウバー）
    case columns
    /// 格子に並べたアイコン（左右のウインドウバーの「アイコンの並び」）
    case grid

    /// 行の並べ方から決める。1 列のアイコンの並びは縦に並んでいるので、一覧と同じく、上下の位置で落とす位置を決め、アイコンとアイコンの間に横の線を引く
    init(_ arrangement: RowJoin.Arrangement) {
        switch arrangement {
        case .vertical: self = .rows
        case .horizontal: self = .columns
        case .grid(let columns): self = columns > 1 ? .grid : .rows
        }
    }
}

/// 行をドラッグして、一覧の中なら並べ替え、ストリップの外なら onDropOutside。動かさずに離したらクリック
extension View {
    /// 何もない所のクリック（Finder と同じく、複数の選択を解くのに使う。ウインドウバーとウインドウスイッチャーで同じ）。
    /// 手前の項目・ボタンは自分でクリックを受けるので、ここには来ない。ドラッグして離したときも来ない（落とし損ねで選択を消さない）。
    /// ⌘ を押しながらのクリックでは呼ばない（⌘＋クリックは 1 つずつ足す・外す操作なので、押し損ねて全部消えないように）
    func onEmptyAreaClick(perform action: @escaping () -> Void) -> some View {
        contentShape(Rectangle())
            .onTapGesture {
                guard !NSEvent.modifierFlags.contains(.command) else { return }
                action()
            }
    }
}

/// 動かさずに離したらクリック、少し動かしたらドラッグとして見分ける（ウインドウバーの行・ウインドウスイッチャーの項目で同じ）
///
/// ジェスチャーが途中で終わったとき（onEnded が届かない）・項目が消えたときの後始末もここで行う（onCancelled）。
/// ドラッグのときは onBegan → onChanged（動かすたび）→ onEnded か onCancelled の順に呼ぶ
struct TapOrDrag: ViewModifier {
    /// これより動かしたらドラッグ（それより小さければクリック）
    static let threshold: CGFloat = 4

    /// 位置を測る座標の名前
    let space: String
    let onTap: () -> Void
    var onBegan: (DragGesture.Value) -> Void = { _ in }
    let onChanged: (DragGesture.Value) -> Void
    let onEnded: (DragGesture.Value) -> Void
    var onCancelled: () -> Void = {}
    @State private var isDragging = false
    @GestureState private var tracksGesture = false

    private static func hasMoved(_ value: DragGesture.Value) -> Bool {
        hypot(value.translation.width, value.translation.height) > threshold
    }

    func body(content: Content) -> some View {
        content
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(space))
                    .updating($tracksGesture) { _, tracking, _ in tracking = true }
                    .onChanged { value in
                        if !isDragging {
                            guard Self.hasMoved(value) else { return }
                            isDragging = true
                            onBegan(value)
                        }
                        onChanged(value)
                    }
                    .onEnded { value in
                        // 動かしたのに途中の知らせが届かなかったときも、ドラッグとして終える
                        if !isDragging, Self.hasMoved(value) {
                            isDragging = true
                            onBegan(value)
                        }
                        guard isDragging else {
                            onTap()
                            return
                        }
                        isDragging = false
                        onEnded(value)
                    }
            )
            .onChange(of: tracksGesture) {
                // キャンセルでは onEnded が届かない。正常終了の処理を優先し、その後も残っていれば後始末する
                guard !tracksGesture, isDragging else { return }
                DispatchQueue.main.async {
                    guard !tracksGesture, isDragging else { return }
                    cancel()
                }
            }
            .onDisappear {
                if isDragging { cancel() }
            }
    }

    private func cancel() {
        isDragging = false
        onCancelled()
    }
}

struct ReorderDrag: ViewModifier {
    let index: Int
    let count: Int
    let space: String
    /// 一覧の並べ方（落とす位置を、縦に並べた行なら高さ、横に並べたものなら x、格子なら縦横の位置で決める）
    var layout: ReorderLayout = .rows
    /// 同じアプリの行の番号の範囲（同じアプリをまとめているときだけ）。ドラッグしている間は、範囲の行も一緒に動かす
    var cluster: ClosedRange<Int>?
    /// ドロップできるかと、一緒に動く行を同じ判定で決める。
    var evaluateDrop: ((StripDropTarget) -> (allowed: Bool, followers: Set<Int>))?
    /// アプリグループ見出し・ドロップ帯へ重ねている間に一緒に動かす行（複数選択時は選択中の行すべて）
    var groupDragFollowers: Set<Int> = []
    let reorder: ReorderState
    let strip: StripController
    let onTap: () -> Void
    let onMove: (StripDropTarget) -> Void
    var onDropOutside: (() -> Void)?
    /// ウインドウセットの行の上で離した（ウインドウの行だけ。nil ならウインドウセットには入れない）
    var onDropOnWindowSet: ((UUID) -> Void)?
    /// アプリグループの見出し・ドロップ帯の上で離した（ウインドウの行だけ）
    var onDropOnAppGroup: ((StripAppOrder.Section) -> Void)?
    /// ウインドウの行だけ: バーの外にポインタについて動く見本を出し、別のディスプレイのウインドウバーで離したら、そこへ移す
    var windowDrag: WindowDragInfo?
    @State private var offset: CGSize = .zero

    /// いま重ねているウインドウセット（入れられるときだけ）
    private func hoveredWindowSet(at pointer: CGPoint) -> UUID? {
        guard onDropOnWindowSet != nil, strip.frame.contains(pointer), let point = strip.pointerInContent(at: pointer) else { return nil }
        return strip.windowSetTargets.windowSet(at: point)
    }

    /// いま重ねている行き先（グループの見出しまたはドロップ帯）
    private func hoveredAppGroup(at pointer: CGPoint) -> StripAppOrder.Section? {
        guard onDropOnAppGroup != nil, strip.frame.contains(pointer), let point = strip.pointerInContent(at: pointer) else { return nil }
        return strip.appGroupTargets.section(at: point)
    }

    /// ウインドウバーから、この幅まではみ出しても並べ替えを続ける（pt）。
    /// 細い帯（アイコン 1 列）では、上下に動かしているつもりでも横に少しはみ出しやすく、はみ出すと線が消えて、離すとステージに出てしまうため
    static let outsideTolerance: CGFloat = 24

    /// ポインタがウインドウバーの中（並べ替える範囲）にあるか。並ぶ向きと直角の側に、少しはみ出してもよい
    private func isPointerInStrip(_ pointer: CGPoint) -> Bool {
        StripDragGeometry.isInReorderArea(
            pointer: pointer, strip: strip.frame, display: strip.screen.frame,
            horizontal: layout == .columns, tolerance: Self.outsideTolerance
        )
    }

    /// 線を出したか・出さなかった理由を、開発用の記録に残す（実機のドラッグでしか起きない不具合を調べるため。同じ内容が続く間は書かない）
    private func trace(_ outcome: @autoclosure () -> String) {
        DesktopTrace.log("並べ替えの線", "\(space) \(layout) \(index + 1)/\(count) 枠\(reorder.frames.count) → \(outcome())")
    }

    /// ほかの行のドラッグについて動いているか（同じアプリのまとまりを動かしている間の、ドラッグしていないほうの行）
    private var isFollowing: Bool {
        reorder.followers.contains(index)
    }

    func body(content: Content) -> some View {
        // ドラッグしている行は動かした量だけ、一緒に動く行は、ドラッグしている行と同じ量だけずらす
        let shift = isFollowing ? reorder.followOffset : offset
        return content
            .offset(shift)
            .opacity(offset == .zero ? 1 : 0.85)
            .modifier(TapOrDrag(
                space: space,
                onTap: {
                    resetDrag()
                    onTap()
                },
                onBegan: { _ in
                    strip.isDragging = true
                    if windowDrag != nil {
                        reorder.refreshLocalTarget = {
                            let pointer = NSEvent.mouseLocation
                            guard isPointerInStrip(pointer), hoveredWindowSet(at: pointer) == nil,
                                  hoveredAppGroup(at: pointer) == nil,
                                  let point = strip.pointerInContent(at: pointer),
                                  let candidate = reorder.dropTarget(atContentPoint: point) else { return }
                            reorder.setTarget(allowedTarget(candidate))
                        }
                    }
                },
                onChanged: dragChanged,
                onEnded: dragEnded,
                onCancelled: resetDrag
            ))
            // 行の枠は、ずらす前の位置で覚える。必ず、ずらし（offset）の外側で測る。
            // 内側で測ると、ずらした量が枠に入り、ドラッグしている行（と、一緒に動く行）の枠がポインタについて動く。
            // すると、落とす位置の判定が自分の行に引っかかって「動かない位置」になり、線が出ない・ちらつく（行の上半分をつかむと起きる）
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { reorder.frames[index] = $0 }
    }

    /// 動かしている間: 行を動かし、重ねているウインドウセット・アプリグループ・落とす位置の線を決める
    private func dragChanged(_ value: DragGesture.Value) {
        offset = value.translation
        let pointer = NSEvent.mouseLocation
        if let windowDrag {
            strip.windowDragFeedback?.update(from: strip, pointer: pointer, drag: windowDrag)
        }
        let windowSet = hoveredWindowSet(at: pointer)
        let appGroup = windowSet == nil ? hoveredAppGroup(at: pointer) : nil
        if onDropOnWindowSet != nil { strip.windowSetTargets.hovered = windowSet }
        if onDropOnAppGroup != nil { strip.appGroupTargets.hovered = appGroup }
        var followers = cluster.map(Set.init) ?? []
        if windowSet != nil {
            // ウインドウセットの上では、並べ替えの線を出さない
            reorder.setDropIndex(nil)
            trace("ウインドウセットの上")
        } else if appGroup != nil {
            // アプリグループ見出し・ドロップ帯の上では、並べ替えの線を出さず選択アプリをまとめて動かす
            reorder.setDropIndex(nil)
            followers = groupDragFollowers
            trace("アプリグループの上")
        } else if isPointerInStrip(pointer) {
            let destination = reorder.dropTarget(for: value.location, layout: layout, count: count)
            let evaluation = dropEvaluation(for: destination)
            let target = evaluation.allowed ? destination : nil
            reorder.setTarget(target)
            followers = evaluation.followers
            trace(target == nil ? "落とせない位置 \(destination.index)" : "線 \(destination.index)")
        } else {
            reorder.setDropIndex(nil)
            // 別のディスプレイのバーへは、つかんだ 1 つだけを移すので、同じアプリの行は元の位置に残す
            if strip.windowDragFeedback?.isOverOtherStrip(from: strip) == true { followers = [] }
            trace("ウインドウバーの外")
        }
        reorder.drag(index, followers: followers, offset: value.translation)
    }

    private func dropEvaluation(for destination: StripDropTarget) -> (allowed: Bool, followers: Set<Int>) {
        evaluateDrop?(destination) ?? (!ListReorder.isNoOp(from: index, dropIndex: destination.index), cluster.map(Set.init) ?? [])
    }

    private func allowedTarget(_ destination: StripDropTarget) -> StripDropTarget? {
        dropEvaluation(for: destination).allowed ? destination : nil
    }

    /// 離した: ウインドウセット・アプリグループの上なら入れる・別のディスプレイのウインドウバーなら移す・ウインドウバーの外ならステージに足す・線の位置なら並べ替える
    private func dragEnded(_ value: DragGesture.Value) {
        let pointer = NSEvent.mouseLocation
        let drop = allowedTarget(reorder.dropTarget(for: value.location, layout: layout, count: count))
        let windowSet = hoveredWindowSet(at: pointer)
        let appGroup = windowSet == nil ? hoveredAppGroup(at: pointer) : nil
        // 別のディスプレイのウインドウバーの上で離したか（見本を消す前に、行き先と落とす位置を聞く）
        let destination = strip.windowDragFeedback?.destination(from: strip)
        resetDrag()
        if let windowSet {
            onDropOnWindowSet?(windowSet)
        } else if let appGroup {
            withAnimation(.snappy(duration: 0.2)) { onDropOnAppGroup?(appGroup) }
        } else if let destination, let windowDrag {
            withAnimation(.snappy(duration: 0.2)) {
                windowDrag.onDropOnOtherStrip(destination.strip, destination.position, destination.groupDropIndex)
            }
        } else if !isPointerInStrip(pointer) {
            onDropOutside?()
        } else if let drop {
            withAnimation(.snappy(duration: 0.2)) { onMove(drop) }
        }
    }

    private func resetDrag() {
        offset = .zero
        strip.isDragging = false
        reorder.finishDrag()
        if onDropOnWindowSet != nil { strip.windowSetTargets.hovered = nil }
        if onDropOnAppGroup != nil { strip.appGroupTargets.hovered = nil }
        if windowDrag != nil { strip.windowDragFeedback?.finish(from: strip) }
    }
}

/// 並べ替えられる一覧に付ける: 一覧の座標の名前を付け、一覧の枠と並べ方を ReorderState に覚えさせ、落とす位置の線を重ねる
struct ReorderList: ViewModifier {
    let reorder: ReorderState
    /// 一覧の座標の名前（行の ReorderDrag と同じ）
    let space: String
    /// 行ごとの鍵（ReorderState.keys。数が行の数になる）
    let keys: [String]
    let layout: ReorderLayout
    /// 一覧の外に、線を引ける隙間（DropLine.margin）
    var margin: CGFloat = 0
    var boundarySpecs: [StripBoundaryID: StripBoundarySpec] = [:]
    var onScroll: (() -> Void)?

    func body(content: Content) -> some View {
        content
            .coordinateSpace(.named(space))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WindowSetDropTargets.space)) } action: {
                reorder.listFrame = $0
                reorder.refreshLocalTarget?()
                onScroll?()
            }
            .onChange(of: layout, initial: true) { reorder.layout = layout }
            .onChange(of: keys, initial: true) { reorder.keys = keys }
            .onChange(of: boundarySpecs, initial: true) { reorder.boundarySpecs = boundarySpecs }
            .overlay(alignment: .topLeading) { DropLine(reorder: reorder, count: keys.count, layout: layout, margin: margin) }
    }
}

/// 落とす位置に引く線（縦に並べた行では行の間に横の線、横に並べたもの・格子ではその左に縦の線）
struct DropLine: View {
    let reorder: ReorderState
    let count: Int
    var layout: ReorderLayout = .rows
    /// 一覧の外に、線を引ける隙間（スクロールの欄の余白。いちばん上・下（左・右）の線を、行に重ねずに、その隙間に引く。0 なら一覧の内側に寄せる）
    var margin: CGFloat = 0

    /// 縦の線を引くか（横に並べたもの・格子。縦に並べた行は横の線）
    private var drawsVerticalLine: Bool { layout != .rows }

    var body: some View {
        // 境目の挿入線は、ウインドウバーの境目のビュー（枠の外）と行（まとまりの端）が描く。
        if let target = reorder.target, target.boundarySide == nil {
            // 一覧の大きさ（線を一覧の内側に収めるのに使う）
            GeometryReader { geometry in
                if drawsVerticalLine, let frame = gridLine(target.index, width: geometry.size.width) {
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: 3, height: frame.height)
                        .position(x: frame.minX, y: frame.midY)
                } else if !drawsVerticalLine, let y = lineY(target.index, height: geometry.size.height) {
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: geometry.size.width, height: 3)
                        .position(x: geometry.size.width / 2, y: y)
                }
            }
            .allowsHitTesting(false)
        }
    }

    /// 線の太さの半分。いちばん上（左）・いちばん下（右）に落とすときも、線が見える範囲の外に出て切り取られないよう、この分だけ内側に寄せる
    private static let inset: CGFloat = 1.5
    /// いちばん上・下（左・右）の行の外に線を引くときの、行からの距離
    private static let endGap: CGFloat = 3

    /// 線を、見える範囲（一覧と、外の隙間）に収める（外に出ると、スクロールの欄に切り取られて見えない。
    /// いちばん下までスクロールしたとき、最後の行の下は欄の端になる）
    private func clamped(_ value: CGFloat, length: CGFloat) -> CGFloat {
        let lower = Self.inset - margin
        return min(max(lower, value), max(lower, length + margin - Self.inset))
    }

    /// 横の線の高さ（落とす位置の行と、前の行との間の真ん中。最初なら最初の行の上、最後なら最後の行の下）
    private func lineY(_ drop: Int, height: CGFloat) -> CGFloat? {
        if drop < count, let frame = reorder.frames[drop] {
            if drop > 0, let previous = reorder.frames[drop - 1] { return (previous.maxY + frame.minY) / 2 }
            return clamped(frame.minY - Self.endGap, length: height)
        }
        if let last = reorder.frames[count - 1] { return clamped(last.maxY + Self.endGap, length: height) }
        return nil
    }

    /// 縦の線の位置（x と、線の上端・高さ。落とす位置のアイコンと、同じ行の前のアイコンとの間の真ん中。行の左端なら左、最後なら最後のアイコンの右）
    private func gridLine(_ drop: Int, width: CGFloat) -> CGRect? {
        if drop < count, let frame = reorder.frames[drop] {
            // 前のアイコンが同じ行にあれば、その間の真ん中
            if drop > 0, let previous = reorder.frames[drop - 1], previous.maxX <= frame.minX, abs(previous.midY - frame.midY) < frame.height / 2 {
                return CGRect(x: (previous.maxX + frame.minX) / 2, y: frame.minY, width: 0, height: frame.height)
            }
            return CGRect(x: clamped(frame.minX - Self.endGap, length: width), y: frame.minY, width: 0, height: frame.height)
        }
        if let last = reorder.frames[count - 1] {
            return CGRect(x: clamped(last.maxX + Self.endGap, length: width), y: last.minY, width: 0, height: last.height)
        }
        return nil
    }
}
