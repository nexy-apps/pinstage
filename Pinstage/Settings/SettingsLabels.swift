import PinstageCore
import SwiftUI

// MARK: - 設定の選択肢の表示名
//
// 画面には、いまの言語に訳した言葉を出す。不具合・改善の依頼の報告には、訳す前の日本語を使う（SettingsOption の reportName）。
// PinstageCore には画面の言葉を置かないので、選択肢の名前はここで付ける

extension WindowSwitcherSettings.Grouping {
    var title: LocalizedStringResource {
        switch self {
        case .byDesktop: "デスクトップ別"
        case .flat: "まとめて表示"
        }
    }
}

extension WindowSwitcherSettings.Appearance {
    var title: LocalizedStringResource {
        switch self {
        case .list: "一覧"
        case .icons: "アイコンだけ"
        case .thumbnails: "サムネイル"
        }
    }
}

extension WindowSwitcherSettings.DisplaySize {
    var title: LocalizedStringResource {
        switch self {
        case .small: "小"
        case .medium: "中"
        case .large: "大"
        }
    }
}

extension WindowSwitcherSettings.Confirmation {
    var title: LocalizedStringResource {
        switch self {
        case .onModifierRelease: "修飾キーを離して確定"
        case .explicit: "Enter で確定"
        }
    }
}

extension LayoutKind {
    var title: LocalizedStringResource {
        switch self {
        case .auto: "自動（枚数に合わせる）"
        case .columns: "左右に並べる"
        case .rows: "上下に並べる"
        case .quarters: "4 分割"
        case .sixths: "6 分割"
        case .mainLeft: "左を大きく"
        }
    }
}

extension SingleWindowSize {
    var title: LocalizedStringResource {
        switch self {
        case .keep: "そのまま"
        case .fullHeight: "縦いっぱい（幅はそのまま）"
        case .fill: "ステージいっぱい"
        }
    }
}

extension StripItemSize {
    var title: LocalizedStringResource {
        switch self {
        case .grid: "アイコンの並び"
        case .list: "一覧"
        case .thumbnail: "サムネイル"
        }
    }
}

extension StripDisplays {
    var title: LocalizedStringResource {
        switch self {
        case .all: "すべてのディスプレイ"
        case .mainOnly: "メインのディスプレイだけ"
        }
    }
}

extension StripDesktopButtons {
    var title: LocalizedStringResource {
        switch self {
        case .automatic: "自動"
        case .menuOnly: "まとめボタンのみ"
        case .menuAndButtons: "まとめ＋個別ボタン"
        }
    }
}

extension StripEdge {
    var title: LocalizedStringResource {
        switch self {
        case .left: "左"
        case .right: "右"
        case .top: "上"
        case .bottom: "下"
        }
    }
}

extension StripMode {
    var title: LocalizedStringResource {
        switch self {
        case .alwaysShown: "常に出す"
        case .autoHide: "自動で隠す"
        case .alwaysHidden: "常に隠す"
        }
    }
}

extension StripIconSize {
    var title: LocalizedStringResource {
        switch self {
        case .small: "小"
        case .medium: "中"
        case .large: "大"
        }
    }
}
extension WindowSwitcherSettings {
    /// ウインドウスイッチャーの名前（設定のタブ・メニューなど）
    static var title: LocalizedStringResource { "ウインドウスイッチャー" }
}

extension ShortcutAction {
    var title: LocalizedStringResource {
        switch self {
        case .search: "ウインドウ・グループを検索"
        case .desktopList: "ウインドウスイッチャーを開く"
        case .toggleStrip: "ウインドウバーを出す・隠す"
        case .saveStageAsGroup: "ステージをグループとして保存"
        case .recordScreenAsGroup: "見えている画面をグループとして記録"
        case .nextGroup: "次のグループを呼び出す"
        case .previousGroup: "前のグループを呼び出す"
        case .nextWindow: "次のウインドウを出す"
        case .previousWindow: "前のウインドウを出す"
        default: "\((groupIndex ?? 0) + 1) 番目のグループを呼び出す"
        }
    }

    /// 不具合・改善の依頼の報告に送る名前（画面の言語によらず日本語。SettingsOption の reportName と同じ）
    var reportName: String { title.localized(in: "ja") }
}

extension AppLanguage {
    var title: LocalizedStringResource {
        switch self {
        case .automatic: "自動"
        // 言語の名前は、その言語のまま出す（どちらの画面でも同じ）
        case .japanese: "日本語"
        case .english: "English"
        }
    }
}

// MARK: - ウインドウスイッチャーのキーの説明（画面の下の案内と、設定のタブの一覧）

extension WindowSwitcherKeyGuide.Entry {
    /// キー（「⌘W」など）
    var keys: LocalizedStringResource {
        switch self {
        case .select: "↑↓←→・Tab"
        case .open: "↩"
        case .pick: "space・⌘クリック"
        case .drag: "ドラッグ"
        case .filter: "文字を入力"
        case .desktop: "1〜9"
        case .close: "esc"
        case .closeWindow: "⌘W"
        case .quitApp: "⌘Q"
        case .minimize: "⌘M"
        case .grouping: "⌘G"
        case .appearance: "⌘1〜3"
        }
    }

    /// 画面の下の案内に出す、短い説明
    var short: LocalizedStringResource {
        switch self {
        case .select: "選ぶ"
        case .open: "開く"
        case .pick: "選んで並べる"
        case .drag: "ステージ・グループへ運ぶ"
        case .filter: "絞り込み"
        case .desktop: "デスクトップへ"
        case .close, .closeWindow: "閉じる"
        case .quitApp: "終了"
        case .minimize: "しまう"
        case .grouping: "グループ分け"
        case .appearance: "見た目"
        }
    }

    /// 設定のタブに出す、くわしい説明
    var detail: LocalizedStringResource {
        switch self {
        case .select: "選ぶ（⇧Tab で戻る）"
        case .open: "選んだウインドウに切り替える（修飾キーを離しても）"
        case .pick: "✓ を付けておき、↩ でまとめてステージに並べる（もう一度で外す。何もない所をクリックすると、すべて外す）"
        case .drag: "いまのデスクトップのウインドウを、下の帯のステージ（✓ を付ける）か、いまのデスクトップの欄のグループ（足す）へ落とす。印の付いたものをつかむと、まとめて運ぶ。スイッチャーの中をマウスで押したら、修飾キーを離しても決まらない（↩・esc で閉じる）"
        case .filter: "名前で絞り込む（⌫ で 1 文字戻す）"
        case .desktop: "そのデスクトップへ移る（デスクトップ別のとき）"
        case .close: "閉じる（絞り込み・選んだものがあれば、先にそれを消す）"
        case .closeWindow: "ウインドウを閉じる"
        case .quitApp: "アプリを終了する"
        case .minimize: "ウインドウをしまう"
        case .grouping: "グループ分けを切り替える"
        case .appearance: "見た目を変える（一覧・アイコンだけ・サムネイル）"
        }
    }
}
