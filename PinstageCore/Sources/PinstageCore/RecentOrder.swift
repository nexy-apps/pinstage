import Foundation

/// ウインドウバーのウインドウの並び（一度並べた順番は変えず、新しく開いたものを足す）
///
/// 新しいウインドウは、同じアプリのウインドウがあれば、その最後のすぐ後ろに入れる（同じアプリをとなりに並べる）。
/// なければ末尾に足す（ブラウザのタブと同じ）。
/// 「同じアプリをまとめる」（StripSettings.groupsSameApp）がオンなら、ウインドウバーに並べるときに、同じアプリをまとめる（clustered）。
/// 覚えている並びは、ディスプレイをまたいではまとめない（1 つだけ別のディスプレイへ移したウインドウが、落とした位置に並ぶように）。
/// オフなら、利用者がドラッグで離したものは、その位置のまま動かさない。
public enum RecentOrder {
    /// いまあるものに合わせる（なくなったものは除き、新しいものを足す）。
    /// 同じものは 1 つだけにする（同じウインドウが 2 回入っていても、最初の位置だけを残す）
    /// - Parameter app: ウインドウのアプリ（同じアプリをとなりに並べる。nil なら末尾に足す）
    public static func syncing<ID: Hashable>(_ order: [ID], with current: [ID], app: (ID) -> String? = { _ in nil }) -> [ID] {
        let currentSet = Set(current)
        var keptSet: Set<ID> = []
        let kept = order.filter { currentSet.contains($0) && keptSet.insert($0).inserted }
        let added = current.filter { !keptSet.contains($0) }
        return appending(added, to: kept, app: app)
    }

    /// ディスプレイを移ったもの・新しく開いたものを、移った先のディスプレイの、同じアプリのすぐ後ろへ寄せた並び。
    /// 前からそのディスプレイにあったものは動かさない。すでに同じアプリのとなりにあるもの（落とす位置を選んで移したもの）と、
    /// 移った先に同じアプリがないものは、その位置のまま
    /// - Parameters:
    ///   - moved: ディスプレイを移ったもの・新しく開いたもの
    ///   - display: いまあるディスプレイ（分からなければ nil で、動かさない）
    public static func rejoining<ID: Hashable>(_ moved: [ID], in order: [ID], app: (ID) -> String?, display: (ID) -> String?) -> [ID] {
        var result = order
        var settled = Set(order).subtracting(moved)
        for item in moved where result.contains(item) {
            defer { settled.insert(item) }
            guard let key = app(item), let place = display(item) else { continue }
            let isMate: (ID) -> Bool = { settled.contains($0) && display($0) == place && app($0) == key }
            // 移った先のディスプレイに並ぶものだけで、となりを見る
            let row = result.filter { $0 == item || (settled.contains($0) && display($0) == place) }
            guard row.contains(where: isMate), let index = row.firstIndex(of: item) else { continue }
            let neighbors = [index - 1, index + 1].filter(row.indices.contains).map { row[$0] }
            if neighbors.contains(where: isMate) { continue }
            result.removeAll { $0 == item }
            if let last = result.lastIndex(where: isMate) { result.insert(item, at: last + 1) }
        }
        return result
    }

    /// 同じアプリのものを、そのアプリがいちばん最初に出てくる位置にまとめた並び（アプリの中の順番・アプリどうしの順番は変えない）。
    /// アプリが分からないものは、それぞれその位置のまま
    public static func clustered<ID>(_ order: [ID], app: (ID) -> String?) -> [ID] {
        var clusters: [[ID]] = []
        var clusterOfApp: [String: Int] = [:]
        for item in order {
            if let key = app(item), let index = clusterOfApp[key] {
                clusters[index].append(item)
            } else {
                if let key = app(item) { clusterOfApp[key] = clusters.count }
                clusters.append([item])
            }
        }
        return clusters.flatMap { $0 }
    }

    /// 新しいものを足した並び。同じアプリのものがあれば、その最後のすぐ後ろに入れ、なければ末尾に足す。
    /// すでに並んでいるものは足さない（同じウインドウを 2 回並べない）
    public static func appending<ID: Hashable>(_ added: [ID], to base: [ID], app: (ID) -> String?) -> [ID] {
        var result = base
        var present = Set(base)
        for item in added where present.insert(item).inserted {
            if let key = app(item), let last = result.lastIndex(where: { app($0) == key }) {
                result.insert(item, at: last + 1)
            } else {
                result.append(item)
            }
        }
        return result
    }
}
