import Testing
@testable import PinstageCore

@Suite("前面で使ったウインドウの順番")
struct WindowFocusHistoryTests {
    @Test("最近使った順で一度ずつ並べ、まだ使っていないものはウインドウバー順")
    func recentOrder() {
        var history = WindowFocusHistory<String>()
        history.record("b")
        history.record("d")
        history.record("b")
        #expect(history.mostRecent == "b")
        #expect(history.ordered(["a", "b", "c", "d", "b"]) == ["b", "d", "a", "c"])
    }

    @Test("記録した順番から閉じたウインドウを取り除く")
    func pruning() {
        var history = WindowFocusHistory<String>()
        history.record("b")
        history.record("a")
        history.prune(keeping: ["b"])
        #expect(history.mostRecent == "b")
        #expect(history.ordered(["c", "a", "b"]) == ["b", "c", "a"])
    }

    @Test("隠れたウインドウを候補から外すと、その前に使ったウインドウが次に来る")
    func skipsWindowOutsideCandidates() {
        var history = WindowFocusHistory<String>()
        history.record("previous")
        history.record("hidden")
        history.record("active")

        #expect(history.ordered(["active", "unused", "previous"]) == ["active", "previous", "unused"])
        // 候補を絞っても、閉じたわけではないウインドウの履歴は消さない。
        #expect(history.ordered(["active", "hidden", "previous"]) == ["active", "hidden", "previous"])
    }
}
