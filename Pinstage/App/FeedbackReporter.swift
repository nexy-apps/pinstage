import AppKit
import FeedbackKit
import PinstageCore

/// 「不具合の報告・改善の依頼…」のフォームを開く（フォームの画面と送る処理は FeedbackKit が持つ）。
///
/// 自動で付ける情報の決まりは共通のノート「不具合・改善の依頼の窓口（仕様）」の 15 の節。
/// 個人の情報になりうるもの（グループ・型・ウインドウ・アプリ・デスクトップの名前、ウインドウの題名）は付けない（数だけにする）
enum FeedbackReporter {
    /// 中継に送るときのアプリの ID。開発のビルド（app.nexy.Pinstage.dev）でも本番の ID を渡す（部品の決まり）
    static let appID = "app.nexy.Pinstage"

    /// 中継の URL（Info.plist の NexyFeedbackEndpoint）。空のビルドでは、メニューに項目を出さない
    static var endpoint: URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "NexyFeedbackEndpoint") as? String,
              !text.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        return URL(string: text)
    }

    /// 集めるのに使うもの（設定・ショートカット・起動・更新の状態）
    struct Sources {
        let stage: StageController
        let shortcuts: ShortcutCenter
        let launchAtLogin: LaunchAtLogin
        let updates: AppUpdates
    }

    /// フォームを開く（すでに開いていれば前に出す）
    static func show(_ sources: Sources) {
        guard let endpoint else { return }
        // システム設定で変えられることがあるので、問い合わせ直してから集める
        sources.launchAtLogin.refresh()
        sources.updates.refresh()
        let rows = FeedbackContext.rows(settings: settings(sources), usage: usage(sources))
        FeedbackForm.show(
            appID: appID,
            appName: "Pinstage",
            endpoint: endpoint,
            settings: rows.map { FeedbackSetting(name: $0.name, value: $0.value) }
        )
    }

    // MARK: - 設定

    /// 設定の画面と同じ言葉で並べる。部品は全体で 20 行までしか送らないので、変えた設定は不具合に関わりやすい順に並べる
    private static func settings(_ sources: Sources) -> [FeedbackContext.Setting] {
        let stage = sources.stage
        let strip = stage.stripSettings
        let switcher = stage.windowSwitcherSettings
        let onOff = FeedbackContext.onOff

        // 画面に出す言葉の取り出し方を 1 回だけ書き、いまの値と初期値の両方に使う
        func fromStrip(_ name: String, always: Bool = false, _ text: (StripSettings) -> String) -> FeedbackContext.Setting {
            .init(name: name, value: text(strip), initial: text(.default), always: always)
        }
        func fromSwitcher(_ name: String, _ text: (WindowSwitcherSettings) -> String) -> FeedbackContext.Setting {
            .init(name: name, value: text(switcher), initial: text(WindowSwitcherSettings()))
        }

        var settings: [FeedbackContext.Setting] = [
            // いつも送る：macOS の設定（「一般」のタブの「macOS の設定」。どれも並べ方の不具合の原因になりやすい）
            .init(name: "一般：アクセシビリティ", value: allowed(AccessibilityPermission.isTrusted),
                  initial: allowed(true), always: true),
            .init(name: "一般：画面収録", value: allowed(CGPreflightScreenCaptureAccess()),
                  initial: allowed(true), always: true),
            .init(name: "一般：ステージマネージャ", value: onOff(SystemStageManager.isEnabled),
                  initial: onOff(false), always: true),
            // いつも送る：ウインドウバーの置き方と形式
            fromStrip("ウインドウバー：位置", always: true) { $0.edge.title },
            fromStrip("ウインドウバー：出し方", always: true) { $0.mode.title },
            fromStrip("ウインドウバー：形式", always: true) { $0.itemSize.title },

            // ここから下は、初期値から変えたときだけ送る
            // ウインドウバー
            fromStrip("ウインドウバー：出すディスプレイ") { $0.displays.title },
            fromStrip("ウインドウバー：ウインドウバーの後ろにウインドウを入り込ませない") { onOff($0.keepsWindowsOffStrip) },
            fromStrip("ウインドウバー：ステージとの間") { "\(Int($0.stageGap)) pt" },
            fromStrip("ウインドウバー：大きさ") { $0.iconSize.title },
            fromStrip("ウインドウバー：同じアプリのウインドウをまとめる") { onOff($0.groupsSameApp) },
            // 画面では「デスクトップボタン」の節の「表示する」「並べ方」
            fromStrip("ウインドウバー：デスクトップボタンを表示する") { onOff($0.showsDesktopList) },
            fromStrip("ウインドウバー：デスクトップボタンの並べ方") { $0.desktopButtons.title },
            // 一般（ステージ・グループ）
            .init(name: "一般：1 枚だけ出すときの大きさ", value: stage.singleWindowSize.title, initial: SingleWindowSize.default.title),
            .init(name: "一般：グループを解消する前に確かめる", value: onOff(stage.confirmsGroupDissolution),
                  initial: onOff(GroupDissolutionSetting.initialValue)),
            // ウインドウスイッチャー
            fromSwitcher("\(WindowSwitcherSettings.title)：確定のしかた") { $0.confirmation.title },
            fromSwitcher("\(WindowSwitcherSettings.title)：グループ分け") { $0.grouping.title },
            fromSwitcher("\(WindowSwitcherSettings.title)：見た目") { $0.appearance.title },
            fromSwitcher("\(WindowSwitcherSettings.title)：大きさ") { $0.displaySize.title },
            // ショートカット（キーそのものは送らず、件数だけ）
            .init(name: "ショートカット：初期設定から変えたもの", value: countOrNone(sources.shortcuts.bindings.changedActions.count),
                  initial: countOrNone(0)),
            // 不具合に関わりにくいので最後
            .init(name: "一般：ログイン時に起動", value: onOff(sources.launchAtLogin.isRegistered), initial: onOff(false)),
        ]
        // 更新の機能を使えるビルドだけ（設定の画面にも、このときだけ出る）。初期値は Info.plist の SUEnableAutomaticChecks
        if sources.updates.isAvailable {
            settings.append(.init(name: "一般：新しい版を自動で確かめる", value: onOff(sources.updates.checksAutomatically), initial: onOff(true)))
        }
        return settings
    }

    /// 「macOS の設定」の許可の値の言葉
    private static func allowed(_ isAllowed: Bool) -> String {
        isAllowed ? "許可している" : "許可していない"
    }

    private static func countOrNone(_ count: Int) -> String {
        count == 0 ? "なし" : FeedbackContext.count(count)
    }

    // MARK: - 使っている様子

    private static func usage(_ sources: Sources) -> [FeedbackContext.Row] {
        let stage = sources.stage
        var rows = [
            FeedbackContext.Row(name: "ディスプレイとデスクトップの数", value: "ディスプレイ \(NSScreen.screens.count) 枚・\(desktopCount(stage.desktopDisplays))"),
            FeedbackContext.Row(name: "macOS：Dock とメニューバー", value: systemBars()),
            // ほかのデスクトップのもの・最小化したものも含む（アクセシビリティの許可がないと 0）
            FeedbackContext.Row(name: "ウインドウの数", value: FeedbackContext.count(stage.windows.count)),
            FeedbackContext.Row(name: "グループと型の数",
                                value: "グループ \(stage.library.groups.count) 個・型 \(stage.library.customLayouts.count) 個"),
        ]
        // 効かないショートカットは、あるときだけ（操作の名前を添える。キーそのものは送らない）
        let unavailable = ShortcutAction.allCases.filter(sources.shortcuts.unavailable.contains)
        if !unavailable.isEmpty {
            rows.append(FeedbackContext.Row(
                name: "ショートカット：ほかのアプリが使っていて効かないもの",
                value: "\(FeedbackContext.count(unavailable.count))（\(unavailable.map(\.title).joined(separator: "、"))）"
            ))
        }
        return rows
    }

    /// デスクトップの数（フルスクリーンのアプリのデスクトップは分けて数える。非公開の API で読めないときは、そう書く）
    private static func desktopCount(_ displays: [SkyLight.Display]?) -> String {
        guard let displays else { return "デスクトップは読めない" }
        let spaces = displays.flatMap(\.spaces)
        let fullScreen = spaces.filter(\.isFullScreen).count
        let text = "デスクトップ \(spaces.count - fullScreen) 個"
        return fullScreen == 0 ? text : "\(text)（ほかにフルスクリーン \(fullScreen) 個）"
    }

    /// Dock の位置と、Dock・メニューバーを自動で隠すか（ステージの広さと、ウインドウバーとの重なりに関わる）
    private static func systemBars() -> String {
        SystemBars.reload()
        let dock = SystemBars.dockAutoHides ? "自動で隠す" : "常に表示"
        let menuBar = SystemBars.menuBarAutoHides ? "自動で隠す" : "常に表示"
        return "Dock は\(SystemBars.dockEdge.title)・\(dock)／メニューバーは\(menuBar)"
    }
}
