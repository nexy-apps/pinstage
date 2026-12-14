import CoreGraphics

/// 区切り線の両側では、同じ行番号でも所属先が違う。
public struct StripDropTarget: Equatable, Sendable {
    public enum BoundarySide: Equatable, Sendable { case previous, following }

    public let index: Int
    public let boundarySide: BoundarySide?

    public init(index: Int, boundarySide: BoundarySide? = nil) {
        self.index = index
        self.boundarySide = boundarySide
    }
}

/// ドラッグ中の判定と、ポインタについて動く見本の位置。座標は AppKit と同じ（左下が原点）。
public enum StripDragGeometry {
    /// 区切り線の枠は一覧の座標で測る。格子でも境目では上と下で判定する。
    public static func dropTarget(at point: CGPoint, index: Int, boundaries: [Int: CGRect], horizontal: Bool) -> StripDropTarget {
        let position = horizontal ? point.x : point.y
        let boundary = boundaries.first { _, frame in
            horizontal ? (frame.minX...frame.maxX).contains(position) : (frame.minY...frame.maxY).contains(position)
        }
        guard let (index, frame) = boundary ?? boundaries[index].map({ (index, $0) }) else {
            return StripDropTarget(index: index)
        }
        let middle = horizontal ? frame.midX : frame.midY
        return StripDropTarget(index: index, boundarySide: position < middle ? .previous : .following)
    }

    /// 並べ替えのはみ出しを許す。ただし隣のディスプレイまで並べ替えの範囲にはしない。
    public static func isInReorderArea(
        pointer: CGPoint, strip: CGRect, display: CGRect, horizontal: Bool, tolerance: CGFloat
    ) -> Bool {
        guard display.contains(pointer) else { return false }
        let area = horizontal ? strip.insetBy(dx: 0, dy: -tolerance) : strip.insetBy(dx: -tolerance, dy: 0)
        return area.contains(pointer)
    }

    /// ポインタの右下に出す。端で収まらないときは反対側に回し、ディスプレイの中に収める。
    public static func previewFrame(pointer: CGPoint, size: CGSize, in visible: CGRect) -> CGRect {
        let gap: CGFloat = 14
        let width = min(size.width, visible.width)
        let height = min(size.height, visible.height)
        let x = pointer.x + gap + width <= visible.maxX ? pointer.x + gap : pointer.x - gap - width
        let y = pointer.y - gap - height >= visible.minY ? pointer.y - gap - height : pointer.y + gap
        return CGRect(
            x: min(max(x, visible.minX), visible.maxX - width),
            y: min(max(y, visible.minY), visible.maxY - height),
            width: width, height: height
        )
    }
}
