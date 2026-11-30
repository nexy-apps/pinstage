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
        let preferred = surface == .switcher ? display?.current : nil
        return DesktopSpaceGroup.grouping(spaces, by: \.display, prioritizing: { $0.id == preferred })
    }

    /// 並べ替えずに、選んだウインドウをそのデスクトップで前に出す。
    /// 割り当てが変わった・閉じたなどで行き先がなくなっていれば、そのまま。
    ///
    /// いまのデスクトップにもあるウインドウ（すべてのデスクトップに割り当てたもの）を、いま見ていないデスクトップの欄から選んだときは、
    /// 先にそのデスクトップへ移ってから前に出す（前に出すだけでは、いまのデスクトップのまま出てしまうため）。
    /// 移るときは、そのデスクトップにだけあるウインドウのうち、いちばん前のものを先に前に出す（ほかのデスクトップのウインドウを出すときと同じ SkyLight.focus。
    /// macOS には、デスクトップを切り替える公開の API がないため）。
    /// 移れなかったとき（そのデスクトップにふつうのウインドウがない・移り終わらない）は、いまのデスクトップで前に出す
    func focusFromDesktopList(_ id: AXUIElement, on desktop: UInt64?) {
        guard isTrusted, let item = item(for: id), !hiddenWindowIDs.contains(id),
              AXWindow.isValid(id) else { return }
        let spaces = windowSpaces?[id]
        if let desktop, spaces?.contains(desktop) != true { return }
        let current = SkyLight.currentSpaces()
        if let desktop, !current.contains(desktop), spaces?.isDisjoint(with: current) == false,
           let anchor = frontmostWindow(onlyOn: desktop), let anchorID = anchor.windowID,
           SkyLight.focus(windowID: anchorID, pid: anchor.pid) {
            Task { @MainActor in
                // 着くまで最大 1.5 秒待つ
                let arrived = await Waiting.until(limit: .seconds(1.5), interval: .milliseconds(50)) {
                    SkyLight.currentSpaces().contains(desktop)
                }
                // 実機で、切り替えが効いたかを追えるように残す（開発用のビルドだけ）
                DesktopTrace.log("スイッチャーからデスクトップへ",
                                 arrived ? "移れた: \(desktop)（\(anchor.appName) を足がかりに）" : "移れなかった（いまのデスクトップで出す）: \(desktop)")
                guard AXWindow.isValid(id) else { return }
                self.showFromDesktopList(item)
            }
            return
        }
        showFromDesktopList(item)
    }

    /// そのデスクトップにだけあるウインドウのうち、いちばん前のもの（そのデスクトップへ移るときの足がかり）。
    /// すべてのデスクトップに割り当てたもの・しまってあるもの・× で閉じて隠しただけのものは使わない。なければ nil
    private func frontmostWindow(onlyOn desktop: UInt64) -> WindowItem? {
        let candidates = windows.filter { item in
            item.windowID != nil && !item.isMinimized && !hiddenWindowIDs.contains(item.id) && windowSpaces?[item.id] == [desktop]
        }
        guard !candidates.isEmpty else { return nil }
        let byNumber = Dictionary(candidates.compactMap { item in item.windowID.map { (Int($0), item) } }, uniquingKeysWith: { first, _ in first })
        // すべてのウインドウの一覧は、前から後ろの順に並ぶ
        return WindowListEntry.all().lazy.compactMap { byNumber[$0.number] }.first ?? candidates.first
    }

    /// スイッチャーで選んだウインドウを前に出す（並べ替えない）
    private func showFromDesktopList(_ item: WindowItem) {
        AXWindow.prepareToShow(item.id, pid: item.pid)
        raiseWindow(item)
        // 外から前に出したときと同じように、実際のフォーカスに青い枠だけを合わせる。
        scheduleFocusSync()
    }
}
