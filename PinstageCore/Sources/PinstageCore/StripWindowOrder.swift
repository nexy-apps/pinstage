/// ウインドウバー・スイッチャーでウインドウをドラッグしたとき、覚えている全体の並びをどう変えるか
///
/// 覚えている並びは、すべてのディスプレイ・デスクトップのウインドウを 1 本に並べたもので、同じアプリが離れていることもある。
/// 「同じアプリをまとめる」がオンなら、画面には、一覧ごとに同じアプリをまとめて並べる（RecentOrder.clustered）。
/// 並べ替えるときに全体をまとめ直すと、見えていないウインドウやほかのディスプレイの並びまで変わるので、
/// 動かすものだけを、見えている行を目印に入れ直す（動かさないものどうしの順番は変えない）。
public struct StripWindowOrder<ID: Hashable> {
    /// 同じアプリをまとめて並べているか
    private let groupsSameApp: Bool
    /// ウインドウのアプリ（分からなければ nil で、どれともまとめない）
    private let app: (ID) -> String?
    /// ウインドウのあるディスプレイ（分からないもの・ディスプレイを見分けないときは nil で、どのディスプレイのものとしても扱う）
    private let display: (ID) -> String?

    public init(groupsSameApp: Bool, app: @escaping (ID) -> String?, display: @escaping (ID) -> String?) {
        self.groupsSameApp = groupsSameApp
        self.app = app
        self.display = display
    }

    /// 一覧の中での並べ替え
    ///
    /// 同じアプリをまとめているときは、
    /// - 同じアプリのウインドウのとなりに落としたら、そのウインドウだけを動かす（アプリの中の順番を変える）
    /// - ほかのアプリの間に落としたら、見えている同じアプリのウインドウをまとめて動かす。
    ///   見えていないもの（ほかのデスクトップのウインドウ）も、同じディスプレイのものは一緒に動かす
    /// - Parameters:
    ///   - order: 覚えている全体の並び
    ///   - visible: 一覧に見えている行の並び（from・dropIndex は、この中での番号。dropIndex はその行の前で、visible.count なら最後の行の後ろ）
    public func moving(from: Int, to dropIndex: Int, visible: [ID], in order: [ID]) -> [ID] {
        guard visible.indices.contains(from), (0...visible.count).contains(dropIndex),
              !ListReorder.isNoOp(from: from, dropIndex: dropIndex)
        else { return order }
        let item = visible[from]
        guard groupsSameApp, let key = app(item) else {
            return ListReorder.movedSubset(all: order, visible: visible, from: from, dropIndex: dropIndex)
        }
        if let place = neighbor(of: key, at: dropIndex, in: visible) {
            return movingWithinApp(item, to: place, visible: visible, in: order)
        }
        let home = display(item)
        let shown = Set(visible)
        let block = order.filter { app($0) == key && (shown.contains($0) || isOn(home, $0)) }
        return ListReorder.inserted(block, all: order, visible: visible, dropIndex: dropIndex)
    }

    /// ほかの一覧から持ってきたもの（別のディスプレイから移したもの・固定をやめたもの）を、落とす位置に入れる
    ///
    /// 同じアプリをまとめているときは、行き先に見えている同じアプリがあれば、そのとなりに入れる。
    /// なければ、行き先のディスプレイの見えていない同じアプリ（ほかのデスクトップのウインドウ）も一緒に動かす
    /// - Parameters:
    ///   - items: 入れるもの（この順番のまま、まとめて入れる）
    ///   - home: 行き先のディスプレイ
    ///   - visible: 行き先に見えている行の並び（入れるものは含めない）
    public func inserting(_ items: [ID], on home: String?, at dropIndex: Int, visible: [ID], in order: [ID]) -> [ID] {
        guard groupsSameApp, (0...visible.count).contains(dropIndex) else {
            return ListReorder.inserted(items, all: order, visible: visible, dropIndex: dropIndex)
        }
        let apps = Set(items.compactMap(app))
        if apps.count == 1, let key = apps.first, let place = neighbor(of: key, at: dropIndex, in: visible) {
            return Self.placing(items, place, in: order)
        }
        let shown = Set(visible), shownApps = Set(visible.compactMap(app)), moving = Set(items)
        let companions = order.filter { other in
            guard !moving.contains(other), !shown.contains(other), let key = app(other) else { return false }
            return apps.contains(key) && !shownApps.contains(key) && isOn(home, other)
        }
        return ListReorder.inserted(items + companions, all: order, visible: visible, dropIndex: dropIndex)
    }

    /// ディスプレイを移ったウインドウ・新しいウインドウを、いまのディスプレイの同じアプリのとなりへ寄せる（RecentOrder.rejoining）。
    /// 寄せないと、まとめて並べるときに、前からあったほうが新しいウインドウの位置へ引き寄せられて動いてしまう
    /// - Parameter previous: 前に見たときの、ウインドウのあるディスプレイ
    public func rejoining(displaysBefore previous: [ID: String], in order: [ID]) -> [ID] {
        guard groupsSameApp, !previous.isEmpty else { return order }
        let moved = order.filter { display($0) != nil && display($0) != previous[$0] }
        return RecentOrder.rejoining(moved, in: order, app: app, display: display)
    }

    // MARK: - 同じアプリのとなりへ入れる

    /// 入れる位置の目印（その行のすぐ前か、すぐ後ろ）
    private enum Place {
        case before(ID), after(ID)
    }

    /// 落とす位置のすぐ前後に、そのアプリの行があれば、その行を目印にする
    private func neighbor(of key: String, at dropIndex: Int, in visible: [ID]) -> Place? {
        if dropIndex > 0, app(visible[dropIndex - 1]) == key { return .after(visible[dropIndex - 1]) }
        if dropIndex < visible.count, app(visible[dropIndex]) == key { return .before(visible[dropIndex]) }
        return nil
    }

    private static func placing(_ items: [ID], _ place: Place, in order: [ID]) -> [ID] {
        let moving = Set(items)
        var result = order.filter { !moving.contains($0) }
        let index: Int? = switch place {
        case .before(let id): result.firstIndex(of: id)
        case .after(let id): result.firstIndex(of: id).map { $0 + 1 }
        }
        guard let index else { return order }
        result.insert(contentsOf: items, at: index)
        return result
    }

    /// 同じアプリの中で、1 つだけを動かす
    private func movingWithinApp(_ item: ID, to place: Place, visible: [ID], in order: [ID]) -> [ID] {
        // 見えている同じアプリの行の場所は変えずに、順番だけを入れ替える（先頭のものを後ろへ動かしても、アプリの位置が変わらない）
        let key = app(item), shown = Set(visible)
        let isMate: (ID) -> Bool = { shown.contains($0) && app($0) == key }
        var mates = Self.placing([item], place, in: order.filter(isMate)).makeIterator()
        let swapped = order.map { isMate($0) ? mates.next() ?? $0 : $0 }
        // 複数のディスプレイのウインドウが混ざった一覧で、つかんでいないディスプレイの並びまで変わるなら、つかんだものだけを動かす
        let home = display(item)
        let others = Set(order.compactMap(display)).subtracting([home].compactMap { $0 })
        let keepsOthers = others.allSatisfy { other in
            [order, order.filter(shown.contains)].allSatisfy { row in
                let members = Set(row.filter { display($0) == other })
                return RecentOrder.clustered(order.filter(members.contains), app: app)
                    == RecentOrder.clustered(swapped.filter(members.contains), app: app)
            }
        }
        return keepsOthers ? swapped : Self.placing([item], place, in: order)
    }

    /// そのディスプレイのものとして扱うか（どこにあるか分からないものは、どのディスプレイのものとしても扱う）
    private func isOn(_ home: String?, _ id: ID) -> Bool {
        guard let place = display(id) else { return true }
        return place == home
    }
}
