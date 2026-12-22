import Foundation
import Testing
@testable import PinstageCore

@Suite("ウインドウバーの固定順")
struct StripAppOrderTests {
    @Test func filtersPerDesktopAndKeepsWindowOrder() {
        var order = StripAppOrder()
        let filesID = order.addGroup(name: "ファイル管理")
        let files = StripAppOrder.Section.group(filesID)
        let development = StripAppOrder.Section.group(order.addGroup(name: "開発"))
        order.move("finder", to: files, at: .last)
        order.move("preview", to: files, at: .last)
        order.move("editor", to: development, at: .last)
        order.move("terminal", to: .solo, at: .last)

        let desktop = ["safari-1", "preview-1", "finder-2", "terminal-1", "finder-1", "safari-2"]
        let app: (String) -> String? = { $0.split(separator: "-").first.map(String.init) }
        let sections = order.sections(for: desktop, app: app)
        #expect(sections.map(\.id) == [.group(filesID), .solo(after: filesID), .unregistered])
        #expect(sections.flatMap(\.windows) == ["finder-2", "finder-1", "preview-1", "terminal-1", "safari-1", "safari-2"])
        #expect(order.sections(for: ["editor-1", "finder-1"], app: app).flatMap(\.windows) == ["finder-1", "editor-1"])
        #expect(StripAppOrder().sections(for: desktop, app: app).flatMap(\.windows) == desktop)
    }

    @Test func savesMembershipAndMovesOnlyDraggedApp() {
        let domain = "pinstage.tests.app-order.\(UUID())"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        var order = StripAppOrder()
        let id = order.addGroup(name: "開発")
        let development = StripAppOrder.Section.group(id)
        for app in ["editor", "browser", "viewer"] { order.move(app, to: development, at: .last) }
        order.move("viewer", to: development, at: .before("editor"))
        order.move("safari", to: development, at: .after("editor"))
        #expect(order.apps(in: development) == ["viewer", "editor", "safari", "browser"])
        order.move("safari", to: .solo, at: .last)
        #expect(order.apps(in: development) == ["viewer", "editor", "browser"])
        order.save(to: defaults)
        var restored = StripAppOrder(defaults: defaults)
        #expect(restored == order)
        restored.removeGroup(id)
        #expect(restored.soloApps == ["viewer", "editor", "browser", "safari"])
    }

    @Test func boundarySidesCanHaveDifferentMembershipAtTheSameIndex() {
        var order = StripAppOrder()
        let files = StripAppOrder.Section.group(order.addGroup(name: "ファイル管理"))
        let dev = StripAppOrder.Section.group(order.addGroup(name: "開発"))
        order.move("finder", to: files, at: .last)
        order.move("editor", to: dev, at: .last)
        order.move("browser", to: dev, at: .last)
        let visible = ["finder", "editor", "editor", "safari"] as [String?]
        #expect(order.dropAction(from: 3, to: StripDropTarget(index: 1, boundarySide: .previous), visibleApps: visible)
            == .app("safari", files, .last))
        #expect(order.dropAction(from: 3, to: StripDropTarget(index: 1, boundarySide: .following), visibleApps: visible)
            == .app("safari", dev, .first))
        #expect(order.dropAction(from: 3, to: StripDropTarget(index: 3, boundarySide: .previous), visibleApps: visible)
            == .app("safari", dev, .last))
        #expect(order.dropAction(from: 3, to: StripDropTarget(index: 2), visibleApps: visible) == nil)
        #expect(order.dropAction(from: 1, to: StripDropTarget(index: 3, boundarySide: .following), visibleApps: visible) == .unregister)
        #expect(order.dropAction(from: 1, to: StripDropTarget(index: 3, boundarySide: .previous), visibleApps: visible) == .windowInApp)
    }

    @Test("複数アプリを移しても、既存の所属先の順番とほかのアプリの所属を保つ")
    func groupsAppsInSelectionOrder() {
        var order = StripAppOrder()
        let original = order.addGroup(name: "連絡", apps: ["chat", "mail"])
        order.move("finder", to: .solo, at: .last)
        let files = order.addGroup(name: "ファイル管理", apps: ["finder", "preview", "finder"])

        #expect(order.apps(in: .group(files)) == ["finder", "preview"])
        #expect(order.soloApps.isEmpty)

        order.addApps(["preview", "mail", "finder"], toGroup: files)
        #expect(order.apps(in: .group(files)) == ["finder", "preview", "mail"])
        #expect(order.apps(in: .group(original)) == ["chat"])
        #expect(order.section(of: "mail") == .group(files))
    }

    @Test("スイッチャーでデスクトップ別に分けても、固定順とアプリ内の順を保つ")
    func keepsFixedOrderAcrossDesktopMembership() {
        var order = StripAppOrder()
        order.addGroup(name: "空")
        #expect(!order.hasRegisteredApps)
        order.addGroup(name: "ファイル管理", apps: ["finder", "preview"])
        order.move("terminal", to: .solo, at: .last)
        #expect(order.hasRegisteredApps)

        let windows = ["notes-1", "preview-1", "finder-2", "terminal-1", "finder-1", "notes-2"]
        let byApp: (String) -> String? = { $0.split(separator: "-").first.map(String.init) }
        let ordered = order.sections(for: windows, app: byApp).flatMap(\.windows)
        let list = DesktopWindowList(
            windows: ordered,
            membership: ["notes-1": [1], "preview-1": [1, 2], "finder-2": [2],
                         "terminal-1": [1], "finder-1": [1, 2], "notes-2": [2]],
            desktops: [1, 2]
        )
        #expect(ordered == ["finder-2", "finder-1", "preview-1", "terminal-1", "notes-1", "notes-2"])
        #expect(list.byDesktop[1] == ["finder-1", "preview-1", "terminal-1", "notes-1"])
        #expect(list.byDesktop[2] == ["finder-2", "finder-1", "preview-1", "notes-2"])
    }

    @Test("複数アプリを指定位置へまとめて移し、グループから外すと元のグループのすぐ後ろに単独で固定される")
    func movesMultipleAppsAndUngroups() {
        var order = StripAppOrder()
        let files = order.addGroup(name: "ファイル管理", apps: ["finder", "preview"])
        let comm = order.addGroup(name: "連絡", apps: ["mail", "safari"])

        // 固定なしと別グループのアプリをまとめて指定位置へ入れる
        order.move(["notes", "finder", "notes"], to: .group(comm), at: .before("safari"))
        #expect(order.apps(in: .group(comm)) == ["mail", "notes", "finder", "safari"])
        #expect(order.apps(in: .group(files)) == ["preview"])

        // 移動先に基準のアプリ自身が含まれていても壊れない
        order.move(["mail", "safari"], to: .group(comm), at: .after("mail"))
        #expect(order.apps(in: .group(comm)) == ["mail", "safari", "notes", "finder"])

        // グループから外すと元のグループのすぐ後ろへ移り、固定なしのアプリは固定しない
        order.ungroup(["notes", "calendar", "preview"])
        #expect(order.apps(in: .group(comm)) == ["mail", "safari", "finder"])
        #expect(order.apps(in: .group(files)).isEmpty)
        #expect(order.items.map(\.id) == [.group(files), .app("preview"), .group(comm), .app("notes")])
        #expect(order.section(of: "calendar") == .unregistered)

        // 複数アプリの固定をまとめて解除できる
        order.remove(["safari", "notes", "calendar"])
        #expect(order.apps(in: .group(comm)) == ["mail", "finder"])
        #expect(order.soloApps == ["preview"])
        #expect(order.section(of: "safari") == .unregistered)
        #expect(order.section(of: "notes") == .unregistered)
    }

    @Test("複数選択に別所属のアプリがあれば、同じグループの端でもドロップ先として扱う")
    func dropActionAllowsMultiSelectionIntoGroup() {
        var order = StripAppOrder()
        let comm = order.addGroup(name: "連絡", apps: ["mail"])
        let visible = ["mail", "notes", "calendar"] as [String?]

        // 単体なら同じ位置への no-op だが、固定なしアプリを含む複数選択なら連絡グループへ入れられる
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
        order.moveItem(.group(c), toDropIndex: 0, visible: [.group(a), .group(b), .group(c)])
        #expect(order.groups.map(\.id) == [c, a, hidden, b])

        // 動かない位置（同じ場所）は何も変わらない
        order.moveItem(.group(a), toDropIndex: 1, visible: [.group(c), .group(a), .group(b)])
        order.moveItem(.group(a), toDropIndex: 2, visible: [.group(c), .group(a), .group(b)])
        #expect(order.groups.map(\.id) == [c, a, hidden, b])

        // 先頭の C を表示中の末尾（B の後ろ）へ
        order.moveItem(.group(c), toDropIndex: 3, visible: [.group(c), .group(a), .group(b)])
        #expect(order.groups.map(\.id) == [a, hidden, b, c])
        #expect(order.apps(in: .group(c)) == ["safari"])
        #expect(order.apps(in: .group(hidden)) == ["xcode"])

        // 別バーなど visible に含まれないグループも、先頭・間・末尾へ挿入できる
        order.moveItem(.group(a), toDropIndex: 1, visible: [.group(b), .group(c)])
        #expect(order.groups.map(\.id) == [hidden, b, a, c])
        order.moveItem(.group(a), toDropIndex: 0, visible: [.group(b), .group(c)])
        #expect(order.groups.map(\.id) == [hidden, a, b, c])
        order.moveItem(.group(a), toDropIndex: 2, visible: [.group(b), .group(c)])
        #expect(order.groups.map(\.id) == [hidden, b, c, a])
    }

    @Test("グループの枠の外に落とすと、グループの間・上・下に単独で固定する")
    func dropsBetweenGroupsAsSolo() {
        var order = StripAppOrder()
        let a = order.addGroup(name: "A", apps: ["finder"])
        let hidden = order.addGroup(name: "非表示", apps: ["xcode"])
        let b = order.addGroup(name: "B", apps: ["mail", "safari"])
        let visible = ["finder", "mail", "safari", "notes"] as [String?]
        func drop(_ from: Int, _ index: Int, _ side: StripDropTarget.BoundarySide?, moving: [String] = []) -> StripAppOrder.DropAction? {
            order.dropAction(from: from, to: StripDropTarget(index: index, boundarySide: side), visibleApps: visible, movingApps: moving)
        }
        // グループの中のアプリも、固定なしのアプリも、枠の外なら単独で固定する
        #expect(drop(2, 1, .between) == .app("safari", .solo, .beforeGroup(b)))
        #expect(drop(3, 0, .between) == .app("notes", .solo, .beforeGroup(a)))
        #expect(drop(1, 3, .between) == .app("mail", .solo, .afterGroup(b)))
        // 同じ番号でも、枠の中なら前後のグループに入る
        #expect(drop(3, 1, .previous) == .app("notes", .group(a), .last))
        #expect(drop(3, 1, .following) == .app("notes", .group(b), .first))
        // アプリが分からないウインドウは固定できない
        #expect(order.dropAction(from: 1, to: StripDropTarget(index: 0, boundarySide: .between), visibleApps: ["finder", nil]) == nil)

        order.move("safari", to: .solo, at: .beforeGroup(b))
        #expect(order.items.map(\.id) == [.group(a), .group(hidden), .app("safari"), .group(b)])
        order.move(["notes", "mail"], to: .solo, at: .afterGroup(a))
        #expect(order.items.map(\.id) == [.group(a), .app("notes"), .app("mail"), .group(hidden), .app("safari"), .group(b)])
    }

    @Test("単独で固定したアプリを、枠の外で動かす・固定をやめる")
    func movesSoloAppsAroundGroups() {
        var order = StripAppOrder()
        order.move("mail", to: .solo, at: .last)
        let a = order.addGroup(name: "A", apps: ["finder"])
        order.move("notes", to: .solo, at: .last)
        // 新しいグループは、グループがなければ先頭に入る
        #expect(order.items.map(\.id) == [.group(a), .app("mail"), .app("notes")])
        order.move("mail", to: .solo, at: .beforeGroup(a))

        let visible = ["mail", "mail", "finder", "notes", "safari"] as [String?]
        func drop(_ from: Int, _ index: Int, _ side: StripDropTarget.BoundarySide?, moving: [String] = []) -> StripAppOrder.DropAction? {
            order.dropAction(from: from, to: StripDropTarget(index: index, boundarySide: side), visibleApps: visible, movingApps: moving)
        }
        #expect(drop(0, 3, .between) == .app("mail", .solo, .before("notes")))
        #expect(drop(3, 2, .between) == .app("notes", .solo, .beforeGroup(a)))
        // すぐとなりの隙間は動かない位置。同じアプリの 2 枚目があれば、アプリの中の並べ替えになる
        #expect(drop(1, 2, .between) == nil)
        #expect(drop(0, 2, .between) == .windowInApp)
        #expect(drop(3, 3, .between) == nil)
        #expect(drop(3, 4, .between) == nil)
        // 離れた所にある単独のアプリの前後にも置ける
        #expect(drop(0, 3, .following) == .app("mail", .solo, .before("notes")))
        #expect(drop(0, 4, .previous) == .app("mail", .solo, .after("notes")))
        // 点線の先なら固定をやめる（まとめて選んだ中に、固定したアプリがあるときも）
        #expect(drop(3, 4, .following) == .unregister)
        #expect(drop(2, 5, nil) == .unregister)
        #expect(drop(4, 5, nil) == nil)
        #expect(drop(4, 5, nil, moving: ["safari", "mail"]) == .unregister)
    }

    @Test("グループの見出しは、単独で固定したアプリの前後へも動かせる")
    func movesGroupAroundSoloApps() {
        var order = StripAppOrder()
        let a = order.addGroup(name: "A", apps: ["finder"])
        let b = order.addGroup(name: "B", apps: ["safari"])
        order.move(["mail", "notes"], to: .solo, at: .last)
        order.moveItem(.group(a), toDropIndex: 3, visible: order.items.map(\.id))
        #expect(order.items.map(\.id) == [.group(b), .app("mail"), .group(a), .app("notes")])

        let windows = ["notes", "mail", "finder", "safari", "other"]
        #expect(order.sections(for: windows) { $0 }.map(\.id)
            == [.group(b), .solo(after: b), .group(a), .solo(after: a), .unregistered])
        // 間のグループが見えていなければ、単独のアプリは 1 つにまとまる
        let merged = order.sections(for: ["notes", "mail", "safari"]) { $0 }
        #expect(merged.map(\.id) == [.group(b), .solo(after: b)])
        #expect(merged.last?.windows == ["mail", "notes"])

        order.moveItem(.app("notes"), by: -1)
        order.moveItem(.app("notes"), by: 5)
        #expect(order.items.map(\.id) == [.group(b), .app("mail"), .app("notes"), .group(a)])
    }

    @Test("位置を決めずに所属だけを変えるときは、すでにそこにいるアプリを動かさない")
    func assignsMembership() {
        var order = StripAppOrder()
        let a = order.addGroup(name: "A", apps: ["finder"])
        order.assign(["mail"], to: .solo)
        order.assign(["finder", "mail", "notes"], to: .solo)
        #expect(order.items.map(\.id) == [.group(a), .app("mail"), .app("finder"), .app("notes")])
        order.assign(["notes"], to: .group(a))
        order.assign(["mail"], to: .unregistered)
        #expect(order.items == [.group(.init(id: a, name: "A", apps: ["notes"])), .app("finder")])
    }

    @Test("混ぜた並びに対応する前の保存データは、同じ見た目で読み、前のアプリでも読める形で書く")
    func keepsCompatibilityWithOldData() throws {
        let id = UUID()
        let old = #"{"groups":[{"id":"\#(id.uuidString)","name":"A","apps":["finder"]}],"ungrouped":["mail","notes"]}"#
        var order = try JSONDecoder().decode(StripAppOrder.self, from: Data(old.utf8))
        #expect(order.items.map(\.id) == [.group(id), .app("mail"), .app("notes")])

        order.move("notes", to: .solo, at: .beforeGroup(id))
        let data = try JSONEncoder().encode(order)
        #expect(try JSONDecoder().decode(StripAppOrder.self, from: data) == order)
        struct Old: Decodable { let groups: [StripAppOrder.Group]; let ungrouped: [String] }
        let read = try JSONDecoder().decode(Old.self, from: data)
        #expect(read.groups == order.groups)
        #expect(read.ungrouped == ["notes", "mail"])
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
