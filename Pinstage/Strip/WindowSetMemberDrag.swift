import SwiftUI

/// ストリップの中での、ドラッグによるウインドウセットへの出し入れ（ウインドウセットの行の位置と、いま重ねているウインドウセット）
@Observable
final class WindowSetDropTargets {
    /// ストリップの中身全体の座標の名前（左上が原点。StripController.pointerInContent と同じ）
    nonisolated static let space = "strip.root"

    /// ウインドウセットごとの行の枠
    var frames: [UUID: CGRect] = [:]
    /// ウインドウセットの欄の見えている範囲（スクロールで隠れた行には落とさない）
    var viewport: CGRect = .null
    /// いま重ねているウインドウセット（光らせる）
    var hovered: UUID?
    /// ウインドウセットの見本のアイコンごとの枠（同じウインドウセットの中で並べ替えるとき、どのアイコンに重ねたかを見る）
    var memberFrames: [MemberKey: CGRect] = [:]
    /// いま重ねている、同じウインドウセットのアイコン（光らせる）
    var hoveredMember: MemberKey?

    /// その位置にあるウインドウセット（見えている行だけ）
    func windowSet(at point: CGPoint) -> UUID? {
        guard viewport.isNull || viewport.contains(point) else { return nil }
        return frames.first { $0.value.contains(point) }?.key
    }

    /// その位置にある、そのウインドウセットのアイコン（自分は除く）
    func member(at point: CGPoint, inWindowSet id: UUID, excluding index: Int) -> MemberKey? {
        memberFrames.first { $0.key.windowSetID == id && $0.key.index != index && $0.value.contains(point) }?.key
    }
}

/// ウインドウセットの見本のアイコン 1 つ（どのウインドウセットの何番目か）
struct MemberKey: Hashable {
    let windowSetID: UUID
    let index: Int
}

/// 見本のアイコンをドラッグして、外す・ほかのウインドウセットへ移すための手がかり
struct MemberDragContext {
    let windowSetID: UUID
    let strip: StripController
    let stage: StageController
}

/// 見本のアイコンをドラッグする
///
/// - ウインドウセットの行の外で離す: そのウインドウセットから外す（外へ出ている間は「−」の印を出す）
/// - ほかのウインドウセットの行の上で離す: そちらへ移す（移す先を光らせる）
/// - 同じウインドウセットのほかのアイコンの上で離す: 並び順を変える（重ねているアイコンを光らせる）
/// - 自分のウインドウセットの行の中の、それ以外のところで離す: 何もしない
/// 動かさずに離したときは、行のクリック（ウインドウセットを呼び出す）になる
struct MemberDrag: ViewModifier {
    let context: MemberDragContext?
    let index: Int
    /// 同じウインドウセットのアイコンに重ねて離したとき、入れ替えるか（false なら、その位置へ差し込む）
    let swaps: Bool
    @State private var offset: CGSize = .zero
    @State private var isRemoving = false

    func body(content: Content) -> some View {
        if let context {
            let key = MemberKey(windowSetID: context.windowSetID, index: index)
            content
                // 同じウインドウセットのほかのアイコンを、ここに重ねているとき（並べ替えの行き先）は光らせる
                .overlay {
                    if context.strip.windowSetTargets.hoveredMember == key {
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(Color.accentColor, lineWidth: 2)
                            .background(Color.accentColor.opacity(0.2), in: RoundedRectangle(cornerRadius: 3))
                            .allowsHitTesting(false)
                    }
                }
                .offset(offset)
                .zIndex(offset == .zero ? 0 : 2)
                .overlay(alignment: .topTrailing) {
                    if isRemoving {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.white, .red)
                            .offset(x: offset.width + 4, y: offset.height - 4)
                    }
                }
                .highPriorityGesture(
                    DragGesture(minimumDistance: 3, coordinateSpace: .global)
                        .onChanged { value in
                            context.strip.isDragging = true
                            offset = value.translation
                            let target = target(context)
                            context.strip.windowSetTargets.hovered = target == context.windowSetID ? nil : target
                            context.strip.windowSetTargets.hoveredMember = target == context.windowSetID ? sibling(context) : nil
                            isRemoving = target == nil
                        }
                        .onEnded { _ in
                            let target = target(context)
                            let sibling = target == context.windowSetID ? sibling(context) : nil
                            offset = .zero
                            isRemoving = false
                            context.strip.isDragging = false
                            context.strip.windowSetTargets.hovered = nil
                            context.strip.windowSetTargets.hoveredMember = nil
                            if let target {
                                if target != context.windowSetID {
                                    context.stage.moveMember(at: index, from: context.windowSetID, to: target)
                                } else if let sibling {
                                    // 同じウインドウセットのほかのアイコンの上で離したら、並び順を変える
                                    withAnimation(.snappy(duration: 0.2)) {
                                        context.stage.reorderMember(inWindowSet: context.windowSetID, from: index, to: sibling.index, swap: swaps)
                                    }
                                }
                            } else {
                                context.stage.removeMember(at: index, fromWindowSet: context.windowSetID)
                            }
                        }
                )
                // 枠は、ずらす前の位置で覚える。ずらし（offset）の外側で測る（内側で測ると、ずらした量が枠に入る）
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WindowSetDropTargets.space)) } action: {
                    context.strip.windowSetTargets.memberFrames[key] = $0
                }
                .onDisappear { context.strip.windowSetTargets.memberFrames[key] = nil }
                .help("同じウインドウセットのアイコンへドラッグで並び順を変える・ウインドウセットの外へドラッグで外す・ほかのウインドウセットへドラッグで移す")
        } else {
            content
        }
    }

    /// いまポインタがあるウインドウセット（なければ nil = 外す）
    private func target(_ context: MemberDragContext) -> UUID? {
        context.strip.pointerInContent().flatMap(context.strip.windowSetTargets.windowSet(at:))
    }

    /// いまポインタがある、同じウインドウセットのほかのアイコン（並べ替えの行き先）
    private func sibling(_ context: MemberDragContext) -> MemberKey? {
        context.strip.pointerInContent().flatMap {
            context.strip.windowSetTargets.member(at: $0, inWindowSet: context.windowSetID, excluding: index)
        }
    }
}
