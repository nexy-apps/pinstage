import Foundation

/// ストリップを出すか隠すか
public enum StripVisibility: String, CaseIterable, Codable, Sendable {
    case show
    case hide
    case toggle
}

/// 外から頼まれる操作（URL・「ショートカット」アプリ）
public enum PinstageCommand: Equatable, Sendable {
    /// グループを呼び出す（グループの名前か ID）
    case recallWindowSet(String)
    case nextWindowSet
    case previousWindowSet
    case strip(StripVisibility)
    case search
    /// ステージをグループとして保存する（名前がなければ仮の名前）
    case saveStageAsWindowSet(name: String?)
    /// アプリの一覧を、いま見ているデスクトップに呼び出す（一覧の名前か ID）
    case recallAppSet(String)
}

/// Pinstage の URL（pinstage://…）
///
/// - pinstage://windowSet/開発 … 「開発」グループを呼び出す（名前の代わりにグループの ID でもよい）
/// - pinstage://windowSet/next ・ pinstage://windowSet/previous … 次・前のグループ
/// - pinstage://strip/show ・ hide ・ toggle … ストリップを出す・隠す・切り替える
/// - pinstage://search … 検索の欄を出す
/// - pinstage://save?name=資料作り … ステージをグループとして保存する
/// - pinstage://apps/開発 … アプリの一覧「開発」を、いま見ているデスクトップに呼び出す（名前の代わりに一覧の ID でもよい）
///
/// 開発のビルドは pinstage-dev://、更新の試験用アプリは pinstage-updatetest:// を名乗る（配る版と両方が pinstage:// を名乗ると、
/// どちらが開くか決まらないため。決まりは共通のノート「Pinシリーズの決まり」）。どのスキームを名乗るかはビルドの設定
/// （project.yml の PINSTAGE_URL_SCHEME）が決めるので、ここでは、呼ぶ側が渡したスキーム（動いているアプリのもの）で読み書きする
public enum PinstageURL {
    /// 配る版の URL スキーム（アプリの Info.plist から読めないときの控え）
    public static let scheme = "pinstage"

    /// scheme には、動いているアプリの URL スキームを渡す
    public static func parse(_ url: URL, scheme: String) -> PinstageCommand? {
        guard url.scheme?.lowercased() == scheme.lowercased() else { return nil }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        // pinstage://windowSet/開発 では host が "group"、path が "/開発"
        let action = (url.host(percentEncoded: false) ?? "").lowercased()
        let argument = url.path(percentEncoded: false).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        switch action {
        case "group":
            switch argument.lowercased() {
            case "": return nil
            case "next": return .nextWindowSet
            case "previous", "prev": return .previousWindowSet
            default: return .recallWindowSet(argument)
            }
        case "strip":
            return StripVisibility(rawValue: argument.lowercased()).map(PinstageCommand.strip) ?? (argument.isEmpty ? .strip(.toggle) : nil)
        case "search":
            return .search
        case "save":
            let name = components?.queryItems?.first(where: { $0.name == "name" })?.value
            return .saveStageAsWindowSet(name: name.flatMap(SavedItemNaming.normalized))
        case "apps":
            return argument.isEmpty ? nil : .recallAppSet(argument)
        default:
            return nil
        }
    }

    /// グループを呼び出す URL（名前を URL に使える形にする）。scheme には、動いているアプリの URL スキームを渡す
    public static func windowSetURL(name: String, scheme: String) -> URL? {
        url(host: "group", name: name, scheme: scheme)
    }

    /// アプリの一覧を呼び出す URL（名前を URL に使える形にする）。scheme には、動いているアプリの URL スキームを渡す
    public static func appSetURL(name: String, scheme: String) -> URL? {
        url(host: "apps", name: name, scheme: scheme)
    }

    private static func url(host: String, name: String, scheme: String) -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.path = "/" + name
        return components.url
    }
}

extension StageLibrary {
    /// 名前か ID でグループを探す（ID → 名前がぴったり同じ → 大文字小文字・全角半角・ひらがなカタカナの違いを除いて同じ、の順）
    public func windowSet(matching key: String) -> WindowSet? {
        Self.first(in: windowSets, matching: key, id: \.id, name: \.name)
    }

    /// 名前か ID でアプリの一覧を探す（グループと同じ順で探す）
    public func appSet(matching key: String) -> AppSet? {
        Self.first(in: appSets, matching: key, id: \.id, name: \.name)
    }

    private static func first<Item>(in items: [Item], matching key: String, id: (Item) -> UUID, name: (Item) -> String) -> Item? {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let uuid = UUID(uuidString: trimmed), let item = items.first(where: { id($0) == uuid }) { return item }
        if let item = items.first(where: { name($0) == trimmed }) { return item }
        let normalized = SearchMatcher.normalize(trimmed)
        return items.first { SearchMatcher.normalize(name($0)) == normalized }
    }
}
