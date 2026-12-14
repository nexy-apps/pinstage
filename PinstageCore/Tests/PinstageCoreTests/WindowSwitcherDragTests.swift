import Foundation
import Testing
@testable import PinstageCore

@Suite("ウインドウスイッチャーのドラッグ")
struct WindowSwitcherDragTests {
    /// いまのデスクトップの a・b・c と、すべてのデスクトップの all。x はほかのデスクトップ
    private let rules = WindowSwitcherDragRules(currentDesktop: ["a", "b", "c", "all"])

    @Test("いまのデスクトップのウインドウはつかめる。ほかのデスクトップのものはつかめない（印と同じ）")
    func canCarry() {
        #expect(rules.canCarry("a"))
        #expect(rules.canCarry("all"))
        #expect(!rules.canCarry("x"))
        #expect(rules.carried(grabbing: "x", marked: []).isEmpty)
        #expect(rules.carried(grabbing: "x", marked: ["x", "a"]).isEmpty)
    }

    @Test("印のないウインドウをつかんだら、それだけを運ぶ")
    func unmarked() {
        #expect(rules.carried(grabbing: "a", marked: []) == ["a"])
        #expect(rules.carried(grabbing: "c", marked: ["a", "b"]) == ["c"])
    }

    @Test("印の付いたウインドウをつかんだら、印の付いたものを、付けた順にまとめて運ぶ")
    func marked() {
        #expect(rules.carried(grabbing: "a", marked: ["b", "c", "a"]) == ["b", "c", "a"])
        #expect(rules.carried(grabbing: "c", marked: ["b", "c", "a"]) == ["b", "c", "a"])
        // いまのデスクトップのものでなくなった印（デスクトップを移したなど）は運ばない
        #expect(rules.carried(grabbing: "a", marked: ["x", "a"]) == ["a"])
    }

    @Test("すべてのデスクトップのウインドウは、どの欄からつかんでも同じ 1 つ。2 つの欄で印を付けても 1 つと数える")
    func allDesktopsOnce() {
        // 欄ではなくウインドウで見分けるので、2 つの欄の項目は同じ "all"
        #expect(rules.carried(grabbing: "all", marked: []) == ["all"])
        #expect(rules.carried(grabbing: "all", marked: ["all", "a", "all"]) == ["all", "a"])
    }

    @Test("落とせる先: ステージとグループ。何もない所・ほかのデスクトップの欄は落とせない")
    func accepts() {
        let signature = WindowSignature(bundleID: "com.apple.Safari", title: "資料")
        let windowSet = WindowSwitcherDropTarget.windowSet(UUID())
        #expect(WindowSwitcherDrop.accepts(.stage, carried: [signature]))
        #expect(WindowSwitcherDrop.accepts(windowSet, carried: [signature, nil]))
        #expect(!WindowSwitcherDrop.accepts(nil, carried: [signature]))
        // 運んでいるものがない・グループに入れられるものがない
        #expect(!WindowSwitcherDrop.accepts(.stage, carried: []))
        #expect(WindowSwitcherDrop.accepts(.stage, carried: [nil]))
        #expect(!WindowSwitcherDrop.accepts(windowSet, carried: [nil]))
    }

    @Test("グループに足す: もう入っているもの・重なったものは足さない（運んだ順）")
    func addToWindowSet() {
        let safari = WindowSignature(bundleID: "com.apple.Safari", title: "資料")
        let notes = WindowSignature(bundleID: "com.apple.Notes", title: "メモ")
        let code = WindowSignature(bundleID: "com.example.editor", title: "app")
        var library = StageLibrary(windowSets: [WindowSet(name: "作業", members: [safari], layout: .builtIn(.auto), displayID: nil)])
        let id = library.windowSets[0].id
        let added = library.addMembers([notes, safari], toWindowSet: id)
        #expect(added == 1)
        #expect(library.windowSets[0].members == [safari, notes])
        let again = library.addMembers([safari, notes], toWindowSet: id)
        #expect(again == 0)
        #expect(library.windowSets[0].members == [safari, notes])
        let deduped = library.addMembers([code, notes, code], toWindowSet: id)
        #expect(deduped == 1)
        #expect(library.windowSets[0].members == [safari, notes, code])
        let unknown = library.addMembers([code], toWindowSet: UUID())
        #expect(unknown == 0)
    }

    @Test("下の帯（落とす先）を出すときは、その分だけ高くする")
    func dropBarHeight() {
        typealias Layout = WindowSwitcherLayout
        let plain = Layout.overviewHeight(for: .list, sectionCounts: [6], titledSections: false, columns: 1, maximumHeight: 900)
        let withBar = Layout.overviewHeight(for: .list, sectionCounts: [6], titledSections: false, columns: 1, maximumHeight: 900, showsDropBar: true)
        #expect(withBar == plain + Layout.blockSpacing + Layout.dropBarHeight)
    }

    @Test("デスクトップ欄どうしのドラッグ判定: 同じ欄・別ディスプレイの現在欄・別の仮想デスクトップ・欄外を分ける")
    func sectionDropEvaluation() {
        typealias Drop = WindowSwitcherSectionDrop
        // 同じ欄（現在・非表示どちらも）
        #expect(Drop.evaluate(sourceSection: "d1", sourceDisplay: "disp1", hoveredSection: "d1", hoveredDisplay: "disp1") == .sameSection)
        #expect(Drop.evaluate(sourceSection: "d2", sourceDisplay: nil as String?, hoveredSection: "d2", hoveredDisplay: nil as String?) == .sameSection)

        // 別ディスプレイの現在欄同士
        #expect(Drop.evaluate(sourceSection: "d1", sourceDisplay: "disp1", hoveredSection: "d3", hoveredDisplay: "disp2") == .otherDisplay)

        // 同じディスプレイの別の仮想デスクトップ（現在→非表示・非表示→現在・非表示→非表示）
        #expect(Drop.evaluate(sourceSection: "d1", sourceDisplay: "disp1", hoveredSection: "d2", hoveredDisplay: nil) == .blockedDesktop)
        #expect(Drop.evaluate(sourceSection: "d2", sourceDisplay: nil, hoveredSection: "d1", hoveredDisplay: "disp1") == .blockedDesktop)
        #expect(Drop.evaluate(sourceSection: "d2", sourceDisplay: nil as String?, hoveredSection: "d4", hoveredDisplay: nil) == .blockedDesktop)
        #expect(Drop.evaluate(sourceSection: "d1", sourceDisplay: "disp1", hoveredSection: "d2", hoveredDisplay: "disp1") == .blockedDesktop)

        // 別ディスプレイの非表示デスクトップ欄（現在→非表示・非表示→現在）
        #expect(Drop.evaluate(sourceSection: "d1", sourceDisplay: "disp1", hoveredSection: "d4", hoveredDisplay: nil) == .blockedDesktop)
        #expect(Drop.evaluate(sourceSection: "d2", sourceDisplay: nil, hoveredSection: "d3", hoveredDisplay: "disp2") == .blockedDesktop)

        // 欄の外
        #expect(Drop.evaluate(sourceSection: "d1", sourceDisplay: "disp1", hoveredSection: nil as String?, hoveredDisplay: nil) == .none)
    }
}
