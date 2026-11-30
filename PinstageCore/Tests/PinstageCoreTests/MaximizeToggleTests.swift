import CoreGraphics
import PinstageCore
import Testing

@Suite("ウインドウバーのダブルクリック（広げる・元に戻す）")
struct MaximizeToggleTests {
    private let stage = CGRect(x: 200, y: 25, width: 1720, height: 1030)
    private let small = CGRect(x: 400, y: 200, width: 800, height: 600)

    @Test("広げていなければ、ステージいっぱいに広げ、いまの枠を覚える")
    func maximize() {
        expect(MaximizeToggle.toggle(current: small, memory: nil, stage: stage),
               target: stage, memory: .init(restore: small, maximized: stage))
    }

    @Test("広げたままもう一度ダブルクリックしたら、広げる前の枠に戻す（アプリが少し丸めても、広げたままとみなす）")
    func restore() {
        let memory = MaximizeToggle.Memory(restore: small, maximized: stage)
        expect(MaximizeToggle.toggle(current: stage, memory: memory, stage: stage), target: small, memory: nil)
        expect(MaximizeToggle.toggle(current: stage.insetBy(dx: 1, dy: 1), memory: memory, stage: stage), target: small, memory: nil)
    }

    @Test("広げたあとに、ほかのウインドウと並べた・動かしたなどで枠が変わっても、広げた状態は保ち、次のダブルクリックで広げる前の枠に戻す")
    func movedAfterMaximize() {
        let memory = MaximizeToggle.Memory(restore: small, maximized: stage)
        let sideBySide = CGRect(x: 200, y: 25, width: 860, height: 1030)
        expect(MaximizeToggle.toggle(current: sideBySide, memory: memory, stage: stage), target: small, memory: nil)
    }

    @Test("戻したあとにもう一度ダブルクリックすると、また広げる")
    func maximizeAgainAfterRestore() {
        let memory = MaximizeToggle.Memory(restore: small, maximized: stage)
        let restored = MaximizeToggle.toggle(current: stage, memory: memory, stage: stage)
        expect(MaximizeToggle.toggle(current: restored.target, memory: restored.memory, stage: stage),
               target: stage, memory: .init(restore: small, maximized: stage))
    }

    @Test("ステージが変わっても（ウインドウバーの幅を変えたなど）、前に広げた枠のままなら元に戻す")
    func stageChanged() {
        let memory = MaximizeToggle.Memory(restore: small, maximized: stage)
        let narrower = CGRect(x: 260, y: 25, width: 1660, height: 1030)
        expect(MaximizeToggle.toggle(current: stage, memory: memory, stage: narrower), target: small, memory: nil)
    }

    @Test("広げる前からステージいっぱいだったときは、戻す先がないので、広げたままにする")
    func alreadyFilled() {
        let memory = MaximizeToggle.Memory(restore: stage, maximized: stage)
        expect(MaximizeToggle.toggle(current: stage, memory: memory, stage: stage),
               target: stage, memory: .init(restore: stage, maximized: stage))
    }

    /// 動かす先と覚え書きを確かめる（タプルは == で比べられないため）
    private func expect(_ result: (target: CGRect, memory: MaximizeToggle.Memory?), target: CGRect, memory: MaximizeToggle.Memory?,
                        sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(result.target == target, sourceLocation: sourceLocation)
        #expect(result.memory == memory, sourceLocation: sourceLocation)
    }
}
