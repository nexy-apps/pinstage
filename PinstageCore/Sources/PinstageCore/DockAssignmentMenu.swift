import Foundation

/// Dock の項目の右クリック →「オプション」の、「割り当て先」の見つけ方
///
/// 「オプション」の中は、いちばん下の区切り線から後ろが「割り当て先:」「すべてのデスクトップ」・デスクトップの項目・「なし」で、
/// デスクトップの項目は、ディスプレイが 1 つなら「このデスクトップ」、ディスプレイが複数なら「ディスプレイ1のデスクトップ」「ディスプレイ2のデスクトップ」…
/// （ディスプレイの順は、非公開の API が返すディスプレイの並び順と同じ）になる（2026-12-03 に実機の macOS 27 で確かめた形）。
/// 言葉は macOS の言語で変わるので、言葉ではなく並び方で見分ける。形が違えば、見つからないとする。
///
/// いまの割り当ては ✓ では見ない（ディスプレイが複数あると、割り当てたあとも「なし」に ✓ が付いたままのことがあった）。
/// macOS の設定（com.apple.spaces の app-bindings）で見る（binding）
public enum DockAssignmentMenu {
    /// メニューの 1 項目（アクセシビリティの API で読んだもの）
    public struct Item: Equatable, Sendable {
        public let title: String
        public let isEnabled: Bool

        public init(title: String, isEnabled: Bool) {
            self.title = title
            self.isEnabled = isEnabled
        }

        /// 区切り線（名前がなく、押せない）
        var isSeparator: Bool { title.isEmpty && !isEnabled }
    }

    /// 見つけた「割り当て先」の項目（「オプション」の中での番号）
    public struct Section: Equatable, Sendable {
        /// デスクトップの項目（「このデスクトップ」1 つか、ディスプレイの順の「ディスプレイ N のデスクトップ」）
        public let desktops: [Int]
        /// 「なし」
        public let none: Int

        /// そのディスプレイ（非公開の API の並び順の番号）のデスクトップに割り当てる項目
        public func desktop(forDisplayAt index: Int) -> Int? {
            if desktops.count == 1 { return desktops[0] }
            return desktops.indices.contains(index) ? desktops[index] : nil
        }
    }

    /// 「オプション」の中の項目から、「割り当て先」を見つける（形が違えば nil）
    /// - Parameter displayCount: つながっているディスプレイの数
    public static func section(in items: [Item], displayCount: Int) -> Section? {
        let start = (items.lastIndex(where: \.isSeparator).map { $0 + 1 }) ?? 0
        let tail = Array(items[start...])
        // 見出し・すべてのデスクトップ・デスクトップの項目・なし
        let desktopCount = tail.count - 3
        guard desktopCount == 1 || (desktopCount == displayCount && displayCount > 1),
              tail.allSatisfy({ !$0.title.isEmpty }), tail[1...].allSatisfy(\.isEnabled)
        else { return nil }
        return Section(desktops: Array((start + 2)..<(start + 2 + desktopCount)), none: items.count - 1)
    }

    /// Dock の「割り当て先」で決めた割り当て
    public enum Binding: Equatable, Sendable {
        /// 「すべてのデスクトップ」（ウインドウは、そのディスプレイのどのデスクトップにも出る）
        case allDesktops
        /// 「このデスクトップ」など、決まったデスクトップ
        case desktop
    }

    /// そのアプリの、Dock の「割り当て先」での割り当て（割り当てていなければ nil）
    /// - Parameter bindings: macOS の設定（com.apple.spaces）の app-bindings
    ///   （キーは bundle ID を小文字にしたもの。値は「すべてのデスクトップ」なら "AllSpaces"、ほかはデスクトップの UUID）
    public static func binding(of bundleID: String, in bindings: [String: Any]) -> Binding? {
        guard let value = bindings.first(where: { $0.key.caseInsensitiveCompare(bundleID) == .orderedSame })?.value else { return nil }
        return (value as? String) == "AllSpaces" ? .allDesktops : .desktop
    }
}
