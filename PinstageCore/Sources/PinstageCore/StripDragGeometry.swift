import CoreGraphics

/// 境目では、同じ行番号でも所属先が違う（前のまとまりの末尾・グループの枠の外・次のまとまりの先頭）。
public struct StripDropTarget: Equatable, Sendable {
    public enum BoundarySide: Equatable, Sendable {
        case previous, following
        /// グループの枠の外（単独で固定する）
        case between
    }

    public let index: Int
    public let boundarySide: BoundarySide?

    public init(index: Int, boundarySide: BoundarySide? = nil) {
        self.index = index
        self.boundarySide = boundarySide
    }
}

/// まとまりの境目（枠は一覧の座標）
public struct StripBoundary: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// 固定したまとまり同士の隙間
        case gap
        /// 固定なしの前の点線。手前の半分は単独で固定、先の半分は固定なし
        case divider
        /// 先頭のグループの前・末尾のグループの後ろ（その先もずっと枠の外）
        case leading, trailing
    }

    /// 境目のすぐ後ろの行の番号
    public let index: Int
    public let kind: Kind
    public let frame: CGRect

    public init(index: Int, kind: Kind, frame: CGRect) {
        self.index = index
        self.kind = kind
        self.frame = frame
    }

    /// 隙間は狭くて狙いにくいので、グループの枠の余白の分だけ、判定を両側へ広げる
    static let slop: CGFloat = 6

    /// グループの枠の外として扱う範囲
    func outsideRange(horizontal: Bool) -> ClosedRange<CGFloat> {
        let lower = horizontal ? frame.minX : frame.minY
        let upper = horizontal ? frame.maxX : frame.maxY
        return switch kind {
        case .gap: (lower - Self.slop)...(upper + Self.slop)
        case .divider: (lower - Self.slop)...((lower + upper) / 2)
        case .leading: -CGFloat.infinity...(upper + Self.slop)
        case .trailing: (lower - Self.slop)...CGFloat.infinity
        }
    }
}

/// ドラッグ中の判定と、ポインタについて動く見本の位置。座標は AppKit と同じ（左下が原点）。
public enum StripDragGeometry {
    /// 境目の枠は一覧の座標で測る。格子でも境目では上と下で判定する。
    public static func dropTarget(at point: CGPoint, index: Int, boundaries: [StripBoundary], horizontal: Bool) -> StripDropTarget {
        let position = horizontal ? point.x : point.y
        if let outside = boundaries.first(where: { $0.outsideRange(horizontal: horizontal).contains(position) }) {
            return StripDropTarget(index: outside.index, boundarySide: .between)
        }
        let touching = boundaries.first {
            horizontal ? ($0.frame.minX...$0.frame.maxX).contains(position) : ($0.frame.minY...$0.frame.maxY).contains(position)
        }
        guard let boundary = touching ?? boundaries.first(where: { $0.index == index }) else { return StripDropTarget(index: index) }
        let middle = horizontal ? boundary.frame.midX : boundary.frame.midY
        return StripDropTarget(index: boundary.index, boundarySide: position < middle ? .previous : .following)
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
