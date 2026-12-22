import Foundation

/// ウインドウバーに固定するアプリの順番。ウインドウの一覧とは別に保存する。
///
/// アプリグループと、単独で固定したアプリ（グループに入れず、並び順だけ決めたもの）を、1 本の並びに混ぜて持つ。
/// どちらにも入っていないアプリは「固定なし」で、いつも最後に並べる
public struct StripAppOrder: Equatable, Sendable {
    public struct Group: Codable, Equatable, Identifiable, Sendable {
        public var id = UUID()
        public var name: String
        public var apps: [String] = []
    }

    /// アプリの所属
    public enum Section: Hashable, Sendable {
        case group(UUID)
        /// 単独で固定
        case solo
        /// 固定なし
        case unregistered
    }

    /// 並びの 1 つ分
    public enum Item: Equatable, Identifiable, Sendable {
        case group(Group)
        /// 単独で固定したアプリ
        case app(String)

        public var id: ItemID {
            switch self {
            case .group(let group): .group(group.id)
            case .app(let app): .app(app)
            }
        }
    }

    public enum ItemID: Hashable, Sendable {
        case group(UUID)
        case app(String)
    }

    /// 表示するときのまとまりの見分け。単独で固定したアプリは、続いているものを 1 つにまとめる
    /// （グループの間ごとに 1 つできるので、すぐ前に見えているグループで見分ける。先頭なら nil）
    public enum SpanID: Hashable, Sendable {
        case group(UUID)
        case solo(after: UUID?)
        case unregistered

        /// 固定したアプリのまとまりか
        public var isFixed: Bool { self != .unregistered }
    }

    public enum Position: Equatable, Sendable {
        case first, last, before(String), after(String)
        /// グループの枠のすぐ外（単独で固定するときだけ）
        case beforeGroup(UUID), afterGroup(UUID)
    }

    public enum DropAction: Equatable, Sendable {
        case window, windowInApp
        case app(String, Section, Position)
        /// 固定をやめる
        case unregister
    }

    public private(set) var items: [Item] = []
    private static let key = "strip.appOrder"

    public var groups: [Group] {
        items.compactMap { if case .group(let group) = $0 { group } else { nil } }
    }

    /// 単独で固定したアプリ（並びの順）
    public var soloApps: [String] {
        items.compactMap { if case .app(let app) = $0 { app } else { nil } }
    }

    public var hasRegisteredApps: Bool {
        items.contains { item in
            switch item {
            case .group(let group): !group.apps.isEmpty
            case .app: true
            }
        }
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
        for item in items {
            switch item {
            case .group(let group) where group.apps.contains(app): return .group(group.id)
            case .app(app): return .solo
            default: continue
            }
        }
        return .unregistered
    }

    public func apps(in section: Section) -> [String] {
        switch section {
        case .group(let id): groups.first { $0.id == id }?.apps ?? []
        case .solo: soloApps
        case .unregistered: []
        }
    }

    private func index(of id: ItemID) -> Int? {
        items.firstIndex { $0.id == id }
    }

    /// グループの中身を変える（なければ何もしない）
    private mutating func updateGroup(_ id: UUID, _ change: (inout Group) -> Void) {
        guard let index = index(of: .group(id)), case .group(var group) = items[index] else { return }
        change(&group)
        items[index] = .group(group)
    }

    /// 新しいグループは、最後のグループのすぐ後ろに足す（グループがなければ先頭）。
    @discardableResult
    public mutating func addGroup(name: String, apps: [String] = []) -> UUID {
        let group = Group(name: name)
        let last = items.lastIndex { if case .group = $0 { true } else { false } }
        items.insert(.group(group), at: last.map { $0 + 1 } ?? 0)
        addApps(apps, toGroup: group.id)
        return group.id
    }

    /// すでにいるアプリの順番を保ち、新しいアプリを渡された順で末尾に足す。
    public mutating func addApps(_ apps: [String], toGroup id: UUID) {
        guard !apps.isEmpty, index(of: .group(id)) != nil else { return }
        let additions = Self.uniqueApps(apps, excluding: Set(self.apps(in: .group(id))))
        remove(additions)
        updateGroup(id) { $0.apps.append(contentsOf: additions) }
    }

    /// 位置を決めずに所属だけを変える（グループの見出しや、下の帯の落とし先に落としたとき）。すでにそこにいるアプリは動かさない。
    public mutating func assign(_ apps: [String], to section: Section) {
        switch section {
        case .group(let id): addApps(apps, toGroup: id)
        case .solo: move(apps.filter { self.section(of: $0) != .solo }, to: .solo, at: .last)
        case .unregistered: remove(apps)
        }
    }

    public mutating func renameGroup(_ id: UUID, to name: String) {
        updateGroup(id) { $0.name = name }
    }

    /// 並びの中で、グループか単独で固定したアプリを 1 つ分ずらす（設定の上下のボタン）。
    public mutating func moveItem(_ id: ItemID, by offset: Int) {
        guard let index = index(of: id), items.indices.contains(index + offset) else { return }
        let item = items.remove(at: index)
        items.insert(item, at: index + offset)
    }

    /// 表示中の並び（グループと単独で固定したアプリ）の落とす位置へ移動する（未表示のものの順番は保つ）。
    /// 移動するものが visible に含まれていない場合（別ディスプレイのバーからの移動など）も、指定位置へ挿入する。
    public mutating func moveItem(_ id: ItemID, toDropIndex dropIndex: Int, visible: [ItemID]) {
        guard (0...visible.count).contains(dropIndex), let sourceIndex = index(of: id) else { return }
        if let from = visible.firstIndex(of: id), ListReorder.isNoOp(from: from, dropIndex: dropIndex) { return }
        let moved = items.remove(at: sourceIndex)
        if dropIndex < visible.count {
            items.insert(moved, at: index(of: visible[dropIndex]) ?? items.endIndex)
        } else if let last = visible.last, let lastIndex = index(of: last) {
            items.insert(moved, at: lastIndex + 1)
        } else {
            items.append(moved)
        }
    }

    /// グループをなくす。中のアプリは、同じ場所に単独で固定して残す。
    public mutating func removeGroup(_ id: UUID) {
        guard let index = index(of: .group(id)) else { return }
        items.replaceSubrange(index...index, with: apps(in: .group(id)).map(Item.app))
    }

    public mutating func remove(_ app: String) {
        remove([app])
    }

    /// 指定した複数アプリの固定順・グループ所属をまとめて外す。
    public mutating func remove(_ apps: [String]) {
        let targets = Set(apps.filter { !$0.isEmpty })
        guard !targets.isEmpty else { return }
        items = items.compactMap { item in
            switch item {
            case .app(let app): return targets.contains(app) ? nil : item
            case .group(var group):
                group.apps.removeAll { targets.contains($0) }
                return .group(group)
            }
        }
    }

    /// 指定したアプリのうち、グループに所属しているものだけを、元のグループのすぐ後ろに単独で固定する。
    public mutating func ungroup(_ apps: [String]) {
        let targets = Self.uniqueApps(apps)
        for group in groups {
            move(targets.filter { group.apps.contains($0) }, to: .solo, at: .afterGroup(group.id))
        }
    }

    public mutating func move(_ app: String, to section: Section, at position: Position) {
        move([app], to: section, at: position)
    }

    /// 複数アプリを、渡された順番を保ったまま指定した所属と位置へまとめて移す。
    public mutating func move(_ apps: [String], to section: Section, at position: Position) {
        let unique = Self.uniqueApps(apps)
        guard !unique.isEmpty else { return }
        switch section {
        case .group(let id):
            guard index(of: .group(id)) != nil,
                  let index = Self.insertionIndex(in: self.apps(in: section).map(ItemID.app), at: position, moving: unique) else { return }
            remove(unique)
            updateGroup(id) { $0.apps.insert(contentsOf: unique, at: index) }
        case .solo:
            guard let index = Self.insertionIndex(in: items.map(\.id), at: position, moving: unique) else { return }
            remove(unique)
            items.insert(contentsOf: unique.map(Item.app), at: index)
        case .unregistered: return
        }
    }

    /// 動かすものを取り除いたあとの並びでの、差し込む位置（基準がなければ nil）
    private static func insertionIndex(in current: [ItemID], at position: Position, moving: [String]) -> Int? {
        let movingIDs = Set(moving.map(ItemID.app))
        func remaining(upTo end: Int) -> Int { current.prefix(end).filter { !movingIDs.contains($0) }.count }
        switch position {
        case .first: return 0
        case .last: return remaining(upTo: current.count)
        case .before(let app): return current.firstIndex(of: .app(app)).map { remaining(upTo: $0) }
        case .after(let app): return current.firstIndex(of: .app(app)).map { remaining(upTo: $0 + 1) }
        case .beforeGroup(let id): return current.firstIndex(of: .group(id)).map { remaining(upTo: $0) }
        case .afterGroup(let id): return current.firstIndex(of: .group(id)).map { remaining(upTo: $0 + 1) }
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
        if target.boundarySide == .between {
            // グループの枠の外。となりのグループやアプリを目印に、単独で固定する
            guard let app, let position = soloPosition(before: after, after: before) else { return nil }
            if source == .solo, !movingApps.contains(where: { $0 != app }), before == app || after == app {
                return noOp ? nil : .windowInApp
            }
            return .app(app, .solo, position)
        }
        let movesOutsideDestination = movingApps.contains { section(of: $0) != destination }
        if destination == .unregistered {
            if source != .unregistered || movesOutsideDestination { return .unregister }
            return noOp ? nil : .window
        }
        guard let app else { return nil }
        if !movesOutsideDestination && source == destination && (before == app || after == app) {
            return noOp ? nil : .windowInApp
        }
        // 他のアプリのウインドウが続く位置に、別のアプリを挟まない。
        if let before, before == after { return nil }
        let position: Position
        // 単独で固定したアプリはグループの間ごとに分かれるので、端ではなく、となりのアプリを目印にする
        switch target.boundarySide {
        case .previous: position = destination == .solo ? before.map(Position.after) ?? .last : .last
        case .following: position = destination == .solo ? after.map(Position.before) ?? .first : .first
        case .between, nil:
            guard let anchor, (!noOp || movesOutsideDestination) else { return nil }
            position = index < visibleApps.count ? .before(anchor) : .after(anchor)
        }
        return .app(app, destination, position)
    }

    /// グループの枠の外に落とすときの位置（すぐ後ろの固定したもの、なければすぐ前の固定したものを目印にする）
    private func soloPosition(before next: String?, after previous: String?) -> Position? {
        if let next {
            switch section(of: next) {
            case .group(let id): return .beforeGroup(id)
            case .solo: return .before(next)
            case .unregistered: break
            }
        }
        guard let previous else { return nil }
        return switch section(of: previous) {
        case .group(let id): .afterGroup(id)
        case .solo: .after(previous)
        case .unregistered: nil
        }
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
    /// 単独で固定したアプリは、間に見えているグループがなければ 1 つのまとまりにする。
    public func sections<Window>(for windows: [Window], app: (Window) -> String?) -> [(id: SpanID, windows: [Window])] {
        guard hasRegisteredApps else { return windows.isEmpty ? [] : [(.unregistered, windows)] }
        let registered = Set(groups.flatMap(\.apps) + soloApps)
        var byApp: [String: [Window]] = [:]
        var unregistered: [Window] = []
        for window in windows {
            if let id = app(window), registered.contains(id) {
                byApp[id, default: []].append(window)
            } else {
                unregistered.append(window)
            }
        }
        var result: [(id: SpanID, windows: [Window])] = []
        var previousGroup: UUID?
        for item in items {
            switch item {
            case .group(let group):
                let windows = group.apps.flatMap { byApp[$0] ?? [] }
                guard !windows.isEmpty else { continue }
                result.append((.group(group.id), windows))
                previousGroup = group.id
            case .app(let app):
                guard let windows = byApp[app] else { continue }
                if let last = result.indices.last, result[last].id == .solo(after: previousGroup) {
                    result[last].windows += windows
                } else {
                    result.append((.solo(after: previousGroup), windows))
                }
            }
        }
        if !unregistered.isEmpty { result.append((.unregistered, unregistered)) }
        return result
    }
}

/// 保存の形。前のアプリに戻しても読めるよう、グループと単独のアプリを分けた一覧（groups・ungrouped）も書き、混ぜた順番を sequence に足す。
/// sequence がないデータ（混ぜた並びに対応する前に保存したもの）は、前と同じ見た目になるよう、グループのあとに単独のアプリを並べる
extension StripAppOrder: Codable {
    private enum CodingKeys: String, CodingKey { case groups, ungrouped, sequence }

    /// 並びの 1 つ分（どちらか片方だけが入る）
    private struct Entry: Codable {
        var group: UUID?
        var app: String?
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let groups = try container.decode([Group].self, forKey: .groups).map(Item.group)
        let apps = try container.decode([String].self, forKey: .ungrouped).map(Item.app)
        var rest = groups + apps
        for entry in try container.decodeIfPresent([Entry].self, forKey: .sequence) ?? [] {
            guard let id = entry.group.map(ItemID.group) ?? entry.app.map(ItemID.app),
                  let index = rest.firstIndex(where: { $0.id == id }) else { continue }
            items.append(rest.remove(at: index))
        }
        items += rest
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(groups, forKey: .groups)
        try container.encode(soloApps, forKey: .ungrouped)
        try container.encode(items.map { item in
            switch item {
            case .group(let group): Entry(group: group.id)
            case .app(let app): Entry(app: app)
            }
        }, forKey: .sequence)
    }
}
