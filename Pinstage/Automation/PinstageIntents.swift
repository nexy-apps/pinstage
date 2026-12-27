import AppIntents
import PinstageCore

// macOS の「ショートカット」アプリに渡す、Pinstage の操作。
// 「ショートカット」アプリの「オートメーション」（時刻・アプリの起動・ディスプレイの接続・集中モードなど）と組み合わせて、
// 自動で動かせる。Siri・Spotlight からも呼び出せる。操作は AutomationCenter（URL と同じ）を通して行う。

// MARK: - ウインドウセット

// 既存の「ショートカット」が参照する型名と引数名は、公開済みの識別子として残す。

/// 「ショートカット」アプリで選べるグループ
nonisolated struct GroupEntity: AppEntity {
    // 見出しの複数形と訳し分けるため、1 つを指すキーにする。
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: LocalizedStringResource("ウインドウセット（1 つ）", defaultValue: "ウインドウセット"))
    static let defaultQuery = GroupEntityQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

/// 「ショートカット」アプリに、グループの一覧を渡す（動いていなければ、保存したファイルから読む）
nonisolated struct GroupEntityQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [GroupEntity] {
        await Self.allWindowSets().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [GroupEntity] {
        await Self.allWindowSets()
    }

    @MainActor
    static func allWindowSets() -> [GroupEntity] {
        AutomationCenter.savedItems(\.windowSets).map { GroupEntity(id: $0.id, name: $0.name) }
    }
}

// MARK: - アプリ一覧

/// 「ショートカット」アプリで選べるアプリ一覧
nonisolated struct AppSetEntity: AppEntity {
    // 見出しの複数形と訳し分けるため、1 つを指すキーにする（メタデータ抽出の制約で初期化子を直接書く）。
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: LocalizedStringResource("アプリ一覧（1 つ）", defaultValue: "アプリ一覧"))
    static let defaultQuery = AppSetEntityQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

/// 「ショートカット」アプリに、アプリ一覧を渡す（動いていなければ、保存したファイルから読む）
nonisolated struct AppSetEntityQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [AppSetEntity] {
        await Self.allAppSets().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [AppSetEntity] {
        await Self.allAppSets()
    }

    @MainActor
    static func allAppSets() -> [AppSetEntity] {
        AutomationCenter.savedItems(\.appSets).map { AppSetEntity(id: $0.id, name: $0.name) }
    }
}

// MARK: - 操作

/// グループを呼び出す
struct RecallGroupIntent: AppIntent {
    static let title: LocalizedStringResource = "ウインドウセットを呼び出す"
    static let description = IntentDescription("Pinstage のウインドウセットのウインドウを、保存した並べ方で前に出します。閉じているアプリは起動します。")

    @Parameter(title: LocalizedStringResource("ウインドウセット（1 つ）", defaultValue: "ウインドウセット"))
    var group: GroupEntity

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$group) を呼び出す")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await AutomationCenter.waitForShared().perform(.recallWindowSet(group.id.uuidString))
        return .result()
    }
}

/// アプリ一覧を呼び出す
struct RecallAppSetIntent: AppIntent {
    static let title: LocalizedStringResource = "アプリ一覧を呼び出す"
    static let description = IntentDescription("Pinstage に登録したアプリ一覧を、ポインタのあるディスプレイの、いま見ているデスクトップに揃えます。起動していないアプリは起動し、ほかのデスクトップで起動しているアプリはこのデスクトップへ移します。")

    @Parameter(title: LocalizedStringResource("アプリ一覧（1 つ）", defaultValue: "アプリ一覧"))
    var appSet: AppSetEntity

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$appSet) を呼び出す")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await AutomationCenter.waitForShared().perform(.recallAppSet(appSet.id.uuidString))
        return .result()
    }
}

/// ストリップを出す・隠す・切り替える
nonisolated enum StripVisibilityOption: String, AppEnum {
    case show
    case hide
    case toggle

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "ウインドウバー"
    static let caseDisplayRepresentations: [StripVisibilityOption: DisplayRepresentation] = [
        .show: "出す",
        .hide: "隠す",
        .toggle: "切り替える",
    ]

    var visibility: StripVisibility {
        switch self {
        case .show: .show
        case .hide: .hide
        case .toggle: .toggle
        }
    }
}

struct SetStripIntent: AppIntent {
    static let title: LocalizedStringResource = "ウインドウバーを出す・隠す"
    static let description = IntentDescription("Pinstage のウインドウバー（画面の端の、ウインドウとウインドウセットの一覧）を出す・隠す・切り替えます。出し方が「常に出す」のときは、いつも出しているので変わりません。")

    @Parameter(title: "操作", default: .toggle)
    var action: StripVisibilityOption

    static var parameterSummary: some ParameterSummary {
        Summary("ウインドウバーを \(\.$action)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await AutomationCenter.waitForShared().perform(.strip(action.visibility))
        return .result()
    }
}

/// ステージをグループとして保存する
struct SaveStageAsGroupIntent: AppIntent {
    static let title: LocalizedStringResource = "ウインドウセットとして保存"
    static let description = IntentDescription("ポインタのあるディスプレイのステージに出ているウインドウを、ウインドウセットとして保存します。")

    @Parameter(title: "名前", description: "空のときは「ウインドウセット 1」のような仮の名前にします。")
    var name: String?

    static var parameterSummary: some ParameterSummary {
        Summary("ステージをウインドウセット \(\.$name) として保存")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await AutomationCenter.waitForShared().perform(.saveStageAsWindowSet(name: name))
        return .result()
    }
}

/// 検索の欄を出す
struct OpenSearchIntent: AppIntent {
    static let title: LocalizedStringResource = "ウインドウ・ウインドウセットを検索"
    static let description = IntentDescription("Pinstage の検索欄を開きます。")

    @MainActor
    func perform() async throws -> some IntentResult {
        try await AutomationCenter.waitForShared().perform(.search)
        return .result()
    }
}

// MARK: - Siri・Spotlight から呼び出せる言い方

nonisolated struct PinstageShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecallGroupIntent(),
            phrases: [
                "\(.applicationName) でウインドウセットを呼び出す",
                "\(.applicationName) で \(\.$group) を呼び出す",
            ],
            shortTitle: "ウインドウセットを呼び出す",
            systemImageName: "square.stack.3d.up"
        )
        AppShortcut(
            intent: RecallAppSetIntent(),
            phrases: [
                "\(.applicationName) でアプリ一覧を呼び出す",
                "\(.applicationName) でアプリ一覧 \(\.$appSet) を呼び出す",
            ],
            shortTitle: "アプリ一覧を呼び出す",
            systemImageName: "square.grid.2x2"
        )
        AppShortcut(
            intent: SetStripIntent(),
            phrases: ["\(.applicationName) のウインドウバーを切り替える"],
            shortTitle: "ウインドウバーを出す・隠す",
            systemImageName: "sidebar.left"
        )
        AppShortcut(
            intent: OpenSearchIntent(),
            phrases: ["\(.applicationName) で検索する"],
            shortTitle: "検索",
            systemImageName: "magnifyingglass"
        )
    }
}
