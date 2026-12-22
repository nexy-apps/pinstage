import AppKit
import Observation
import os
import PinstageCore

/// ステージ（最前面に出すウインドウの組み合わせ）・グループ・型をまとめて扱う本体
///
/// - ディスプレイごとにステージを持つ（ウインドウバーを押したディスプレイのステージを変える）
/// - ウインドウバーのクリック・⌘＋クリック・ドラッグで、ステージの組み合わせを変える
/// - ウインドウバーで変えたときは、そのディスプレイの型で並べて最前面に出す
/// - ウインドウバーの外でウインドウを前に出したときは、配置を変えずに選択だけを合わせる
/// - グループと登録した型は、ファイルに保存して再起動のあとも残す
///
/// グループの保存・編集は StageController+WindowSets.swift、デスクトップ関連は StageController+Desktops.swift、
/// アプリの一覧は StageController+AppSets.swift、登録した型は StageController+Layouts.swift にある。
/// 選んだウインドウの枠を変える仕事は StagePlacement が受け持つ。
@Observable
final class StageController {
    /// いま開いているウインドウ（ウインドウバーの並び順。新しく開いたものが末尾。ほかのデスクトップのものも含む）
    private(set) var windows: [WindowItem] = []
    /// 実際に前面で使った順。ウインドウバーの並びとは別に持つ。
    private(set) var windowFocusHistory = WindowFocusHistory<AXUIElement>()
    /// いま見ているデスクトップ（操作スペース）にあるウインドウ
    private(set) var currentSpaceIDs: Set<AXUIElement> = []
    /// どのデスクトップのウインドウバーにも並べるウインドウ（最小化したもの・隠したアプリのもの。画面に出ていないので、どのデスクトップのものか分からない）
    private(set) var floatingIDs: Set<AXUIElement> = []
    /// いちばん新しく読んだ、画面に出ているウインドウの一覧（読んでいなければ nil）。
    /// ウインドウバーが、自分のデスクトップのウインドウの一覧を覚えるのに使う
    @ObservationIgnored private(set) var desktopSnapshot: DesktopSnapshot<AXUIElement>?
    /// ウインドウごとの、あるデスクトップ（非公開の API で読む。読めないときは nil）。
    /// デスクトップごとのウインドウバーが、自分のデスクトップのウインドウを決めるのに使う
    private(set) var windowSpaces: [AXUIElement: Set<UInt64>]?
    /// デスクトップ別のウインドウ一覧に使う、ディスプレイごとのデスクトップ
    private(set) var desktopDisplays: [SkyLight.Display]?
    /// 隠されたウインドウ（× で閉じてもウインドウを捨てずに隠すだけのアプリのもの）。ウインドウバーには並べない（並び順の記録には残す）
    private(set) var hiddenWindowIDs: Set<AXUIElement> = []
    /// 最後にデスクトップを切り替えた時刻（切り替えた直後は、行き先のウインドウがまだ画面に出ていないことがあるので、隠されたかを見分けない）
    @ObservationIgnored private var spaceChangedAt: TimeInterval = 0
    /// デスクトップの名前（「デスクトップ 3」など。ディスプレイごとに左から数える。非公開の API で読む）
    private(set) var desktopNames: [UInt64: DesktopName] = [:]
    /// デスクトップの番号ごとの UUID（グループを出すデスクトップ。非公開の API が使えないときは空）
    private(set) var desktopUUIDs: [UInt64: String] = [:]
    /// アプリ（bundle ID）ごとの、公開されたバッジまたは標準の Dock バッジ
    private(set) var appBadges: [String: [AppIconBadge]] = [:]
    /// 最後にバッジを読んだ時刻（読み直しのたびではなく、少し間を空けて読む）
    @ObservationIgnored private var badgesReadAt: TimeInterval = 0
    /// ほかのデスクトップのウインドウを探す（非公開の API）
    @ObservationIgnored private let discovery = OtherSpaceDiscovery()
    /// ウインドウごとの、あるディスプレイ（ディスプレイの鍵。ディスプレイごとのウインドウバーに、そのディスプレイのウインドウを並べるため）
    private(set) var windowDisplays: [AXUIElement: String] = [:]
    /// ディスプレイごとのステージ
    private(set) var board = StageBoard<AXUIElement>()
    /// 保存しているグループと型
    private(set) var library = StageLibrary()
    /// アクセシビリティの許可があるか
    private(set) var isTrusted = AccessibilityPermission.isTrusted
    /// macOS のステージマネージャがオンか（オンだと並べたとおりにならないので、ウインドウバーと設定で知らせる）
    private(set) var isSystemStageManagerOn = SystemStageManager.isEnabled
    /// ステージマネージャの案内を、この起動の間は出さない（利用者が × で閉じた）
    var dismissedStageManagerNotice = false
    /// 起動中のアプリのバンドル ID（SwiftUI の描画中に毎回 NSWorkspace へ問い合わせないようにここで更新する）
    private(set) var runningBundleIDs: Set<String> = NSWorkspace.shared.runningBundleIDs
    /// グループを呼び出している途中か（アプリの起動を待っている間）
    private(set) var recallingWindowSetID: UUID?
    /// アプリの一覧を呼び出している途中か（続けて押したとき、二重に連れてこないように）
    @ObservationIgnored var isRecallingAppSet = false
    /// 最後に呼び出したグループ（「次のグループ」「前のグループ」の起点）
    private(set) var lastRecalledWindowSetID: UUID?
    /// 最後に呼び出したグループを出したディスプレイと、そのとき出したウインドウ
    /// （グループの並べ方を変えたとき、まだそのまま出していれば、その場で並び直すため）
    private(set) var lastRecalledStage: (screenKey: String, windows: Set<AXUIElement>)?
    /// ウインドウバーの設定
    var stripSettings: StripSettings {
        didSet {
            guard stripSettings != oldValue else { return }
            stripSettings.save(to: defaults)
            onStripSettingsChanged?(oldValue)
        }
    }
    var stripAppOrder: StripAppOrder {
        didSet {
            if stripAppOrder != oldValue { stripAppOrder.save(to: defaults) }
        }
    }
    /// ショートカットの切り替え画面の設定
    var windowSwitcherSettings: WindowSwitcherSettings {
        didSet {
            if windowSwitcherSettings != oldValue { windowSwitcherSettings.save(to: defaults) }
        }
    }
    /// ウインドウを 1 枚だけ出すときの大きさ
    var singleWindowSize: SingleWindowSize {
        didSet { singleWindowSize.save(to: defaults) }
    }
    /// グループを解消する前に確かめるか（メンバーが 1 つ以下になったとき。設定の「一般」と、確かめのダイアログのチェックで変わる）
    var confirmsWindowSetDissolution: Bool {
        didSet { WindowSetDissolutionSetting.save(confirmsWindowSetDissolution, to: defaults) }
    }
    /// グループごとの、メンバーのいるデスクトップから分かったこと（出すデスクトップが決まっているグループだけ）。
    /// 読み直したとき・グループを書き換えたときに求め直し、ウインドウバーの行は引くだけにする（行を描くたびに当てはめ直さないように）。
    /// 書き換えるのは updateWindowSetDesktopStatuses（StageController+WindowSets.swift）だけ
    var windowSetDesktopStatuses: [UUID: WindowSetDesktopStatus] = [:]
    /// グループを出すデスクトップを、メンバーのいる所に合わせるとき、行き先が落ち着くまで待つ仕組み
    @ObservationIgnored var desktopFollower = DesktopFollowStabilizer<UUID>()

    /// グループ・型を保存した（「ショートカット」アプリに、グループの一覧が変わったことを知らせるため）
    @ObservationIgnored var onLibraryChanged: (() -> Void)?
    /// ウインドウバーの設定が変わった（変わる前の設定）
    @ObservationIgnored var onStripSettingsChanged: ((StripSettings) -> Void)?

    /// 設定を読み書きする場所（開発用の見本では、本物の設定を書き換えないように、別の場所を渡す）
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let store = StageLibraryStore(fileURL: StageLibraryStore.defaultFileURL())
    @ObservationIgnored private var refreshTimer: Timer?
    @ObservationIgnored private let placement = StagePlacement()
    /// 画面に出ているウインドウの一覧が変わったかを、こまめに確かめるタイマー
    @ObservationIgnored private var windowListTimer: Timer?
    /// 前に確かめたときに画面に出ていた、ほかのアプリのふつうのウインドウの番号（まだ確かめていなければ nil）
    @ObservationIgnored private var onScreenNumbers: Set<Int>?
    /// ウインドウを読み直したときにすること（ウインドウバーが一覧を覚え直す・ウインドウバーに重なったウインドウを戻す）
    @ObservationIgnored private var refreshHandlers: [() -> Void] = []
    @ObservationIgnored private var raiseTask: Task<Void, Never>?
    /// 閉じた・終了した直後に一覧を少し待って読み直す仕事（連打したときは前のものをやめる）
    @ObservationIgnored private var refreshSoonTask: Task<Void, Never>?
    /// 並べる操作で前に出したアプリ（遅れて届くフォーカスの知らせの見分けに使う）
    @ObservationIgnored private var raisedAppPIDs: Set<pid_t> = []
    @ObservationIgnored private var focusSyncTask: Task<Void, Never>?
    /// 前に確かめたフォーカス。同じウインドウのままなら、ウインドウバーで明示的に外した選択を書き戻さない
    @ObservationIgnored private var lastFocus: (pid: pid_t, window: AXUIElement?)?
    /// 起動して初めてウインドウを読んだときに、覚えた並び順に並べ直したか
    @ObservationIgnored private var restoredWindowOrder = false
    @ObservationIgnored private let log = Logger(pinstage: "Stage")

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        stripSettings = StripSettings(defaults: defaults)
        stripAppOrder = StripAppOrder(defaults: defaults)
        windowSwitcherSettings = WindowSwitcherSettings(defaults: defaults)
        singleWindowSize = SingleWindowSize(defaults: defaults)
        confirmsWindowSetDissolution = WindowSetDissolutionSetting.confirms(in: defaults)
    }

    // MARK: - 起動と終了

    func start() {
        AXWindow.configureMessagingTimeout()
        loadLibrary()
        if !isTrusted { AccessibilityPermission.prompt() }
        refresh()
        followFrontWindows()
        // ウインドウの開け閉め・名前の変化と、許可の変化を拾うため、少しずつ読み直す
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        // × で閉じた・隠したなどを、すぐ一覧に映す。閉じるときにウインドウを捨てずに隠すだけのアプリ（LINE など）は、
        // 閉じた知らせを出さないので、画面に出ているウインドウの一覧（軽く読める）を見て、変わったときだけ読み直す
        windowListTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshIfWindowListChanged() }
        }
        // デスクトップを切り替えたときの読み直しは、StripManager が行う（先に、そのデスクトップのウインドウバーを用意するため）
    }

    /// 起動したとき: ウインドウバーのあるディスプレイごとに、いちばん前に見えているウインドウをステージに選ぶ。
    /// 位置と大きさはそのまま（外で前に出したときと同じ）。起動した Pinstage が前面のアプリになるので、前面のアプリからは選べない
    private func followFrontWindows() {
        for screen in stripScreens {
            guard let front = visibleArrangement(on: screen).last?.item else { continue }
            board.followFocus(of: front.id, on: Self.displayKey(screen))
        }
    }

    func stop() {
        refreshTimer?.invalidate()
        windowListTimer?.invalidate()
        refreshSoonTask?.cancel()
        refreshSoonTask = nil
        placement.cancelChecks()
        raiseTask?.cancel()
        cancelFocusSync()
        saveWindowOrder()
    }

    // MARK: - ウインドウを読み直す

    /// ウインドウを読み直したときにすることを足す
    func addRefreshHandler(_ handler: @escaping () -> Void) {
        refreshHandlers.append(handler)
    }

    /// 画面に出ているウインドウ（ほかのアプリの、ふつうのウインドウ）が変わっていたら、読み直す
    private func refreshIfWindowListChanged() {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let numbers = Set(WindowListEntry.onScreen().filter { $0.pid != ownPID && $0.isNormalWindow }.map(\.number))
        guard numbers != onScreenNumbers else { return }
        // 初めて確かめたときは覚えるだけ（起動したときに読んでいるので、読み直さなくてよい）
        let isFirst = onScreenNumbers == nil
        onScreenNumbers = numbers
        if !isFirst { refresh() }
    }

    /// 開いているウインドウを読み直す
    func refresh() {
        isTrusted = AccessibilityPermission.isTrusted
        let running = NSWorkspace.shared.runningBundleIDs
        if running != runningBundleIDs { runningBundleIDs = running }
        let stageManagerOn = SystemStageManager.isEnabled
        if stageManagerOn != isSystemStageManagerOn { isSystemStageManagerOn = stageManagerOn }
        guard isTrusted else {
            if !windows.isEmpty {
                windows = []
                windowFocusHistory = WindowFocusHistory()
            }
            lastFocus = nil
            return
        }
        let next = readWindows()
        let existing = Set(next.map(\.id))
        // 変わったときだけ入れ直す（変わらないのに入れ直すと、ウインドウバー全体が 1.5 秒ごとに描き直される）
        if next != windows {
            windows = next
            windowFocusHistory.prune(keeping: existing)
        }
        let previousDisplays = windowDisplays
        classify(next)
        rejoinSameApp(displaysBefore: previousDisplays)
        followMemberDesktops()
        readBadgesIfNeeded()
        var pruned = board
        pruned.prune(keeping: existing)
        if pruned != board { board = pruned }
        refreshHandlers.forEach { $0() }
        // フォーカス変更の知らせに対応していないアプリや、まだ一覧になかったウインドウも拾う
        if focusSyncTask == nil { syncFocusedWindow() }
        discoverOtherSpaceWindows()
    }

    /// いま開いているウインドウを、ウインドウバーに並べる順番で読む
    private func readWindows() -> [WindowItem] {
        var current = WindowCatalog.enumerate()
        // 番号を読めなかったウインドウは、前に読めた番号を使う（応答の遅いアプリで、ときどき読めないことがある）
        let knownNumbers = Dictionary(windows.compactMap { item in item.windowID.map { (item.id, $0) } }, uniquingKeysWith: { first, _ in first })
        for index in current.indices where current[index].windowID == nil {
            current[index].windowID = knownNumbers[current[index].id]
        }
        // 別の操作スペースのウインドウは、多くのアプリでウインドウの一覧に出てこない。
        // まだあるウインドウは残しておく（ステージから外したり、並び順を崩したりしないように）
        let listed = Set(current.map(\.id))
        let listedNumbers = Set(current.compactMap(\.windowID))
        let unlisted = windows.filter { item in
            // 一覧に出てきたウインドウは、一覧のほうを使う（ほかのデスクトップで見つけた部品と、同じウインドウのことがある）
            !listed.contains(item.id) && !(item.windowID.map(listedNumbers.contains) ?? false)
        }
        if !unlisted.isEmpty {
            // 画面のウインドウの一覧は、残すものがあるときだけ、1 回だけ読む
            let entries = Dictionary(WindowListEntry.all().map { ($0.number, $0) }, uniquingKeysWith: { first, _ in first })
            var isRunning: [pid_t: Bool] = [:]
            current += unlisted.compactMap { item in
                // アプリが動いているかは、アプリごとに 1 回だけ調べる
                let running = isRunning[item.pid] ?? AXWindow.isRunning(pid: item.pid)
                isRunning[item.pid] = running
                return running ? keptUnlisted(item, entries: entries) : nil
            }
        }
        // 同じウインドウを指す部品が 2 つあれば、1 つにする（一覧に出てきたほうを残す。残しておいた古い部品は、一覧のあとに並ぶ）
        current = WindowEligibility.uniqueByNumber(current, number: \.windowID)
        if !restoredWindowOrder, !current.isEmpty {
            // 起動して初めて読んだときは、前に終了したときの並び順に並べ直す
            restoredWindowOrder = true
            let signatures = current.map { $0.signature ?? WindowSignature(bundleID: "", title: $0.title) }
            let order = WindowOrderStore.restoredOrder(saved: WindowOrderStore.load(from: defaults), current: signatures)
            return order.map { current[$0] }
        }
        let byID = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // 新しいウインドウは、同じアプリのウインドウのすぐ後ろに入れる（なければ末尾）。まとめる設定なら、並べるときにまとめる（groupingSameApp）
        return RecentOrder.syncing(windows.map(\.id), with: current.map(\.id)) { byID[$0]?.appKey }
            .compactMap { byID[$0] }
    }

    /// 「同じアプリのウインドウをまとめる」がオンなら、一緒に並べるウインドウを、同じアプリごとにまとめる（オフなら、そのまま）
    func groupingSameApp(_ items: [WindowItem]) -> [WindowItem] {
        stripSettings.groupsSameApp ? RecentOrder.clustered(items, app: \.appKey) : items
    }

    /// ディスプレイを移ったウインドウ・新しいウインドウを、いまのディスプレイの同じアプリのとなりへ寄せる
    /// （寄せないと、並べるときに、前からあったほうが新しいウインドウの位置へ引き寄せられて動いてしまう）
    private func rejoinSameApp(displaysBefore previous: [AXUIElement: String]) {
        guard stripSettings.groupsSameApp, separatesDisplays, !previous.isEmpty, previous != windowDisplays else { return }
        let ids = windows.map(\.id)
        let moved = ids.filter { windowDisplays[$0] != nil && windowDisplays[$0] != previous[$0] }
        guard !moved.isEmpty else { return }
        let byID = Dictionary(windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let order = RecentOrder.rejoining(moved, in: ids, app: { byID[$0]?.appKey }, display: { windowDisplays[$0] })
        if order != ids { windows = order.compactMap { byID[$0] } }
    }

    /// 前に並べていて、いまアクセシビリティの一覧に出てこないウインドウを残すか（決まりは PinstageCore の OtherSpaceWindows）。
    /// 部品がまだ使えて、画面のウインドウの一覧にもまだあるものを残す（すべてのデスクトップに割り当てたアプリの、隠しているだけのものは残さない）。
    /// 残すものは、しまってあるかを読み直す（最小化すると一覧から外れるアプリがあり、古い値のままだと、× で閉じて隠したものと取り違える）
    private func keptUnlisted(_ item: WindowItem, entries: [Int: WindowListEntry]) -> WindowItem? {
        guard AXWindow.isValid(item.id) else { return nil }
        let presence: OtherSpaceWindows.Presence
        if let id = item.windowID {
            presence = entries[Int(id)].map { .listed(spaces: SkyLight.spaces(ofWindow: id), isOnScreen: $0.isOnScreen) } ?? .gone
        } else {
            presence = .unknownNumber
        }
        var kept = item
        if let minimized: Bool = AXWindow.attribute(item.id, kAXMinimizedAttribute) { kept.isMinimized = minimized }
        let keeps = OtherSpaceWindows.keepsUnlisted(
            presence: presence,
            isMinimizedOrHidden: kept.isMinimized || NSRunningApplication(processIdentifier: item.pid)?.isHidden == true
        )
        return keeps ? kept : nil
    }

    /// いまのデスクトップのもの・どのディスプレイのものかを見分ける（見分け方は WindowClassifier）
    private func classify(_ items: [WindowItem]) {
        let result = WindowClassifier.classify(items, separatesDisplays: separatesDisplays)
        // 変わったときだけ入れ直す（同じ値でも入れ直すと、見ているウインドウバーが描き直される）
        if result.desktopNames != desktopNames { desktopNames = result.desktopNames }
        if result.desktopUUIDs != desktopUUIDs { desktopUUIDs = result.desktopUUIDs }
        if result.windowSpaces != windowSpaces { windowSpaces = result.windowSpaces }
        if result.desktopDisplays != desktopDisplays { desktopDisplays = result.desktopDisplays }
        desktopSnapshot = result.activeSpace.snapshot
        if result.activeSpace.ids != currentSpaceIDs { currentSpaceIDs = result.activeSpace.ids }
        if result.activeSpace.floating != floatingIDs { floatingIDs = result.activeSpace.floating }
        // ディスプレイを見分けなかったとき（ウインドウバーが 1 つ）は、前の値のままにする
        if let displays = result.windowDisplays, displays != windowDisplays { windowDisplays = displays }
        // デスクトップを切り替えた直後（1 秒）は、隠されたかを見分け直さない（行き先のウインドウを、隠されたものと取り違えないように）
        if ProcessInfo.processInfo.systemUptime - spaceChangedAt >= 1, result.hiddenWindows != hiddenWindowIDs {
            hiddenWindowIDs = result.hiddenWindows
        }
    }

    /// すべてのデスクトップに割り当てたウインドウか（決まりは PinstageCore の WindowSpaces。デスクトップが分からなければ false）
    func isOnAllDesktops(_ item: WindowItem) -> Bool {
        windowSpaces?[item.id].map(WindowSpaces.isOnAllDesktops) ?? false
    }

    /// デスクトップを切り替えた（StripManager から）
    func noteSpaceChanged() {
        spaceChangedAt = ProcessInfo.processInfo.systemUptime
        // 切り替えた直後は、ほかのデスクトップのウインドウの一覧が揃っていないので、グループを出すデスクトップの行き先を数え直す
        desktopFollower.reset()
        scheduleFocusSync()
    }

    /// ウインドウのあるデスクトップの名前（except のデスクトップにあるとき・分からないときは nil）
    func desktopName(of item: WindowItem, except space: UInt64?) -> DesktopName? {
        // すべてのデスクトップに割り当てたウインドウは、どのデスクトップにもあるので、ほかのデスクトップの印は付けない
        guard let spaces = windowSpaces?[item.id], !spaces.isEmpty, !WindowSpaces.isOnAllDesktops(spaces) else { return nil }
        if let space, spaces.contains(space) { return nil }
        return spaces.lazy.compactMap { self.desktopNames[$0] }.first
    }

    /// ほかのデスクトップのウインドウを探して、一覧に足す（見つけたら読み直す）
    private func discoverOtherSpaceWindows() {
        discovery.discover(known: Set(windows.compactMap(\.windowID))) { [weak self] found in
            guard let self else { return }
            adoptWindowNumbers(from: found)
            // 探している間に一覧に入ったもの・もう並んでいる部品は除く（同じ部品を足すと、同じウインドウがウインドウバーに 2 つ並ぶ）
            let known = Set(windows.compactMap(\.windowID))
            let listed = Set(windows.map(\.id))
            let new = found.filter { !known.contains($0.windowID ?? 0) && !listed.contains($0.id) }
            guard !new.isEmpty else { return }
            // 新しく開いたものと同じく足す（同じアプリのすぐ後ろ、なければ末尾。あとの読み直しで、閉じるまで残る）
            let byID = Dictionary((windows + new).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            windows = RecentOrder.appending(new.map(\.id), to: windows.map(\.id)) { byID[$0]?.appKey }.compactMap { byID[$0] }
            refresh()
        }
    }

    /// 番号を読めていなかったウインドウが、探して見つけた部品と同じなら、その番号を覚える
    /// （覚えないと、知らないウインドウとして、また探してしまう）
    private func adoptWindowNumbers(from found: [WindowItem]) {
        let numbers = Dictionary(found.compactMap { item in item.windowID.map { (item.id, $0) } }, uniquingKeysWith: { first, _ in first })
        guard windows.contains(where: { $0.windowID == nil && numbers[$0.id] != nil }) else { return }
        windows = windows.map { item in
            var item = item
            if item.windowID == nil { item.windowID = numbers[item.id] }
            return item
        }
    }

    /// 閉じた・終了したのを、すぐウインドウバーに映す（アプリが閉じ終えるまで少し待つ）
    private func refreshSoon() {
        refreshSoonTask?.cancel()
        refreshSoonTask = Task { [weak self] in
            for _ in 0..<3 {
                do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
                guard let self else { return }
                refresh()
            }
        }
    }

    // MARK: - ウインドウバーに並べるウインドウ

    /// 隠されたウインドウ（× で閉じて隠しただけのもの）を除いた、いま開いているウインドウ
    var visibleWindows: [WindowItem] {
        hiddenWindowIDs.isEmpty ? windows : windows.filter { !hiddenWindowIDs.contains($0.id) }
    }

    /// そのディスプレイのウインドウバーに並べる候補
    /// - そのウインドウバーのデスクトップのウインドウ。最小化したもの・隠したアプリのものは、どのデスクトップのウインドウバーにも並べる
    /// - そのディスプレイにあるウインドウ（ウインドウバーが 1 つのときはすべて）
    func spaceWindows(on screen: NSScreen, spaceIDs: Set<AXUIElement>) -> [WindowItem] {
        var result = visibleWindows.filter { spaceIDs.contains($0.id) || floatingIDs.contains($0.id) }
        if separatesDisplays {
            let key = Self.displayKey(screen)
            // どのディスプレイのものか分からないウインドウ（枠が読めないもの）は、どのウインドウバーにも並べる
            result = result.filter { windowDisplays[$0.id].map { $0 == key } ?? true }
        }
        return groupingSameApp(result)
    }

    func stripSections(on screen: NSScreen, spaceIDs: Set<AXUIElement>) -> [(id: StripAppOrder.SpanID, windows: [WindowItem])] {
        stripAppOrder.sections(for: spaceWindows(on: screen, spaceIDs: spaceIDs), app: \.bundleID)
    }

    // MARK: - ディスプレイ

    /// ウインドウバーを出すディスプレイ（設定のまま。そのディスプレイでは、ステージからウインドウバーの分を除く）
    var stripScreens: [NSScreen] {
        switch stripSettings.displays {
        case .all: NSScreen.screens
        case .mainOnly: NSScreen.primary.map { [$0] } ?? []
        }
    }

    /// ウインドウバーごとに、そのディスプレイのウインドウだけを並べるか（ウインドウバーが 2 つ以上あるとき）
    var separatesDisplays: Bool {
        stripScreens.count > 1
    }

    /// ディスプレイの名前（ステージを分ける鍵）
    static func displayKey(_ screen: NSScreen) -> String {
        screen.displayUUID ?? "display-\(screen.displayNumber ?? 0)"
    }

    /// その鍵（displayKey）の、いまつないでいるディスプレイ（外したディスプレイなら nil）
    static func screen(forKey key: String) -> NSScreen? {
        NSScreen.screens.first { displayKey($0) == key }
    }

    /// ポインタのあるディスプレイ（ショートカットで操作するときに使う）
    static var screenUnderPointer: NSScreen? {
        screen(at: NSEvent.mouseLocation) ?? NSScreen.primary
    }

    static func screen(at point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
    }

    // MARK: - ステージの操作（ウインドウバーから）

    func stage(on screen: NSScreen) -> StageBoard<AXUIElement>.Stage {
        board.stage(on: Self.displayKey(screen))
    }

    /// そのディスプレイのステージを変える（apply なら、変えたあと並べて前に出す）。
    /// ほかのディスプレイのステージからウインドウが外れたら、apply にかかわらず、そのディスプレイの残りを詰めて並べ直す（前には出さない）
    func updateStage(on screen: NSScreen, apply: Bool, raise: Bool = true, _ change: (inout StageBoard<AXUIElement>.Stage) -> Void) {
        let pruned = board.update(on: Self.displayKey(screen), change)
        for other in pruned.compactMap(Self.screen(forKey:)) {
            applyStage(on: other, raise: false)
        }
        if apply { applyStage(on: screen, raise: raise) }
    }

    /// そのディスプレイのステージに出しているウインドウ（出す順番。後ろほど前面）
    func stageItems(on screen: NSScreen) -> [WindowItem] {
        stage(on: screen).selection.members.compactMap(item(for:))
    }

    func item(for id: AXUIElement) -> WindowItem? {
        windows.first { $0.id == id }
    }

    /// クリック: そのウインドウだけを出す
    func showOnly(_ item: WindowItem, on screen: NSScreen) {
        // ダブルクリックの 1 回目かもしれないので、並べ直す前の枠を取っておく（toggleMaximized）
        placement.rememberFrameBeforeClick(item)
        updateStage(on: screen, apply: true) { $0.selection.showOnly(item.id) }
    }

    /// ダブルクリック: そのウインドウだけを、ステージいっぱいに広げて出す（並べ方の型にかかわらず）。
    /// 広げた状態は、もう一度ダブルクリックするか、ほかのウインドウと一緒に並べるまで保つ（あいだにほかのウインドウを 1 枚だけ出しても、戻ってきたらまた広がる）。
    /// もう一度ダブルクリックしたら、広げる前の大きさに戻す（決まりは PinstageCore の MaximizeToggle）
    func toggleMaximized(_ item: WindowItem, on screen: NSScreen) {
        // 1 回目のクリックで並べたあとの確かめ直しが残っていると、広げた枠を 1 回目の枠に戻してしまうので、やめる
        placement.cancelCheck(for: Self.displayKey(screen))
        updateStage(on: screen, apply: false) { $0.selection.showOnly(item.id) }
        placement.toggleMaximized(item, in: stageArea(on: screen), keeping: windows)
        raise([item])
    }

    /// ⌘＋クリック: 足す・外す
    func toggle(_ item: WindowItem, on screen: NSScreen) {
        updateStage(on: screen, apply: true) { $0.selection.toggle(item.id) }
    }

    /// ステージへドラッグ: 足す
    func add(_ item: WindowItem, on screen: NSScreen) {
        add([item], on: screen)
    }

    /// ステージへまとめて足す（同じアプリのまとまりをドラッグしたとき。並べ直すのは 1 回だけ）
    func add(_ items: [WindowItem], on screen: NSScreen) {
        updateStage(on: screen, apply: true) { stage in
            items.forEach { stage.selection.add($0.id) }
        }
    }

    /// 別のディスプレイのウインドウバーやスイッチャーへドラッグ: そのディスプレイのステージに、持ってきたウインドウだけを出す。
    /// 落とす位置が分かれば、行き先のウインドウバーのその位置に並べる（同じウインドウバーの中で並べ替えるのと同じ）
    /// - Parameters:
    ///   - dropIndex: 行き先のウインドウバーの、落とす位置（分からないときは nil で、並びは変えない）
    ///   - visible: 行き先のウインドウバーに並んでいるウインドウ
    ///   - raise: 移動したウインドウを前面に出すか（スイッチャー内からの移動では false にしてパネルを閉じない）
    func move(_ items: [WindowItem], to screen: NSScreen, dropIndex: Int?, visible: [AXUIElement], raise: Bool = true) {
        let ids = items.map(\.id)
        if let dropIndex { insertWindows(ids, on: screen, dropIndex: dropIndex, visible: visible) }
        present(items, on: screen, raise: raise)
        if !raise {
            refresh()
            refreshSoon()
        }
    }

    /// ステージから外す（ウインドウはそのまま。残りを並べ直す）
    func remove(_ item: WindowItem, on screen: NSScreen) {
        updateStage(on: screen, apply: true) { $0.selection.remove(item.id) }
    }

    /// 並べ方を変える（ステージに出していれば並べ直す）
    func setLayout(_ choice: LayoutChoice, on screen: NSScreen) {
        updateStage(on: screen, apply: true) { $0.layout = choice }
    }

    // MARK: - ウインドウバーの外で前に出したウインドウ

    /// アプリの切り替えや Mission Control の直後は、前面アプリとフォーカスが落ち着くまで少し待つ
    func scheduleFocusSync() {
        guard isTrusted, raiseTask == nil else { return }
        cancelFocusSync()
        focusSyncTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, let self else { return }
            focusSyncTask = nil
            syncFocusedWindow()
        }
    }

    private func cancelFocusSync() {
        focusSyncTask?.cancel()
        focusSyncTask = nil
    }

    /// 前面のアプリ（ウインドウを扱えるアプリのときだけ。Pinstage 自身などは nil）
    private var frontmostManageablePID: pid_t? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.hasManageableWindows else { return nil }
        return app.processIdentifier
    }

    private func syncFocusedWindow(ignoring raisedPIDs: Set<pid_t> = []) {
        guard isTrusted, raiseTask == nil, let pid = frontmostManageablePID else { return }
        if lastFocus?.pid != pid { lastFocus = (pid, nil) }
        guard let focused = AXWindow.focusedWindow(of: pid), lastFocus?.window != focused else { return }
        // 自分で並べた直後は、そのアプリが一時的に別のウインドウを前に出しても選択を崩さない。
        let keepsSelection = raisedPIDs.contains(pid)
        if keepsSelection { lastFocus = (pid, focused) }
        guard let (item, entry) = visibleFocus(focused, pid: pid) else { return }
        if windowFocusHistory.mostRecent != item.id { windowFocusHistory.record(item.id) }
        guard !keepsSelection, !AXWindow.isFullScreen(focused), let screen = focusScreen(focused, entry: entry) else { return }
        lastFocus = (pid, focused)
        // 組み合わせて出しているウインドウの 1 つを使い始めたときも、そのウインドウだけの選択にする（Finder と同じ。ウインドウは動かさない）
        let wasOnStage = board.contains(item.id)
        var next = board
        guard next.followFocus(of: item.id, on: Self.displayKey(screen)) else { return }
        // 組み合わせの外のウインドウに移ったときは、並べたあとの確かめ直しをやめる（組み合わせの中なら、並べた枠のままなので続ける）
        if !wasOnStage { placement.cancelCheck(for: Self.displayKey(screen)) }
        board = next
    }

    /// 選択を合わせるディスプレイ（ウインドウバーが 1 つのときはそこ、複数あるときは実際にウインドウがある画面）
    private func focusScreen(_ focused: AXUIElement, entry: WindowListEntry?) -> NSScreen? {
        separatesDisplays
            ? (entry?.bounds ?? AXWindow.frame(of: focused)).flatMap { DisplayLocator().display(for: $0)?.screen }
            : stripScreens.first
    }

    /// ウインドウバーの何もない所を押した。Finder と同じく複数の選択を解き、いま使っているウインドウ（前面のアプリのフォーカス）だけを選ぶ。
    /// ウインドウは動かさない。使っているウインドウがウインドウバーに並ばないもの（Pinstage 自身・フルスクリーン・ウインドウのないアプリ）なら、
    /// 押したウインドウバーのディスプレイの選択を空にする
    func selectOnlyActiveWindow(on screen: NSScreen) {
        guard isTrusted, raiseTask == nil else { return }
        var next = board
        if let pid = frontmostManageablePID, let focused = AXWindow.focusedWindow(of: pid), !AXWindow.isFullScreen(focused),
           let (item, entry) = visibleFocus(focused, pid: pid) {
            lastFocus = (pid, focused)
            next.followFocus(of: item.id, on: Self.displayKey(focusScreen(focused, entry: entry) ?? screen))
        } else {
            next.clearSelection(on: Self.displayKey(screen))
        }
        if next != board { board = next }
    }

    /// フォーカスされた要素から、いま画面に出ている実際のウインドウを特定する。
    private func visibleFocus(_ focused: AXUIElement, pid: pid_t) -> (WindowItem, WindowListEntry?)? {
        let number = SkyLight.windowID(of: focused)
        guard let item = windows.first(where: { $0.pid == pid && ($0.id == focused || (number != nil && $0.windowID == number)) })
        else { return nil }
        // 切り替えの途中で、移動前のデスクトップのウインドウや最小化したものが返ることがある。
        if let id = number ?? item.windowID {
            let entry = WindowListEntry.onScreen().first { $0.number == Int(id) && $0.pid == pid && $0.layer == 0 }
            return entry.map { (item, $0) }
        }
        return desktopSnapshot?.onScreen.contains(item.id) == true ? (item, nil) : nil
    }

    // MARK: - 並べて前に出す

    /// そのディスプレイのステージのウインドウを、選んだ型で並べて最前面に出す
    /// - Parameter raise: 並べたウインドウを前に出すか（ほかのディスプレイの空きを詰めるだけのときは出さない）
    func applyStage(on screen: NSScreen, raise: Bool = true) {
        let stage = self.stage(on: screen)
        let items = stageItems(on: screen)
        guard !items.isEmpty else { return }
        placement.arrange(
            items, in: stageArea(on: screen), layout: stage.layout,
            customLayouts: library.customLayouts, singleWindowSize: singleWindowSize, displayKey: Self.displayKey(screen)
        )
        // ウインドウバーの行の並びは変えない（⌘＋クリックで続けて選ぶとき、選びたい行がずれないように）
        if raise { self.raise(items) }
    }

    /// すべてのディスプレイのステージを並べ直す（ウインドウバーの幅や出し方が変わり、ステージの範囲が変わったとき）
    func reapplyAllStages() {
        for screen in NSScreen.screens where !stage(on: screen).selection.isEmpty {
            applyStage(on: screen)
        }
    }

    /// ステージの範囲（アクセシビリティの座標）。ウインドウバーを出しているディスプレイでは、ウインドウバーの分を除く
    /// - Parameter settings: この設定のときの範囲（省けば、いまの設定）
    func stageArea(on screen: NSScreen, settings: StripSettings? = nil) -> CGRect {
        let settings = settings ?? stripSettings
        let primaryHeight = NSScreen.primary?.frame.height ?? screen.frame.height
        let visible = screen.visibleFrame
        let key = Self.displayKey(screen)
        let hasStrip = stripScreens.contains { Self.displayKey($0) == key }
        let frame = hasStrip
            ? StripGeometry.stageFrame(in: visible, mode: settings.mode, edge: settings.edge, thickness: settings.effectiveThickness, gap: settings.stageGap)
            : visible
        return ScreenCoordinates.toAccessibility(frame, primaryScreenHeight: primaryHeight)
    }

    /// ステージの範囲が広がったとき（ウインドウバーを狭めた・ほかの辺へ移した）、
    /// 前のステージの端（ウインドウバーの横）にくっつけていたウインドウを、新しい端まで広げる（反対側の端はそのまま）。
    /// ステージに出しているウインドウは、並べ直すので除く
    func followWidenedStage(from old: StripSettings) {
        guard old.mode == .alwaysShown, stripSettings.mode == .alwaysShown else { return }
        let locator = DisplayLocator()
        for screen in stripScreens {
            let key = Self.displayKey(screen)
            let oldArea = stageArea(on: screen, settings: old)
            let newArea = stageArea(on: screen)
            guard oldArea != newArea else { continue }
            let onStage = Set(stage(on: screen).selection.members)
            for item in windows where !item.isMinimized && currentSpaceIDs.contains(item.id) && !onStage.contains(item.id) {
                guard let frame = AXWindow.frame(of: item.id),
                      let widened = StripAvoidance.following(frame, stageFrom: oldArea, to: newArea),
                      locator.key(for: frame) == key
                else { continue }
                AXWindow.setFrame(item.id, pid: item.pid, to: widened)
            }
        }
    }

    /// 後ろから順に前に出す（最後のものが最前面）。アプリを切り替えるたびに少し待つ
    private func raise(_ items: [WindowItem]) {
        raiseTask?.cancel()
        cancelFocusSync()
        raiseTask = Task {
            for item in items {
                if Task.isCancelled { return }
                raisedAppPIDs.insert(item.pid)
                raiseWindow(item)
                try? await Task.sleep(for: .milliseconds(50))
            }
            // 前に出すよう頼んだあとで届く、アプリ自身のフォーカス変更が落ち着くのを待つ。
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            raiseTask = nil
            let raised = raisedAppPIDs
            raisedAppPIDs.removeAll()
            syncFocusedWindow(ignoring: raised)
        }
    }

    /// 配置は変えずに前に出す。別のデスクトップにあれば、そこへ移る。
    func raiseWindow(_ item: WindowItem) {
        if let spaces = windowSpaces?[item.id], !spaces.isEmpty, spaces.isDisjoint(with: SkyLight.currentSpaces()),
           let id = item.windowID ?? SkyLight.windowID(of: item.id) {
            SkyLight.focus(windowID: id, pid: item.pid)
        }
        AXWindow.raise(item.id, pid: item.pid)
    }

    // MARK: - アプリのバッジ

    /// 公開されたバッジと標準の Dock バッジを読む（2 秒に 1 回まで）。
    private func readBadgesIfNeeded() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - badgesReadAt >= 2 else { return }
        badgesReadAt = now
        let badges = AppIconBadge.merge(standard: DockBadges.read(), published: PublishedAppBadges.read())
        if badges != appBadges { appBadges = badges }
    }

    /// そのウインドウのアプリのバッジ
    func badges(for item: WindowItem) -> [AppIconBadge] {
        item.bundleID.flatMap { appBadges[$0] } ?? []
    }

    // MARK: - ウインドウスイッチャーからの操作

    /// 選んだウインドウだけを、ステージに並べる（ウインドウスイッチャーで ✓ を付けたもの。付けた順に並べる）
    func present(_ items: [WindowItem], on screen: NSScreen, raise: Bool = true) {
        guard !items.isEmpty else { return }
        updateStage(on: screen, apply: true, raise: raise) { $0.selection.replace(with: items.map(\.id)) }
    }

    /// ウインドウをしまう（Dock へ最小化する）
    func minimize(_ item: WindowItem) {
        AXWindow.minimize(item.id)
        refreshSoon()
    }

    // MARK: - 閉じる・終了する

    /// ウインドウを閉じる（保存していなければ、アプリが聞く）
    func close(_ item: WindowItem) {
        AXWindow.close(item.id)
        refreshSoon()
    }

    /// そのウインドウのアプリを終了する（ふつうの終了。保存していない書類があれば、アプリが聞く）
    func quitApp(of item: WindowItem) {
        NSRunningApplication(processIdentifier: item.pid)?.terminate()
        refreshSoon()
    }

    // MARK: - ウインドウバーのウインドウの並び順

    /// ウインドウバーのウインドウを並べ替える（ドラッグ。dropIndex はその番号の行の前。並びはアプリを終了するまで残る）
    /// - Parameter visible: ウインドウバーに並べている行（index・dropIndex は、この中での番号）。
    ///   いまのデスクトップのウインドウだけを並べているときも、ほかのデスクトップのウインドウの並びは崩さない
    func moveWindow(from index: Int, dropIndex: Int, visible: [AXUIElement], withinApp: Bool = false) {
        let home = visible.indices.contains(index) ? windowDisplays[visible[index]] : nil
        reorderWindows(display: home, shown: visible) { order, app in
            // 同じアプリをまとめているときは、ほかのアプリの間へ落としたら、同じアプリのウインドウをまとめて動かす
            stripSettings.groupsSameApp && !withinApp
                ? ListReorder.movedSubset(all: order, visible: visible, from: index, dropIndex: dropIndex, clusteringBy: app)
                : ListReorder.movedSubset(all: order, visible: visible, from: index, dropIndex: dropIndex)
        }
    }

    /// ウインドウを、行き先の一覧の落とす位置へまとめて入れる（別のディスプレイのウインドウバーへ移したとき・固定をやめて、固定なしの欄に落としたとき）
    /// - Parameters:
    ///   - screen: 行き先のディスプレイ
    ///   - visible: 行き先に並んでいる行（dropIndex は、この中での番号）
    func insertWindows(_ ids: [AXUIElement], on screen: NSScreen, dropIndex: Int, visible: [AXUIElement]) {
        reorderWindows(display: Self.displayKey(screen), shown: visible + ids) { order, app in
            // 同じアプリをまとめているときは、行き先の同じアプリのまとまりに入れる
            stripSettings.groupsSameApp
                ? ListReorder.inserted(ids, all: order, visible: visible, dropIndex: dropIndex, clusteringBy: app)
                : ListReorder.inserted(ids, all: order, visible: visible, dropIndex: dropIndex)
        }
    }

    /// ウインドウバーのウインドウの並び順を変えて覚える（並べ替え・別のディスプレイのウインドウバーへの移動）
    /// - Parameters:
    ///   - display: 並べ替えるウインドウバーのディスプレイ
    ///   - shown: 並べ替えるウインドウバーのウインドウ（移している途中で、まだ元のディスプレイにあるものも入れる）
    ///   - change: いまの並びと、ウインドウのアプリを引く関数から、新しい並びを決める。
    ///     ほかのディスプレイのウインドウは別のアプリとして扱う（同じアプリでも、一緒に動かさない・まとめない）
    private func reorderWindows(
        display: String?, shown: [AXUIElement],
        _ change: (_ order: [AXUIElement], _ app: (AXUIElement) -> String?) -> [AXUIElement]
    ) {
        let byID = Dictionary(windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let here = Set(shown)
        let app: (AXUIElement) -> String? = { [separatesDisplays, windowDisplays] id in
            guard let key = byID[id]?.appKey else { return nil }
            guard separatesDisplays, !here.contains(id), let other = windowDisplays[id], other != display else { return key }
            return "\(other)\n\(key)"
        }
        let current = windows.map(\.id)
        // まとめて並べているときは、見えている並びにそろえてから動かす
        let order = change(stripSettings.groupsSameApp ? RecentOrder.clustered(current, app: app) : current, app)
        guard order != current else { return }
        windows = order.compactMap { byID[$0] }
        saveWindowOrder()
    }

    /// ウインドウバーのウインドウの並び順を覚える（再起動のあとも残すため。並べ替えたとき・終了するとき）
    private func saveWindowOrder() {
        guard restoredWindowOrder else { return }
        WindowOrderStore.save(windows.compactMap(\.signature), to: defaults)
    }

    /// ポインタのあるディスプレイで、いま前に出しているウインドウの次（前）のウインドウだけを出す（ウインドウバーの並び順で。ショートカット）
    func showAdjacentWindow(forward: Bool) {
        guard let screen = Self.screenUnderPointer else { return }
        let front = stage(on: screen).selection.members.last
        // ウインドウバーに並べている順番（いまのデスクトップの、このディスプレイのウインドウ）で切り替える
        let candidates = stripSections(on: screen, spaceIDs: currentSpaceIDs).flatMap(\.windows)
        let current = front.flatMap { id in candidates.firstIndex { $0.id == id } }
        guard let index = Cycling.index(after: current, count: candidates.count, forward: forward) else { return }
        showOnly(candidates[index], on: screen)
    }

    // MARK: - グループを呼び出す

    /// グループを呼び出す。閉じているアプリは起動し直し、ウインドウが出るのを少し待ってから並べる。
    /// 覚えたディスプレイがつながっていなければ、fallback のディスプレイに出す
    func recall(_ windowSet: WindowSet, fallback: NSScreen?) async {
        guard recallingWindowSetID == nil else { return }
        recallingWindowSetID = windowSet.id
        defer { recallingWindowSetID = nil }

        refresh()
        var matches = match(windowSet)
        // 見つからなかったウインドウのアプリを起動する（動いていれば、ウインドウを開き直すよう頼む）
        let needsLaunch = Set(zip(windowSet.members, matches).filter { $0.1.windowIndex == nil }.map(\.0.bundleID))
        if !needsLaunch.isEmpty {
            needsLaunch.forEach { launchApp(bundleID: $0) }
            // 起動したアプリのウインドウが出るまで、最大 6 秒待つ
            for _ in 0..<30 {
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                refresh()
                matches = match(windowSet)
                if matches.allSatisfy({ $0.windowIndex != nil }) { break }
            }
        }

        let candidates = windowsWithSignature()
        let ids = matches.compactMap(\.windowIndex).map { candidates[$0].item.id }
        let remembered = windowSet.displayID.flatMap(NSScreen.screen(withDisplayUUID:))
        guard !ids.isEmpty, let screen = remembered ?? fallback ?? NSScreen.primary else { return }
        lastRecalledWindowSetID = windowSet.id
        lastRecalledStage = (Self.displayKey(screen), Set(ids))
        // 記録した配置は、メンバーごとに枠が決まっているので、見つからなかったメンバーの枠を抜く（ほかの枠がずれないように）
        let layout = windowSet.layout.keepingSlots(where: matches.map { $0.windowIndex != nil })
        updateStage(on: screen, apply: true) { stage in
            stage.selection.replace(with: ids)
            stage.layout = layout
        }
    }

    /// 何番目のグループを呼び出す（ショートカット）。覚えたディスプレイがなければ、ポインタのあるディスプレイに出す
    func recallWindowSet(at index: Int) {
        guard library.windowSets.indices.contains(index) else { return }
        let windowSet = library.windowSets[index]
        Task { await recall(windowSet, fallback: Self.screenUnderPointer) }
    }

    /// 最後に呼び出したグループの次（forward が false なら前）のグループを呼び出す（ショートカット）
    func recallAdjacentWindowSet(forward: Bool) {
        let current = lastRecalledWindowSetID.flatMap(library.windowSetIndex(id:))
        guard let index = Cycling.index(after: current, count: library.windowSets.count, forward: forward) else { return }
        recallWindowSet(at: index)
    }

    func windowsWithSignature() -> [(item: WindowItem, signature: WindowSignature)] {
        windows.compactMap { item in item.signature.map { (item, $0) } }
    }

    private func match(_ windowSet: WindowSet) -> [WindowMatcher.Match] {
        WindowMatcher.match(
            windowSet.members,
            candidates: windowsWithSignature().map(\.signature),
            runningBundleIDs: NSWorkspace.shared.runningBundleIDs
        )
    }

    /// アプリを起動する（動いていれば、ウインドウを開き直すよう頼む）。アプリが見つからなければ false
    @discardableResult
    func launchApp(bundleID: String) -> Bool {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            log.notice("アプリが見つかりません: \(bundleID, privacy: .public)")
            return false
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration, completionHandler: nil)
        return true
    }

    #if DEBUG
    // MARK: - 見本（開発用）

    enum PreviewDesktops {
        case none, singleDisplay, multipleDisplays
    }

    /// 見本のグループを変える（保存しない。README の画像で、グループを保存したところを見せるため。editLibrary は本物に保存してしまう）
    func editPreviewLibrary(_ change: (inout StageLibrary) -> Void) {
        change(&library)
    }

    /// 見本のデータを入れる（ウインドウバーの見た目を画像に描き出して確かめるため。保存はしない）
    func loadPreview(
        windows: [WindowItem],
        windowSets: [WindowSet],
        onStage: [AXUIElement],
        screen: NSScreen,
        isTrusted: Bool = true,
        isSystemStageManagerOn: Bool = false,
        layout: LayoutChoice? = nil,
        customLayouts: [CustomLayout] = [],
        otherDesktop: [AXUIElement] = [],
        allDesktops: [AXUIElement] = [],
        desktopPreview: PreviewDesktops = .none,
        badges: [String: String] = [:]
    ) {
        appBadges = AppIconBadge.merge(standard: badges, published: [:])
        self.windows = windows
        self.isTrusted = isTrusted
        self.isSystemStageManagerOn = isSystemStageManagerOn
        currentSpaceIDs = Set(windows.map(\.id))
        library = StageLibrary(windowSets: windowSets, customLayouts: customLayouts)
        if !otherDesktop.isEmpty || !allDesktops.isEmpty {
            // ほかのデスクトップ（2）のウインドウと、すべてのデスクトップ（1〜3）に割り当てたウインドウ
            let other = otherDesktop.map { ($0, Set([UInt64(2)])) }
            let all = allDesktops.map { ($0, Set<UInt64>([1, 2, 3])) }
            windowSpaces = Dictionary(other + all, uniquingKeysWith: { first, _ in first })
            desktopNames = [1: DesktopName(number: 1), 2: DesktopName(number: 2), 3: DesktopName(number: 3)]
        }
        if desktopPreview != .none {
            let multipleDisplays = desktopPreview == .multipleDisplays
            let ids: [UInt64] = multipleDisplays ? [1, 2, 3, 4] : [1, 2, 3]
            let firstDisplay = SkyLight.Display(identifier: Self.displayKey(screen),
                                                spaces: (multipleDisplays ? [1, 2] : ids).map { .init(id: $0, isFullScreen: false) },
                                                current: 1)
            let previewDisplays = multipleDisplays
                ? [firstDisplay, SkyLight.Display(identifier: "Preview-Secondary", spaces: [3, 4].map { .init(id: $0, isFullScreen: false) }, current: 3)]
                : [firstDisplay]
            desktopDisplays = previewDisplays
            desktopNames = DesktopNaming.names(displays: previewDisplays.map { display in
                display.spaces.map { .init(id: $0.id, isFullScreen: $0.isFullScreen) }
            })
            // 複数ディスプレイの見本では両方にウインドウを振り分ける。最後の 1 つはすべてのデスクトップに置く。
            windowSpaces = Dictionary(uniqueKeysWithValues: windows.enumerated().map { index, window in
                let desktop = multipleDisplays ? ids[index / 2 % ids.count] : index < 3 ? 1 : 2
                return (window.id, index == windows.count - 1 ? Set(ids) : [desktop])
            })
        }
        updateStage(on: screen, apply: false) { stage in
            stage.selection.replace(with: onStage)
            if let layout { stage.layout = layout }
        }
    }
    #endif

    // MARK: - 保存

    /// グループ・型を書き換える。変わったときだけ保存する
    @discardableResult
    func editLibrary<Result>(_ change: (inout StageLibrary) -> Result) -> Result {
        var edited = library
        let result = change(&edited)
        if edited != library {
            library = edited
            saveLibrary()
            updateWindowSetDesktopStatuses()
        }
        return result
    }

    private func loadLibrary() {
        do {
            library = try store.load()
        } catch {
            // 読めないファイルは脇へ移して、空から始める（次の保存で上書きして失わないように）
            let moved = store.moveAsideUnreadable()
            log.error("ウインドウセットを読み込めませんでした: \(error.localizedDescription, privacy: .public)。移した先: \(moved?.path ?? "なし", privacy: .public)")
            library = StageLibrary()
        }
    }

    private func saveLibrary() {
        do {
            try store.save(library)
        } catch {
            log.error("ウインドウセットを保存できませんでした: \(error.localizedDescription, privacy: .public)")
        }
        onLibraryChanged?()
    }
}
