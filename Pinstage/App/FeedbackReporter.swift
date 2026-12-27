import AppKit
import FeedbackKit
import PinstageCore

/// 「不具合の報告・改善の依頼…」のフォームを開く（フォームの画面と送る処理は FeedbackKit が持つ）。
///
/// 自動で付ける情報の決まりは共通のノート「不具合・改善の依頼の窓口（仕様）」の 15 の節（値の言葉は PinstageCore の FeedbackContext）。
/// 名前も値も、画面の言語によらず日本語で送る（作者が読むため）。選択肢の名前は、訳す前の日本語（SettingsOption の reportName）を使う（Pin シリーズの決まり 16 の節）。
/// 個人の情報になりうるもの（グループ・型・ウインドウ・アプリ・デスクトップの名前、ウインドウの題名）は付けない（数だけにする）
struct FeedbackReporter {
    /// 中継に送るときのアプリの ID。開発のビルド（app.nexy.Pinstage.dev）でも本番の ID を渡す（部品の決まり）
    private static let appID = "app.nexy.Pinstage"

    /// 中継の URL（Info.plist の NexyFeedbackEndpoint）
    let endpoint: URL
    let stage: StageController
    let thumbnails: ThumbnailStore
    let shortcuts: ShortcutCenter
    let launchAtLogin: LaunchAtLogin
    let updates: AppUpdates

    /// フォームを開く（すでに開いていれば前に出す）
    func show() {
        // システム設定で変えられることがあるので、問い合わせ直してから集める
        thumbnails.refreshPermission()
        launchAtLogin.refresh()
        updates.refresh()
        let rows = FeedbackContext.rows(always: alwaysRows(), usage: usageRows(), changed: changedSettings())
        FeedbackForm.show(
            appID: Self.appID,
            appName: "Pinstage",
            endpoint: endpoint,
            settings: rows.map { FeedbackSetting(name: $0.name, value: $0.value) }
        )
    }

    // MARK: - いつも送る設定

    /// macOS の設定（「一般」のタブの「macOS の設定」。どれも並べ方の不具合の原因になりやすい）と、ウインドウバーの置き方と形式
    private func alwaysRows() -> [FeedbackContext.Row] {
        let strip = stage.stripSettings
        return [
            .init(name: "一般：アクセシビリティ", value: FeedbackContext.allowed(stage.isTrusted)),
            .init(name: "一般：画面収録", value: FeedbackContext.allowed(thumbnails.hasPermission)),
            .init(name: "一般：ステージマネージャ", value: FeedbackContext.onOff(stage.isSystemStageManagerOn)),
            .init(name: "ウインドウバー：位置", value: strip.edge.reportName),
            .init(name: "ウインドウバー：出し方", value: strip.mode.reportName),
            .init(name: "ウインドウバー：表示形式", value: strip.itemSize.reportName),
        ]
    }

    // MARK: - 初期値から変えたときだけ送る設定

    /// 設定の画面と同じ言葉で並べる。部品は全体で 20 行までしか送らないので、不具合に関わりやすい順に並べる
    private func changedSettings() -> [FeedbackContext.Setting] {
        let onOff = FeedbackContext.onOff

        // 画面に出す言葉の取り出し方を 1 回だけ書き、いまの値と初期値の両方に使う
        func fromStrip(_ item: String, _ text: (StripSettings) -> String) -> FeedbackContext.Setting {
            .init(name: "ウインドウバー：\(item)", value: text(stage.stripSettings), initial: text(.default))
        }
        func fromSwitcher(_ item: String, _ text: (WindowSwitcherSettings) -> String) -> FeedbackContext.Setting {
            .init(name: "\(WindowSwitcherSettings.title.localized(in: "ja"))：\(item)", value: text(stage.windowSwitcherSettings), initial: text(WindowSwitcherSettings()))
        }

        var settings: [FeedbackContext.Setting] = [
            // ウインドウバー
            fromStrip("出すディスプレイ") { $0.displays.reportName },
            fromStrip("ウインドウバーの後ろにウインドウを入り込ませない") { onOff($0.keepsWindowsOffStrip) },
            fromStrip("ステージとのすき間") { "\(Int($0.stageGap)) pt" },
            fromStrip("大きさ") { $0.iconSize.reportName },
            fromStrip("同じアプリのウインドウをまとめる") { onOff($0.groupsSameApp) },
            // 画面では「デスクトップボタン」の節の「表示する」「ボタンの種類」（送信項目名は右クリックメニューと同じ「デスクトップボタンの種類」）
            fromStrip("デスクトップボタンを表示") { onOff($0.showsDesktopList) },
            fromStrip("デスクトップボタンの種類") { $0.desktopButtons.reportName },
            // 一般（言語・ステージ・グループ）
            .init(name: "一般：言語", value: InterfaceLanguage.setting.value.reportName, initial: AppLanguage.automatic.reportName),
            .init(name: "一般：ウインドウ 1 枚のときの大きさ", value: stage.singleWindowSize.reportName, initial: SingleWindowSize.default.reportName),
            .init(name: "一般：ウインドウセットを解消する前に確認する", value: onOff(stage.confirmsWindowSetDissolution),
                  initial: onOff(WindowSetDissolutionSetting.initialValue)),
            // ウインドウスイッチャー
            fromSwitcher("確定のしかた") { $0.confirmation.reportName },
            fromSwitcher("グループ分け") { $0.grouping.reportName },
            fromSwitcher("見た目") { $0.appearance.reportName },
            fromSwitcher("大きさ") { $0.displaySize.reportName },
            fromSwitcher("ウインドウセットを表示") { onOff($0.showsWindowSets) },
            fromSwitcher("アプリ一覧を表示") { onOff($0.showsAppSets) },
            // ショートカット（キーそのものは送らず、件数だけ）
            .init(name: "ショートカット：初期設定から変更したもの",
                  value: FeedbackContext.countOrNone(shortcuts.bindings.changedActions.count), initial: FeedbackContext.countOrNone(0)),
            // 不具合に関わりにくいので最後。初めて入れたときは、ログイン項目に入っていない
            .init(name: "一般：ログイン時に起動", value: onOff(launchAtLogin.isRegistered), initial: onOff(false)),
        ]
        // 更新の機能を使えるビルドだけ（設定の画面にも、このときだけ出る）
        if updates.isAvailable {
            settings.append(.init(name: "一般：アップデートを自動で確認", value: onOff(updates.checksAutomatically),
                                  initial: onOff(Bundle.main.checksForUpdatesAutomaticallyByDefault)))
        }
        return settings
    }

    // MARK: - 使っている様子

    private func usageRows() -> [FeedbackContext.Row] {
        let spaces = stage.desktopDisplays?.flatMap(\.spaces)
        var rows: [FeedbackContext.Row] = [
            .init(name: "ディスプレイとデスクトップの数", value: FeedbackContext.displaysAndDesktops(
                displays: NSScreen.screens.count,
                desktops: spaces.map { (total: $0.count, fullScreen: $0.filter(\.isFullScreen).count) }
            )),
            .init(name: "macOS：Dock とメニューバー", value: Self.systemBars()),
            // ほかのデスクトップのもの・最小化したものも含む（アクセシビリティの許可がないと 0）
            .init(name: "ウインドウの数", value: FeedbackContext.count(stage.windows.count, unit: "枚")),
            .init(name: "ウインドウセット・型・アプリ一覧の数",
                  value: "ウインドウセット \(FeedbackContext.count(stage.library.windowSets.count))・型 \(FeedbackContext.count(stage.library.customLayouts.count))・アプリ一覧 \(FeedbackContext.count(stage.library.appSets.count))"),
        ]
        // 効かないショートカットは、あるときだけ（操作の名前を添える。キーそのものは送らない）
        let unavailable = ShortcutAction.allCases.filter(shortcuts.unavailable.contains)
        if !unavailable.isEmpty {
            rows.append(.init(name: "ショートカット：ほかのアプリで使用中のため使えないもの",
                              value: FeedbackContext.countWithNames(unavailable.map(\.reportName))))
        }
        return rows
    }

    /// Dock の位置と、Dock・メニューバーを自動で隠すか（ステージの広さと、ウインドウバーとの重なりに関わる）
    private static func systemBars() -> String {
        SystemBars.reload()
        let dock = SystemBars.dockAutoHides ? "自動で隠す" : "常に表示"
        let menuBar = SystemBars.menuBarAutoHides ? "自動で隠す" : "常に表示"
        return "Dock は\(SystemBars.dockEdge.reportName)・\(dock)／メニューバーは\(menuBar)"
    }
}
