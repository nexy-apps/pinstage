/// グループと型の仮の名前
public enum SavedItemNaming {
    /// 仮の名前の頭（「グループ」「マイ型」など）。画面の言葉なので、アプリの側で訳したものを渡す（Pin シリーズの決まり 16 の節）
    public struct Prefix: Sendable {
        /// 新しく付ける名前の頭（いまの画面の言語のもの）
        public let current: String
        /// 番号を数えるときに見る頭（どの言語で付いた名前も数え、言語を変えても同じ番号を付けないように）
        public let counted: [String]

        public init(current: String, counted: [String]) {
            self.current = current
            self.counted = counted
        }
    }

    /// 「グループ 1」「グループ 2」… のうち、まだ使っていないいちばん小さい番号の名前。
    /// ほかの言語の頭で付いた名前（「Group 2」など）の番号も、使っている番号として数える
    public static func nextName(prefix: Prefix, existing: [String]) -> String {
        let used = Set(existing)
        let prefixes = [prefix.current] + prefix.counted
        var number = 1
        while prefixes.contains(where: { used.contains("\($0) \(number)") }) { number += 1 }
        return "\(prefix.current) \(number)"
    }

    /// 入力された名前を整える（前後の空白を除き、空なら nil）
    public static func normalized(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
