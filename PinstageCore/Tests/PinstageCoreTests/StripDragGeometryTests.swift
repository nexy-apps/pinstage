import CoreGraphics
import Testing
@testable import PinstageCore

@Suite("ウインドウバーからのドラッグ")
struct StripDragGeometryTests {
    @Test("隙間とその少し外は枠の外、その先は前後のまとまりの中と判定する（縦と横で同じ）")
    func boundarySides() {
        let gap = StripBoundary(index: 2, kind: .gap, frame: CGRect(x: 65, y: 65, width: 7, height: 7))
        for horizontal in [true, false] {
            func target(_ position: CGFloat, _ index: Int) -> StripDropTarget {
                let point = horizontal ? CGPoint(x: position, y: 0) : CGPoint(x: 0, y: position)
                return StripDragGeometry.dropTarget(at: point, index: index, boundaries: [gap], horizontal: horizontal)
            }
            for position: CGFloat in [60, 68, 77] { #expect(target(position, 2) == StripDropTarget(index: 2, boundarySide: .between)) }
            #expect(target(57, 2) == StripDropTarget(index: 2, boundarySide: .previous))
            #expect(target(80, 2) == StripDropTarget(index: 2, boundarySide: .following))
            #expect(target(120, 3) == StripDropTarget(index: 3))
        }
    }

    @Test("点線の手前は単独で固定、先は固定なし。先頭と末尾のグループの外は、どこまでも枠の外")
    func dividerAndEnds() {
        let boundaries = [
            StripBoundary(index: 0, kind: .leading, frame: CGRect(x: 0, y: 0, width: 100, height: 0)),
            StripBoundary(index: 2, kind: .divider, frame: CGRect(x: 0, y: 80, width: 100, height: 20)),
        ]
        func target(_ y: CGFloat, _ index: Int) -> StripDropTarget {
            StripDragGeometry.dropTarget(at: CGPoint(x: 50, y: y), index: index, boundaries: boundaries, horizontal: false)
        }
        #expect(target(-40, 0) == StripDropTarget(index: 0, boundarySide: .between))
        #expect(target(20, 0) == StripDropTarget(index: 0, boundarySide: .following))
        #expect(target(85, 2) == StripDropTarget(index: 2, boundarySide: .between))
        #expect(target(97, 2) == StripDropTarget(index: 2, boundarySide: .following))

        let trailing = StripBoundary(index: 3, kind: .trailing, frame: CGRect(x: 0, y: 200, width: 100, height: 0))
        #expect(StripDragGeometry.dropTarget(at: CGPoint(x: 0, y: 900), index: 3, boundaries: [trailing], horizontal: false)
            == StripDropTarget(index: 3, boundarySide: .between))
    }

    @Test("グループの枠とアイコンが混ざった格子では、横に並んだアイコンの間だけ左右で位置を決める")
    func blockDropIndex() {
        let frames = [0: CGRect(x: 0, y: 0, width: 100, height: 60), 1: CGRect(x: 0, y: 70, width: 45, height: 40),
                      2: CGRect(x: 55, y: 70, width: 45, height: 40), 3: CGRect(x: 0, y: 120, width: 100, height: 60)]
        func index(_ x: CGFloat, _ y: CGFloat) -> Int { ListReorder.blockDropIndex(for: CGPoint(x: x, y: y), frames: frames, count: 4) }
        #expect(index(90, 20) == 0)
        #expect(index(5, 40) == 1)
        #expect(index(50, 90) == 2)
        #expect(index(95, 90) == 3)
        #expect(index(50, 115) == 3)
        #expect(index(50, 170) == 4)
    }

    @Test("同じディスプレイでは少しはみ出しても並べ替え、境界の先では隣のディスプレイへの移動になる")
    func reorderToleranceDoesNotCrossDisplays() {
        let display = CGRect(x: 0, y: 0, width: 1600, height: 1000)
        let rightStrip = StripGeometry.shownFrame(in: display, edge: .right, thickness: 64)
        #expect(StripDragGeometry.isInReorderArea(
            pointer: CGPoint(x: 1525, y: 500), strip: rightStrip, display: display, horizontal: false, tolerance: 24
        ))
        #expect(!StripDragGeometry.isInReorderArea(
            pointer: CGPoint(x: 1605, y: 500), strip: rightStrip, display: display, horizontal: false, tolerance: 24
        ))

        let topStrip = StripGeometry.shownFrame(in: display, edge: .top, thickness: 64)
        #expect(StripDragGeometry.isInReorderArea(
            pointer: CGPoint(x: 800, y: 925), strip: topStrip, display: display, horizontal: true, tolerance: 24
        ))
        #expect(!StripDragGeometry.isInReorderArea(
            pointer: CGPoint(x: 800, y: 1005), strip: topStrip, display: display, horizontal: true, tolerance: 24
        ))
    }

    @Test("見本はポインタの右下に出て、移動量についていく")
    func followsPointer() {
        let visible = CGRect(x: 0, y: 30, width: 1000, height: 600)
        let size = CGSize(width: 210, height: 44)
        let first = StripDragGeometry.previewFrame(pointer: CGPoint(x: 100, y: 250), size: size, in: visible)
        let next = StripDragGeometry.previewFrame(pointer: CGPoint(x: 130, y: 230), size: size, in: visible)
        #expect(first == CGRect(x: 114, y: 192, width: 210, height: 44))
        #expect(next == first.offsetBy(dx: 30, dy: -20))
    }

    @Test("左隣など原点が負のディスプレイでも、端に来たら見本を反対側に回して画面内に収める")
    func flipsAtDisplayEdges() {
        let visible = CGRect(x: -800, y: 100, width: 800, height: 600)
        let pointer = CGPoint(x: -8, y: 109)
        let frame = StripDragGeometry.previewFrame(pointer: pointer, size: CGSize(width: 210, height: 44), in: visible)
        #expect(frame == CGRect(x: -232, y: 123, width: 210, height: 44))
        #expect(visible.contains(frame))
        #expect(!frame.contains(pointer))
    }
}
