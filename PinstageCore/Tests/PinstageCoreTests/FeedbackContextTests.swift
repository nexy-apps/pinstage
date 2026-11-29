import Testing
@testable import PinstageCore

@Suite("不具合の報告・改善の依頼に自動で付ける情報")
struct FeedbackContextTests {
    typealias Setting = FeedbackContext.Setting
    typealias Row = FeedbackContext.Row

    @Test("初期値のままの設定は送らない")
    func unchangedSettingIsSkipped() {
        let rows = FeedbackContext.rows(always: [], usage: [], changed: [Setting(name: "ウインドウバー：大きさ", value: "小", initial: "小")])
        #expect(rows.isEmpty)
    }

    @Test("初期値から変えた設定は、初期値を添えて送る")
    func changedSettingShowsInitial() {
        let rows = FeedbackContext.rows(always: [], usage: [], changed: [Setting(name: "ウインドウバー：大きさ", value: "中", initial: "小")])
        #expect(rows == [Row(name: "ウインドウバー：大きさ", value: "中（初期値：小）")])
    }

    @Test("並びは、いつも送る設定 → 使っている様子 → 変えた設定の順。いつも送る設定は値をそのまま送る")
    func order() {
        let rows = FeedbackContext.rows(
            always: [Row(name: "ウインドウバー：出し方", value: "自動で隠す")],
            usage: [Row(name: "ウインドウの数", value: "12 個")],
            changed: [
                Setting(name: "変えた設定", value: "B", initial: "A"),
                Setting(name: "変えていない設定", value: "A", initial: "A"),
            ]
        )
        #expect(rows == [
            Row(name: "ウインドウバー：出し方", value: "自動で隠す"),
            Row(name: "ウインドウの数", value: "12 個"),
            Row(name: "変えた設定", value: "B（初期値：A）"),
        ])
    }

    @Test("値の言葉")
    func valueWords() {
        #expect(FeedbackContext.onOff(true) == "オン")
        #expect(FeedbackContext.onOff(false) == "オフ")
        #expect(FeedbackContext.allowed(true) == "許可している")
        #expect(FeedbackContext.allowed(false) == "許可していない")
        #expect(FeedbackContext.count(3) == "3 個")
        #expect(FeedbackContext.count(2, unit: "枚") == "2 枚")
        #expect(FeedbackContext.countOrNone(0) == "なし")
        #expect(FeedbackContext.countOrNone(2) == "2 個")
        #expect(FeedbackContext.countWithNames(["検索", "次のグループを呼び出す"]) == "2 個（検索、次のグループを呼び出す）")
    }

    @Test("ディスプレイとデスクトップの数（フルスクリーンは分けて数え、読めないときはそう書く）")
    func displaysAndDesktops() {
        #expect(FeedbackContext.displaysAndDesktops(displays: 2, desktops: (total: 4, fullScreen: 0)) == "ディスプレイ 2 枚・デスクトップ 4 個")
        #expect(FeedbackContext.displaysAndDesktops(displays: 1, desktops: (total: 5, fullScreen: 1))
            == "ディスプレイ 1 枚・デスクトップ 4 個（ほかにフルスクリーン 1 個）")
        #expect(FeedbackContext.displaysAndDesktops(displays: 1, desktops: nil) == "ディスプレイ 1 枚・デスクトップは読めない")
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
