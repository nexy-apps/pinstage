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

    @Test("複数アプリを移しても、既存の所属先の順番とほかのアプリの所属を保つ")
    func groupsAppsInSelectionOrder() {
        var order = StripAppOrder()
        let original = order.addGroup(name: "連絡", apps: ["slack", "mail"])
        order.move("finder", to: .ungrouped, at: .last)
        let files = order.addGroup(name: "ファイル管理", apps: ["finder", "forklift", "finder"])

        #expect(order.apps(in: .group(files)) == ["finder", "forklift"])
        #expect(order.ungrouped.isEmpty)

        order.addApps(["forklift", "mail", "finder"], toGroup: files)
        #expect(order.apps(in: .group(files)) == ["finder", "forklift", "mail"])
        #expect(order.apps(in: .group(original)) == ["slack"])
        #expect(order.section(of: "mail") == .group(files))
    }

    @Test("スイッチャーでデスクトップ別に分けても、固定順とアプリ内の順を保つ")
    func keepsFixedOrderAcrossDesktopMembership() {
        var order = StripAppOrder()
        order.addGroup(name: "空")
        #expect(!order.hasRegisteredApps)
        order.addGroup(name: "ファイル管理", apps: ["finder", "forklift"])
        order.move("terminal", to: .ungrouped, at: .last)
        #expect(order.hasRegisteredApps)

        let windows = ["notes-1", "forklift-1", "finder-2", "terminal-1", "finder-1", "notes-2"]
        let byApp: (String) -> String? = { $0.split(separator: "-").first.map(String.init) }
        let ordered = order.sections(for: windows, app: byApp).flatMap(\.windows)
        let list = DesktopWindowList(
            windows: ordered,
            membership: ["notes-1": [1], "forklift-1": [1, 2], "finder-2": [2],
                         "terminal-1": [1], "finder-1": [1, 2], "notes-2": [2]],
            desktops: [1, 2]
        )
        #expect(ordered == ["finder-2", "finder-1", "forklift-1", "terminal-1", "notes-1", "notes-2"])
        #expect(list.byDesktop[1] == ["finder-1", "forklift-1", "terminal-1", "notes-1"])
        #expect(list.byDesktop[2] == ["finder-2", "finder-1", "forklift-1", "notes-2"])
    }

    @Test("複数アプリを指定位置へまとめて移し、グループから外すと未所属の固定順に移る")
    func movesMultipleAppsAndUngroups() {
        var order = StripAppOrder()
        let files = order.addGroup(name: "ファイル管理", apps: ["finder", "forklift"])
        let comm = order.addGroup(name: "連絡", apps: ["mail", "safari"])

        // 未登録と別グループのアプリをまとめて指定位置へ入れる
        order.move(["notes", "finder", "notes"], to: .group(comm), at: .before("safari"))
        #expect(order.apps(in: .group(comm)) == ["mail", "notes", "finder", "safari"])
        #expect(order.apps(in: .group(files)) == ["forklift"])

        // 移動先に基準のアプリ自身が含まれていても壊れない
        order.move(["mail", "safari"], to: .group(comm), at: .after("mail"))
        #expect(order.apps(in: .group(comm)) == ["mail", "safari", "notes", "finder"])

        // グループから外すと未所属の固定順へ移り、未登録アプリは登録しない
        order.ungroup(["notes", "calendar", "forklift"])
        #expect(order.apps(in: .group(comm)) == ["mail", "safari", "finder"])
        #expect(order.apps(in: .group(files)).isEmpty)
        #expect(order.ungrouped == ["notes", "forklift"])
        #expect(order.section(of: "calendar") == .unregistered)

        // 複数アプリの固定をまとめて解除できる
        order.remove(["safari", "notes", "calendar"])
        #expect(order.apps(in: .group(comm)) == ["mail", "finder"])
        #expect(order.ungrouped == ["forklift"])
        #expect(order.section(of: "safari") == .unregistered)
        #expect(order.section(of: "notes") == .unregistered)
    }

    @Test("複数選択に別所属のアプリがあれば、同じグループの端でもドロップ先として扱う")
    func dropActionAllowsMultiSelectionIntoGroup() {
        var order = StripAppOrder()
        let comm = order.addGroup(name: "連絡", apps: ["mail"])
        let visible = ["mail", "notes", "calendar"] as [String?]

        // 単体なら同じ位置への no-op だが、未登録アプリを含む複数選択なら連絡グループへ入れられる
        #expect(order.dropAction(from: 0, to: StripDropTarget(index: 0), visibleApps: visible) == nil)
        #expect(
            order.dropAction(from: 0, to: StripDropTarget(index: 0), visibleApps: visible, movingApps: ["mail", "notes"])
            == .app("mail", .group(comm), .before("mail"))
        )
    }

    @Test("表示中のグループをドラッグで並べ替えても、未表示グループの相対位置と中身のアプリを保つ")
    func movesGroupAcrossVisibleDropIndices() {
        var order = StripAppOrder()
        let a = order.addGroup(name: "A", apps: ["finder"])
        let hidden = order.addGroup(name: "非表示", apps: ["xcode"])
        let b = order.addGroup(name: "B", apps: ["mail"])
        let c = order.addGroup(name: "C", apps: ["safari"])

        // 末尾の C を先頭（A の前）へ
        order.moveGroup(c, toDropIndex: 0, visibleGroupIDs: [a, b, c])
        #expect(order.groups.map(\.id) == [c, a, hidden, b])

        // 動かない位置（同じ場所）は何も変わらない
        order.moveGroup(a, toDropIndex: 1, visibleGroupIDs: [c, a, b])
        order.moveGroup(a, toDropIndex: 2, visibleGroupIDs: [c, a, b])
        #expect(order.groups.map(\.id) == [c, a, hidden, b])

        // 先頭の C を表示中の末尾（B の後ろ）へ
        order.moveGroup(c, toDropIndex: 3, visibleGroupIDs: [c, a, b])
        #expect(order.groups.map(\.id) == [a, hidden, b, c])
        #expect(order.apps(in: .group(c)) == ["safari"])
        #expect(order.apps(in: .group(hidden)) == ["xcode"])

        // 別バーなど visibleGroupIDs に含まれないグループも、先頭・間・末尾へ挿入できる
        order.moveGroup(a, toDropIndex: 1, visibleGroupIDs: [b, c])
        #expect(order.groups.map(\.id) == [hidden, b, a, c])
        order.moveGroup(a, toDropIndex: 0, visibleGroupIDs: [b, c])
        #expect(order.groups.map(\.id) == [hidden, a, b, c])
        order.moveGroup(a, toDropIndex: 2, visibleGroupIDs: [b, c])
        #expect(order.groups.map(\.id) == [hidden, b, c, a])
    }

    @Test("選択中の項目を右クリックしたら選択中の全アプリを重複なしで返し、未選択ならその 1 つだけを返す")
    func resolvesTargetAppsForContextMenu() {
        let selection: [(id: String, app: String?)] = [
            ("w1", "finder"),
            ("w2", "safari"),
            ("w3", "finder"),
            ("w4", nil),
            ("w5", "mail"),
        ]

        // 選択中の項目を操作したときは、選択中の全アプリを順番どおり重複なしで返す
        #expect(StripAppOrder.targetApps(for: "w2", app: "safari", in: selection) == ["finder", "safari", "mail"])
        // 選択中のうち bundleID がない項目を操作しても、選択中の他のアプリを返す
        #expect(StripAppOrder.targetApps(for: "w4", app: nil, in: selection) == ["finder", "safari", "mail"])
        // 未選択の項目を操作したときは、その項目だけのアプリを返す
        #expect(StripAppOrder.targetApps(for: "w9", app: "notes", in: selection) == ["notes"])
        // 同じアプリのウインドウだけ複数選択していても、アプリは 1 つ
        #expect(
            StripAppOrder.targetApps(for: "w1", app: "finder", in: [("w1", "finder"), ("w3", "finder")])
            == ["finder"]
        )
        // 選択が空のときは操作した項目だけ（bundleID がなければ空）
        #expect(StripAppOrder.targetApps(for: "w1", app: "finder", in: []) == ["finder"])
        #expect(StripAppOrder.targetApps(for: "w4", app: nil, in: []).isEmpty)
    }
}
