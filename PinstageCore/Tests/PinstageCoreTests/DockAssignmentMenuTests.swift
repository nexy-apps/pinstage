import Testing
@testable import PinstageCore

@Suite("Dock の割り当て先")
struct DockAssignmentMenuTests {
    typealias Item = DockAssignmentMenu.Item

    func options(all: Bool = false, this: Bool = false, none: Bool = true) -> [Item] {
        [
            Item(title: "Dockに残す", isEnabled: true, isChecked: false),
            Item(title: "ログイン時に開く", isEnabled: true, isChecked: false),
            Item(title: "Finderに表示", isEnabled: true, isChecked: false),
            Item(title: "", isEnabled: false, isChecked: false),
            Item(title: "割り当て先:", isEnabled: true, isChecked: false),
            Item(title: "すべてのデスクトップ", isEnabled: true, isChecked: all),
            Item(title: "このデスクトップ", isEnabled: true, isChecked: this),
            Item(title: "なし", isEnabled: true, isChecked: none),
        ]
    }

    @Test("いちばん下の区切り線から後ろの 4 つで、「このデスクトップ」と「なし」を見つける（言葉は見ない）")
    func findsSection() {
        #expect(DockAssignmentMenu.section(in: options()) == .init(thisDesktop: 6, none: 7, isAssigned: false))
        let english = options().enumerated().map { index, item in
            Item(title: index == 3 ? "" : "Item \(index)", isEnabled: item.isEnabled, isChecked: item.isChecked)
        }
        #expect(DockAssignmentMenu.section(in: english)?.thisDesktop == 6)
    }

    @Test("すべてのデスクトップ・このデスクトップに ✓ があれば、もう割り当ててある")
    func assigned() {
        #expect(DockAssignmentMenu.section(in: options(all: true, none: false))?.isAssigned == true)
        #expect(DockAssignmentMenu.section(in: options(this: true, none: false))?.isAssigned == true)
    }

    @Test("形が違えば見つからない（項目が多い・少ない・押せない）")
    func unexpectedShape() {
        var more = options()
        more.append(Item(title: "デスクトップ（別のディスプレイ）", isEnabled: true, isChecked: false))
        #expect(DockAssignmentMenu.section(in: more) == nil)
        #expect(DockAssignmentMenu.section(in: Array(options().dropLast())) == nil)
        var disabled = options()
        disabled[6] = Item(title: "このデスクトップ", isEnabled: false, isChecked: false)
        #expect(DockAssignmentMenu.section(in: disabled) == nil)
        #expect(DockAssignmentMenu.section(in: []) == nil)
    }
}
