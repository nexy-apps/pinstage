import PinstageCore
import Testing

@Suite("ウインドウバーの行を押したとき")
struct RowClickTests {
    @Test("1 回はそのウインドウだけを出し、2 回（ダブルクリック）は広げる・戻す")
    func singleAndDouble() {
        #expect(RowClick.action(clickCount: 1, command: false) == .showOnly)
        #expect(RowClick.action(clickCount: 2, command: false) == .toggleMaximized)
    }

    @Test("ダブルクリックを続けたら（4 回・6 回）、2 回ごとに 1 回だけ切り替え、間の 3 回目・5 回目は何もしない")
    func repeatedDoubleClick() {
        let actions = (1...6).map { RowClick.action(clickCount: $0, command: false) }
        #expect(actions == [.showOnly, .toggleMaximized, .none, .toggleMaximized, .none, .toggleMaximized])
    }

    @Test("⌘ を押していれば、回数によらず足す・外す")
    func command() {
        #expect(RowClick.action(clickCount: 1, command: true) == .toggleOnStage)
        #expect(RowClick.action(clickCount: 2, command: true) == .toggleOnStage)
    }

    @Test("回数が読めない（0）ときは、1 回として扱う")
    func unknownCount() {
        #expect(RowClick.action(clickCount: 0, command: false) == .showOnly)
    }
}
