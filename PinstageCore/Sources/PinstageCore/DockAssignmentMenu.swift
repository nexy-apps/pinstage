import Foundation

/// Dock の項目の右クリック →「オプション」の、「割り当て先」の見つけ方
///
/// 「オプション」の中は、いちばん下の区切り線から後ろが「割り当て先:」「すべてのデスクトップ」「このデスクトップ」「なし」の 4 つで、
/// いまの割り当てに ✓ が付く（2026-12-03 に実機の macOS 27 で確かめた形）。
/// 言葉は macOS の言語で変わるので、言葉ではなく並び方と ✓ の印で見分ける。形が違えば（複数のディスプレイで項目が増えたときなど）、見つからないとする
public enum DockAssignmentMenu {
    /// メニューの 1 項目（アクセシビリティの API で読んだもの）
    public struct Item: Equatable, Sendable {
        public let title: String
        public let isEnabled: Bool
        /// ✓ が付いているか
        public let isChecked: Bool

        public init(title: String, isEnabled: Bool, isChecked: Bool) {
            self.title = title
            self.isEnabled = isEnabled
            self.isChecked = isChecked
        }

        /// 区切り線（名前がなく、押せない）
        var isSeparator: Bool { title.isEmpty && !isEnabled }
    }

    /// 見つけた「割り当て先」の項目（「オプション」の中での番号）
    public struct Section: Equatable, Sendable {
        /// 「このデスクトップ」
        public let thisDesktop: Int
        /// 「なし」
        public let none: Int
        /// もう、どこかに割り当ててあるか（「すべてのデスクトップ」か「このデスクトップ」に ✓）
        public let isAssigned: Bool
    }

    /// 「オプション」の中の項目から、「割り当て先」を見つける（形が違えば nil）
    public static func section(in items: [Item]) -> Section? {
        let start = (items.lastIndex(where: \.isSeparator).map { $0 + 1 }) ?? 0
        let tail = Array(items[start...])
        // 見出し・すべてのデスクトップ・このデスクトップ・なし
        guard tail.count == 4, tail.allSatisfy({ !$0.title.isEmpty }), tail[1...].allSatisfy(\.isEnabled) else { return nil }
        return Section(thisDesktop: start + 2, none: start + 3, isAssigned: tail[1].isChecked || tail[2].isChecked)
    }
}
