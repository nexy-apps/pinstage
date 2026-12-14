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
        var seen = Set(groups[index].apps)
        let additions = apps.filter { !$0.isEmpty && seen.insert($0).inserted }
        for app in additions { remove(app) }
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

    public mutating func removeGroup(_ id: UUID) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        ungrouped.append(contentsOf: groups.remove(at: index).apps)
    }

    public mutating func remove(_ app: String) {
        ungrouped.removeAll { $0 == app }
        for index in groups.indices { groups[index].apps.removeAll { $0 == app } }
    }

    public mutating func move(_ app: String, to section: Section, at position: Position) {
        guard !app.isEmpty, section != .unregistered else { return }
        if case .group(let id) = section, !groups.contains(where: { $0.id == id }) { return }
        var destination = apps(in: section).filter { $0 != app }
        let index: Int
        switch position {
        case .first: index = 0
        case .last: index = destination.count
        case .before(let anchor):
            guard let found = destination.firstIndex(of: anchor) else { return }
            index = found
        case .after(let anchor):
            guard let found = destination.firstIndex(of: anchor) else { return }
            index = found + 1
        }
        destination.insert(app, at: index)
        remove(app)
        switch section {
        case .group(let id):
            if let index = groups.firstIndex(where: { $0.id == id }) { groups[index].apps = destination }
        case .ungrouped: ungrouped = destination
        case .unregistered: break
        }
    }

    /// ドラッグ中に指定した所属と位置を、ウインドウ順かアプリ順の変更にする。
    public func dropAction(from: Int, to target: StripDropTarget, visibleApps: [String?]) -> DropAction? {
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
        if source == destination && (before == app || after == app) {
            return noOp ? nil : .windowInApp
        }
        // 他のアプリのウインドウが続く位置に、別のアプリを挟まない。
        if let before, before == after { return nil }
        let position: Position
        switch target.boundarySide {
        case .previous: position = .last
        case .following: position = .first
        case nil:
            guard let anchor, !noOp else { return nil }
            position = index < visibleApps.count ? .before(anchor) : .after(anchor)
        }
        return .app(app, destination, position)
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
