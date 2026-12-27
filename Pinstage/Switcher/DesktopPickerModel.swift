import AppKit
import Carbon.HIToolbox
import Observation
import PinstageCore

/// スイッチャー内の特定の欄にあるアプリグループを識別する鍵（ドラッグ枠の記録用）
struct DesktopPickerAppGroupKey: Hashable {
    let section: DesktopPickerSection.ID
    let groupID: UUID
}

/// スイッチャー内でウインドウをドラッグして並び順・アプリグループを変えるときの移動先
enum DesktopPickerReorderTarget: Equatable {
    /// アプリグループ枠・下の帯の落とし先に落として、所属だけを変える
    case assign(StripAppOrder.Section)
    /// アプリグループ枠のすぐ外（前か後ろ）に、単独で固定する
    case besideGroup(DesktopPickerAppGroupKey, before: Bool)
    /// ウインドウ項目の前（before: true）または後ろ（before: false）へ移動
    case window(row: DesktopPickerRowID, before: Bool)
}

/// ウインドウの項目の前か後ろ（挿入線を引く場所）
struct DesktopPickerRowEdge: Equatable {
    let row: DesktopPickerRowID
    let before: Bool
}

/// スイッチャーの各デスクトップ（またはまとめて表示）の中で、アプリグループ・単独で固定・固定なしを分けるまとまり。
struct DesktopPickerAppGroup: Identifiable {
    let id: StripAppOrder.SpanID
    let title: String?
    let isFramedGroup: Bool
    let hasDivider: Bool
    let windows: [WindowItem]
}

struct DesktopPickerSection: Identifiable {
    enum ID: Hashable { case desktop(UInt64), current, unassigned, flat }
    let id: ID
    let title: String
    let isCurrent: Bool
    let windows: [WindowItem]
    /// アプリグループが有効でまとまりを表示するときの内訳（空なら従来のフラット表示）
    var appGroups: [DesktopPickerAppGroup] = []
    var badges: [AXUIElement: DesktopPickerBadge] = [:]
    /// 欄の最下部に、ウインドウとは分けて並べるグループ（そのデスクトップのウインドウバーに並ぶもの）
    var windowSets: [WindowSet] = []
    /// 欄のいちばん下に、アイコンだけで並べるアプリの一覧（選ぶと、このデスクトップに揃える）
    var appSets: [AppSet] = []

    /// 固定した並び（グループと単独で固定したアプリ）と、その行の番号の範囲（windows の中での番号）
    var fixedItems: [StripFixedItem] { StripFixedItem.items(in: appGroups.map { ($0.id, $0.windows) }) }

    /// ウインドウ・グループ・アプリ一覧のすべてが空か（絞り込み結果が 0 件かの判定に使う）
    var isEmpty: Bool { windows.isEmpty && windowSets.isEmpty && appSets.isEmpty }

    var spaceID: UInt64? {
        if case .desktop(let id) = id { return id }
        return nil
    }

    func rowID(_ window: WindowItem) -> DesktopPickerRowID {
        DesktopPickerRowID(section: id, item: .window(window.id))
    }

    func rowID(_ windowSet: WindowSet) -> DesktopPickerRowID {
        DesktopPickerRowID(section: id, item: .windowSet(windowSet.id))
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
        case windowSet(UUID)
    }

    let section: DesktopPickerSection.ID
    let item: Item
}

/// 選んでいるもの（ウインドウか、グループか。どの欄のものか）
enum DesktopPickerTarget {
    case window(WindowItem, in: DesktopPickerSection)
    case windowSet(WindowSet, in: DesktopPickerSection)

    var section: DesktopPickerSection {
        switch self {
        case .window(_, let section), .windowSet(_, let section): section
        }
    }

    var rowID: DesktopPickerRowID {
        switch self {
        case .window(let window, let section): section.rowID(window)
        case .windowSet(let windowSet, let section): section.rowID(windowSet)
        }
    }

    var window: WindowItem? {
        if case .window(let window, _) = self { return window }
        return nil
    }
}

/// キーで移動するときの塊。各欄の「ウインドウの格子（アプリグループごと）」と「ウインドウセットの格子」を別の塊として並べる
private struct DesktopPickerBlock {
    enum Content {
        case windows([WindowItem])
        case windowSets([WindowSet])
    }

    let section: DesktopPickerSection
    let content: Content

    var isWindowSetBlock: Bool {
        if case .windowSets = content { return true }
        return false
    }

    var count: Int {
        switch content {
        case .windows(let items): items.count
        case .windowSets(let sets): sets.count
        }
    }

    func target(at index: Int) -> DesktopPickerTarget {
        switch content {
        case .windows(let items): .window(items[index], in: section)
        case .windowSets(let sets): .windowSet(sets[index], in: section)
        }
    }

    func index(of row: DesktopPickerRowID) -> Int? {
        guard row.section == section.id else { return nil }
        switch (content, row.item) {
        case (.windows(let items), .window(let id)): return items.firstIndex { $0.id == id }
        case (.windowSets(let sets), .windowSet(let id)): return sets.firstIndex { $0.id == id }
        default: return nil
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
    /// パネル内のウインドウ配置に使える横幅（アイコン・サムネイルのグループ横並び幅計算と同期させる）
    private(set) var availableWidth: CGFloat = 0
    /// グループの格子の列の数（ウインドウの格子とは別に、グループのいちばん狭い幅で決める）
    private(set) var windowSetColumns = 1
    var selected: DesktopPickerRowID?
    /// 打った文字（ウインドウ名・アプリ名で絞り込む）
    private(set) var query = ""
    /// すべてのキーの一覧（⌘/・下の案内の右端のボタン）を出しているか
    var showsKeyList = false
    /// ✓ を付けたウインドウ（space・⌘＋クリック・ステージへのドラッグで付ける。↩ で、まとめてステージに並べる。付けた順）
    private(set) var marked: [AXUIElement] = []
    /// いまのドラッグ（運んでいないときは nil。始めたとき・終えたときだけ変わる）
    private(set) var drag: DesktopPickerDragSession?
    /// いまドラッグして並べ替えているアプリグループ
    private(set) var groupDrag: DesktopPickerGroupDragSession?
    /// 足したことが分かるように、一瞬光らせるグループ
    private(set) var flashingWindowSet: UUID?
    /// 下の行に出す、ドラッグの知らせ（グループに足した・運べない）。キーを押すか、次のドラッグで消す
    private(set) var dragNotice: String?
    /// 下の帯の「ステージ」の枠（DesktopPickerDrop.space の座標。下の帯が描いたときに覚える）
    @ObservationIgnored var stageDropFrame: CGRect?
    /// 欄のグループの項目の枠（DesktopPickerDrop.space の座標。落とせるものだけ。すべてのデスクトップのグループは、いくつもの欄に出るので、行ごとに覚える）
    @ObservationIgnored var windowSetDropFrames: [DesktopPickerRowID: CGRect] = [:]
    /// ウインドウ項目ごとの枠（スイッチャー内のドラッグ並び替え用。DesktopPickerDrop.space の座標）
    @ObservationIgnored var windowDropFrames: [DesktopPickerRowID: CGRect] = [:]
    /// アプリグループ枠ごとの座標（ウインドウ追加・グループごと並べ替え用。DesktopPickerDrop.space の座標）
    @ObservationIgnored var appGroupDropFrames: [DesktopPickerAppGroupKey: CGRect] = [:]
    /// ドラッグ中だけ下の帯に出す、画面未表示の作成済みグループチップの枠
    @ObservationIgnored var dropTrayFrames: [StripAppOrder.Section: CGRect] = [:]
    /// 各デスクトップ欄の枠（別ディスプレイへの移動・別の仮想デスクトップへの移動不可の判定用。DesktopPickerDrop.space の座標）
    @ObservationIgnored var sectionDropFrames: [DesktopPickerSection.ID: CGRect] = [:]
    /// 禁止ポインターに替えている間か（元の矢印へ戻すかの判断に使う）
    @ObservationIgnored private var showsBlockedCursor = false
    /// 一覧の見えている範囲（スクロールで隠れたグループの項目には落とさない）
    @ObservationIgnored var listViewport: CGRect = .null
    @ObservationIgnored private var flashTask: Task<Void, Never>?
    var onClose: () -> Void = {}
    /// 表示（グループ分け・見た目・大きさ・絞り込み）を変えたとき（パネルを、中身に合う大きさにする）
    var onLayoutChange: () -> Void = {}
    /// ダイアログ（グループ名入力）を出す間、パネルを一時的に下げておく
    @ObservationIgnored var whilePrompting: (() -> Void) -> Void = { $0() }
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
        let initialWidth = WindowSwitcherLayout.overviewWidth(for: appearance, visibleWidth: screen.visibleFrame.width)
        columns = WindowSwitcherLayout.columns(
            for: appearance, size: stage.windowSwitcherSettings.displaySize,
            panelWidth: initialWidth
        )
        availableWidth = WindowSwitcherLayout.usableWidth(panelWidth: initialWidth)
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
        select(recentVisibleWindowIDs.first)
    }

    /// 直前に使っていたウインドウ（いま前にあるウインドウの、1 つ前）を選ぶ。なければそのまま
    private func selectPrevious() {
        let recent = recentVisibleWindowIDs
        guard recent.count > 1 else { return }
        select(recent[1])
    }

    /// × で閉じて隠したウインドウは履歴には残すが、スイッチャーで選ぶ候補にはしない。
    private var recentVisibleWindowIDs: [AXUIElement] {
        focusHistory.ordered(stage.visibleWindows.map(\.id))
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
    var showsWindowSets: Bool {
        stage.windowSwitcherSettings.showsWindowSets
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
    func setShowsWindowSets(_ shows: Bool) {
        guard shows != showsWindowSets else { return }
        let item = selectedTarget(in: sections)?.rowID.item
        stage.windowSwitcherSettings.showsWindowSets = shows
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
        let windowSets = displayGroups
        let sections = windowSets.flatMap(\.items)
        let displayCount = windowSets.filter { $0.id != nil }.count
        columns = WindowSwitcherLayout.columns(for: appearance, size: displaySize, panelWidth: width,
                                               showsDisplayGroups: displayCount > 0)
        availableWidth = WindowSwitcherLayout.usableWidth(panelWidth: width, showsDisplayGroups: displayCount > 0)
        windowSetColumns = WindowSwitcherLayout.windowSetColumns(size: displaySize, panelWidth: width, showsDisplayGroups: displayCount > 0)
        let height = WindowSwitcherLayout.overviewHeight(
            for: appearance, size: displaySize, sectionCounts: sections.map(\.windows.count),
            titledSections: sections.contains { !$0.title.isEmpty }, columns: columns,
            maximumHeight: (visible.height * WindowSwitcherLayout.maximumHeightShare).rounded(.down),
            displayGroupCount: displayCount,
            showsNotice: isMissingThumbnailPermission,
            showsDropBar: stage.isTrusted,
            windowSetCounts: sections.map(\.windowSets.count), windowSetColumns: windowSetColumns,
            appSetSections: sections.map { !$0.appSets.isEmpty },
            appGroupBlocks: sections.map { section in
                section.appGroups.map {
                    WindowSwitcherLayout.AppGroupBlock(count: $0.windows.count, isFramedGroup: $0.isFramedGroup, hasDivider: $0.hasDivider)
                }
            },
            availableWidth: availableWidth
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
        case .windowSet(let windowSet): select(windowSet: windowSet)
        case nil: break
        }
    }

    /// 表示を変えたあとも、同じグループを選んだままにする（すべてのデスクトップのグループは、いまのデスクトップの欄のものを選ぶ。
    /// 見つからなければ選び直さない。選んだ行がなくなったときの決まり（position）で、いまのデスクトップの最初のウインドウになる）
    private func select(windowSet id: UUID) {
        guard let section = currentFirst(sections).first(where: { $0.windowSets.contains { $0.id == id } }),
              let windowSet = section.windowSets.first(where: { $0.id == id }) else { return }
        selected = section.rowID(windowSet)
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

    /// 接続中のディスプレイのステージに出しているウインドウか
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

    /// 右クリックのアプリグループ操作で対象にするアプリ一覧（✓ を付けたウインドウなら ✓ 付き全体、それ以外は単体）
    func contextMenuApps(for window: WindowItem) -> [String] {
        let selectedWindows = markedItems.map { (id: $0.id, app: $0.bundleID) }
        return StripAppOrder.targetApps(for: window.id, app: window.bundleID, in: selectedWindows)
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
    var dropWindowSets: [WindowSet] {
        stage.windowSets(on: screen, desktop: stage.currentSpace(on: screen))
    }

    /// その欄のそのグループの項目に、落とせるか（いまのデスクトップのウインドウバーに並ぶグループだけ）
    func acceptsDrop(on windowSet: WindowSet) -> Bool {
        dropWindowSets.contains { $0.id == windowSet.id }
    }

    var isDragging: Bool { drag != nil }
    var isDraggingGroup: Bool { groupDrag != nil }

    /// ドラッグ中のウインドウやアプリグループを、別ディスプレイの現在欄として受け入れようとしているか
    func isDisplayDropTarget(_ sectionID: DesktopPickerSection.ID) -> Bool {
        drag?.targetDisplaySectionID == sectionID || groupDrag?.targetDisplaySectionID == sectionID
    }

    /// 別の仮想デスクトップ欄の上へドラッグしていて、移動できない状態か（禁止ポインターと案内を出す）
    var isBlockedDesktopDrop: Bool {
        drag?.isBlockedDesktopDrop == true || groupDrag?.isBlockedDesktopDrop == true
    }

    /// ドラッグ中だけ下の帯に出す行き先（画面のどの欄にも表示されていない作成済みグループと、ドラッグ元の欄に見えていない「単独で固定」「固定なし」）
    var trayTargets: [StripAppOrder.Section] {
        guard let drag, drag.items.contains(where: { $0.bundleID != nil }) else { return [] }
        let order = stage.stripAppOrder
        let sections = sections
        let visibleIDs = Set(sections.flatMap(\.appGroups).compactMap { group -> UUID? in
            if case .group(let id) = group.id { return id }
            return nil
        })
        var targets = order.groups.filter { !visibleIDs.contains($0.id) }.map { StripAppOrder.Section.group($0.id) }
        let source = sections.first { $0.id == drag.sourceSectionID }?.windows ?? []
        let isUnregistered: (WindowItem) -> Bool = { ($0.bundleID.map(order.section(of:)) ?? .unregistered) == .unregistered }
        // グループの枠のすぐ外や、単独で固定したウインドウの前後に落とせるときは、専用の行き先を出さない
        if source.allSatisfy(isUnregistered) { targets.append(.solo) }
        if !source.contains(where: isUnregistered) { targets.append(.unregistered) }
        return targets
    }

    /// いま運んでいるウインドウか（元の項目を薄く描く。すべてのデスクトップのウインドウは、どの欄のものも）
    func isCarried(_ window: WindowItem) -> Bool {
        drag?.ids.contains(window.id) == true
    }

    /// ウインドウをつかんで、少し動かした（印の付いたものをつかんだら、印の付いたものをまとめて運ぶ）。
    /// ほかのデスクトップのウインドウも、固定順・アプリグループ変更のために運べる（ステージ帯・ウインドウセット・別ディスプレイ移動は現在デスクトップのみ）
    func beginDrag(_ window: WindowItem, in section: DesktopPickerSection, at location: CGPoint) {
        let currentCarried = dragRules.carried(grabbing: window.id, marked: marked).compactMap(stage.item(for:))
        let items = currentCarried.isEmpty ? [window] : currentCarried
        let canDropOnStage = !currentCarried.isEmpty
        clearDragNotice()
        drag = DesktopPickerDragSession(
            items: items, location: location, canDropOnStageOrWindowSet: canDropOnStage,
            sourceSectionID: section.id
        )
        moveDrag(to: location)
    }

    func moveDrag(to location: CGPoint) {
        guard let drag else { return }
        drag.location = location
        let resolved = resolveDrop(at: location, for: drag)
        if resolved.target != drag.target { drag.target = resolved.target }
        if resolved.display?.sectionID != drag.targetDisplaySectionID { drag.targetDisplaySectionID = resolved.display?.sectionID }
        if resolved.reorder != drag.reorderTarget { drag.reorderTarget = resolved.reorder }
        if resolved.isBlocked != drag.isBlockedDesktopDrop { drag.isBlockedDesktopDrop = resolved.isBlocked }
        updateDragCursor(blocked: resolved.isBlocked)
    }

    /// ポインタの下で離したときの行き先（下の帯 → 空グループのチップ → デスクトップ欄の順で調べる）
    private struct DragResolution {
        var target: WindowSwitcherDropTarget?
        var display: (sectionID: DesktopPickerSection.ID, screen: NSScreen)?
        var reorder: DesktopPickerReorderTarget?
        var isBlocked = false
    }

    private func resolveDrop(at point: CGPoint, for drag: DesktopPickerDragSession) -> DragResolution {
        let hit = sectionDropOutcome(at: point, sourceSection: drag.sourceSectionID,
                                     canMoveToDisplay: drag.canDropOnStageOrWindowSet)
        if case .blockedDesktop = hit { return DragResolution(isBlocked: true) }
        if let target = acceptedTarget(at: point, for: drag) { return DragResolution(target: target) }
        if let section = trayTarget(at: point), drag.items.contains(where: { $0.bundleID != nil }) {
            return DragResolution(reorder: .assign(section))
        }
        switch hit {
        case .otherDisplay(let id, let screen):
            return DragResolution(display: (id, screen))
        case .sameSection:
            return DragResolution(reorder: acceptedReorderTarget(at: point, for: drag, in: drag.sourceSectionID))
        case .blockedDesktop, .none:
            return DragResolution()
        }
    }

    /// 離した。ステージなら ✓ を付ける・ウインドウセットなら足す・別ディスプレイの現在欄なら移す・グループ枠やウインドウの上なら並び順と所属を更新する。
    /// 別の仮想デスクトップ欄の上では何もしない
    func endDrag(at location: CGPoint) {
        guard let drag else { return }
        let resolved = resolveDrop(at: location, for: drag)
        cancelDrag()
        switch resolved.target {
        case .stage:
            // 並べたいウインドウを集める所。落とすたびに並べ替えず、続けて足してから ↩ でまとめて並べる
            marked += drag.items.map(\.id).filter { !marked.contains($0) }
        case .windowSet(let id):
            let name = stage.library.windowSet(id: id)?.name ?? String(localized: singleWindowSetName)
            let added = stage.addWindows(drag.items, toWindowSet: id)
            if added > 0 {
                flash(id)
                dragNotice = String(localized: "「\(name)」に \(added) 枚追加しました（↩ または esc で閉じる）")
            } else {
                dragNotice = String(localized: "もう「\(name)」に入っています")
            }
        case nil:
            if let display = resolved.display {
                stage.move(drag.items, to: display.screen, dropIndex: nil, visible: [], raise: false)
                notifyMovedToDisplay(display.sectionID)
                onLayoutChange()
            } else if let reorder = resolved.reorder {
                applyReorderDrop(reorder, items: drag.items)
            }
        }
    }

    /// ドラッグをやめる（esc・項目が消えた・ジェスチャーが途中で終わった）。禁止ポインターにしていたら矢印に戻す
    func cancelDrag() {
        if drag != nil { drag = nil }
        if groupDrag != nil { groupDrag = nil }
        updateDragCursor(blocked: false)
    }

    /// 別の仮想デスクトップへは移動できないと伝えるため、ポインターを禁止の形にする（blocked）・矢印に戻す
    /// （スイッチャーのパネルは前面アプリでないことがあるので、先に SkyLight でカーソル変更を受け付けてもらう）
    private func updateDragCursor(blocked: Bool) {
        if blocked {
            SkyLight.allowCursorChangesInBackground()
            NSCursor.operationNotAllowed.set()
            showsBlockedCursor = true
        } else if showsBlockedCursor {
            showsBlockedCursor = false
            NSCursor.arrow.set()
        }
    }

    /// アプリグループの見出しをつかんで並べ替え・別ディスプレイ移動を始める
    func beginGroupDrag(
        _ groupID: UUID, name: String, items: [WindowItem], in sectionID: DesktopPickerSection.ID,
        visibleItems: [StripAppOrder.ItemID], at location: CGPoint
    ) {
        clearDragNotice()
        groupDrag = DesktopPickerGroupDragSession(
            groupID: groupID, groupName: name, items: items, sectionID: sectionID,
            visibleItems: visibleItems, location: location
        )
        moveGroupDrag(to: location)
    }

    func moveGroupDrag(to location: CGPoint) {
        guard let groupDrag else { return }
        groupDrag.location = location
        let resolved = resolveGroupDrop(at: location, for: groupDrag)
        let displaySectionID = resolved.section.displaySectionID
        if groupDrag.targetDisplaySectionID != displaySectionID { groupDrag.targetDisplaySectionID = displaySectionID }
        if groupDrag.dropIndex != resolved.index { groupDrag.dropIndex = resolved.index }
        let edge = resolved.index.flatMap { soloEdge(at: $0, in: groupDrag.targetSectionID) }
        if groupDrag.soloEdge != edge { groupDrag.soloEdge = edge }
        if groupDrag.isBlockedDesktopDrop != resolved.section.isBlocked {
            groupDrag.isBlockedDesktopDrop = resolved.section.isBlocked
        }
        updateDragCursor(blocked: resolved.section.isBlocked)
    }

    func endGroupDrag(at location: CGPoint) {
        guard let groupDrag else { return }
        let resolved = resolveGroupDrop(at: location, for: groupDrag)
        cancelDrag()
        if let index = resolved.index {
            stage.stripAppOrder.moveItem(.group(groupDrag.groupID), toDropIndex: index, visible: resolved.visibleItems)
        }
        if case .otherDisplay(let sectionID, let screen) = resolved.section {
            stage.move(groupDrag.items, to: screen, dropIndex: nil, visible: [], raise: false)
            notifyMovedToDisplay(sectionID)
        }
        if resolved.index != nil || resolved.section.displaySectionID != nil {
            onLayoutChange()
        }
    }

    /// 挿入線を出すときと、実際に離したときで同じ位置を使う
    private func resolveGroupDrop(
        at point: CGPoint, for drag: DesktopPickerGroupDragSession
    ) -> (section: SectionDrop, visibleItems: [StripAppOrder.ItemID], index: Int?) {
        let section = sectionDropOutcome(at: point, sourceSection: drag.sectionID, canMoveToDisplay: !drag.items.isEmpty)
        let sectionID: DesktopPickerSection.ID
        let visible: [StripAppOrder.ItemID]
        switch section {
        case .otherDisplay(let id, _):
            sectionID = id
            visible = fixedItems(in: id).map(\.id)
        case .sameSection:
            sectionID = drag.sectionID
            visible = drag.visibleItems
        case .blockedDesktop, .none:
            return (section, [], nil)
        }
        return (section, visible, groupDropIndex(at: point, dragging: drag.groupID, in: sectionID))
    }

    private enum SectionDrop {
        case sameSection
        case otherDisplay(DesktopPickerSection.ID, NSScreen)
        case blockedDesktop
        case none

        var isBlocked: Bool {
            if case .blockedDesktop = self { return true }
            return false
        }

        var displaySectionID: DesktopPickerSection.ID? {
            if case .otherDisplay(let id, _) = self { return id }
            return nil
        }
    }

    /// その欄がいま表に出ているデスクトップなら、対応するディスプレイを返す（非表示のデスクトップや不明欄は nil）
    private func currentDisplayScreen(for sectionID: DesktopPickerSection.ID) -> NSScreen? {
        guard case .desktop(let spaceID) = sectionID,
              stage.desktopDisplays?.contains(where: { $0.current == spaceID }) == true else { return nil }
        return stage.screen(showing: spaceID)
    }

    /// ポインタの下にあるデスクトップ欄（見えている範囲だけ）
    private func hoveredSectionID(at point: CGPoint) -> DesktopPickerSection.ID? {
        guard listViewport.isNull || listViewport.contains(point) else { return nil }
        return sectionDropFrames.first(where: { $0.value.contains(point) })?.key
    }

    /// ドラッグ元の欄から、ポインタの下の欄への移動がどう扱われるか（決まりは PinstageCore の WindowSwitcherSectionDrop）
    private func sectionDropOutcome(
        at point: CGPoint, sourceSection: DesktopPickerSection.ID, canMoveToDisplay: Bool
    ) -> SectionDrop {
        guard let hovered = hoveredSectionID(at: point) else { return .none }
        if hovered == sourceSection { return .sameSection }
        // 「デスクトップ不明」は仮想デスクトップの行き先ではない
        guard case .desktop = hovered else { return .none }
        let sourceScreen = canMoveToDisplay ? currentDisplayScreen(for: sourceSection) : nil
        let hoveredScreen = currentDisplayScreen(for: hovered)
        let outcome = WindowSwitcherSectionDrop.evaluate(
            sourceSection: sourceSection,
            sourceDisplay: sourceScreen.map(StageController.displayKey),
            hoveredSection: hovered,
            hoveredDisplay: hoveredScreen.map(StageController.displayKey)
        )
        switch outcome {
        case .sameSection: return .sameSection
        case .otherDisplay:
            guard let hoveredScreen else { return .none }
            return .otherDisplay(hovered, hoveredScreen)
        case .blockedDesktop: return .blockedDesktop
        case .none: return .none
        }
    }

    private func fixedItems(in sectionID: DesktopPickerSection.ID) -> [StripFixedItem] {
        sections.first { $0.id == sectionID }?.fixedItems ?? []
    }

    /// グループを落とす位置が、単独で固定したアプリの前（最後なら後ろ）のとき、線を引くウインドウ
    private func soloEdge(at dropIndex: Int, in sectionID: DesktopPickerSection.ID) -> DesktopPickerRowEdge? {
        guard let section = sections.first(where: { $0.id == sectionID }) else { return nil }
        let items = section.fixedItems
        let before = dropIndex < items.count
        guard let item = before ? items[dropIndex] : items.last, case .app = item.id else { return nil }
        let window = section.windows[before ? item.rows.lowerBound : item.rows.upperBound - 1]
        return DesktopPickerRowEdge(row: section.rowID(window), before: before)
    }

    private func notifyMovedToDisplay(_ sectionID: DesktopPickerSection.ID) {
        let name = displayGroups.first(where: { $0.items.contains(where: { $0.id == sectionID }) })?.id?.title
            ?? sections.first(where: { $0.id == sectionID })?.title
        if let name, !name.isEmpty {
            dragNotice = String(localized: "「\(name)」へ移動しました")
        }
    }

    private func groupDropIndex(
        at point: CGPoint, dragging groupID: UUID, in sectionID: DesktopPickerSection.ID
    ) -> Int? {
        guard let section = sections.first(where: { $0.id == sectionID }) else { return nil }
        let items = section.fixedItems
        let rects: [(Int, CGRect)] = items.enumerated().compactMap { offset, item in
            switch item.id {
            case .group(let id):
                return appGroupDropFrames[DesktopPickerAppGroupKey(section: sectionID, groupID: id)].map { (offset, $0) }
            case .app:
                let frame = section.windows[item.rows].compactMap { windowDropFrames[section.rowID($0)] }
                    .reduce(CGRect.null) { $0.union($1) }
                return frame.isNull ? nil : (offset, frame)
            }
        }
        guard !rects.isEmpty else { return nil }
        let index: Int
        if appearance == .list {
            index = rects.first(where: { point.y < $0.1.midY })?.0 ?? items.count
        } else {
            let sameRow = rects.filter { point.y >= $0.1.minY - 6 && point.y <= $0.1.maxY + 6 }
            if let last = sameRow.last {
                index = sameRow.first(where: { point.x < $0.1.midX })?.0 ?? (last.0 + 1)
            } else {
                index = rects.first(where: { point.y < $0.1.minY })?.0 ?? items.count
            }
        }
        if let from = items.firstIndex(where: { $0.id == .group(groupID) }), index == from || index == from + 1 {
            return nil
        }
        return index
    }

    /// その位置にある、落とせるグループの項目（見えている範囲だけ）
    private func windowSetDrop(at point: CGPoint) -> UUID? {
        guard listViewport.isNull || listViewport.contains(point),
              let row = windowSetDropFrames.first(where: { $0.value.contains(point) })?.key,
              case .windowSet(let id) = row.item else { return nil }
        return id
    }

    /// 下の帯の行き先（スクロール外なので、欄より先に判定する）
    private func trayTarget(at point: CGPoint) -> StripAppOrder.Section? {
        dropTrayFrames.first(where: { $0.value.contains(point) })?.key
    }

    /// スイッチャー内のウインドウ並び替え・アプリグループ追加の移動先を判定する（ドラッグ元と同じ欄の中だけ）
    private func acceptedReorderTarget(
        at point: CGPoint, for drag: DesktopPickerDragSession, in sectionID: DesktopPickerSection.ID
    ) -> DesktopPickerReorderTarget? {
        guard listViewport.isNull || listViewport.contains(point) else { return nil }
        if let (row, frame) = windowDropFrames.first(where: { $0.key.section == sectionID && $0.value.contains(point) }) {
            if case .window(let targetID) = row.item, !drag.ids.contains(targetID) {
                let before = appearance == .list ? point.y < frame.midY : point.x < frame.midX
                guard canDrop(drag.items, besideWindow: targetID, before: before, in: sectionID) else { return nil }
                return .window(row: row, before: before)
            }
            return nil
        }
        guard drag.items.contains(where: { $0.bundleID != nil }) else { return nil }
        if let beside = groupEdge(at: point, in: sectionID) { return beside }
        if let key = appGroupDropFrames.first(where: { $0.key.section == sectionID && $0.value.contains(point) })?.key {
            return .assign(.group(key.groupID))
        }
        return nil
    }

    /// 固定なしの行では、同じアプリをまとめているとき、ほかのアプリのまとまりの中には落とせない
    /// （落としてもまとまりの外に並び、線の位置とずれるため。ウインドウバーと同じ）
    private func canDrop(
        _ items: [WindowItem], besideWindow targetID: AXUIElement, before: Bool, in sectionID: DesktopPickerSection.ID
    ) -> Bool {
        guard stage.stripSettings.groupsSameApp,
              let windows = sections.first(where: { $0.id == sectionID })?.windows,
              let index = windows.firstIndex(where: { $0.id == targetID }),
              (windows[index].bundleID.map(stage.stripAppOrder.section(of:)) ?? .unregistered) == .unregistered,
              !items.contains(where: { $0.appKey == windows[index].appKey }) else { return true }
        return ListReorder.canDrop(at: before ? index : index + 1, keys: windows.map(\.appKey), cluster: nil)
    }

    /// グループ枠のすぐ外（枠どうしの隙間と、枠の縁の余白）なら、単独で固定する位置を返す
    private func groupEdge(at point: CGPoint, in sectionID: DesktopPickerSection.ID) -> DesktopPickerReorderTarget? {
        let outside = WindowSwitcherLayout.appGroupSpacing
        let inside = WindowSwitcherLayout.appGroupInset - 2
        // 隙間では前後の 2 つの枠に当たるので、いつも後ろの枠の前にそろえる（線がちらつかないように）
        for item in fixedItems(in: sectionID).reversed() {
            guard case .group(let id) = item.id else { continue }
            let key = DesktopPickerAppGroupKey(section: sectionID, groupID: id)
            guard let frame = appGroupDropFrames[key], frame.insetBy(dx: -outside, dy: -outside).contains(point),
                  !frame.insetBy(dx: inside, dy: inside).contains(point) else { continue }
            let before: Bool
            if appearance != .list, point.x <= frame.minX + inside {
                before = true
            } else if appearance != .list, point.x >= frame.maxX - inside {
                before = false
            } else {
                before = point.y < frame.midY
            }
            return .besideGroup(key, before: before)
        }
        return nil
    }

    private func applyReorderDrop(_ target: DesktopPickerReorderTarget, items: [WindowItem]) {
        let movingApps = uniqueBundleIDs(of: items)
        switch target {
        case .assign(let destination):
            guard !movingApps.isEmpty else { return }
            stage.stripAppOrder.assign(movingApps, to: destination)
            let label = stage.stripAppOrder.label(for: destination)
            dragNotice = switch destination {
            case .group: String(localized: "「\(label.name)」に入れました")
            case .solo: String(localized: "単独で固定しました")
            case .unregistered: String(localized: "固定を解除しました")
            }
            onLayoutChange()
        case .besideGroup(let key, let before):
            guard !movingApps.isEmpty else { return }
            stage.stripAppOrder.move(movingApps, to: .solo, at: before ? .beforeGroup(key.groupID) : .afterGroup(key.groupID))
            onLayoutChange()
        case .window(let row, let before):
            guard case .window(let targetID) = row.item,
                  let section = sections.first(where: { $0.id == row.section }),
                  let targetWindow = section.windows.first(where: { $0.id == targetID }) else { return }
            let destSection = targetWindow.bundleID.map(stage.stripAppOrder.section(of:)) ?? .unregistered
            if destSection != .unregistered {
                if items.count == 1, items[0].appKey == targetWindow.appKey {
                    reorderSingleWindow(items[0], relativeTo: targetWindow, in: section, before: before, withinApp: true)
                } else if !movingApps.isEmpty, let targetApp = targetWindow.bundleID {
                    stage.stripAppOrder.move(movingApps, to: destSection, at: before ? .before(targetApp) : .after(targetApp))
                }
            } else {
                let hasRegistered = movingApps.contains { stage.stripAppOrder.section(of: $0) != .unregistered }
                if hasRegistered {
                    unregister(movingApps, relativeTo: targetWindow, in: section, before: before)
                } else if items.count == 1 {
                    reorderSingleWindow(items[0], relativeTo: targetWindow, in: section, before: before, withinApp: false)
                }
            }
            onLayoutChange()
        }
    }

    /// アプリの固定をやめて、そのウインドウを、固定なしの行の、線の位置に並べる（ウインドウバーで固定なしの欄に落としたときと同じ）
    private func unregister(_ apps: [String], relativeTo target: WindowItem, in section: DesktopPickerSection, before: Bool) {
        let isMoving: (WindowItem) -> Bool = { $0.bundleID.map(apps.contains) ?? false }
        let isStaying: (WindowItem) -> Bool = { [stage] window in
            (window.bundleID.map(stage.stripAppOrder.section(of:)) ?? .unregistered) == .unregistered && !isMoving(window)
        }
        guard let targetIndex = section.windows.firstIndex(where: { $0.id == target.id }) else { return }
        let staying = section.windows.filter(isStaying).map(\.id)
        let dropIndex = section.windows.prefix(before ? targetIndex : targetIndex + 1).filter(isStaying).count
        stage.stripAppOrder.remove(apps)
        stage.insertWindows(section.windows.filter(isMoving).map(\.id), on: stage.windowDisplays[target.id], dropIndex: dropIndex, visible: staying)
    }

    private func reorderSingleWindow(
        _ moved: WindowItem, relativeTo target: WindowItem, in section: DesktopPickerSection, before: Bool, withinApp: Bool
    ) {
        let subset = section.windows.filter { window in
            if withinApp { return window.appKey == moved.appKey }
            return (window.bundleID.map(stage.stripAppOrder.section(of:)) ?? .unregistered) == .unregistered
        }
        guard let source = subset.firstIndex(where: { $0.id == moved.id }),
              let targetIndex = subset.firstIndex(where: { $0.id == target.id }) else { return }
        let dropIndex = before ? targetIndex : targetIndex + 1
        stage.moveWindow(from: source, dropIndex: dropIndex, visible: subset.map(\.id))
    }

    private func uniqueBundleIDs(of items: [WindowItem]) -> [String] {
        var seen: Set<String> = []
        return items.compactMap { item in
            guard let id = item.bundleID, seen.insert(id).inserted else { return nil }
            return id
        }
    }

    /// 下の行の知らせを消す（消すものがあるときだけ書き換える。同じ値でも書き換えると、スイッチャー全体が描き直されるため）
    private func clearDragNotice() {
        if dragNotice != nil { dragNotice = nil }
    }

    /// その位置の、落とせる先（スクロールで隠れたグループ・落とせない先は nil）
    private func acceptedTarget(at point: CGPoint, for drag: DesktopPickerDragSession) -> WindowSwitcherDropTarget? {
        let target = stageDropFrame?.contains(point) == true
            ? WindowSwitcherDropTarget.stage
            : windowSetDrop(at: point).map(WindowSwitcherDropTarget.windowSet)
        return target.flatMap { drag.accepts($0) ? $0 : nil }
    }

    /// グループの行を一瞬光らせる（足したことが分かるように）
    private func flash(_ id: UUID) {
        flashTask?.cancel()
        flashingWindowSet = id
        flashTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            self?.flashingWindowSet = nil
        }
    }

    var displayGroups: [DesktopPickerDisplayGroup] {
        guard stage.isTrusted else { return [] }
        let filter = WindowSwitcherFilter(query: query)
        let matchingWindows = stage.visibleWindows.filter {
            filter.matches(title: $0.title, appName: $0.appName)
        }
        let appOrder = stage.stripAppOrder
        let usesAppOrder = appOrder.hasRegisteredApps
        // 固定順を使うときは、バーと同じウインドウ順をもとに、各デスクトップの表示対象だけを取り出す。
        let windows = usesAppOrder ? appOrder.sections(for: matchingWindows, app: \.bundleID).flatMap(\.windows) : matchingWindows
        // すべてのディスプレイのデスクトップ（開いたディスプレイのいまのデスクトップが先頭）
        let spaceGroups = stage.desktopListDisplayGroups(on: screen, for: .switcher)
        let spaces = spaceGroups.flatMap(\.items)
        if grouping == .byDesktop, spaces.isEmpty {
            // デスクトップを見分けられない場合、分かる範囲だけを出す。
            let (here, other) = (
                stage.groupingSameApp(windows.filter { stage.currentSpaceIDs.contains($0.id) }),
                stage.groupingSameApp(windows.filter { !stage.currentSpaceIDs.contains($0.id) })
            )
            let current = DesktopPickerSection(
                id: .current, title: String(localized: "現在のデスクトップ"), isCurrent: true, windows: here,
                appGroups: appGroups(for: here),
                windowSets: shownWindowSets(dropWindowSets, filter: filter), appSets: shownAppSets(filter: filter)
            )
            if !query.isEmpty, current.isEmpty { return unlabelledWindowSet(unassignedSection(other)) }
            return unlabelledWindowSet([current] + unassignedSection(other))
        }
        let ids = windows.map(\.id)
        let items = Dictionary(windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let membership = stage.windowSpaces ?? [:]
        if grouping == .flat {
            let ordered = usesAppOrder ? stage.groupingSameApp(windows) : focusHistory.ordered(ids).compactMap { items[$0] }
            var section = flatSection(ordered, spaces: spaces, membership: membership)
            // まとめて表示では、開いたディスプレイのいまのデスクトップのグループ（下の帯と同じ）を、最下部に並べる
            section.windowSets = shownWindowSets(dropWindowSets, filter: filter)
            // アプリの一覧も、開いたディスプレイのいまのデスクトップに揃えるものとして並べる
            section.appSets = shownAppSets(filter: filter)
            return unlabelledWindowSet([section])
        }
        let index = DesktopWindowList(windows: ids, membership: membership, desktops: Set(spaces.map(\.id)))
        // アプリの一覧は、どのデスクトップの欄にも同じものを並べる
        let appSets = shownAppSets(filter: filter)
        let desktopGroups: [DesktopPickerDisplayGroup] = spaceGroups.compactMap { displayGroup in
            displayGroup.compactMapItems { space in
                let windows = stage.groupingSameApp((index.byDesktop[space.id] ?? []).compactMap { items[$0] })
                let windowSets = shownWindowSets(stage.windowSets(onDesktop: space.id), filter: filter)
                // 絞り込み中は、合うもののないデスクトップやディスプレイの枠を出さない。
                guard query.isEmpty || !windows.isEmpty || !windowSets.isEmpty || !appSets.isEmpty else { return nil }
                return DesktopPickerSection(id: .desktop(space.id), title: space.name.title, isCurrent: space.isCurrent,
                                            windows: windows, appGroups: appGroups(for: windows),
                                            windowSets: windowSets, appSets: appSets)
            }
        }
        let unassigned = unassignedSection(stage.groupingSameApp(index.unassigned.compactMap { items[$0] }))
        if let displayGroup = desktopGroups.first, displayGroup.id == nil {
            // 一画面で枠がないときは、所属不明の項目も同じグループに置く。
            return unlabelledWindowSet(displayGroup.items + unassigned)
        }
        return desktopGroups + unlabelledWindowSet(unassigned)
    }

    private func unlabelledWindowSet(_ sections: [DesktopPickerSection]) -> [DesktopPickerDisplayGroup] {
        sections.isEmpty ? [] : [DesktopPickerDisplayGroup(id: nil, items: sections)]
    }

    /// 欄に並べるグループ（設定の「グループを表示」がオフなら並べない。絞り込み中は、名前が合うものだけ）
    private func shownWindowSets(_ windowSets: [WindowSet], filter: WindowSwitcherFilter) -> [WindowSet] {
        showsWindowSets ? windowSets.filter { filter.matches(title: $0.name, appName: "") } : []
    }

    /// 欄に並べるアプリの一覧（設定の「アプリ一覧を表示」がオフなら並べない。絞り込み中は、名前が合うものだけ）。
    /// どのデスクトップの欄にも同じ一覧を並べる（選んだ欄のデスクトップに揃える）
    private func shownAppSets(filter: WindowSwitcherFilter) -> [AppSet] {
        showsAppSets ? stage.library.appSets.filter { filter.matches(title: $0.name, appName: "") } : []
    }

    /// まとめて表示するときは、複数のデスクトップにあるウインドウも一度だけ出す。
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
        return DesktopPickerSection(id: .flat, title: "", isCurrent: false, windows: ordered,
                                    appGroups: appGroups(for: ordered), badges: badges)
    }

    private func unassignedSection(_ windows: [WindowItem]) -> [DesktopPickerSection] {
        guard !windows.isEmpty else { return [] }
        return [DesktopPickerSection(id: .unassigned, title: String(localized: "デスクトップ不明"), isCurrent: false,
                                     windows: windows, appGroups: appGroups(for: windows))]
    }

    /// 固定順が登録されているとき、表示対象のウインドウをアプリグループ・単独で固定・固定なしのまとまりに分ける。
    /// アプリグループが 1 つもなく、固定したものと固定なしの混在もない場合は空を返して従来の表示を保つ。
    private func appGroups(for windows: [WindowItem]) -> [DesktopPickerAppGroup] {
        let appOrder = stage.stripAppOrder
        guard appOrder.hasRegisteredApps, !windows.isEmpty else { return [] }
        let spans = appOrder.sections(for: windows, app: \.bundleID)
        let hasAppGroup = spans.contains { if case .group = $0.id { true } else { false } }
        let hasBoundary = spans.count > 1
        guard hasAppGroup || hasBoundary else { return [] }
        return spans.enumerated().map { index, span in
            switch span.id {
            case .group(let id):
                let name = appOrder.groups.first(where: { $0.id == id })?.name
                return DesktopPickerAppGroup(id: span.id, title: name, isFramedGroup: true, hasDivider: false, windows: span.windows)
            case .solo:
                return DesktopPickerAppGroup(id: span.id, title: nil, isFramedGroup: false, hasDivider: false, windows: span.windows)
            case .unregistered:
                return DesktopPickerAppGroup(id: span.id, title: nil,
                                             isFramedGroup: false, hasDivider: index > 0, windows: span.windows)
            }
        }
    }

    /// キーで移動するときの塊（各欄のウインドウ／アプリグループ → その欄のウインドウセット → 次の欄 …の順）
    private func blocks(_ sections: [DesktopPickerSection]) -> [DesktopPickerBlock] {
        sections.flatMap { section in
            let windowBlocks: [DesktopPickerBlock] = section.appGroups.isEmpty
                ? [DesktopPickerBlock(section: section, content: .windows(section.windows))]
                : section.appGroups.map { DesktopPickerBlock(section: section, content: .windows($0.windows)) }
            let setBlocks = section.windowSets.isEmpty
                ? []
                : [DesktopPickerBlock(section: section, content: .windowSets(section.windowSets))]
            return windowBlocks + setBlocks
        }
    }

    private func position(in blocks: [DesktopPickerBlock]) -> WindowSwitcherNavigation.Position? {
        if let selected {
            for (index, block) in blocks.enumerated() {
                if let item = block.index(of: selected) { return .init(section: index, item: item) }
            }
        }
        // 選んだ行がなくなったときは、いまのデスクトップの最初のウインドウ（ウインドウがなければウインドウセット）
        let ordered = currentFirst(blocks.filter { !$0.isWindowSetBlock }.map(\.section))
        if let section = ordered.first(where: { !$0.windows.isEmpty }),
           let index = blocks.firstIndex(where: { !$0.isWindowSetBlock && $0.section.id == section.id && $0.count > 0 }) {
            return .init(section: index, item: 0)
        }
        if let section = ordered.first(where: { !$0.windowSets.isEmpty }),
           let index = blocks.firstIndex(where: { $0.isWindowSetBlock && $0.section.id == section.id }) {
            return .init(section: index, item: 0)
        }
        return nil
    }

    /// 選んでいるもの（選んだ行がなくなったときは、いまのデスクトップのウインドウを優先し、ウインドウがなければグループ）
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
    func activate(_ windowSet: WindowSet, in section: DesktopPickerSection) {
        onClose()
        stage.recallFromDesktopList(windowSet, on: section.spaceID, fallback: screen)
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
        case .windowSet(let windowSet, let section): activate(windowSet, in: section)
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
            // キーの一覧・ドラッグ・絞り込み・選んだものを先に消し、何もなければ閉じる
            if showsKeyList {
                showsKeyList = false
            } else if isDragging || isDraggingGroup {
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
        case kVK_ANSI_Slash where command:
            showsKeyList.toggle()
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
            from: position, direction, counts: blocks.map(\.count), columns: blocks.map { $0.isWindowSetBlock ? windowSetColumns : columns }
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
        } else if let windowSet = section.windowSets.first {
            selected = section.rowID(windowSet)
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
    /// ドラッグ元の欄（別ディスプレイへの移動判定用）
    let sourceSectionID: DesktopPickerSection.ID
    /// ドラッグしているポインタの位置（DesktopPickerDrop.space の座標）
    var location: CGPoint
    /// ポインタの下の、落とせる先（ステージ帯・ウインドウセット。落とせない所では nil）
    var target: WindowSwitcherDropTarget?
    /// ポインタの下の、別ディスプレイの現在デスクトップ欄（移動先として光らせる）
    var targetDisplaySectionID: DesktopPickerSection.ID?
    /// ポインタの下の、別の仮想デスクトップ欄（移動できない。禁止ポインターと案内を出す）
    var isBlockedDesktopDrop = false
    /// ポインタの下の、並び替え・アプリグループ移動の移動先
    var reorderTarget: DesktopPickerReorderTarget?
    /// いまのデスクトップのウインドウだけか（ステージ帯・ウインドウセットへ落とせる条件）
    let canDropOnStageOrWindowSet: Bool
    /// グループに入れられる手がかり（落とせる先かを、動かすたびに引き直さないように、始めたときに 1 回だけ作る）
    @ObservationIgnored private let signatures: [WindowSignature?]

    init(
        items: [WindowItem], location: CGPoint, canDropOnStageOrWindowSet: Bool,
        sourceSectionID: DesktopPickerSection.ID
    ) {
        self.items = items
        ids = Set(items.map(\.id))
        signatures = items.map(\.signature)
        self.location = location
        self.canDropOnStageOrWindowSet = canDropOnStageOrWindowSet
        self.sourceSectionID = sourceSectionID
    }

    /// その先に落とせるか（決まりは PinstageCore の WindowSwitcherDrop）
    func accepts(_ target: WindowSwitcherDropTarget) -> Bool {
        canDropOnStageOrWindowSet && WindowSwitcherDrop.accepts(target, carried: signatures)
    }
}

/// スイッチャーでアプリグループごと並べ替え・別ディスプレイ移動するときのドラッグ状態
@Observable
final class DesktopPickerGroupDragSession {
    let groupID: UUID
    let groupName: String
    let items: [WindowItem]
    let sectionID: DesktopPickerSection.ID
    /// 元の欄に表示中の固定した並び（グループと単独で固定したアプリ）
    let visibleItems: [StripAppOrder.ItemID]
    var location: CGPoint
    /// 挿入線を出す対象の欄（元の欄、または別ディスプレイの現在デスクトップ欄）
    var targetSectionID: DesktopPickerSection.ID { targetDisplaySectionID ?? sectionID }
    /// 別ディスプレイの現在デスクトップ欄に重ねているときの欄 ID（枠を光らせる）
    var targetDisplaySectionID: DesktopPickerSection.ID?
    /// 別の仮想デスクトップ欄の上をドラッグ中（移動できない。禁止ポインターと案内を出す）
    var isBlockedDesktopDrop = false
    var dropIndex: Int?
    /// 挿入線を、単独で固定したアプリのウインドウの前後に引くとき、そのウインドウ
    var soloEdge: DesktopPickerRowEdge?

    init(
        groupID: UUID, groupName: String, items: [WindowItem], sectionID: DesktopPickerSection.ID,
        visibleItems: [StripAppOrder.ItemID], location: CGPoint
    ) {
        self.groupID = groupID
        self.groupName = groupName
        self.items = items
        self.sectionID = sectionID
        self.visibleItems = visibleItems
        self.location = location
    }
}
