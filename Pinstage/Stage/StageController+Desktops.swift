import AppKit
import PinstageCore

/// 複数ディスプレイのデスクトップを同じ画面に出すときの、所属ディスプレイの情報。
struct DesktopListDisplay: Hashable {
    let number: Int
    let title: String
}

typealias DesktopSpaceGroup = DesktopDisplayGroup<DesktopListDisplay?, DesktopListSpace>

enum DesktopListSurface: Equatable {
    case windowBar
    case switcher
}

/// デスクトップ別の切り替え一覧で使う、ボタンと見出しの情報
struct DesktopListSpace: Identifiable, Equatable {
    let id: UInt64
    let name: DesktopName
    let isCurrent: Bool
    let display: DesktopListDisplay?

    var displayNumber: Int? { display?.number }

    var title: String {
        if let display { return "\(display.title) · \(name.title)" }
        return name.title
    }

    var helpTitle: String { isCurrent ? String(localized: "\(title)（現在）") : title }
}

extension StageController {
    /// 設定画面とスイッチャー内の切り替えで、保存と画面収録の許可の扱いをそろえる。
    @discardableResult
    func setWindowSwitcherAppearance(
        _ preferred: WindowSwitcherSettings.Appearance, thumbnails: ThumbnailStore
    ) -> WindowSwitcherSettings.Appearance {
        let changed = windowSwitcherSettings.appearance != preferred
        if changed { windowSwitcherSettings.appearance = preferred }
        return thumbnails.windowSwitcherAppearance(preferred, requestsPermission: changed)
    }

    /// ウインドウバーはその画面のデスクトップ順。メインにだけ出す設定とショートカットでは、全画面を含む。
    func desktopListGroups(on screen: NSScreen, for surface: DesktopListSurface) -> [DesktopSpaceGroup] {
        guard isTrusted, let desktopDisplays else { return [] }
        let display = SkyLight.display(forKey: Self.displayKey(screen), in: desktopDisplays)
        let allDisplays = surface == .switcher || stripSettings.displays == .mainOnly
        let displayed = allDisplays ? desktopDisplays : display.map { [$0] } ?? []
        let displayNames = displayed.count > 1
            ? Dictionary(NSScreen.screens.map { (Self.displayKey($0), $0.localizedName) }, uniquingKeysWith: { first, _ in first })
            : [:]
        let nameCounts = Dictionary(grouping: displayNames.values, by: { $0 }).mapValues(\.count)
        let spaces = displayed.enumerated().flatMap { index, source in
            let displayName = displayNames[source.identifier].map { name in
                (nameCounts[name] ?? 0) > 1 ? "\(name)（\(index + 1)）" : name
            }
            let info = displayed.count > 1
                ? DesktopListDisplay(number: index + 1, title: displayName ?? String(localized: "ディスプレイ \(index + 1)"))
                : nil
            return source.spaces.compactMap { space in
                desktopNames[space.id].map { name in
                    DesktopListSpace(id: space.id, name: name, isCurrent: source.current == space.id,
                                     display: info)
                }
            }
        }
        // 並び順は、ディスプレイもデスクトップも変えない（スイッチャーでも、いまのデスクトップを先頭へ移さない。いまのデスクトップは見た目で示す）
        return DesktopSpaceGroup.grouping(spaces, by: \.display)
    }

    /// 並べ替えずに、選んだウインドウをそのデスクトップで前に出す。
    /// 割り当てが変わった・閉じたなどで行き先がなくなっていれば、そのまま。
    ///
    /// いまのデスクトップにもあるウインドウ（すべてのデスクトップに割り当てたもの）を、いま見ていないデスクトップの欄から選んだときは、
    /// 先にそのデスクトップへ移ってから前に出す（前に出すだけでは、いまのデスクトップのまま出てしまうため。移り方は DesktopSwitch）。
    /// 移れなかったときは、いまのデスクトップで前に出す
    func focusFromDesktopList(_ id: AXUIElement, on desktop: UInt64?) {
        guard isTrusted, let item = item(for: id), !hiddenWindowIDs.contains(id),
              AXWindow.isValid(id) else { return }
        let spaces = windowSpaces?[id]
        if let desktop, spaces?.contains(desktop) != true { return }
        let current = SkyLight.currentSpaces()
        if let desktop, !current.contains(desktop), spaces?.isDisjoint(with: current) == false,
           let screen = screen(showing: desktop) {
            Task { @MainActor in
                let arrived = await DesktopSwitch.show(desktop, on: screen)
                // 実機で、切り替えが効いたかを追えるように残す（開発用のビルドだけ）
                DesktopTrace.log("スイッチャーからデスクトップへ", arrived ? "移れた: \(desktop)" : "移れなかった（いまのデスクトップで出す）: \(desktop)")
                // 選んだウインドウを前に出してから、足がかりのウインドウを片付ける
                if AXWindow.isValid(id) { self.showFromDesktopList(item) }
                DesktopSwitch.finish()
            }
            return
        }
        showFromDesktopList(item)
    }

    /// スイッチャーで選んだグループを呼び出す。いま見ていないデスクトップの欄から選んだときは、先にそのデスクトップへ移ってから呼び出す
    /// （ウインドウを選んだときと同じ。移り方は DesktopSwitch。移れなかったときは、そのまま呼び出す）
    /// - Parameters:
    ///   - desktop: 選んだ欄のデスクトップ（まとめて表示などで分からなければ nil）
    ///   - fallback: グループの覚えたディスプレイがつながっていないときに出すディスプレイ
    func recallFromDesktopList(_ group: StageGroup, on desktop: UInt64?, fallback: NSScreen) {
        Task { @MainActor in
            if let desktop, !SkyLight.currentSpaces().contains(desktop), let screen = screen(showing: desktop) {
                let arrived = await DesktopSwitch.show(desktop, on: screen)
                DesktopTrace.log("スイッチャーからデスクトップへ（グループ）", arrived ? "移れた: \(desktop)" : "移れなかった（そのまま呼び出す）: \(desktop)")
                await recall(group, fallback: screen)
                DesktopSwitch.finish()
            } else {
                await recall(group, fallback: fallback)
            }
        }
    }

    /// そのデスクトップのウインドウバーに並ぶグループ（スイッチャーの、そのデスクトップの欄の最下部に並べる）
    func groups(onDesktop desktop: UInt64) -> [StageGroup] {
        guard let screen = screen(showing: desktop) else { return [] }
        return groups(on: screen, desktop: desktop)
    }

    /// そのデスクトップのあるディスプレイ（デスクトップがすべてのディスプレイにまたがる設定では、メインのディスプレイ）
    private func screen(showing desktop: UInt64) -> NSScreen? {
        guard let display = desktopDisplays?.first(where: { $0.spaces.contains { $0.id == desktop } }) else { return nil }
        return NSScreen.screen(withDisplayUUID: display.identifier) ?? NSScreen.screens.first
    }

    /// スイッチャーで選んだウインドウを前に出す（並べ替えない）
    private func showFromDesktopList(_ item: WindowItem) {
        AXWindow.prepareToShow(item.id, pid: item.pid)
        raiseWindow(item)
        // 外から前に出したときと同じように、実際のフォーカスに青い枠だけを合わせる。
        scheduleFocusSync()
    }
}
