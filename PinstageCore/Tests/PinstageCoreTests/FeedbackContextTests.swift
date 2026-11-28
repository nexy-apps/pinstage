import Testing
@testable import PinstageCore

@Suite("不具合の報告に自動で付ける情報")
struct FeedbackContextTests {
    typealias Setting = FeedbackContext.Setting
    typealias Row = FeedbackContext.Row

    @Test("いつも送る設定は、初期値のままでも値をそのまま送る")
    func alwaysSettingIsSentAsIs() {
        let rows = FeedbackContext.rows(
            settings: [Setting(name: "ウインドウバー：位置", value: "左", initial: "左", always: true)],
            usage: []
        )
        #expect(rows == [Row(name: "ウインドウバー：位置", value: "左")])
    }

    @Test("ほかの設定は、初期値のままなら送らない")
    func unchangedSettingIsSkipped() {
        let rows = FeedbackContext.rows(
            settings: [Setting(name: "ウインドウバー：大きさ", value: "小", initial: "小")],
            usage: []
        )
        #expect(rows.isEmpty)
    }

    @Test("初期値から変えた設定は、初期値を添えて送る")
    func changedSettingShowsInitial() {
        let rows = FeedbackContext.rows(
            settings: [Setting(name: "ウインドウバー：大きさ", value: "中", initial: "小")],
            usage: []
        )
        #expect(rows == [Row(name: "ウインドウバー：大きさ", value: "中（初期値：小）")])
    }

    @Test("並びは、いつも送る設定 → 使っている様子 → 変えた設定の順")
    func order() {
        let rows = FeedbackContext.rows(
            settings: [
                Setting(name: "変えた設定", value: "B", initial: "A"),
                Setting(name: "いつもの設定", value: "自動で隠す", initial: "常に出す", always: true),
                Setting(name: "変えていない設定", value: "A", initial: "A"),
            ],
            usage: [Row(name: "ウインドウの数", value: "12 個")]
        )
        #expect(rows.map(\.name) == ["いつもの設定", "ウインドウの数", "変えた設定"])
        // いつも送る設定は、初期値と違っても初期値を添えない
        #expect(rows.first?.value == "自動で隠す")
    }

    @Test("値の言葉")
    func valueWords() {
        #expect(FeedbackContext.onOff(true) == "オン")
        #expect(FeedbackContext.onOff(false) == "オフ")
        #expect(FeedbackContext.count(3) == "3 個")
        #expect(FeedbackContext.count(2, unit: "枚") == "2 枚")
    }

    @Test("初期設定から変えたショートカットだけを数える（外したものも数える）")
    func changedShortcuts() {
        var bindings = ShortcutBindings.defaults
        #expect(bindings.changedActions.isEmpty)
        // 初期設定では割り当てのない操作に割り当てる
        bindings.set(Shortcut(keyCode: 0, modifiers: ShortcutModifier.command.carbonValue, key: "A"), for: .nextWindow)
        // 初期設定のキーを外す
        bindings.set(nil, for: .search)
        #expect(bindings.changedActions == [.search, .nextWindow])
    }
}
