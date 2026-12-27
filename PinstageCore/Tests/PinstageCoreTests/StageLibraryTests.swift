import CoreGraphics
import Foundation
import Testing
@testable import PinstageCore

@Suite("グループの書き換え")
struct StageLibraryWindowSetTests {
    private let safari = WindowSignature(bundleID: "com.apple.Safari", title: "資料")
    private let notes = WindowSignature(bundleID: "com.apple.Notes", title: "メモ")

    private func content(_ members: [WindowSignature], layout: LayoutChoice = .builtIn(.auto)) -> WindowSet.Content {
        WindowSet.Content(members: members, layout: layout, displayID: "D1")
    }

    @Test("グループを足す。名前が空なら仮の名前、あれば前後の空白を除く")
    func addWindowSet() {
        var library = StageLibrary()
        let first = library.addWindowSet(name: nil, defaultPrefix: .testWindowSet, content: content([safari]))
        let second = library.addWindowSet(name: "  開発  ", defaultPrefix: .testWindowSet, content: content([notes], layout: .builtIn(.rows)))
        let third = library.addWindowSet(name: "   ", defaultPrefix: .testWindowSet, content: content([safari]))
        #expect(first.name == "ウインドウセット 1")
        #expect(second.name == "開発")
        #expect(third.name == "ウインドウセット 2")
        #expect(library.windowSets.map(\.id) == [first.id, second.id, third.id])
        #expect(library.windowSet(id: second.id)?.content == content([notes], layout: .builtIn(.rows)))
    }

    @Test("中身を入れ替えても、名前と並び順はそのまま")
    func setContent() {
        var library = StageLibrary()
        let first = library.addWindowSet(name: "開発", defaultPrefix: .testWindowSet, content: content([safari]))
        let second = library.addWindowSet(name: "資料", defaultPrefix: .testWindowSet, content: content([notes]))
        let recorded = WindowSet.Content(members: [notes, safari], layout: .recorded([]), displayID: "D2")
        let replaced = library.setContent(recorded, ofWindowSet: first.id)
        #expect(replaced)
        #expect(library.windowSets.map(\.name) == ["開発", "資料"])
        #expect(library.windowSets[0].content == recorded)
        #expect(library.windowSets[1].id == second.id)
        let unknown = library.setContent(recorded, ofWindowSet: UUID())
        #expect(!unknown)
    }

    @Test("編集したグループで置き換える。名前を空にしたら、前の名前のまま")
    func updateWindowSet() {
        var library = StageLibrary()
        var windowSet = library.addWindowSet(name: "開発", defaultPrefix: .testWindowSet, content: content([safari]))
        windowSet.name = "  "
        windowSet.members = [notes]
        let updated = library.updateWindowSet(windowSet)
        #expect(updated)
        #expect(library.windowSets[0].name == "開発")
        #expect(library.windowSets[0].members == [notes])
        windowSet.name = "資料作り"
        library.updateWindowSet(windowSet)
        #expect(library.windowSets[0].name == "資料作り")
        let unknown = library.updateWindowSet(WindowSet(name: "ない", members: [], layout: .builtIn(.auto), displayID: nil))
        #expect(!unknown)
    }

    @Test("編集画面で置き換えても、出すデスクトップはいまの値のまま（開いている間についていった先を戻さない）")
    func updateWindowSetKeepsDesktop() {
        var library = StageLibrary()
        var windowSet = library.addWindowSet(name: "開発", defaultPrefix: .testWindowSet, content: WindowSet.Content(members: [safari], layout: .builtIn(.auto), displayID: "D1", desktopID: "A"))
        library.setDesktop("B", ofWindowSet: windowSet.id)
        windowSet.members = [safari, notes]
        library.updateWindowSet(windowSet)
        #expect(library.windowSets[0].desktopID == "B")
        #expect(library.windowSets[0].members == [safari, notes])
    }

    @Test("名前を変える・消す・ID で探す")
    func renameAndRemove() {
        var library = StageLibrary()
        let windowSet = library.addWindowSet(name: "開発", defaultPrefix: .testWindowSet, content: content([safari]))
        let blank = library.renameWindowSet(windowSet.id, to: "  ")
        let renamed = library.renameWindowSet(windowSet.id, to: " 仕事 ")
        #expect(!blank)
        #expect(renamed)
        #expect(library.windowSet(id: windowSet.id)?.name == "仕事")
        #expect(library.windowSetIndex(id: windowSet.id) == 0)
        library.removeWindowSet(windowSet.id)
        #expect(library.windowSet(id: windowSet.id) == nil)
        #expect(library.windowSetIndex(id: windowSet.id) == nil)
    }

    @Test("見えているグループの中で並べ替えても、見えていないグループの並びは崩さない")
    func moveWindowSet() {
        var library = StageLibrary()
        let a = library.addWindowSet(name: "A", defaultPrefix: .testWindowSet, content: content([safari]))
        let hidden = library.addWindowSet(name: "ほかのディスプレイ", defaultPrefix: .testWindowSet, content: content([safari]))
        let b = library.addWindowSet(name: "B", defaultPrefix: .testWindowSet, content: content([safari]))
        let c = library.addWindowSet(name: "C", defaultPrefix: .testWindowSet, content: content([safari]))
        // 見えているのは A・B・C。C をいちばん上へ
        library.moveWindowSet(visible: [a.id, b.id, c.id], from: 2, dropIndex: 0)
        #expect(library.windowSets.map(\.name) == ["C", "A", "ほかのディスプレイ", "B"])
        #expect(library.windowSets.contains { $0.id == hidden.id })
    }
}

@Suite("登録した型の書き換え")
struct StageLibraryLayoutTests {
    private let slot = UnitRect(x: 0, y: 0, width: 0.5, height: 1)

    @Test("仮の名前で登録する")
    func addCustomLayout() {
        var library = StageLibrary()
        let first = library.addCustomLayout(slots: [slot], defaultPrefix: .testLayout)
        let second = library.addCustomLayout(slots: [slot], defaultPrefix: .testLayout)
        #expect(first.name == "並べ方の型 1")
        #expect(second.name == "並べ方の型 2")
        #expect(library.nextCustomLayoutName(prefix: .testLayout) == "並べ方の型 3")
        #expect(library.customLayout(id: second.id) == second)
    }

    @Test("同じ ID の型は置き換え、なければ足す（空の名前で更新しても前の名前を維持する）")
    func saveCustomLayout() {
        var library = StageLibrary()
        var layout = library.addCustomLayout(slots: [slot], defaultPrefix: .testLayout)
        layout.slots = [slot, slot]
        library.saveCustomLayout(layout)
        #expect(library.customLayouts.count == 1)
        #expect(library.customLayouts[0].slots.count == 2)
        // 空文字・空白のみで更新しても前の名前を維持する
        layout.name = ""
        library.saveCustomLayout(layout)
        #expect(library.customLayouts[0].name == "並べ方の型 1")
        layout.name = "   "
        library.saveCustomLayout(layout)
        #expect(library.customLayouts[0].name == "並べ方の型 1")
        library.saveCustomLayout(CustomLayout(name: "新しい型", slots: [slot]))
        #expect(library.customLayouts.map(\.name) == ["並べ方の型 1", "新しい型"])
    }

    @Test("名前を変える（空の名前には変えない）")
    func renameCustomLayout() {
        var library = StageLibrary()
        let layout = library.addCustomLayout(slots: [slot], defaultPrefix: .testLayout)
        let blank = library.renameCustomLayout(layout.id, to: "")
        let renamed = library.renameCustomLayout(layout.id, to: "左右")
        #expect(!blank)
        #expect(renamed)
        #expect(library.customLayouts[0].name == "左右")
    }

    @Test("型を消すと、その型を使っていたグループは「自動」になる")
    func removeCustomLayout() {
        var library = StageLibrary()
        let layout = library.addCustomLayout(slots: [slot], defaultPrefix: .testLayout)
        let member = WindowSignature(bundleID: "com.apple.Safari", title: "")
        library.addWindowSet(name: "型を使う", defaultPrefix: .testWindowSet, content: WindowSet.Content(members: [member], layout: .custom(layout.id), displayID: nil))
        library.addWindowSet(name: "使わない", defaultPrefix: .testWindowSet, content: WindowSet.Content(members: [member], layout: .builtIn(.rows), displayID: nil))
        library.removeCustomLayout(layout.id)
        #expect(library.customLayouts.isEmpty)
        #expect(library.windowSets.map(\.layout) == [.builtIn(.auto), .builtIn(.rows)])
    }
}

@Suite("並べ方から枠と名前を決める")
struct LayoutChoiceTests {
    private let area = CGRect(x: 100, y: 50, width: 1200, height: 800)
    private let custom = CustomLayout(name: "左右", slots: [UnitRect(x: 0, y: 0, width: 0.4, height: 1), UnitRect(x: 0.4, y: 0, width: 0.6, height: 1)])

    @Test("用意した型は、型の計算のとおり")
    func builtIn() {
        let frames = LayoutChoice.builtIn(.mainLeft).frames(count: 3, in: area, customLayouts: [])
        #expect(frames == StageLayout.frames(count: 3, in: area, kind: .mainLeft))
    }

    @Test("登録した型・記録した配置は、その枠のとおり")
    func ownSlots() {
        let expected = custom.frames(count: 2, in: area)
        #expect(LayoutChoice.custom(custom.id).frames(count: 2, in: area, customLayouts: [custom]) == expected)
        #expect(LayoutChoice.recorded(custom.slots).frames(count: 2, in: area, customLayouts: []) == expected)
        // 枠より多いウインドウは、ずらして重ねて置く（登録した型と同じ）
        #expect(LayoutChoice.recorded(custom.slots).frames(count: 3, in: area, customLayouts: []) == custom.frames(count: 3, in: area))
    }

    @Test("消した型は「自動」で並べる")
    func missingCustom() {
        let frames = LayoutChoice.custom(UUID()).frames(count: 2, in: area, customLayouts: [custom])
        #expect(frames == StageLayout.frames(count: 2, in: area, kind: .auto))
    }

    @Test("名前のもと（消した型は「自動」）")
    func name() {
        #expect(LayoutChoice.builtIn(.rows).name(customLayouts: []) == .builtIn(.rows))
        #expect(LayoutChoice.custom(custom.id).name(customLayouts: [custom]) == .custom("左右"))
        #expect(LayoutChoice.custom(custom.id).name(customLayouts: []) == .builtIn(.auto))
        #expect(LayoutChoice.recorded([]).name(customLayouts: []) == .recorded)
    }

    @Test("1 枚だけのとき、大きさを変えないのは、用意した型だけ")
    func resizesSingleWindow() {
        for kind in LayoutKind.allCases {
            #expect(!LayoutChoice.builtIn(kind).resizesSingleWindow)
        }
        #expect(LayoutChoice.custom(custom.id).resizesSingleWindow)
        #expect(LayoutChoice.recorded([]).resizesSingleWindow)
    }

    @Test("見本を描くときの枠は、丸めない")
    func unitRectFrame() {
        let slot = UnitRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25)
        #expect(slot.frame(in: CGSize(width: 101, height: 63)) == CGRect(x: 25.25, y: 31.5, width: 50.5, height: 15.75))
        #expect(WindowSetPreview.aspectRatio == 1.6)
    }

    @Test("照合の結果から、当てはまったウインドウの番号を取り出す")
    func windowIndex() {
        #expect(WindowMatcher.Match.window(3).windowIndex == 3)
        #expect(WindowMatcher.Match.missingWindow.windowIndex == nil)
        #expect(WindowMatcher.Match.appNotRunning.windowIndex == nil)
    }
}
