import Foundation

/// 不具合の報告・改善の依頼に自動で付ける情報（名前と値の 1 行）を組み立てる決まり（どちらにも同じものを付ける）。
///
/// 決まりは共通のノート「不具合・改善の依頼の窓口（仕様）」の 15 の節「Pinstage で自動で付ける情報」。
/// - いつも送る設定は、値をそのまま送る
/// - ほかの設定は、初期値から変えたものだけを、「中（初期値：小）」のように初期値を添えて送る
/// - 使っている様子（ディスプレイとデスクトップの数など）は、いつも送る
///
/// 名前は設定の画面と同じ言葉で「タブの名前：項目の名前」と書く（値も画面に出ている言葉にする）。
/// 画面の言語によらず、日本語（訳す前の言葉）で送る（作者が読むため。Pin シリーズの決まり 16 の節）。
/// 個人の情報になりうるもの（グループ・型・ウインドウ・アプリ・デスクトップの名前）は、ここに渡さない（数だけにする）
public enum FeedbackContext {
    /// 送る 1 行
    public struct Row: Equatable, Sendable {
        public var name: String
        public var value: String

        public init(name: String, value: String) {
            self.name = name
            self.value = value
        }
    }

    /// 初期値から変えたときだけ送る設定
    public struct Setting: Sendable {
        /// 「タブの名前：項目の名前」
        public var name: String
        /// いまの値（画面に出ている言葉）
        public var value: String
        /// 初期値（画面に出ている言葉）
        public var initial: String

        public init(name: String, value: String, initial: String) {
            self.name = name
            self.value = value
            self.initial = initial
        }

        /// 送る 1 行。初期値のままなら nil
        var row: Row? {
            guard value != initial else { return nil }
            return Row(name: name, value: "\(value)（初期値：\(initial)）")
        }
    }

    /// 送る行の並びを作る。並びは「いつも送る設定 → 使っている様子 → 変えた設定」の順。
    /// 部品は全体で 20 行までしか送らない（超えた分は後ろから切る）ので、大事なものを前に置く
    public static func rows(always: [Row], usage: [Row], changed: [Setting]) -> [Row] {
        always + usage + changed.compactMap(\.row)
    }

    // MARK: - 値の言葉

    /// オン・オフの設定の値の言葉
    public static func onOff(_ isOn: Bool) -> String {
        isOn ? "オン" : "オフ"
    }

    /// macOS の許可の値の言葉
    public static func allowed(_ isAllowed: Bool) -> String {
        isAllowed ? "許可している" : "許可していない"
    }

    /// 数の値の言葉（例：「3 個」）
    public static func count(_ value: Int, unit: String = "個") -> String {
        "\(value) \(unit)"
    }

    /// 0 なら「なし」にする数の値の言葉
    public static func countOrNone(_ value: Int) -> String {
        value == 0 ? "なし" : count(value)
    }

    /// ディスプレイとデスクトップの数の値の言葉（フルスクリーンのアプリのデスクトップは分けて数える）
    /// - Parameter desktops: すべてのデスクトップの数と、そのうちフルスクリーンのものの数。読めないときは nil
    public static func displaysAndDesktops(displays: Int, desktops: (total: Int, fullScreen: Int)?) -> String {
        let head = "ディスプレイ \(count(displays, unit: "枚"))・"
        guard let desktops else { return head + "デスクトップは読めない" }
        let text = head + "デスクトップ \(count(desktops.total - desktops.fullScreen))"
        return desktops.fullScreen == 0 ? text : "\(text)（ほかにフルスクリーン \(count(desktops.fullScreen))）"
    }

    /// 名前を添えた数の値の言葉（例：「2 個（検索、次のグループを呼び出す）」）。名前に「・」が入ることがあるので「、」で区切る
    public static func countWithNames(_ names: [String]) -> String {
        "\(count(names.count))（\(names.joined(separator: "、"))）"
    }
}
