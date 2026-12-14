import CoreGraphics
import Foundation
import Testing
@testable import PinstageCore

@Suite("型の編集")
struct LayoutEditingTests {
    let rect = UnitRect(x: 0.2, y: 0.2, width: 0.4, height: 0.4)

    @Test("動かすときは目盛りに合わせ、ステージの外へ出さない")
    func move() {
        let moved = LayoutEditing.moved(rect, dx: 0.12, dy: 0, step: 0.05)
        #expect(abs(moved.x - 0.3) < 1e-9)
        let far = LayoutEditing.moved(rect, dx: 5, dy: -5, step: nil)
        #expect(far.x == 0.6)
        #expect(far.y == 0)
    }

    @Test("右下の角で大きくし、左上の角は動かさない")
    func resizeBottomRight() {
        let resized = LayoutEditing.resized(rect, corner: .bottomRight, dx: 0.1, dy: 0.1, step: nil)
        #expect(resized.x == 0.2)
        #expect(abs(resized.width - 0.5) < 1e-9)
        #expect(abs(resized.height - 0.5) < 1e-9)
    }

    @Test("左上の角で動かすと、右下の角はそのまま")
    func resizeTopLeft() {
        let resized = LayoutEditing.resized(rect, corner: .topLeft, dx: -0.1, dy: -0.1, step: nil)
        #expect(abs(resized.x - 0.1) < 1e-9)
        #expect(abs((resized.x + resized.width) - 0.6) < 1e-9)
    }

    @Test("小さくしすぎない・ステージの外へは広げない")
    func resizeLimits() {
        let tiny = LayoutEditing.resized(rect, corner: .bottomRight, dx: -1, dy: -1, step: nil)
        #expect(abs(tiny.width - LayoutEditing.minimumSize) < 1e-9)
        let huge = LayoutEditing.resized(rect, corner: .bottomRight, dx: 5, dy: 5, step: nil)
        #expect(abs((huge.x + huge.width) - 1) < 1e-9)
    }

    @Test("最前面・最背面へ移す")
    func reorder() {
        let a = UnitRect(x: 0, y: 0, width: 0.1, height: 0.1)
        let b = UnitRect(x: 0.5, y: 0, width: 0.1, height: 0.1)
        let c = UnitRect(x: 0.8, y: 0, width: 0.1, height: 0.1)
        let front = LayoutEditing.reordered([a, b, c], index: 0, toFront: true)
        #expect(front.slots == [b, c, a])
        #expect(front.index == 2)
        let back = LayoutEditing.reordered([a, b, c], index: 2, toFront: false)
        #expect(back.slots == [c, a, b])
        #expect(back.index == 0)
    }
}

@Suite("ショートカット")
struct ShortcutTests {
    @Test("初期設定はグループが ⌃⌥1〜9、ストリップが ⌃⌥S")
    func defaults() {
        let bindings = ShortcutBindings.defaults
        #expect(bindings.shortcut(for: .windowSet1)?.displayString == "⌃⌥1")
        #expect(bindings.shortcut(for: .windowSet9)?.displayString == "⌃⌥9")
        #expect(bindings.shortcut(for: .toggleStrip)?.displayString == "⌃⌥S")
        #expect(bindings.shortcut(for: .desktopList)?.displayString == "⌥⇥")
        #expect(bindings.shortcut(for: .saveStageAsWindowSet) == nil)
    }

    @Test("同じキーをほかの操作に割り当てると、前の操作から外す")
    func conflict() {
        var bindings = ShortcutBindings.defaults
        let key = bindings.shortcut(for: .windowSet1)!
        let removed = bindings.set(key, for: .saveStageAsWindowSet)
        #expect(removed == .windowSet1)
        #expect(bindings.shortcut(for: .windowSet1) == nil)
        #expect(bindings.shortcut(for: .saveStageAsWindowSet) == key)
    }

    @Test("外したものは、保存して読み戻しても外れたまま")
    func persistence() throws {
        let suite = "PinstageTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(ShortcutBindings(defaults: defaults) == .defaults)
        var bindings = ShortcutBindings.defaults
        bindings.set(nil, for: .windowSet2)
        bindings.save(to: defaults)
        let loaded = ShortcutBindings(defaults: defaults)
        #expect(loaded.shortcut(for: .windowSet2) == nil)
        #expect(loaded.shortcut(for: .windowSet1) == bindings.shortcut(for: .windowSet1))
    }

    @Test("⌘・⌥・⌃ のどれかがないキーは割り当てない")
    func requiredModifier() {
        #expect(!Shortcut(keyCode: 1, modifiers: ShortcutModifier.shift.carbonValue, key: "S").hasRequiredModifier)
        #expect(Shortcut(keyCode: 1, modifiers: ShortcutModifier.command.carbonValue, key: "S").hasRequiredModifier)
    }
}

@Suite("サムネイルのウインドウの照合")
struct CaptureWindowMatcherTests {
    typealias W = CaptureWindowMatcher.Window

    @Test("同じアプリで名前が同じものを選ぶ")
    func title() {
        let result = CaptureWindowMatcher.match(
            [W(pid: 1, title: "資料", frame: CGRect(x: 0, y: 0, width: 100, height: 100))],
            candidates: [
                W(pid: 1, title: "別", frame: CGRect(x: 0, y: 0, width: 100, height: 100)),
                W(pid: 1, title: "資料", frame: CGRect(x: 300, y: 0, width: 100, height: 100)),
            ]
        )
        #expect(result == [1])
    }

    @Test("名前が分からない（空の）ときは、位置で照らし合わせる（空どうしを同じ名前とみなさない）")
    func unknownTitle() {
        let result = CaptureWindowMatcher.match(
            [W(pid: 1, title: "", frame: CGRect(x: 0, y: 0, width: 100, height: 100)),
             W(pid: 1, title: "", frame: CGRect(x: 500, y: 0, width: 100, height: 100))],
            candidates: [W(pid: 1, title: "", frame: CGRect(x: 500, y: 0, width: 100, height: 100))]
        )
        #expect(result == [nil, 0])
    }

    @Test("名前が違っても、枠がほぼ同じなら同じウインドウ。ほかのアプリは選ばない")
    func frame() {
        let result = CaptureWindowMatcher.match(
            [W(pid: 1, title: "", frame: CGRect(x: 10, y: 10, width: 200, height: 200)),
             W(pid: 2, title: "x", frame: CGRect(x: 0, y: 0, width: 50, height: 50))],
            candidates: [
                W(pid: 1, title: "名前", frame: CGRect(x: 12, y: 10, width: 200, height: 200)),
                W(pid: 3, title: "x", frame: CGRect(x: 0, y: 0, width: 50, height: 50)),
            ]
        )
        #expect(result == [0, nil])
    }
}

@Suite("ディスプレイごとのステージ")
struct StageBoardTests {
    @Test("あるディスプレイのステージに入れると、ほかのディスプレイのステージから外れる")
    func exclusive() {
        var board = StageBoard<String>()
        board.update(on: "A") { $0.selection.replace(with: ["x", "y"]) }
        board.update(on: "B") { $0.selection.add("x") }
        #expect(board.stage(on: "A").selection.members == ["y"])
        #expect(board.stage(on: "B").selection.members == ["x"])
    }

    @Test("ウインドウが外れたほかのディスプレイを返す（外れなければ返さない）")
    func reportsPrunedDisplays() {
        var board = StageBoard<String>()
        board.update(on: "A") { $0.selection.replace(with: ["x", "y"]) }
        board.update(on: "C") { $0.selection.replace(with: ["z"]) }
        #expect(board.update(on: "B") { $0.selection.add("x") } == ["A"])
        #expect(board.update(on: "B") { $0.selection.add("w") } == [])
        // 外れて空になったディスプレイも返す
        #expect(board.update(on: "B") { $0.selection.replace(with: ["y", "z"]) } == ["A", "C"])
        #expect(board.stage(on: "A").selection.members.isEmpty)
    }

    @Test("並べ方はディスプレイごとに持つ")
    func layoutPerDisplay() {
        var board = StageBoard<String>()
        board.update(on: "A") { $0.layout = .builtIn(.rows) }
        #expect(board.stage(on: "A").layout == .builtIn(.rows))
        #expect(board.stage(on: "B").layout == .builtIn(.auto))
    }

    @Test("組み合わせ内のウインドウを使い始めたら、複数の選択を解いて、そのウインドウだけを選ぶ（並べ方はそのまま）")
    func focusWithinStage() {
        var board = StageBoard<String>()
        board.update(on: "A") {
            $0.selection.replace(with: ["a1", "b1"])
            $0.layout = .builtIn(.rows)
        }
        let changed = board.followFocus(of: "a1", on: "A")
        #expect(changed)
        #expect(board.stage(on: "A").selection.members == ["a1"])
        #expect(board.stage(on: "A").layout == .builtIn(.rows))
    }

    @Test("すでにそのウインドウだけを選んでいれば、何もしない")
    func focusOnOnlySelected() {
        var board = StageBoard<String>()
        board.update(on: "A") { $0.selection.showOnly("a1") }
        let before = board
        let changed = board.followFocus(of: "a1", on: "A")
        #expect(!changed)
        #expect(board == before)
    }

    @Test("選択を空にする（空なら何もしない。ほかのディスプレイはそのまま）")
    func clearSelection() {
        var board = StageBoard<String>()
        board.update(on: "A") { $0.selection.replace(with: ["a1", "b1"]) }
        board.update(on: "B") { $0.selection.replace(with: ["c1"]) }
        let cleared = board.clearSelection(on: "A")
        #expect(cleared)
        #expect(board.stage(on: "A").selection.isEmpty)
        #expect(board.stage(on: "B").selection.members == ["c1"])
        let clearedAgain = board.clearSelection(on: "A")
        #expect(!clearedAgain)
        #expect(board.contains("c1"))
        #expect(!board.contains("a1"))
    }

    @Test("組み合わせ外を前に出すとそのウインドウだけを選び、次はそこに足す")
    func focusOutsideStage() {
        var board = StageBoard<String>()
        board.update(on: "A") {
            $0.selection.replace(with: ["a1", "b1"])
            $0.layout = .builtIn(.rows)
        }
        board.update(on: "B") { $0.selection.replace(with: ["c1", "d1"]) }
        let other = board.stage(on: "B")
        let changed = board.followFocus(of: "a2", on: "A")
        #expect(changed)
        #expect(board.stage(on: "A").selection.members == ["a2"])
        #expect(board.stage(on: "A").layout == .builtIn(.rows))
        #expect(board.stage(on: "B") == other)
        board.update(on: "A") { $0.selection.toggle("b1") }
        #expect(board.stage(on: "A").selection.members == ["a2", "b1"])
    }

    @Test("別のディスプレイの組み合わせに入っているときは、そのディスプレイで、そのウインドウだけを選ぶ（ほかのディスプレイへは移さない）")
    func focusOnExistingStage() {
        var board = StageBoard<String>()
        board.update(on: "A") { $0.selection.showOnly("a1") }
        board.update(on: "B") { $0.selection.replace(with: ["b1", "b2"]) }
        let changed = board.followFocus(of: "b1", on: "A")
        #expect(changed)
        #expect(board.stage(on: "A").selection.members == ["a1"])
        #expect(board.stage(on: "B").selection.members == ["b1"])
    }

    @Test("閉じたウインドウは、すべてのステージから外れる")
    func prune() {
        var board = StageBoard<String>()
        board.update(on: "A") { $0.selection.replace(with: ["x"]) }
        board.update(on: "B") { $0.selection.replace(with: ["y"]) }
        board.prune(keeping: ["y"])
        #expect(board.stage(on: "A").selection.isEmpty)
        #expect(board.stage(on: "B").selection.members == ["y"])
    }
}

@Suite("グループの見本")
struct WindowSetPreviewTests {
    @Test("用意した型は、実際と同じ形で描く")
    func builtIn() {
        let slots = WindowSetPreview.slots(count: 2, layout: .builtIn(.auto), customLayouts: [])
        #expect(slots == [UnitRect(x: 0, y: 0, width: 0.5, height: 1), UnitRect(x: 0.5, y: 0, width: 0.5, height: 1)])
    }

    @Test("1 枚だけのときは、真ん中に大きめに描く")
    func single() {
        let slots = WindowSetPreview.slots(count: 1, layout: .builtIn(.mainLeft), customLayouts: [])
        #expect(slots == [WindowSetPreview.singleSlot])
    }

    @Test("登録した型は、その枠で描く。消した型は均等で描く")
    func custom() {
        let layout = CustomLayout(name: "マイ型", slots: [UnitRect(x: 0.1, y: 0.1, width: 0.5, height: 0.5)])
        let slots = WindowSetPreview.slots(count: 1, layout: .custom(layout.id), customLayouts: [layout])
        #expect(slots == [UnitRect(x: 0.1, y: 0.1, width: 0.5, height: 0.5)])
        let missing = WindowSetPreview.slots(count: 2, layout: .custom(UUID()), customLayouts: [])
        #expect(missing.count == 2)
        #expect(missing[0].width == 0.5)
    }

}

@Suite("順に切り替える")
struct CyclingTests {
    @Test("次・前。端まで行ったら反対の端に戻る")
    func cycle() {
        #expect(Cycling.index(after: 0, count: 3, forward: true) == 1)
        #expect(Cycling.index(after: 2, count: 3, forward: true) == 0)
        #expect(Cycling.index(after: 0, count: 3, forward: false) == 2)
    }

    @Test("まだ選んでいなければ、次は先頭、前は最後。空なら nil")
    func start() {
        #expect(Cycling.index(after: nil, count: 3, forward: true) == 0)
        #expect(Cycling.index(after: nil, count: 3, forward: false) == 2)
        #expect(Cycling.index(after: 5, count: 3, forward: true) == 0)
        #expect(Cycling.index(after: nil, count: 0, forward: true) == nil)
    }
}

@Suite("ウインドウの並び順を残す")
struct WindowOrderTests {
    let a = WindowSignature(bundleID: "a", title: "A")
    let b = WindowSignature(bundleID: "b", title: "B")
    let c = WindowSignature(bundleID: "c", title: "C")

    @Test("覚えた順に並べ直し、当てはまらないものは末尾に置く")
    func restore() {
        // いまは c, a, b の順。覚えたのは b, a の順
        let order = WindowOrderStore.restoredOrder(saved: [b, a], current: [c, a, b])
        #expect(order == [2, 1, 0])
        // 当てはまらないものに、覚えた並びと同じアプリのものがあれば、そのすぐ後ろに入れる
        let a2 = WindowSignature(bundleID: "a", title: "A の 2 つ目")
        #expect(WindowOrderStore.restoredOrder(saved: [a, b], current: [b, a2, a]) == [2, 1, 0])
    }

    @Test("名前が変わっていても、同じアプリのウインドウに当てはめる")
    func renamed() {
        let renamedA = WindowSignature(bundleID: "a", title: "変わった名前")
        #expect(WindowOrderStore.restoredOrder(saved: [b, a], current: [renamedA, b]) == [1, 0])
    }

    @Test("保存して読み戻せる")
    func persistence() throws {
        let suite = "PinstageTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(WindowOrderStore.load(from: defaults).isEmpty)
        WindowOrderStore.save([a, b], to: defaults)
        #expect(WindowOrderStore.load(from: defaults) == [a, b])
    }
}

@Suite("あとから足したショートカット")
struct AddedShortcutTests {
    @Test("保存したあとに足した操作には、初期設定を入れる（外したものは外したまま）")
    func addedActions() throws {
        let suite = "PinstageTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        // 切り替える操作を足す前の保存（グループ 1 だけ外している）
        let custom = Shortcut(keyCode: 84, modifiers: ShortcutModifier.control.carbonValue, key: "2")
        let stored: [String: Shortcut] = ["group2": custom]
        defaults.set(try JSONEncoder().encode(stored), forKey: "shortcuts.bindings")
        let before: [ShortcutAction] = [.toggleStrip, .saveStageAsWindowSet] + ShortcutAction.windowSetActions
        defaults.set(before.map(\.rawValue), forKey: "shortcuts.knownActions")
        let loaded = ShortcutBindings(defaults: defaults)
        #expect(loaded.shortcut(for: .windowSet1) == nil)
        #expect(loaded.shortcut(for: .windowSet2) == custom)
        #expect(loaded.shortcut(for: .nextWindowSet)?.displayString == "⌃⌥]")
        #expect(loaded.shortcut(for: .desktopList)?.displayString == "⌥⇥")
        #expect(loaded.shortcut(for: .nextWindow) == nil)
        // 保存し直したあとは、外したものを外したまま読む
        var edited = loaded
        edited.set(nil, for: .nextWindowSet)
        edited.save(to: defaults)
        #expect(ShortcutBindings(defaults: defaults).shortcut(for: .nextWindowSet) == nil)
    }

    @Test("既存の操作が ⌥Tab を使っていたら、新しい操作に割り当てない")
    func preservesExistingOptionTab() throws {
        let suite = "PinstageTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let tab = try #require(ShortcutAction.desktopList.defaultShortcut)
        defaults.set(try JSONEncoder().encode(["search": tab]), forKey: "shortcuts.bindings")
        defaults.set(["search"], forKey: "shortcuts.knownActions")
        let loaded = ShortcutBindings(defaults: defaults)
        #expect(loaded.shortcut(for: .search) == tab)
        #expect(loaded.shortcut(for: .desktopList) == nil)
    }
}

@Suite("検索")
struct SearchMatcherTests {
    typealias Item = SearchItem<Int>
    let items: [Item] = [
        Item(id: 1, title: "開発", subtitle: "Xcode Safari"),
        Item(id: 2, title: "資料 - Safari", subtitle: "Safari"),
        Item(id: 3, title: "ダウンロード", subtitle: "ForkLift"),
        Item(id: 4, title: "safari のメモ", subtitle: "メモ"),
    ]

    @Test("何も打たなければ、渡した順のまますべて")
    func empty() {
        #expect(SearchMatcher.results(query: "  ", items: items).map(\.id) == [1, 2, 3, 4])
    }

    @Test("名前の頭に合うもの → 名前に含むもの → 添える名前に合うもの、の順")
    func ranking() {
        // 4 は名前の頭、2 は名前に含む、1 は添える名前に含む
        #expect(SearchMatcher.results(query: "safari", items: items).map(\.id) == [4, 2, 1])
    }

    @Test("空白で区切った言葉は、すべてを含むものだけ")
    func multipleTerms() {
        #expect(SearchMatcher.results(query: "safari 資料", items: items).map(\.id) == [2])
        #expect(SearchMatcher.results(query: "safari 存在しない", items: items).isEmpty)
    }

    @Test("大文字小文字・全角半角・ひらがなカタカナを区別しない")
    func normalize() {
        #expect(SearchMatcher.results(query: "ＳＡＦＡＲＩ", items: items).count == 3)
        #expect(SearchMatcher.results(query: "だうんろーど", items: items).map(\.id) == [3])
        #expect(SearchMatcher.results(query: "fork", items: items).map(\.id) == [3])
    }
}

@Suite("検索のショートカット")
struct SearchShortcutTests {
    @Test("初期設定は ⌃⌥Space")
    func defaultKey() {
        #expect(ShortcutBindings.defaults.shortcut(for: .search)?.displayString == "⌃⌥Space")
    }
}

@Suite("型のひな形")
struct LayoutTemplateTests {
    @Test("前の 5 つは、用意した並べ方と同じ順番（「自動」は除く）。最後の「重ねる」は型でしか作れない")
    func matchesBuiltInOrder() {
        let builtIn = LayoutKind.allCases.filter { $0 != .auto }
        #expect(LayoutEditing.templates.prefix(builtIn.count).map(\.kind) == builtIn)
        #expect(LayoutEditing.templates.last?.kind == nil)
    }

    @Test("形も、用意した並べ方と同じ（枠の数だけ並べたとき）")
    func matchesBuiltInShape() {
        let area = CGRect(x: 0, y: 0, width: 1200, height: 600)
        let kinds: [LayoutKind] = [.columns, .rows, .quarters, .sixths, .mainLeft]
        for (template, kind) in zip(LayoutEditing.templates, kinds) {
            let fromTemplate = template.slots.map { $0.rect(in: area).integral }
            #expect(fromTemplate == StageLayout.frames(count: template.slots.count, in: area, kind: kind))
        }
    }
}

