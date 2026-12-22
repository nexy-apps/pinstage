import Testing
@testable import PinstageCore

/// 見本のウインドウは「アプリの 1 文字＋番号」（a1・a2 は同じアプリ A）。ディスプレイは表で渡す
@Suite("ウインドウの並べ替え（ディスプレイ・デスクトップをまたぐ並び）")
struct StripWindowOrderTests {
    private func rules(_ displays: [String: String] = [:], groups: Bool = true) -> StripWindowOrder<String> {
        StripWindowOrder(groupsSameApp: groups, app: Self.app, display: { displays[$0] })
    }

    private static func app(_ id: String) -> String? {
        id.first.map(String.init)
    }

    /// 画面に並ぶ順（同じアプリをまとめる）
    private static func shown(_ order: [String], _ isShown: (String) -> Bool = { _ in true }) -> [String] {
        RecentOrder.clustered(order.filter(isShown), app: app)
    }

    // MARK: - 一覧の中での並べ替え

    @Test("ほかのアプリの間へはまとめて動かし、同じアプリの中では順番を変える")
    func movesCluster() {
        let all = ["a1", "a2", "b1", "c1"]
        func move(_ from: Int, _ drop: Int) -> [String] { rules().moving(from: from, to: drop, visible: all, in: all) }
        // a2 を c1 の後ろへ → A がまとめて c1 の後ろへ
        #expect(move(1, 4) == ["b1", "c1", "a1", "a2"])
        // a1 を b1 と c1 の間へ → A がまとめて動く
        #expect(move(0, 3) == ["b1", "a1", "a2", "c1"])
        // a2 を a1 の前へ → A の中で入れ替わる
        #expect(move(1, 0) == ["a2", "a1", "b1", "c1"])
        // c1 を先頭へ → c1 だけ動く
        #expect(move(3, 0) == ["c1", "a1", "a2", "b1"])
        // 動かないところ・範囲の外に落としたら、そのまま
        #expect(move(2, 3) == all)
        #expect(move(0, 5) == all)
        #expect(move(4, 0) == all)
    }

    @Test("まとめていないときは、つかんだウインドウだけを動かす")
    func movesOnlyOneWithoutGrouping() {
        let all = ["a1", "a2", "b1", "c1"]
        #expect(rules(groups: false).moving(from: 0, to: 3, visible: all, in: all) == ["a2", "b1", "a1", "c1"])
    }

    @Test("ほかのデスクトップに同じアプリが離れてあっても、線の位置に並ぶ")
    func ignoresHiddenMates() {
        // x2 はほかのデスクトップにあり、見えているのは a1・x1・b1。b1 を先頭へ
        let order = rules().moving(from: 2, to: 0, visible: ["a1", "x1", "b1"], in: ["x2", "a1", "x1", "b1"])
        #expect(order == ["x2", "b1", "a1", "x1"])
    }

    @Test("アプリをまとめて動かすとき、同じディスプレイのほかのデスクトップのものは連れていき、別のディスプレイのものは動かさない")
    func bringsHiddenMatesOnSameDisplay() {
        let displays = ["a1": "左", "a2": "左", "a3": "右", "b1": "左", "c1": "右"]
        // 見えているのは左の a1・b1（a2 は左のほかのデスクトップ）。a1 を b1 の後ろへ
        let order = rules(displays).moving(from: 0, to: 2, visible: ["a1", "b1"], in: ["a2", "a3", "a1", "c1", "b1"])
        #expect(order == ["a3", "c1", "b1", "a2", "a1"])
    }

    @Test("離れて覚えているまとまりの先頭を後ろへ動かしても、アプリの位置は変わらない")
    func keepsClusterPlace() {
        // 画面には x1・x2・a1 と並んでいる。x1 を x2 の後ろへ
        let order = rules().moving(from: 0, to: 2, visible: ["x1", "x2", "a1"], in: ["x1", "a1", "x2"])
        #expect(Self.shown(order) == ["x2", "x1", "a1"])
    }

    @Test("複数のディスプレイをまとめて表示した一覧で並べ替えても、つかんでいないディスプレイの並びは変わらない")
    func keepsOtherDisplaysInCombinedList() {
        let displays = ["x2": "右", "b2": "右", "a1": "左", "x1": "左", "x3": "左"]
        // 画面には x2・x1・b2・a1 と並んでいる。右の b2 を末尾へ
        let moved = rules(displays).moving(from: 2, to: 4, visible: ["x2", "x1", "b2", "a1"], in: ["x2", "b2", "a1", "x1"])
        #expect(Self.shown(moved) == ["x2", "x1", "a1", "b2"])
        #expect(Self.shown(moved) { displays[$0] == "左" } == ["a1", "x1"])
        // 同じアプリの中で、左の x3 を右の x2 の前へ
        let within = rules(displays).moving(
            from: 2, to: 0, visible: ["x2", "x1", "x3", "b2", "a1"], in: ["x2", "b2", "a1", "x1", "x3"]
        )
        #expect(Self.shown(within) == ["x3", "x2", "x1", "b2", "a1"])
        #expect(Self.shown(within) { displays[$0] == "右" } == ["x2", "b2"])
    }

    // MARK: - ほかの一覧から持ってくる

    @Test("1 つだけ別のディスプレイへ移せて、残りの並びは変わらない")
    func movesOnlyOneToOtherDisplay() {
        // a1・a2・p1 は左、b1・c1 は右。a2 を右の b1 と c1 の間へ
        let displays = ["a1": "左", "a2": "左", "p1": "左", "b1": "右", "c1": "右", "a3": "右"]
        #expect(rules(displays).inserting(["a2"], on: "右", at: 1, visible: ["b1", "c1"], in: ["a1", "a2", "p1", "b1", "c1"])
            == ["a1", "p1", "b1", "a2", "c1"])
        // 右のほかのデスクトップにある a3 は連れていく
        #expect(rules(displays).inserting(["a2"], on: "右", at: 1, visible: ["b1", "c1"], in: ["a3", "a1", "a2", "p1", "b1", "c1"])
            == ["a1", "p1", "b1", "a2", "a3", "c1"])
    }

    @Test("行き先に同じアプリがあれば、そのまとまりに入る（離れて覚えていても、線の位置に並ぶ）")
    func insertsIntoCluster() {
        let visible = ["a1", "a2", "b1"]
        // まとまりの中・すぐ後ろ・すぐ前
        #expect(rules().inserting(["a3"], on: nil, at: 1, visible: visible, in: ["a3"] + visible) == ["a1", "a3", "a2", "b1"])
        #expect(rules().inserting(["a3"], on: nil, at: 2, visible: visible, in: visible + ["a3"]) == ["a1", "a2", "a3", "b1"])
        #expect(rules().inserting(["a3"], on: nil, at: 0, visible: visible, in: visible + ["a3"]) == ["a3", "a1", "a2", "b1"])
        let apart = rules().inserting(["a3"], on: nil, at: 2, visible: visible, in: ["a1", "b1", "a2", "a3"])
        #expect(Self.shown(apart) == ["a1", "a2", "a3", "b1"])
    }

    @Test("固定をやめたアプリのウインドウは、まとめて線の位置に入る。行き先が空・範囲の外なら、そのまま")
    func insertsUnregisteredApps() {
        let all = ["a1", "b1", "c1", "a2"]
        #expect(rules().inserting(["a1", "a2"], on: nil, at: 1, visible: ["b1", "c1"], in: all) == ["b1", "a1", "a2", "c1"])
        #expect(rules(groups: false).inserting(["a1", "a2"], on: nil, at: 2, visible: ["b1", "c1"], in: all) == ["b1", "c1", "a1", "a2"])
        #expect(rules().inserting(["a1"], on: nil, at: 0, visible: [], in: all) == all)
        #expect(rules().inserting(["a1"], on: nil, at: 3, visible: ["b1", "c1"], in: all) == all)
    }

    @Test("ディスプレイを移ったもの・新しいものだけを、同じアプリのとなりへ寄せる")
    func rejoins() {
        let displays = ["a1": "左", "b1": "右", "a2": "右", "c1": "右", "a3": "右"]
        let before = displays.filter { $0.key != "a3" }
        let order = ["a1", "a3", "b1", "a2", "c1"]
        #expect(rules(displays).rejoining(displaysBefore: before, in: order) == ["a1", "b1", "a2", "a3", "c1"])
        // 移ったものがない・初めて見る・まとめていないときは、そのまま
        #expect(rules(displays).rejoining(displaysBefore: displays, in: order) == order)
        #expect(rules(displays).rejoining(displaysBefore: [:], in: order) == order)
        #expect(rules(displays, groups: false).rejoining(displaysBefore: before, in: order) == order)
    }

    // MARK: - いろいろな並びで

    /// 種の決まった乱数（失敗したときに、同じ並びで確かめ直せるように）
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    /// 4 つのアプリのウインドウ 8 つを、2 つのディスプレイ・2 つのデスクトップに散らした並び
    private struct Sample {
        let order: [String]
        let displays: [String: String]
        /// 左のディスプレイの、いまのデスクトップに見えているか
        let isVisible: (String) -> Bool

        init(seed: UInt64) {
            var generator = SeededGenerator(state: seed)
            let ids = ["a", "b", "c", "d"].flatMap { app in (1...2).map { "\(app)\($0)" } }
            order = ids.shuffled(using: &generator)
            displays = Dictionary(uniqueKeysWithValues: ids.map { ($0, Bool.random(using: &generator) ? "左" : "右") })
            let current = Set(ids.filter { _ in Int.random(in: 0..<3, using: &generator) > 0 })
            isVisible = { [displays] in current.contains($0) && displays[$0] == "左" }
        }
    }

    @Test("どんな並びでも、並べ替えたものは線の位置に並び、別のディスプレイの並びは変わらない", arguments: 0..<300)
    func movesToLine(seed: Int) {
        let sample = Sample(seed: UInt64(seed))
        let rules = rules(sample.displays)
        let visible = Self.shown(sample.order, sample.isVisible)
        let keys = visible.map(Self.app)
        for from in visible.indices {
            for drop in 0...visible.count {
                let near = [drop - 1, drop].filter(visible.indices.contains).contains { keys[$0] == keys[from] }
                guard near || ListReorder.canDrop(at: drop, keys: keys, cluster: ListReorder.cluster(at: from, keys: keys)) else { continue }
                let order = rules.moving(from: from, to: drop, visible: visible, in: sample.order)
                // 同じアプリのとなりならつかんだものだけ、ほかのアプリの間なら同じアプリをまとめて、線の位置に入る
                let block = near ? [visible[from]] : visible.filter { Self.app($0) == keys[from] }
                let expected = visible.prefix(drop).filter { !block.contains($0) } + block + visible.dropFirst(drop).filter { !block.contains($0) }
                #expect(Self.shown(order, sample.isVisible) == expected, "\(sample.order) \(visible) \(from)→\(drop)")
                #expect(order.filter { sample.displays[$0] == "右" } == sample.order.filter { sample.displays[$0] == "右" })
                #expect(order.sorted() == sample.order.sorted())
            }
        }
    }

    @Test("どんな並びでも、まとめて表示した一覧で並べ替えて、つかんでいないディスプレイの並びは変わらない", arguments: 0..<300)
    func keepsOthersInCombinedList(seed: Int) {
        let sample = Sample(seed: UInt64(seed))
        let rules = rules(sample.displays)
        let visible = Self.shown(sample.order)
        for from in visible.indices {
            for drop in 0...visible.count {
                let order = rules.moving(from: from, to: drop, visible: visible, in: sample.order)
                let grabbed = visible[from]
                // ほかのアプリの間へ動かしたときは、一緒に動いた同じアプリを除いて比べる
                let near = [drop - 1, drop].filter(visible.indices.contains).contains { Self.app(visible[$0]) == Self.app(grabbed) }
                let others: (String) -> Bool = {
                    sample.displays[$0] != sample.displays[grabbed] && (near || Self.app($0) != Self.app(grabbed))
                }
                #expect(Self.shown(order, others) == Self.shown(sample.order, others), "\(sample.order) \(from)→\(drop)")
            }
        }
    }

    @Test("どんな並びでも、別のディスプレイへ移したものは線の位置に並び、読み直しても動かない", arguments: 0..<300)
    func insertsAtLine(seed: Int) {
        let sample = Sample(seed: UInt64(seed))
        let visible = Self.shown(sample.order, sample.isVisible)
        let keys = visible.map(Self.app)
        guard !visible.isEmpty else { return }
        for item in sample.order where sample.displays[item] == "右" {
            for drop in 0...visible.count where ListReorder.canInsert(at: drop, keys: keys, key: Self.app(item)) {
                var order = rules(sample.displays).inserting([item], on: "左", at: drop, visible: visible, in: sample.order)
                var after = sample.displays
                after[item] = "左"
                let expected = visible.prefix(drop) + [item] + visible.dropFirst(drop)
                let isShown: (String) -> Bool = { $0 == item || sample.isVisible($0) }
                #expect(Self.shown(order, isShown) == Array(expected), "\(sample.order) \(visible) \(item)→\(drop)")
                // ディスプレイを移ったあとの読み直し（rejoining）でも、線の位置のまま
                order = rules(after).rejoining(displaysBefore: sample.displays, in: order)
                #expect(Self.shown(order, isShown) == Array(expected), "読み直し \(sample.order) \(visible) \(item)→\(drop)")
                #expect(order.filter { after[$0] == "右" } == sample.order.filter { after[$0] == "右" })
            }
        }
    }
}
