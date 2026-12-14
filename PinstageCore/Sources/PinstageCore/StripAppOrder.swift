import Foundation

/// ウインドウバーに固定するアプリの順番。ウインドウの一覧とは別に保存する。
public struct StripAppOrder: Codable, Equatable, Sendable {
    public struct Group: Codable, Equatable, Identifiable, Sendable {
        public var id = UUID()
        public var name: String
        public var apps: [String] = []
    }

    public enum Section: Hashable, Sendable {
        case group(UUID)
        case ungrouped
        case unregistered
    }

    public enum Position: Equatable, Sendable {
        case first, last, before(String), after(String)
    }

    public enum DropAction: Equatable, Sendable {
        case window, windowInApp
        case app(String, Section, Position)
    }

    public private(set) var groups: [Group] = []
    public private(set) var ungrouped: [String] = []
    private static let key = "strip.appOrder"

    public var hasRegisteredApps: Bool {
        !ungrouped.isEmpty || groups.contains { !$0.apps.isEmpty }
    }

    public init() {}

    public init(defaults: UserDefaults) {
        self = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? Self()
    }

    public func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    public func section(of app: String) -> Section {
        if let group = groups.first(where: { $0.apps.contains(app) }) { return .group(group.id) }
        return ungrouped.contains(app) ? .ungrouped : .unregistered
    }

    public func apps(in section: Section) -> [String] {
        switch section {
        case .group(let id): groups.first { $0.id == id }?.apps ?? []
        case .ungrouped: ungrouped
        case .unregistered: []
        }
    }

    @discardableResult
    public mutating func addGroup(name: String, apps: [String] = []) -> UUID {
        let group = Group(name: name)
        groups.append(group)
        addApps(apps, toGroup: group.id)
        return group.id
    }

    /// すでにいるアプリの順番を保ち、新しいアプリを渡された順で末尾に足す。
    public mutating func addApps(_ apps: [String], toGroup id: UUID) {
        guard !apps.isEmpty, let index = groups.firstIndex(where: { $0.id == id }) else { return }
        let additions = Self.uniqueApps(apps, excluding: Set(groups[index].apps))
        remove(additions)
        groups[index].apps.append(contentsOf: additions)
    }

    public mutating func renameGroup(_ id: UUID, to name: String) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[index].name = name
    }

    public mutating func moveGroup(_ id: UUID, by offset: Int) {
        guard let index = groups.firstIndex(where: { $0.id == id }), groups.indices.contains(index + offset) else { return }
        let group = groups.remove(at: index)
        groups.insert(group, at: index + offset)
    }

    /// 表示中のグループ一覧上のドロップ位置に合わせてグループを移動する（未表示のグループの順番は保つ）。
    /// 移動するグループが visibleGroupIDs に含まれていない場合（別ディスプレイのバーからの移動など）も、指定位置へ挿入する。
    public mutating func moveGroup(_ id: UUID, toDropIndex dropIndex: Int, visibleGroupIDs: [UUID]) {
        guard (0...visibleGroupIDs.count).contains(dropIndex),
              let sourceIndex = groups.firstIndex(where: { $0.id == id }) else { return }
        if let fromVisible = visibleGroupIDs.firstIndex(of: id),
           dropIndex == fromVisible || dropIndex == fromVisible + 1 {
            return
        }
        let moved = groups.remove(at: sourceIndex)
        if dropIndex < visibleGroupIDs.count {
            let targetID = visibleGroupIDs[dropIndex]
            let targetIndex = groups.firstIndex(where: { $0.id == targetID }) ?? groups.endIndex
            groups.insert(moved, at: targetIndex)
        } else if let lastVisibleID = visibleGroupIDs.last,
                  let lastIndex = groups.firstIndex(where: { $0.id == lastVisibleID }) {
            groups.insert(moved, at: lastIndex + 1)
        } else {
            groups.append(moved)
        }
    }

    public mutating func removeGroup(_ id: UUID) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        ungrouped.append(contentsOf: groups.remove(at: index).apps)
    }

    public mutating func remove(_ app: String) {
        remove([app])
    }

    /// 指定した複数アプリの固定順・グループ所属をまとめて外す。
    public mutating func remove(_ apps: [String]) {
        let targets = Set(apps.filter { !$0.isEmpty })
        guard !targets.isEmpty else { return }
        ungrouped.removeAll { targets.contains($0) }
        for index in groups.indices { groups[index].apps.removeAll { targets.contains($0) } }
    }

    /// 指定したアプリのうち、グループに所属しているものだけをグループ未所属の固定順へ移す。
    public mutating func ungroup(_ apps: [String]) {
        let targets = Self.uniqueApps(apps)
            .filter {
                if case .group = section(of: $0) { return true }
                return false
            }
        guard !targets.isEmpty else { return }
        remove(targets)
        ungrouped.append(contentsOf: targets)
    }

    public mutating func move(_ app: String, to section: Section, at position: Position) {
        move([app], to: section, at: position)
    }

    /// 複数アプリを、渡された順番を保ったまま指定した所属と位置へまとめて移す。
    public mutating func move(_ apps: [String], to section: Section, at position: Position) {
        let unique = Self.uniqueApps(apps)
        guard !unique.isEmpty, section != .unregistered else { return }
        if case .group(let id) = section, !groups.contains(where: { $0.id == id }) { return }
        let movingSet = Set(unique)
        let current = self.apps(in: section)
        var destination = current.filter { !movingSet.contains($0) }
        let index: Int
        switch position {
        case .first: index = 0
        case .last: index = destination.count
        case .before(let anchor):
            guard let found = current.firstIndex(of: anchor) else { return }
            index = current.prefix(found).filter { !movingSet.contains($0) }.count
        case .after(let anchor):
            guard let found = current.firstIndex(of: anchor) else { return }
            index = current.prefix(found + 1).filter { !movingSet.contains($0) }.count
        }
        destination.insert(contentsOf: unique, at: index)
        remove(unique)
        switch section {
        case .group(let id):
            if let groupIndex = groups.firstIndex(where: { $0.id == id }) { groups[groupIndex].apps = destination }
        case .ungrouped: ungrouped = destination
        case .unregistered: break
        }
    }

    /// ドラッグ中に指定した所属と位置を、ウインドウ順かアプリ順の変更にする。
    public func dropAction(
        from: Int, to target: StripDropTarget, visibleApps: [String?], movingApps: [String] = []
    ) -> DropAction? {
        let index = target.index
        guard visibleApps.indices.contains(from), (0...visibleApps.count).contains(index) else { return nil }
        let app = visibleApps[from]
        let source = app.map(section(of:)) ?? .unregistered
        let before = index > 0 ? visibleApps[index - 1] : nil
        let after = index < visibleApps.count ? visibleApps[index] : nil
        let anchor = target.boundarySide == .previous || index == visibleApps.count ? before : after
        let destination = anchor.map(section(of:)) ?? .unregistered
        let noOp = ListReorder.isNoOp(from: from, dropIndex: index)
        if destination == .unregistered {
            return source == .unregistered && !noOp ? .window : nil
        }
        guard let app else { return nil }
        let movesOutsideDestination = movingApps.contains { section(of: $0) != destination }
        if !movesOutsideDestination && source == destination && (before == app || after == app) {
            return noOp ? nil : .windowInApp
        }
        // 他のアプリのウインドウが続く位置に、別のアプリを挟まない。
        if let before, before == after { return nil }
        let position: Position
        switch target.boundarySide {
        case .previous: position = .last
        case .following: position = .first
        case nil:
            guard let anchor, (!noOp || movesOutsideDestination) else { return nil }
            position = index < visibleApps.count ? .before(anchor) : .after(anchor)
        }
        return .app(app, destination, position)
    }

    /// 右クリックやドラッグなどのアプリグループ操作で対象にするアプリ一覧（重複なし・元の順番を保つ）。
    /// 操作した項目が複数選択に含まれていれば選択中の全アプリ、含まれていなければその項目だけのアプリを返す。
    public static func targetApps<ID: Equatable>(
        for clickedID: ID,
        app clickedApp: String?,
        in selection: [(id: ID, app: String?)]
    ) -> [String] {
        if selection.contains(where: { $0.id == clickedID }) {
            let apps = uniqueApps(selection.compactMap(\.app))
            if !apps.isEmpty { return apps }
        }
        guard let clickedApp, !clickedApp.isEmpty else { return [] }
        return [clickedApp]
    }

    private static func uniqueApps(_ apps: [String], excluding existing: Set<String> = []) -> [String] {
        var seen = existing
        return apps.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// 表示されるウインドウだけを、各アプリ内の順番を保って並べる。空のまとまりは返さない。
    public func sections<Window>(for windows: [Window], app: (Window) -> String?) -> [(section: Section, windows: [Window])] {
        guard hasRegisteredApps else { return windows.isEmpty ? [] : [(.unregistered, windows)] }
        let registered = Set(groups.flatMap(\.apps) + ungrouped)
        var byApp: [String: [Window]] = [:]
        var unregistered: [Window] = []
        for window in windows {
            if let id = app(window), registered.contains(id) {
                byApp[id, default: []].append(window)
            } else {
                unregistered.append(window)
            }
        }
        let ordered = groups.map { (Section.group($0.id), $0.apps) } + [(.ungrouped, ungrouped)]
        return (ordered.map { section, apps in (section, apps.flatMap { byApp[$0] ?? [] }) }
            + [(.unregistered, unregistered)]).filter { !$0.1.isEmpty }
    }
}
