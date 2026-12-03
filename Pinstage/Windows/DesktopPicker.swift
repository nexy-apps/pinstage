import AppKit
import Carbon.HIToolbox
import Observation
import PinstageCore
import SwiftUI

struct DesktopPickerSection: Identifiable {
    enum ID: Hashable { case desktop(UInt64), current, unassigned, flat }
    let id: ID
    let title: String
    let isCurrent: Bool
    let windows: [WindowItem]
    var badges: [AXUIElement: DesktopPickerBadge] = [:]
    /// 欄の最下部に、ウインドウとは分けて並べるグループ（そのデスクトップのウインドウバーに並ぶもの）
    var groups: [StageGroup] = []
    /// 欄のいちばん下に、アイコンだけで並べるアプリの一覧（選ぶと、このデスクトップに揃える）
    var appSets: [AppSet] = []

    var spaceID: UInt64? {
        if case .desktop(let id) = id { return id }
        return nil
    }

    func rowID(_ window: WindowItem) -> DesktopPickerRowID {
        DesktopPickerRowID(section: id, item: .window(window.id))
    }

    func rowID(_ group: StageGroup) -> DesktopPickerRowID {
        DesktopPickerRowID(section: id, item: .group(group.id))
    }
}

typealias DesktopPickerDisplayGroup = DesktopDisplayGroup<DesktopListDisplay?, DesktopPickerSection>

struct DesktopPickerBadge {
    let text: String
    let title: String
}

struct DesktopPickerRowID: Hashable {
    /// 行の中身（ウインドウか、グループか）
    enum Item: Hashable {
        case window(AXUIElement)
        case group(UUID)
    }

    let section: DesktopPickerSection.ID
    let item: Item
}

/// 選んでいるもの（ウインドウか、グループか。どの欄のものか）
enum DesktopPickerTarget {
    case window(WindowItem, in: DesktopPickerSection)
    case group(StageGroup, in: DesktopPickerSection)

    var section: DesktopPickerSection {
        switch self {
        case .window(_, let section), .group(_, let section): section
        }
    }

    var rowID: DesktopPickerRowID {
        switch self {
        case .window(let window, let section): section.rowID(window)
        case .group(let group, let section): section.rowID(group)
        }
    }

    var window: WindowItem? {
        if case .window(let window, _) = self { return window }
        return nil
    }
}

/// キーで移動するときの塊。各欄の「ウインドウの格子」と「グループの格子」を、別の塊として並べる（列の数が違うため）
private struct DesktopPickerBlock {
    let section: DesktopPickerSection
    let isGroups: Bool

    var count: Int { isGroups ? section.groups.count : section.windows.count }

    func target(at index: Int) -> DesktopPickerTarget {
        isGroups ? .group(section.groups[index], in: section) : .window(section.windows[index], in: section)
    }

    func index(of row: DesktopPickerRowID) -> Int? {
        guard row.section == section.id else { return nil }
        switch row.item {
        case .window(let id): return isGroups ? nil : section.windows.firstIndex { $0.id == id }
        case .group(let id): return isGroups ? section.groups.firstIndex { $0.id == id } : nil
        }
    }
}

@Observable
final class DesktopPickerModel {
    let stage: StageController
    let screen: NSScreen
    let thumbnails: ThumbnailStore
    /// 実際に表示する見た目（サムネイルの許可がなければ、設定上の見た目と異なる）
    private(set) var appearance: WindowSwitcherSettings.Appearance
    private(set) var columns: Int
    /// グループの格子の列の数（ウインドウの格子とは別に、グループのいちばん狭い幅で決める）
    private(set) var groupColumns = 1
    var selected: DesktopPickerRowID?
    /// 打った文字（ウインドウ名・アプリ名で絞り込む）
    private(set) var query = ""
    /// ✓ を付けたウインドウ（space・⌘＋クリック・ステージへのドラッグで付ける。↩ で、まとめてステージに並べる。付けた順）
    private(set) var marked: [AXUIElement] = []
    /// いまのドラッグ（運んでいないときは nil。始めたとき・終えたときだけ変わる）
    private(set) var drag: DesktopPickerDragSession?
    /// 足したことが分かるように、一瞬光らせるグループ
    private(set) var flashingGroup: UUID?
    /// 下の行に出す、ドラッグの知らせ（グループに足した・運べない）。キーを押すか、次のドラッグで消す
    private(set) var dragNotice: String?
    /// 下の帯の「ステージ」の枠（DesktopPickerDrop.space の座標。下の帯が描いたときに覚える）
    @ObservationIgnored var stageDropFrame: CGRect?
    /// 欄のグループの項目の枠（DesktopPickerDrop.space の座標。落とせるものだけ。すべてのデスクトップのグループは、いくつもの欄に出るので、行ごとに覚える）
    @ObservationIgnored var groupDropFrames: [DesktopPickerRowID: CGRect] = [:]
    /// 一覧の見えている範囲（スクロールで隠れたグループの項目には落とさない）
    @ObservationIgnored var listViewport: CGRect = .null
    @ObservationIgnored private var flashTask: Task<Void, Never>?
    var onClose: () -> Void = {}
    /// 表示（グループ分け・見た目・大きさ・絞り込み）を変えたとき（パネルを、中身に合う大きさにする）
    var onLayoutChange: () -> Void = {}
    /// この回の表示で、離したら確定する修飾キー。空なら、Enter やクリックで確定する。
    @ObservationIgnored private var release: WindowSwitcherRelease<NSEvent.ModifierFlags>

    private let focusHistory: WindowFocusHistory<AXUIElement>
    private var previewCapture: DesktopPickerThumbnails?

    /// - Parameters:
    ///   - appearance: 表示する見た目（サムネイルは、画面収録の許可がなければアイコンだけに読み替えたもの）
    ///   - desktop: 最初に選ぶデスクトップ（ウインドウバーのデスクトップのボタンから開いたとき。そのデスクトップの最初のウインドウを選ぶ）
    ///   - shortcutModifiers: ショートカットで開くときの修飾キー。ボタンから開く場合は nil。
    init(
        stage: StageController, screen: NSScreen, thumbnails: ThumbnailStore,
        appearance: WindowSwitcherSettings.Appearance, focusing desktop: UInt64? = nil,
        shortcutModifiers: NSEvent.ModifierFlags? = nil
    ) {
        self.stage = stage
        self.screen = screen
        self.thumbnails = thumbnails
        self.appearance = appearance
        release = WindowSwitcherRelease(confirmation: stage.windowSwitcherSettings.confirmation, shortcutModifiers: shortcutModifiers)
        focusHistory = stage.windowFocusHistory
        columns = WindowSwitcherLayout.columns(
            for: appearance, size: stage.windowSwitcherSettings.displaySize,
            panelWidth: WindowSwitcherLayout.overviewWidth(for: appearance, visibleWidth: screen.visibleFrame.width)
        )
        previewCapture = appearance == .thumbnails ? DesktopPickerThumbnails(thumbnails: thumbnails) : nil
        // 開いたときは、いま前にあるウインドウ（アクティブなウインドウ）を選ぶ。
        // ウインドウバーのデスクトップの番号から開いたときだけ、そのデスクトップの最初のウインドウを選ぶ
        // どちらも見つからなければ選ばずにおく（position(in:) が、いまのデスクトップの最初のウインドウを選んだものとして扱う）
        if let desktop {
            selectDesktop(desktop)
        } else {
            selectActive()
        }
    }

    /// そのデスクトップの最初のウインドウを選ぶ（デスクトップ別ならその見出しの最初、まとめて表示なら、そのデスクトップにある最初のもの）。
    /// ウインドウがなければ、ふつうに開いたときと同じ（先頭）
    private func selectDesktop(_ desktop: UInt64) {
        let visibleSections = sections
        let membership = stage.windowSpaces ?? [:]
        selected = Self.firstRow(in: visibleSections.filter { $0.spaceID == desktop }) { _ in true }
            ?? Self.firstRow(in: visibleSections) { membership[$0.id]?.contains(desktop) == true }
    }

    /// いま前にあるウインドウ（前面のアプリのフォーカスのあるウインドウ）を選ぶ。読めなければ、最後に使ったウインドウ。
    /// スイッチャーは前面のアプリを変えないパネルで開くので、開いたときも前面のアプリのウインドウを読める。
    /// すべてのデスクトップに割り当てたウインドウは、いまのデスクトップの欄の行を選ぶ（select の決まり）
    private func selectActive() {
        if let app = NSWorkspace.shared.frontmostApplication, let focused = AXWindow.focusedWindow(of: app.processIdentifier) {
            // 一覧にないウインドウ（Pinstage の設定の画面など）なら、選ばれずに次へ進む
            select(focused)
            if selected != nil { return }
        }
        select(focusHistory.ordered(stage.windows.map(\.id)).first)
    }

    /// 直前に使っていたウインドウ（いま前にあるウインドウの、1 つ前）を選ぶ。なければそのまま
    private func selectPrevious() {
        let open = stage.windows.map(\.id)
        let recent = focusHistory.ordered(open)
        guard recent.count > 1 else { return }
        select(recent[1])
    }

    /// 設定で選んでいる見た目（サムネイルは、画面収録の許可がない間、アイコンだけで表示する）
    var preferredAppearance: WindowSwitcherSettings.Appearance {
        stage.windowSwitcherSettings.appearance
    }

    var grouping: WindowSwitcherSettings.Grouping {
        stage.windowSwitcherSettings.grouping
    }

    var displaySize: WindowSwitcherSettings.DisplaySize {
        stage.windowSwitcherSettings.displaySize
    }

    var confirmation: WindowSwitcherSettings.Confirmation {
        stage.windowSwitcherSettings.confirmation
    }

    /// 各デスクトップの欄の最下部に、グループを並べるか（設定の「ウインドウスイッチャー」→「グループを表示」）
    var showsGroups: Bool {
        stage.windowSwitcherSettings.showsGroups
    }

    /// 各デスクトップの欄のいちばん下に、アプリの一覧を並べるか（設定の「ウインドウスイッチャー」→「アプリ一覧を表示」）
    var showsAppSets: Bool {
        stage.windowSwitcherSettings.showsAppSets
    }

    var isWaitingForModifierRelease: Bool { release.isWaiting }

    /// サムネイルを選んでいるのに、画面収録の許可がないため、アイコンだけで表示しているか
    var isMissingThumbnailPermission: Bool {
        preferredAppearance == .thumbnails && appearance != .thumbnails
    }

    /// グループ分けを変える（設定にも残す。選んでいるウインドウ・グループはそのまま）
    func setGrouping(_ grouping: WindowSwitcherSettings.Grouping) {
        guard grouping != self.grouping else { return }
        let item = selectedTarget(in: sections)?.rowID.item
        stage.windowSwitcherSettings.grouping = grouping
        relayout(preserving: item)
    }

    /// 見た目を変える（設定にも残す。選んでいるウインドウはそのまま）。
    /// サムネイルは画面収録の許可が要るので、なければ求め、許可が出るまではアイコンだけで表示する
    func setAppearance(_ preferred: WindowSwitcherSettings.Appearance) {
        let item = selectedTarget(in: sections)?.rowID.item
        let shown = stage.setWindowSwitcherAppearance(preferred, thumbnails: thumbnails)
        guard shown != appearance else { return }
        appearance = shown
        previewCapture?.finish()
        previewCapture = shown == .thumbnails ? DesktopPickerThumbnails(thumbnails: thumbnails) : nil
        relayout(preserving: item)
    }

    /// 各デスクトップの欄にグループを並べるかを変える（設定の「グループを表示」と同じ値。選んでいるものはそのまま。
    /// 選んでいたグループが消えたときは、いまのデスクトップの最初のウインドウを選ぶ）
    func setShowsGroups(_ shows: Bool) {
        guard shows != showsGroups else { return }
        let item = selectedTarget(in: sections)?.rowID.item
        stage.windowSwitcherSettings.showsGroups = shows
        relayout(preserving: item)
    }

    /// グループや表示中のウインドウを変えず、大きさと列数だけを合わせ直す。
    func setDisplaySize(_ size: WindowSwitcherSettings.DisplaySize) {
        guard size != displaySize else { return }
        stage.windowSwitcherSettings.displaySize = size
        onLayoutChange()
    }

    func setConfirmation(_ confirmation: WindowSwitcherSettings.Confirmation) {
        guard confirmation != self.confirmation else { return }
        stage.windowSwitcherSettings.confirmation = confirmation
        // Enter に変えたら今の自動確定を止める。自動確定を有効にするのは次にショートカットで開いたとき。
        release.cancel()
    }

    /// 絞り込みの文字を変える（合うものの最初を選ぶ）
    private func setQuery(_ query: String) {
        guard query != self.query else { return }
        self.query = query
        selected = nil
        onLayoutChange()
    }

    /// 一覧の大きさ（幅は見た目と画面の幅で決め、高さは中身に合わせる。決まりは PinstageCore の WindowSwitcherLayout）。
    /// 格子の列の数も、この幅に合わせる（矢印キーで動く列の数も同じ値を使う）
    func fitOverview(in visible: CGRect) -> CGSize {
        let width = WindowSwitcherLayout.overviewWidth(for: appearance, visibleWidth: visible.width)
        let groups = displayGroups
        let sections = groups.flatMap(\.items)
        let displayCount = groups.filter { $0.id != nil }.count
        columns = WindowSwitcherLayout.columns(for: appearance, size: displaySize, panelWidth: width,
                                               showsDisplayGroups: displayCount > 0)
        groupColumns = WindowSwitcherLayout.groupColumns(size: displaySize, panelWidth: width, showsDisplayGroups: displayCount > 0)
        let height = WindowSwitcherLayout.overviewHeight(
            for: appearance, size: displaySize, sectionCounts: sections.map(\.windows.count),
            titledSections: sections.contains { !$0.title.isEmpty }, columns: columns,
            maximumHeight: (visible.height * WindowSwitcherLayout.maximumHeightShare).rounded(.down),
            displayGroupCount: displayCount,
            showsNotice: isMissingThumbnailPermission,
            showsDropBar: stage.isTrusted,
            groupCounts: sections.map(\.groups.count), groupColumns: groupColumns,
            appSetSections: sections.map { !$0.appSets.isEmpty }
        )
        return CGSize(width: width, height: height)
    }

    func panelFrame() -> CGRect {
        let visible = screen.visibleFrame
        return WindowSwitcherLayout.panelFrame(size: fitOverview(in: visible), in: visible)
    }

    private func relayout(preserving item: DesktopPickerRowID.Item?) {
        onLayoutChange()
        switch item {
        case .window(let window): select(window)
        case .group(let group): select(group: group)
        case nil: break
        }
    }

    /// 表示を変えたあとも、同じグループを選んだままにする（すべてのデスクトップのグループは、いまのデスクトップの欄のものを選ぶ。
    /// 見つからなければ選び直さない。選んだ行がなくなったときの決まり（position）で、いまのデスクトップの最初のウインドウになる）
    private func select(group id: UUID) {
        guard let section = currentFirst(sections).first(where: { $0.groups.contains { $0.id == id } }),
              let group = section.groups.first(where: { $0.id == id }) else { return }
        selected = section.rowID(group)
    }

    /// 表示を変えたあとも、同じウインドウを選んだままにする（グループ分けが変わると、行の番号も変わるので探し直す）
    /// そのウインドウの行を選ぶ。すべてのデスクトップに割り当てたウインドウはどの欄にもあるので、いまのデスクトップの欄の行を選ぶ
    /// （ほかのデスクトップの欄の行を選ぶと、決めたときにそのデスクトップへ移ってしまうため）
    private func select(_ window: AXUIElement?) {
        guard let window, let row = Self.firstRow(in: currentFirst(sections), where: { $0.id == window }) else { return }
        selected = row
    }

    /// 選ぶ行を探す順（開いたディスプレイのいまのデスクトップ → ほかのディスプレイのいまのデスクトップ → 残り。表示の並び順は変えない）
    private func currentFirst(_ sections: [DesktopPickerSection]) -> [DesktopPickerSection] {
        let here = stage.currentSpace(on: screen)
        let rank: (DesktopPickerSection) -> Int = { $0.spaceID != nil && $0.spaceID == here ? 0 : $0.isCurrent ? 1 : 2 }
        return sections.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    private static func firstRow(in sections: [DesktopPickerSection], where matches: (WindowItem) -> Bool) -> DesktopPickerRowID? {
        for section in sections {
            if let window = section.windows.first(where: matches) { return section.rowID(window) }
        }
        return nil
    }

    // MARK: - 選んだウインドウの印

    /// ステージに出しているウインドウか（どのディスプレイのステージでも）
    func isOnStage(_ window: WindowItem) -> Bool {
        NSScreen.screens.contains { stage.stage(on: $0).selection.contains(window.id) }
    }

    /// ✓ を付けているか（space・⌘＋クリック・ステージへのドラッグで付ける）
    func isMarked(_ window: WindowItem) -> Bool {
        marked.contains(window.id)
    }

    /// ✓ を付けたウインドウ（付けた順＝並べる順。閉じたものは除く）
    var markedItems: [WindowItem] {
        marked.compactMap(stage.item(for:))
    }

    /// ✓ を外す（下の帯のステージに並べたアイコンを押したとき）
    func unmark(_ window: WindowItem) {
        marked.removeAll { $0 == window.id }
    }

    /// ✓ をすべて外す（一覧の何もない所を押したとき。Finder と同じ）
    func clearMarks() {
        if !marked.isEmpty { marked = [] }
    }

    /// 選んでいるウインドウを、まとめて並べる候補に入れる・外す。
    /// ほかのアプリのウインドウを、いまのデスクトップへ連れてくることはできないので、いまのデスクトップのウインドウだけ選べる（ドラッグと同じ決まり）
    private func toggleMark(_ window: WindowItem) {
        if let index = marked.firstIndex(of: window.id) {
            marked.remove(at: index)
        } else if dragRules.canCarry(window.id) {
            marked.append(window.id)
        } else {
            NSSound.beep()
        }
    }

    private var sections: [DesktopPickerSection] { displayGroups.flatMap(\.items) }

    // MARK: - ドラッグ＆ドロップ（ステージへ入れる・グループに足す）

    /// つかめるウインドウ・運ぶ組み合わせの決まり（PinstageCore の WindowSwitcherDragRules。スペースの印と同じく、いまのデスクトップのものだけ）
    private var dragRules: WindowSwitcherDragRules<AXUIElement> {
        WindowSwitcherDragRules(currentDesktop: stage.currentSpaceIDs)
    }

    /// ドラッグで足せるグループ（開いたディスプレイの、いまのデスクトップのウインドウバーに並ぶもの。まとめて表示で、いちばん下に並べるものも同じ）。
    /// 運べるのはいまのデスクトップのウインドウだけなので、ほかのデスクトップだけに出るグループには足さない
    var dropGroups: [StageGroup] {
        stage.groups(on: screen, desktop: stage.currentSpace(on: screen))
    }

    /// その欄のそのグループの項目に、落とせるか（いまのデスクトップのウインドウバーに並ぶグループだけ）
    func acceptsDrop(on group: StageGroup) -> Bool {
        dropGroups.contains { $0.id == group.id }
    }

    var isDragging: Bool { drag != nil }

    /// いま運んでいるウインドウか（元の項目を薄く描く。すべてのデスクトップのウインドウは、どの欄のものも）
    func isCarried(_ window: WindowItem) -> Bool {
        drag?.ids.contains(window.id) == true
    }

    /// ウインドウをつかんで、少し動かした（印の付いたものをつかんだら、印の付いたものをまとめて運ぶ）。
    /// ほかのデスクトップのウインドウはつかめない（スペースの印と同じく、ビープで知らせる。そのあとの動き・離したときは何もしない）
    func beginDrag(_ window: WindowItem, at location: CGPoint) {
        let items = dragRules.carried(grabbing: window.id, marked: marked).compactMap(stage.item(for:))
        guard !items.isEmpty else {
            NSSound.beep()
            dragNotice = String(localized: "ほかのデスクトップのウインドウは、いまのデスクトップへ連れてこられないので運べません")
            return
        }
        clearDragNotice()
        drag = DesktopPickerDragSession(items: items, location: location)
        moveDrag(to: location)
    }

    func moveDrag(to location: CGPoint) {
        guard let drag else { return }
        drag.location = location
        let target = acceptedTarget(at: location, for: drag)
        if target != drag.target { drag.target = target }
    }

    /// 離した。ステージなら ✓ を付ける（開いたまま。↩ で、✓ を付けたものをまとめて並べる）。グループなら足して、開いたまま光らせる。ほかの所では何もしない
    func endDrag(at location: CGPoint) {
        guard let drag else { return }
        let target = acceptedTarget(at: location, for: drag)
        cancelDrag()
        switch target {
        case .stage:
            // 並べたいウインドウを集める所。落とすたびに並べ替えず、続けて足してから ↩ でまとめて並べる
            marked += drag.items.map(\.id).filter { !marked.contains($0) }
        case .group(let id):
            let name = stage.library.group(id: id)?.name ?? String(localized: singleGroupWord)
            let added = stage.addWindows(drag.items, toGroup: id)
            if added > 0 {
                flash(id)
                dragNotice = String(localized: "「\(name)」に \(added) 個足しました（↩ か esc で閉じる）")
            } else {
                dragNotice = String(localized: "もう「\(name)」に入っています")
            }
        case nil:
            break
        }
    }

    /// その位置にある、落とせるグループの項目（見えている範囲だけ）
    private func groupDrop(at point: CGPoint) -> UUID? {
        guard listViewport.isNull || listViewport.contains(point),
              let row = groupDropFrames.first(where: { $0.value.contains(point) })?.key,
              case .group(let id) = row.item else { return nil }
        return id
    }

    /// ドラッグをやめる（esc・項目が消えた・ジェスチャーが途中で終わった）
    func cancelDrag() {
        if drag != nil { drag = nil }
    }

    /// 下の行の知らせを消す（消すものがあるときだけ書き換える。同じ値でも書き換えると、スイッチャー全体が描き直されるため）
    private func clearDragNotice() {
        if dragNotice != nil { dragNotice = nil }
    }

    /// その位置の、落とせる先（スクロールで隠れたグループ・落とせない先は nil）
    private func acceptedTarget(at point: CGPoint, for drag: DesktopPickerDragSession) -> WindowSwitcherDropTarget? {
        let target = stageDropFrame?.contains(point) == true
            ? WindowSwitcherDropTarget.stage
            : groupDrop(at: point).map(WindowSwitcherDropTarget.group)
        return target.flatMap { drag.accepts($0) ? $0 : nil }
    }

    /// グループの行を一瞬光らせる（足したことが分かるように）
    private func flash(_ id: UUID) {
        flashTask?.cancel()
        flashingGroup = id
        flashTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            self?.flashingGroup = nil
        }
    }

    var displayGroups: [DesktopPickerDisplayGroup] {
        guard stage.isTrusted else { return [] }
        let filter = WindowSwitcherFilter(query: query)
        let windows = stage.windows.filter {
            !stage.hiddenWindowIDs.contains($0.id) && filter.matches(title: $0.title, appName: $0.appName)
        }
        // すべてのディスプレイのデスクトップ（開いたディスプレイのいまのデスクトップが先頭）
        let spaceGroups = stage.desktopListGroups(on: screen, for: .switcher)
        let spaces = spaceGroups.flatMap(\.items)
        if grouping == .byDesktop, spaces.isEmpty {
            // デスクトップを見分けられない場合、分かる範囲だけを出す。
            let (here, other) = (
                windows.filter { stage.currentSpaceIDs.contains($0.id) },
                windows.filter { !stage.currentSpaceIDs.contains($0.id) }
            )
            let current = DesktopPickerSection(id: .current, title: String(localized: "現在のデスクトップ"), isCurrent: true, windows: here)
            return unlabelledGroup([current] + unassignedSection(other))
        }
        let ids = windows.map(\.id)
        let items = Dictionary(windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let membership = stage.windowSpaces ?? [:]
        if grouping == .flat {
            var section = flatSection(focusHistory.ordered(ids).compactMap { items[$0] }, spaces: spaces, membership: membership)
            // まとめて表示では、開いたディスプレイのいまのデスクトップのグループ（下の帯と同じ）を、最下部に並べる
            section.groups = shownGroups(dropGroups, filter: filter)
            // アプリの一覧も、開いたディスプレイのいまのデスクトップに揃えるものとして並べる
            section.appSets = shownAppSets(filter: filter)
            return unlabelledGroup([section])
        }
        let index = DesktopWindowList(windows: ids, membership: membership, desktops: Set(spaces.map(\.id)))
        // アプリの一覧は、どのデスクトップの欄にも同じものを並べる
        let appSets = shownAppSets(filter: filter)
        let groups: [DesktopPickerDisplayGroup] = spaceGroups.compactMap { group in
            group.compactMapItems { space in
                let windows = (index.byDesktop[space.id] ?? []).compactMap { items[$0] }
                let groups = shownGroups(stage.groups(onDesktop: space.id), filter: filter)
                // 絞り込み中は、合うもののないデスクトップやディスプレイの枠を出さない。
                guard query.isEmpty || !windows.isEmpty || !groups.isEmpty || !appSets.isEmpty else { return nil }
                return DesktopPickerSection(id: .desktop(space.id), title: space.name.title, isCurrent: space.isCurrent,
                                            windows: windows, groups: groups, appSets: appSets)
            }
        }
        let unassigned = unassignedSection(index.unassigned.compactMap { items[$0] })
        if let group = groups.first, group.id == nil {
            // 一画面で枠がないときは、所属不明の項目も同じグループに置く。
            return unlabelledGroup(group.items + unassigned)
        }
        return groups + unlabelledGroup(unassigned)
    }

    private func unlabelledGroup(_ sections: [DesktopPickerSection]) -> [DesktopPickerDisplayGroup] {
        sections.isEmpty ? [] : [DesktopPickerDisplayGroup(id: nil, items: sections)]
    }

    /// まとめて表示するときは、複数のデスクトップにあるウインドウも一度だけ出す。
    /// 欄に並べるグループ（設定の「グループを表示」がオフなら並べない。絞り込み中は、名前が合うものだけ）
    private func shownGroups(_ groups: [StageGroup], filter: WindowSwitcherFilter) -> [StageGroup] {
        showsGroups ? groups.filter { filter.matches(title: $0.name, appName: "") } : []
    }

    /// 欄に並べるアプリの一覧（設定の「アプリ一覧を表示」がオフなら並べない。絞り込み中は、名前が合うものだけ）。
    /// どのデスクトップの欄にも同じ一覧を並べる（選んだ欄のデスクトップに揃える）
    private func shownAppSets(filter: WindowSwitcherFilter) -> [AppSet] {
        showsAppSets ? stage.library.appSets.filter { filter.matches(title: $0.name, appName: "") } : []
    }

    private func flatSection(
        _ ordered: [WindowItem], spaces: [DesktopListSpace], membership: [AXUIElement: Set<UInt64>]
    ) -> DesktopPickerSection {
        let current = Set(spaces.filter(\.isCurrent).map(\.id))
        var badges: [AXUIElement: DesktopPickerBadge] = [:]
        for window in ordered {
            let known = membership[window.id, default: []]
            if !known.isDisjoint(with: current) { continue }
            if let space = spaces.first(where: { known.contains($0.id) }) {
                badges[window.id] = DesktopPickerBadge(text: space.name.number.map(String.init) ?? String(localized: "全画面"), title: space.title)
            } else if !stage.currentSpaceIDs.contains(window.id) {
                badges[window.id] = DesktopPickerBadge(text: String(localized: "不明"), title: String(localized: "デスクトップ不明"))
            }
        }
        return DesktopPickerSection(id: .flat, title: "", isCurrent: false, windows: ordered, badges: badges)
    }

    private func unassignedSection(_ windows: [WindowItem]) -> [DesktopPickerSection] {
        guard !windows.isEmpty else { return [] }
        return [DesktopPickerSection(id: .unassigned, title: String(localized: "デスクトップ不明"), isCurrent: false, windows: windows)]
    }

    /// キーで移動するときの塊（各欄のウインドウ → その欄のグループ → 次の欄 …の順）
    private func blocks(_ sections: [DesktopPickerSection]) -> [DesktopPickerBlock] {
        sections.flatMap { section in
            [DesktopPickerBlock(section: section, isGroups: false)]
                + (section.groups.isEmpty ? [] : [DesktopPickerBlock(section: section, isGroups: true)])
        }
    }

    private func position(in blocks: [DesktopPickerBlock]) -> WindowSwitcherNavigation.Position? {
        if let selected {
            for (index, block) in blocks.enumerated() {
                if let item = block.index(of: selected) { return .init(section: index, item: item) }
            }
        }
        // 選んだ行がなくなったときは、いまのデスクトップの最初のウインドウ（なければ、最初にウインドウのある欄）
        let fallback = currentFirst(blocks.filter { !$0.isGroups }.map(\.section)).first { !$0.windows.isEmpty }
        return fallback.flatMap { section in blocks.firstIndex { !$0.isGroups && $0.section.id == section.id } }
            .map { .init(section: $0, item: 0) }
    }

    /// 選んでいるもの（選んだ行がなくなったときは、いまのデスクトップの最初のウインドウ）
    func selectedTarget(in sections: [DesktopPickerSection]) -> DesktopPickerTarget? {
        let blocks = blocks(sections)
        guard let position = position(in: blocks) else { return nil }
        return blocks[position.section].target(at: position.item)
    }

    private var selectedWindow: WindowItem? { selectedTarget(in: sections)?.window }

    /// ウインドウの項目を押した。⌘＋クリックなら、space と同じく ✓ を付ける・外す（その項目を選びもする。ウインドウバーの ⌘＋クリックで足すのと同じ考え）。
    /// ほかは、そのウインドウに切り替える
    func click(_ window: WindowItem, in section: DesktopPickerSection) {
        if NSEvent.modifierFlags.contains(.command) {
            selected = section.rowID(window)
            toggleMark(window)
        } else {
            activate(window, in: section)
        }
    }

    func activate(_ window: WindowItem, in section: DesktopPickerSection) {
        onClose()
        stage.focusFromDesktopList(window.id, on: section.spaceID)
    }

    /// グループを呼び出す（ウインドウバーのグループの行を押したときと同じ。いま見ていないデスクトップの欄なら、先にそのデスクトップへ移る）
    func activate(_ group: StageGroup, in section: DesktopPickerSection) {
        onClose()
        stage.recallFromDesktopList(group, on: section.spaceID, fallback: screen)
    }

    /// アプリの一覧を、その欄のデスクトップに揃える（いま見ていないデスクトップなら、先に移る。まとめて表示では、開いたディスプレイのいまのデスクトップ）
    func activate(_ set: AppSet, in section: DesktopPickerSection) {
        onClose()
        let desktop = section.spaceID
        stage.recallAppSet(set, onDesktop: desktop, screen: desktop.flatMap { stage.screen(showing: $0) } ?? screen)
    }

    /// 決める（↩・修飾キーを離したとき）。✓ を付けたウインドウがあれば、まとめてステージに並べる。
    /// なければ、選んでいるウインドウに切り替えるか、選んでいるグループを呼び出す
    func confirm() {
        let items = markedItems
        if !items.isEmpty {
            onClose()
            stage.present(items, on: screen)
            return
        }
        switch selectedTarget(in: sections) {
        case .window(let window, let section): activate(window, in: section)
        case .group(let group, let section): activate(group, in: section)
        case nil: onClose()
        }
    }

    /// Tab（forward）・⇧Tab で、並びの順に 1 つ進める・戻す（最後の次は最初）
    func step(forward: Bool) {
        let blocks = blocks(sections)
        guard let next = WindowSwitcherNavigation.stepping(
            from: position(in: blocks), forward: forward, counts: blocks.map(\.count)
        ) else { return }
        select(next, in: blocks)
    }

    /// スイッチャーの中でマウスを押した（項目・ドラッグ・右上の切り替えなど）。
    /// マウスで操作し始めたら、この回は修飾キーを離しても決まらない（ドラッグの途中で ⌥ を離しても閉じない。閉じるのは ↩・esc・クリック）
    func noteMouseDown() {
        release.cancel()
    }

    /// 修飾キーが変わった（ショートカットで開いたとき、押していた修飾キーをすべて離したら決める）
    func handleFlagsChanged(_ flags: NSEvent.ModifierFlags) {
        guard release.consumeIfReleased(flags) else { return }
        confirm()
    }

    /// 画面を出す前に修飾キーを離していた（すばやく ⌥Tab を押して離した）。⌘Tab と同じく、1 つ前のウインドウに戻る
    /// （画面が出たときは、アクティブなウインドウを選んでいる。それを決めても何も変わらないので、ここだけ 1 つ前を選ぶ）
    func handleQuickRelease(_ flags: NSEvent.ModifierFlags) {
        guard release.consumeIfReleased(flags) else { return }
        selectPrevious()
        confirm()
    }

    func handleKey(_ event: NSEvent) -> Bool {
        clearDragNotice()
        let command = event.modifierFlags.contains(.command)
        let control = event.modifierFlags.contains(.control)
        switch Int(event.keyCode) {
        case kVK_Escape:
            // ドラッグ・絞り込み・選んだものを先に消し、何もなければ閉じる
            if isDragging {
                cancelDrag()
            } else if !query.isEmpty {
                setQuery("")
            } else if !marked.isEmpty {
                marked = []
            } else {
                onClose()
            }
            return true
        case kVK_Return, kVK_ANSI_KeypadEnter:
            confirm()
            return true
        case kVK_Tab:
            step(forward: !event.modifierFlags.contains(.shift))
            return true
        case kVK_Space where !command && !control:
            if let window = selectedWindow { toggleMark(window) }
            return true
        case kVK_Delete:
            if !query.isEmpty { setQuery(String(query.dropLast())) }
            return true
        case kVK_ANSI_G where command:
            setGrouping(grouping.toggled)
            return true
        case kVK_ANSI_W where command:
            if let window = selectedWindow { stage.close(window) }
            return true
        case kVK_ANSI_Q where command:
            if let window = selectedWindow { stage.quitApp(of: window) }
            return true
        case kVK_ANSI_M where command:
            if let window = selectedWindow { stage.minimize(window) }
            return true
        case let key where command && Self.numberKeys.prefix(3).contains(key):
            // ⌘1 一覧・⌘2 アイコンだけ・⌘3 サムネイル
            let number = (Self.numberKeys.firstIndex(of: key) ?? 0) + 1
            if let appearance = WindowSwitcherSettings.Appearance(shortcutNumber: number) { setAppearance(appearance) }
            return true
        case let key where !command && !control && query.isEmpty && grouping == .byDesktop && Self.numberKeys.contains(key):
            // 数字キー: そのデスクトップの見出しの最初へ（絞り込んでいないとき）
            jump(toSection: (Self.numberKeys.firstIndex(of: key) ?? 0))
            return true
        case kVK_UpArrow: move(.up)
        case kVK_DownArrow: move(.down)
        case kVK_LeftArrow: move(.left)
        case kVK_RightArrow: move(.right)
        default:
            // 文字は絞り込みに足す（⌘・⌃ との組み合わせは除く）
            guard !command, !control, let characters = event.charactersIgnoringModifiers,
                  let first = characters.unicodeScalars.first, !CharacterSet.controlCharacters.contains(first)
            else { return false }
            setQuery(query + characters)
            return true
        }
        return true
    }

    /// 矢印キーで動かす（格子では、上下は同じ列を優先する）
    private func move(_ direction: WindowSwitcherNavigation.Direction) {
        let blocks = blocks(sections)
        guard let position = position(in: blocks) else { return }
        let next = WindowSwitcherNavigation.moving(
            from: position, direction, counts: blocks.map(\.count), columns: blocks.map { $0.isGroups ? groupColumns : columns }
        )
        select(next, in: blocks)
    }

    private func select(_ position: WindowSwitcherNavigation.Position, in blocks: [DesktopPickerBlock]) {
        selected = blocks[position.section].target(at: position.item).rowID
    }

    /// 見出しの数字と数字キーの行き先を、同じ一覧から決める。
    func numberedDesktops(in sections: [DesktopPickerSection]) -> [DesktopPickerSection] {
        guard grouping == .byDesktop, query.isEmpty else { return [] }
        return Array(sections.filter { $0.spaceID != nil }.prefix(Self.numberKeys.count))
    }

    /// その番号（0 から）のデスクトップの最初のウインドウへ（ウインドウがなければ最初のグループへ。どちらもないデスクトップは選べない）
    private func jump(toSection index: Int) {
        let sections = numberedDesktops(in: sections)
        guard sections.indices.contains(index) else { return }
        let section = sections[index]
        // ウインドウがなければ、その欄のグループの最初へ
        if let window = section.windows.first {
            selected = section.rowID(window)
        } else if let group = section.groups.first {
            selected = section.rowID(group)
        }
    }

    /// 数字のキー（1〜9。⌘1〜3 は見た目、数字だけならデスクトップへ移る）
    private static let numberKeys = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                                     kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]

    func setPreviewVisible(_ row: DesktopPickerRowID, window: WindowItem, _ visible: Bool) {
        previewCapture?.setVisible(row, window: window, visible)
    }

    func finish() {
        release.cancel()
        cancelDrag()
        flashTask?.cancel()
        previewCapture?.finish()
    }
}

/// スイッチャーの 1 回のドラッグ（運ぶもの・ポインタの位置・ポインタの下の落とす先）。
/// 位置は動かすたびに変わるので、モデルとは別の @Observable にして、位置を読む見本と、落とす先を読む下の帯だけを描き直す
@Observable
final class DesktopPickerDragSession {
    /// 運ぶウインドウ（運ぶ順）
    let items: [WindowItem]
    /// 運ぶウインドウの見分け（元の項目を薄く描く）
    let ids: Set<AXUIElement>
    /// ドラッグしているポインタの位置（DesktopPickerDrop.space の座標）
    var location: CGPoint
    /// ポインタの下の、落とせる先（落とせない所では nil）
    var target: WindowSwitcherDropTarget?
    /// グループに入れられる手がかり（落とせる先かを、動かすたびに引き直さないように、始めたときに 1 回だけ作る）
    @ObservationIgnored private let signatures: [WindowSignature?]

    init(items: [WindowItem], location: CGPoint) {
        self.items = items
        ids = Set(items.map(\.id))
        signatures = items.map(\.signature)
        self.location = location
    }

    /// その先に落とせるか（決まりは PinstageCore の WindowSwitcherDrop）
    func accepts(_ target: WindowSwitcherDropTarget) -> Bool {
        WindowSwitcherDrop.accepts(target, carried: signatures)
    }
}

/// ウインドウバーのボタンとショートカットで、同じ一覧を別の場所に出す。
final class DesktopPickerController: NSObject, NSWindowDelegate {
    private let stage: StageController
    private let thumbnails: ThumbnailStore
    private var panel: KeyboardPanel?
    private var activeModel: DesktopPickerModel?
    private weak var sourceStrip: StripController?
    private var localClick: Any?
    private var globalClick: Any?

    init(stage: StageController, thumbnails: ThumbnailStore) {
        self.stage = stage
        self.thumbnails = thumbnails
    }

    /// ショートカット（⌥Tab）で開く。ポインタのあるディスプレイの真ん中に出す。
    /// アクティブなウインドウを選んで開く。すでにショートカットで開いていれば、確定方法にかかわらず次へ進む。
    func openFromShortcut(modifiers: NSEvent.ModifierFlags) {
        if sourceStrip == nil, let model = activeModel {
            model.step(forward: true)
            return
        }
        guard let screen = StageController.screenUnderPointer else { return }
        // コールバックが届く前にキーを離しても確定できるよう、現在の状態でなく登録した修飾キーを渡す。
        show(on: screen, shortcutModifiers: modifiers)
    }

    /// ウインドウバーのデスクトップのボタンから開く。⌥Tab と同じ画面を、そのウインドウバーのディスプレイの真ん中に出す
    /// - Parameter desktop: 最初に選ぶデスクトップ（nil ならまとめボタン。アクティブなウインドウを選ぶ）
    func show(desktop: UInt64?, from strip: StripController) {
        guard stage.stripSettings.showsDesktopList, strip.isShown, strip.isOnActiveSpace else { return }
        show(on: strip.screen, focusing: desktop, from: strip)
    }

    /// 切り替え画面を、そのディスプレイの真ん中に出す（大きさは中身に合わせ、表示を変えたら合わせ直す）
    /// - Parameter strip: 開いたウインドウバー（開いている間、自動で隠さない）
    /// - Parameter shortcutModifiers: ショートカットで開いたときの修飾キー。ボタンから開く場合は nil。
    private func show(
        on screen: NSScreen, focusing desktop: UInt64? = nil, from strip: StripController? = nil,
        shortcutModifiers: NSEvent.ModifierFlags? = nil
    ) {
        let appearance = thumbnails.windowSwitcherAppearance(stage.windowSwitcherSettings.appearance)
        let model = DesktopPickerModel(stage: stage, screen: screen, thumbnails: thumbnails, appearance: appearance,
                                       focusing: desktop, shortcutModifiers: shortcutModifiers)
        let frame = model.panelFrame()
        guard frame.width > 0, frame.height > 0 else { return }
        close()
        let panel = KeyboardPanel()
        let hosting = StripHostingView(rootView: DesktopPickerView(model: model))
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.keyHandler = { model.handleKey($0) }
        panel.flagsHandler = { model.handleFlagsChanged($0) }
        panel.setFrame(frame, display: true)
        panel.delegate = self
        model.onClose = { [weak self] in self?.close() }
        // 画面の中で表示を変えたら、パネルを中身に合う大きさにする（画面の真ん中のまま）
        model.onLayoutChange = { [weak self, weak model] in
            guard let self, let model, let panel = self.panel, self.activeModel === model else { return }
            panel.setFrame(model.panelFrame(), display: true, animate: true)
        }
        sourceStrip = strip
        strip?.windowSwitcherIsOpen = true
        activeModel = model
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
        watchOutsideClicks()
        // 出すまでの間に修飾キーを離していたら（すばやく ⌥Tab を押して離したとき）、すぐ決める（1 つ前のウインドウに戻る）
        if model.isWaitingForModifierRelease {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak model] in
                model?.handleQuickRelease(NSEvent.modifierFlags)
            }
        }
    }

    /// 一覧をキーにしないウインドウ（ストリップなど）を押した場合も、一覧の外なら閉じる。
    private func watchOutsideClicks() {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localClick = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            guard let self else { return event }
            if event.window === panel {
                activeModel?.noteMouseDown()
            } else {
                close()
            }
            return event
        }
        globalClick = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    func close(openedFrom strip: StripController? = nil) {
        if let strip, sourceStrip !== strip { return }
        guard let panel else { return }
        self.panel = nil
        activeModel?.finish()
        activeModel = nil
        sourceStrip?.windowSwitcherIsOpen = false
        sourceStrip = nil
        if let localClick { NSEvent.removeMonitor(localClick) }
        if let globalClick { NSEvent.removeMonitor(globalClick) }
        localClick = nil
        globalClick = nil
        panel.delegate = nil
        panel.orderOut(nil)
        // クリックの処理の途中でも閉じられるよう、中身を手放すのは次の処理に任せる。
        DispatchQueue.main.async {
            panel.contentView = nil
            panel.keyHandler = nil
            panel.flagsHandler = nil
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if notification.object as? NSWindow === panel { close() }
    }

    #if DEBUG
    /// 見本に描く一覧と、その大きさ（本物と同じく中身に合わせる）。model にキーを送ると、選択・印が本物と同じく変わる（README の画像で使う）
    /// - Parameters:
    ///   - desktop: 最初に選ぶデスクトップ（ウインドウバーのボタンから開いたとき）
    ///   - visible: 開くディスプレイの使える範囲（本物と同じく、この中に収まるように並べる）
    static func preview(
        stage: StageController, screen: NSScreen, focusing desktop: UInt64? = nil,
        appearance: WindowSwitcherSettings.Appearance = .icons, fitting visible: CGRect = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    ) -> (model: DesktopPickerModel, view: some View, size: CGSize) {
        let model = DesktopPickerModel(stage: stage, screen: screen, thumbnails: ThumbnailStore(),
                                       appearance: appearance, focusing: desktop)
        let size = model.fitOverview(in: visible)
        // 見本に実際の画面は撮らない。撮れないときのアイコンと名前を描く。
        model.finish()
        return (model, DesktopPickerView(model: model), size)
    }
    #endif
}
