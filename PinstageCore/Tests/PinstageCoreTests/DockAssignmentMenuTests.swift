import Testing
@testable import PinstageCore

@Suite("Dock の割り当て先")
struct DockAssignmentMenuTests {
    typealias Item = DockAssignmentMenu.Item

    /// 「オプション」の中（desktops はデスクトップの項目の名前）
    func options(_ desktops: [String] = ["このデスクトップ"]) -> [Item] {
        [
            Item(title: "Dockに残す", isEnabled: true),
            Item(title: "ログイン時に開く", isEnabled: true),
            Item(title: "Finderに表示", isEnabled: true),
            Item(title: "", isEnabled: false),
            Item(title: "割り当て先:", isEnabled: true),
            Item(title: "すべてのデスクトップ", isEnabled: true),
        ] + desktops.map { Item(title: $0, isEnabled: true) } + [
            Item(title: "なし", isEnabled: true),
        ]
    }

    @Test("ディスプレイが 1 つなら、いちばん下の区切り線から後ろの 4 つで「このデスクトップ」と「なし」を見つける（言葉は見ない）")
    func singleDisplay() {
        #expect(DockAssignmentMenu.section(in: options(), displayCount: 1) == .init(desktops: [6], none: 7))
        let english = options().enumerated().map { index, item in
            Item(title: index == 3 ? "" : "Item \(index)", isEnabled: item.isEnabled)
        }
        #expect(DockAssignmentMenu.section(in: english, displayCount: 1)?.desktop(forDisplayAt: 0) == 6)
    }

    @Test("ディスプレイが複数なら、ディスプレイの順の項目から選ぶ。項目が 1 つ（デスクトップがディスプレイをまたがる設定）なら、どのディスプレイでもそれ")
    func multipleDisplays() {
        let section = DockAssignmentMenu.section(in: options(["ディスプレイ1のデスクトップ", "ディスプレイ2のデスクトップ"]), displayCount: 2)
        #expect(section == .init(desktops: [6, 7], none: 8))
        #expect(section?.desktop(forDisplayAt: 0) == 6)
        #expect(section?.desktop(forDisplayAt: 1) == 7)
        #expect(section?.desktop(forDisplayAt: 2) == nil)
        #expect(DockAssignmentMenu.section(in: options(), displayCount: 2)?.desktop(forDisplayAt: 1) == 6)
    }

    @Test("形が違えば見つからない（ディスプレイの数と合わない・押せない・空）")
    func unexpectedShape() {
        let twoDisplays = options(["ディスプレイ1のデスクトップ", "ディスプレイ2のデスクトップ"])
        #expect(DockAssignmentMenu.section(in: twoDisplays, displayCount: 3) == nil)
        #expect(DockAssignmentMenu.section(in: twoDisplays, displayCount: 1) == nil)
        #expect(DockAssignmentMenu.section(in: options([]), displayCount: 1) == nil)
        var disabled = options()
        disabled[6] = Item(title: "このデスクトップ", isEnabled: false)
        #expect(DockAssignmentMenu.section(in: disabled, displayCount: 1) == nil)
        #expect(DockAssignmentMenu.section(in: [], displayCount: 1) == nil)
    }

    @Test("割り当ては macOS の設定で見て、「すべてのデスクトップ」と決まったデスクトップを分ける（bundle ID の大文字小文字は問わない）")
    func binding() {
        let bindings: [String: Any] = ["com.apple.textedit": "F1B0D821-B928-4F93-AB4A-9E8F3C6B1743", "us.zoom.xos": "AllSpaces"]
        #expect(DockAssignmentMenu.binding(of: "com.apple.TextEdit", in: bindings) == .desktop)
        #expect(DockAssignmentMenu.binding(of: "us.zoom.xos", in: bindings) == .allDesktops)
        #expect(DockAssignmentMenu.binding(of: "com.apple.Notes", in: bindings) == nil)
    }
}
