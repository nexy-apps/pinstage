import Foundation
import Testing
@testable import PinstageCore

@Suite("ウインドウバーの固定順")
struct StripAppOrderTests {
    @Test func filtersPerDesktopAndKeepsWindowOrder() {
        var order = StripAppOrder()
        let files = StripAppOrder.Section.group(order.addGroup(name: "ファイル管理"))
        let development = StripAppOrder.Section.group(order.addGroup(name: "開発"))
        order.move("finder", to: files, at: .last)
        order.move("forklift", to: files, at: .last)
        order.move("kickoff", to: development, at: .last)
        order.move("terminal", to: .ungrouped, at: .last)

        let desktop = ["safari-1", "forklift-1", "finder-2", "terminal-1", "finder-1", "safari-2"]
        let app: (String) -> String? = { $0.split(separator: "-").first.map(String.init) }
        let sections = order.sections(for: desktop, app: app)
        #expect(sections.map(\.section) == [files, .ungrouped, .unregistered])
        #expect(sections.flatMap(\.windows) == ["finder-2", "finder-1", "forklift-1", "terminal-1", "safari-1", "safari-2"])
        #expect(order.sections(for: ["kickoff-1", "finder-1"], app: app).flatMap(\.windows) == ["finder-1", "kickoff-1"])
        #expect(StripAppOrder().sections(for: desktop, app: app).flatMap(\.windows) == desktop)
    }

    @Test func savesMembershipAndMovesOnlyDraggedApp() {
        let domain = "pinstage.tests.app-order.\(UUID())"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        var order = StripAppOrder()
        let id = order.addGroup(name: "開発")
        let development = StripAppOrder.Section.group(id)
        for app in ["kickoff", "orca", "t3"] { order.move(app, to: development, at: .last) }
        order.move("t3", to: development, at: .before("kickoff"))
        order.move("safari", to: development, at: .after("kickoff"))
        #expect(order.apps(in: development) == ["t3", "kickoff", "safari", "orca"])
        order.move("safari", to: .ungrouped, at: .last)
        #expect(order.apps(in: development) == ["t3", "kickoff", "orca"])
        order.save(to: defaults)
        var restored = StripAppOrder(defaults: defaults)
        #expect(restored == order)
        restored.removeGroup(id)
        #expect(restored.ungrouped == ["safari", "t3", "kickoff", "orca"])
    }

    @Test func boundarySidesCanHaveDifferentMembershipAtTheSameIndex() {
        var order = StripAppOrder()
        let files = StripAppOrder.Section.group(order.addGroup(name: "ファイル管理"))
        let dev = StripAppOrder.Section.group(order.addGroup(name: "開発"))
        order.move("finder", to: files, at: .last)
        order.move("kickoff", to: dev, at: .last)
        order.move("orca", to: dev, at: .last)
        let visible = ["finder", "kickoff", "kickoff", "safari"] as [String?]
        #expect(order.dropAction(from: 3, to: StripDropTarget(index: 1, boundarySide: .previous), visibleApps: visible)
            == .app("safari", files, .last))
        #expect(order.dropAction(from: 3, to: StripDropTarget(index: 1, boundarySide: .following), visibleApps: visible)
            == .app("safari", dev, .first))
        #expect(order.dropAction(from: 3, to: StripDropTarget(index: 3, boundarySide: .previous), visibleApps: visible)
            == .app("safari", dev, .last))
        #expect(order.dropAction(from: 3, to: StripDropTarget(index: 2), visibleApps: visible) == nil)
        #expect(order.dropAction(from: 1, to: StripDropTarget(index: 3, boundarySide: .following), visibleApps: visible) == nil)
        #expect(order.dropAction(from: 1, to: StripDropTarget(index: 3, boundarySide: .previous), visibleApps: visible) == .windowInApp)
    }
}
