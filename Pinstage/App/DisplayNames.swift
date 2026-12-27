import Foundation
import PinstageCore

// MARK: - 画面に出す名前（PinstageCore には画面の言葉を置かないので、ここで訳して作る。Pin シリーズの決まり 16 の節）

extension DesktopName {
    /// 名前（「デスクトップ 3」。フルスクリーンのものは「フルスクリーン」）
    var title: String {
        number.map { String(localized: "デスクトップ \($0)") } ?? String(localized: "フルスクリーン")
    }

    /// ストリップの行に添える短い印（「3」。フルスクリーンのものは「フルスクリーン」）
    var shortLabel: String {
        number.map(String.init) ?? String(localized: "フルスクリーン")
    }
}

extension LayoutChoice {
    /// 記録した配置の、メニューなどに出す名前
    static var recordedTitle: String { String(localized: "記録した配置") }

    /// 並べ方の名前（消した型は「自動」。登録した型は、付けた名前のまま）
    func title(customLayouts: [CustomLayout]) -> String {
        switch name(customLayouts: customLayouts) {
        case .builtIn(let kind): String(localized: kind.title)
        case .custom(let name): name
        case .recorded: Self.recordedTitle
        }
    }
}

extension LayoutEditing.Template {
    /// ひな形の名前（用意した並べ方と同じ形なら、その名前）
    var title: String {
        kind.map { String(localized: $0.title) } ?? String(localized: "重ねる")
    }
}

extension AppIconBadge {
    /// 印の説明（ポインタを乗せたとき・読み上げ。「未読 3 件」「通知あり」「通知 5」）
    var description: String {
        if let label, let count {
            return String(localized: "\(label) \(count) 件")
        }
        return text == "•" ? String(localized: "通知あり") : String(localized: "通知 \(text)")
    }
}

/// 1 つのウインドウセットを指す「ウインドウセット」（英語は Window Set）。見出しの「ウインドウセット」（英語は複数の Window Sets）と訳し分けるため、別のキーにする
let singleWindowSetName = LocalizedStringResource("ウインドウセット（1 つ）", defaultValue: "ウインドウセット")
/// 1 つの型を指す「並べ方の型」（英語は Layout）。タブ名の「並べ方の型」（英語は複数の Layouts）と訳し分けるため、別のキーにする
let singleLayoutName = LocalizedStringResource("並べ方の型（1 つ）", defaultValue: "並べ方の型")
/// 1 つのアプリ一覧を指す「アプリ一覧」（英語は App Set）。見出しの「アプリ一覧」（英語は複数の App Sets）と訳し分けるため、別のキーにする
let singleAppSetName = LocalizedStringResource("アプリ一覧（1 つ）", defaultValue: "アプリ一覧")

extension SavedItemNaming.Prefix {
    /// ウインドウセットの仮の名前の頭（「ウインドウセット 1」「Window Set 1」。付けたときの言語で付け、あとで言語を変えても名前は変えない）
    static var windowSet: Self {
        let windowSet = prefix(singleWindowSetName)
        return Self(current: windowSet.current, counted: windowSet.counted + ["グループ", "Group"])
    }

    /// 登録した型の仮の名前の頭（「並べ方の型 1」「Layout 1」。保存済みの「マイ型 N」「My Layout N」も数える）
    static var layout: Self {
        let layout = prefix(singleLayoutName)
        return Self(current: layout.current, counted: layout.counted + ["マイ型", "My Layout"])
    }

    /// アプリ一覧の仮の名前の頭（「アプリ一覧 1」「App Set 1」）
    static var appSet: Self { prefix(singleAppSetName) }

    /// いまの言語の頭で付け、番号は、どの言語の頭で付いた名前も数える（頭の言葉は、言語ごとに翻訳表から引く）
    private static func prefix(_ word: LocalizedStringResource) -> Self {
        Self(current: String(localized: word), counted: InterfaceLanguage.supported.map(word.localized(in:)))
    }
}

extension Bundle {
    /// 設定画面に出す版（1.0.0 より前は「（β版）」を付ける。書き方は Pin シリーズで同じ「β版」）
    var displayVersion: String {
        let version = shortVersion ?? "—"
        return AppVersion.isBeta(version) ? String(localized: "\(version)（β版）") : version
    }
}
