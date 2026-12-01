import Foundation
import Testing
@testable import PinstageCore

@Suite("ほかのデスクトップのウインドウを拾う・残す")
struct OtherSpaceWindowsTests {
    @Test("ほかのデスクトップのウインドウは拾う。どのデスクトップにもないもの（隠しているだけ）は拾わない")
    func discoversOtherDesktop() {
        #expect(OtherSpaceWindows.isDiscoverable(spaces: [2], isOnScreen: false))
        #expect(OtherSpaceWindows.isDiscoverable(spaces: [1], isOnScreen: true))
        #expect(!OtherSpaceWindows.isDiscoverable(spaces: [], isOnScreen: false))
    }

    @Test("すべてのデスクトップに属するのに画面に出ていないもの（すべてのデスクトップに割り当てたアプリの、隠しているだけのもの）は拾わない")
    func skipsOutOfSightOnAllDesktops() {
        #expect(!OtherSpaceWindows.isDiscoverable(spaces: [5, 6, 7], isOnScreen: false))
        // 画面に出ているものは、すべてのデスクトップに割り当てたウインドウ（本物）
        #expect(OtherSpaceWindows.isDiscoverable(spaces: [5, 6, 7], isOnScreen: true))
    }

    @Test("画面のウインドウの一覧から消えたものは残さない（最小化していても）")
    func dropsClosed() {
        #expect(!OtherSpaceWindows.keepsUnlisted(presence: .gone, isMinimizedOrHidden: true))
    }

    @Test("ほかのデスクトップにあるもの・番号が分からないものは残す")
    func keepsOtherDesktop() {
        #expect(OtherSpaceWindows.keepsUnlisted(presence: .listed(spaces: [2], isOnScreen: false), isMinimizedOrHidden: false))
        #expect(OtherSpaceWindows.keepsUnlisted(presence: .unknownNumber, isMinimizedOrHidden: false))
        // 最小化したもの（デスクトップが空のことがある）も残す
        #expect(OtherSpaceWindows.keepsUnlisted(presence: .listed(spaces: [], isOnScreen: false), isMinimizedOrHidden: true))
        // すべてのデスクトップに割り当てた、画面に出ているもの
        #expect(OtherSpaceWindows.keepsUnlisted(presence: .listed(spaces: [5, 6, 7], isOnScreen: true), isMinimizedOrHidden: false))
    }

    @Test("すべてのデスクトップに属するのに画面に出ていないものは、最小化したもの・隠したアプリのものだけ残す")
    func keepsOutOfSightOnlyWhenMinimizedOrHidden() {
        let outOfSight = OtherSpaceWindows.Presence.listed(spaces: [5, 6, 7], isOnScreen: false)
        #expect(!OtherSpaceWindows.keepsUnlisted(presence: outOfSight, isMinimizedOrHidden: false))
        #expect(OtherSpaceWindows.keepsUnlisted(presence: outOfSight, isMinimizedOrHidden: true))
    }

    @Test("最小化したかは、要るときだけ読む")
    func readsMinimizedLazily() {
        var reads = 0
        let read: () -> Bool = { reads += 1; return false }
        _ = OtherSpaceWindows.keepsUnlisted(presence: .listed(spaces: [2], isOnScreen: false), isMinimizedOrHidden: read())
        #expect(reads == 0)
        _ = OtherSpaceWindows.keepsUnlisted(presence: .listed(spaces: [5, 6], isOnScreen: false), isMinimizedOrHidden: read())
        #expect(reads == 1)
    }
}
