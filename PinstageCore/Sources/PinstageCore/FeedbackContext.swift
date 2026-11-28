import Foundation

/// 不具合の報告に自動で付ける情報（名前と値の 1 行）を組み立てる決まり。
///
/// 決まりは共通のノート「不具合・改善の依頼の窓口（仕様）」の 15 の節「Pinstage で自動で付ける情報」。
/// - いつも送る設定は、値をそのまま送る
/// - ほかの設定は、初期値から変えたものだけを、「中（初期値：小）」のように初期値を添えて送る
/// - 使っている様子（ディスプレイとデスクトップの数など）は、いつも送る
///
/// 名前は設定の画面と同じ言葉で「タブの名前：項目の名前」と書く（値も画面に出ている言葉にする）。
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

    /// 設定の 1 つ
    public struct Setting: Equatable, Sendable {
        /// 「タブの名前：項目の名前」
        public var name: String
        /// いまの値（画面に出ている言葉）
        public var value: String
        /// 初期値（画面に出ている言葉）
        public var initial: String
        /// 初期値のままでも送るか
        public var always: Bool

        public init(name: String, value: String, initial: String, always: Bool = false) {
            self.name = name
            self.value = value
            self.initial = initial
            self.always = always
        }

        /// 送る 1 行。送らないときは nil
        var row: Row? {
            if always { return Row(name: name, value: value) }
            guard value != initial else { return nil }
            return Row(name: name, value: "\(value)（初期値：\(initial)）")
        }
    }

    /// 送る行の並びを作る。並びは「いつも送る設定 → 使っている様子 → 変えた設定」の順。
    /// 部品は全体で 20 行までしか送らない（超えた分は後ろから切る）ので、大事なものを前に置く
    public static func rows(settings: [Setting], usage: [Row]) -> [Row] {
        let always = settings.filter(\.always).compactMap(\.row)
        let changed = settings.filter { !$0.always }.compactMap(\.row)
        return always + usage + changed
    }

    /// オン・オフの設定の値の言葉
    public static func onOff(_ isOn: Bool) -> String {
        isOn ? "オン" : "オフ"
    }

    /// 数の値の言葉（例：「3 個」）
    public static func count(_ value: Int, unit: String = "個") -> String {
        "\(value) \(unit)"
    }
}
