import Foundation

/// 登録したアプリの一覧（あるデスクトップのウインドウバーに並んでいたアプリ）
///
/// どのデスクトップで呼び出しても、一覧のアプリをそのデスクトップに揃える（起動していなければ起動する）。
/// ウインドウではなくアプリで覚えるので、同じアプリのウインドウがいくつあっても 1 つに数える。
/// グループとは別のもので、並べ方・ディスプレイ・出すデスクトップは持たない。
public struct AppSet: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    /// 登録したアプリ（ウインドウバーで先に出てきた順）
    public var apps: [App]

    public init(id: UUID = UUID(), name: String, apps: [App]) {
        self.id = id
        self.name = name
        self.apps = apps
    }

    /// 一覧の中の 1 つのアプリ
    public struct App: Codable, Equatable, Hashable, Sendable {
        public var bundleID: String
        /// 登録したときのアプリの名前（アプリを消したあとも、一覧に名前を出せるように）
        public var name: String

        public init(bundleID: String, name: String) {
            self.bundleID = bundleID
            self.name = name
        }
    }

    /// ウインドウバーに並んでいるウインドウから、登録するアプリを決める
    ///
    /// - ウインドウバーで先に出てきた順に、同じアプリは 1 つにまとめる
    /// - 識別名（bundle ID）のないアプリと、excluding のアプリ（Pinstage 自身など）は入れない
    /// - Parameters:
    ///   - windows: ウインドウバーの並び順のウインドウ（アプリの識別名と名前）
    ///   - excluding: 入れないアプリの識別名
    public static func apps(from windows: [(bundleID: String?, appName: String)], excluding: Set<String>) -> [App] {
        var seen = Set<String>()
        return windows.compactMap { window in
            guard let bundleID = window.bundleID, !excluding.contains(bundleID), seen.insert(bundleID).inserted else { return nil }
            return App(bundleID: bundleID, name: window.appName)
        }
    }
}

/// アプリの一覧を呼び出したとき、アプリごとに何をするか
public enum AppSetRecall {
    public enum Action: Equatable, Sendable {
        /// 起動していないので起動する（ウインドウは、いまのデスクトップに出る）
        case launch
        /// 起動しているが、ウインドウが 1 つもないので、ウインドウを開き直すよう頼む（いまのデスクトップに出る）
        case reopen
        /// もう、呼び出したデスクトップにウインドウがある（すべてのデスクトップに割り当てたもの・しまってあるものも含む）
        case present
        /// 起動していて、ウインドウはほかのデスクトップにだけある（ほかのアプリのウインドウは、いまのデスクトップへ連れてこられない）
        case elsewhere
    }

    /// アプリの状態から、することを決める
    /// - Parameters:
    ///   - isRunning: 起動しているか
    ///   - hasWindowHere: 呼び出したデスクトップのウインドウバーに、そのアプリのウインドウが並んでいるか
    ///   - hasWindowAnywhere: どこかのデスクトップに、そのアプリのウインドウがあるか
    public static func action(isRunning: Bool, hasWindowHere: Bool, hasWindowAnywhere: Bool) -> Action {
        guard isRunning else { return .launch }
        if hasWindowHere { return .present }
        return hasWindowAnywhere ? .elsewhere : .reopen
    }
}

extension StageLibrary {
    public func appSet(id: UUID) -> AppSet? {
        appSets.first { $0.id == id }
    }

    /// アプリの一覧を足す（名前が空なら「アプリ一覧 1」のような仮の名前）。足した一覧を返す
    /// - Parameter defaultPrefix: 仮の名前の頭（アプリの側で、画面の言語に訳したもの）
    @discardableResult
    public mutating func addAppSet(name: String?, defaultPrefix: SavedItemNaming.Prefix, apps: [AppSet.App]) -> AppSet {
        let set = AppSet(
            name: name.flatMap(SavedItemNaming.normalized) ?? nextAppSetName(prefix: defaultPrefix),
            apps: apps
        )
        appSets.append(set)
        return set
    }

    /// 仮の名前（アプリ一覧 1・アプリ一覧 2 …）
    public func nextAppSetName(prefix: SavedItemNaming.Prefix) -> String {
        SavedItemNaming.nextName(prefix: prefix, existing: appSets.map(\.name))
    }

    /// 一覧のアプリを入れ替える（名前と並び順はそのまま）。入れ替えたら true
    @discardableResult
    public mutating func setApps(_ apps: [AppSet.App], ofAppSet id: UUID) -> Bool {
        guard let index = appSets.firstIndex(where: { $0.id == id }) else { return false }
        appSets[index].apps = apps
        return true
    }

    /// 一覧の名前を変える（空の名前には変えない）。変えたら true
    @discardableResult
    public mutating func renameAppSet(_ id: UUID, to name: String) -> Bool {
        guard let name = SavedItemNaming.normalized(name), let index = appSets.firstIndex(where: { $0.id == id }) else { return false }
        appSets[index].name = name
        return true
    }

    public mutating func removeAppSet(_ id: UUID) {
        appSets.removeAll { $0.id == id }
    }
}
