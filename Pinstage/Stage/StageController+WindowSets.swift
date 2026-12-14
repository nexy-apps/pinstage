import AppKit
import PinstageCore

/// ウインドウセットの保存と編集
///
/// ウインドウセットの中身（WindowSet.Content）は、いまのステージから作るか、見えている画面を記録して作る。
/// 新しいウインドウセットにするのも、前からあるウインドウセットを上書きするのも、作った中身を入れるだけ。
extension StageController {
    // MARK: - ウインドウセットの中身を作る

    /// そのディスプレイのいまのステージから、ウインドウセットの中身を作る（ステージが空なら nil）
    private func stageContent(on screen: NSScreen) -> WindowSet.Content? {
        let stage = self.stage(on: screen)
        let members = stageItems(on: screen).compactMap(\.signature)
        guard !members.isEmpty else { return nil }
        return WindowSet.Content(members: members, layout: stage.layout, displayID: screen.displayUUID, desktopID: currentDesktopID(on: screen))
    }

    /// そのディスプレイで、いま表に出ているデスクトップの UUID（保存したウインドウセットは、このデスクトップのウインドウバーに出す。分からなければ nil で、すべてのデスクトップ）
    /// 保存する値なので、覚えておいた一覧ではなく、いまの一覧を読み直して決める（切り替えた直後に保存しても、前のデスクトップにならないように）
    private func currentDesktopID(on screen: NSScreen) -> String? {
        Self.currentSpace(on: screen, in: SkyLight.isAvailable ? SkyLight.displays() : nil)?.uuid
    }

    /// そのディスプレイで、いま表に出ているデスクトップ（デスクトップの一覧から引く。分からなければ nil）
    private static func currentSpace(on screen: NSScreen, in displays: [SkyLight.Display]?) -> SkyLight.Space? {
        guard let displays, let display = SkyLight.display(forKey: displayKey(screen), in: displays) else { return nil }
        return display.spaces.first { $0.id == display.current }
    }

    /// デスクトップの番号から、その UUID（ウインドウセットを出すデスクトップとして覚える値。分からなければ nil）
    private func desktopID(of space: UInt64?) -> String? {
        space.flatMap { desktopUUIDs[$0] }
    }

    /// 見えている画面から、ウインドウセットの中身を作る（位置・大きさ・重なりの順番ごと記録する）。ステージも、その組み合わせにする
    private func recordedContent(on screen: NSScreen) -> WindowSet.Content? {
        let arrangement = visibleArrangement(on: screen).filter { $0.item.signature != nil }
        guard !arrangement.isEmpty else { return nil }
        let layout = LayoutChoice.recording(arrangement.map(\.frame), in: stageArea(on: screen))
        updateStage(on: screen, apply: false) { stage in
            stage.selection.replace(with: arrangement.map(\.item.id))
            stage.layout = layout
        }
        return WindowSet.Content(
            members: arrangement.compactMap(\.item.signature),
            layout: layout,
            displayID: screen.displayUUID,
            desktopID: currentDesktopID(on: screen)
        )
    }

    /// そのディスプレイに見えているウインドウと、その枠（後ろから前の順。いまのデスクトップの、最小化していないもの）
    func visibleArrangement(on screen: NSScreen) -> [(item: WindowItem, frame: CGRect)] {
        let frames = AXWindow.frames(of: windows)
        let locator = DisplayLocator()
        let key = Self.displayKey(screen)
        return CurrentSpace.frontToBack(among: windows, frames: frames)
            .compactMap { item -> (item: WindowItem, frame: CGRect)? in
                guard let frame = frames[item.id], locator.key(for: frame) == key else { return nil }
                return (item, frame)
            }
            .reversed()
    }

    // MARK: - 保存する・上書きする

    /// そのディスプレイのステージをウインドウセットとして保存する（名前がなければ仮の名前）。保存したウインドウセットを返す
    @discardableResult
    func saveStageAsWindowSet(on screen: NSScreen, name: String? = nil) -> WindowSet? {
        guard let content = stageContent(on: screen) else { return nil }
        return editLibrary { $0.addWindowSet(name: name, defaultPrefix: .windowSet, content: content) }
    }

    /// 保存メニューでだけ名前を尋ねる。空欄はショートカットと同じ仮の名前にする。
    func promptAndSaveStageAsWindowSet(on screen: NSScreen) {
        guard !stage(on: screen).selection.isEmpty,
              let name = TextPrompt.ask(title: "ウインドウセットの名前", defaultValue: "") else { return }
        saveStageAsWindowSet(on: screen, name: name)
    }

    /// 見えている画面を、位置・大きさ・重なりの順番ごとウインドウセットとして記録する（ステージも、その組み合わせにする）
    func recordScreenAsWindowSet(on screen: NSScreen) {
        guard let content = recordedContent(on: screen) else { return }
        editLibrary { $0.addWindowSet(name: nil, defaultPrefix: .windowSet, content: content) }
    }

    /// そのディスプレイのいまのステージで、ウインドウセットの中身・並べ方・ディスプレイを上書きする（名前と並び順はそのまま）
    func overwriteWindowSet(_ id: UUID, on screen: NSScreen) {
        guard let content = stageContent(on: screen) else { return }
        editLibrary { $0.setContent(content, ofWindowSet: id) }
    }

    /// 見えている画面で、ウインドウセットを記録し直す（名前と並び順はそのまま）
    func rerecordWindowSet(_ id: UUID, on screen: NSScreen) {
        guard library.windowSet(id: id) != nil, let content = recordedContent(on: screen) else { return }
        editLibrary { $0.setContent(content, ofWindowSet: id) }
    }

    // MARK: - 編集する

    /// ウインドウセットの編集画面で直したウインドウセットを保存する（同じ ID のウインドウセットを置き換える）。
    /// 外してメンバーが 1 つ以下になるときは、解消するか確かめる。保存した（解消した）ら true、キャンセルしたら false
    @discardableResult
    func updateWindowSet(_ windowSet: WindowSet) -> Bool {
        editMembers { $0.updateWindowSet(windowSet) }
    }

    /// ウインドウセットの並べ方を変える（右クリックの「並べ方」）。選んだらすぐ、ステージに映す
    /// - そのウインドウセットを呼び出したまま、ステージの中身を変えていなければ、その場で並び直す
    /// - そうでなければ、そのウインドウセットを、選んだ並べ方で呼び出す
    /// - Parameter fallback: ウインドウセットにディスプレイを決めていないときに出すディスプレイ（右クリックしたウインドウバーのディスプレイ）
    func setLayout(_ choice: LayoutChoice, ofWindowSet id: UUID, fallback: NSScreen?) {
        guard var windowSet = library.windowSet(id: id) else { return }
        if windowSet.layout != choice {
            windowSet.layout = choice
            editLibrary { $0.updateWindowSet(windowSet) }
        }
        if lastRecalledWindowSetID == id, let shown = lastRecalledStage,
           let screen = Self.screen(forKey: shown.screenKey),
           Set(stage(on: screen).selection.members) == shown.windows {
            setLayout(choice, on: screen)
        } else {
            let updated = windowSet
            Task { await recall(updated, fallback: fallback) }
        }
    }

    func renameWindowSet(_ id: UUID, to name: String) {
        editLibrary { $0.renameWindowSet(id, to: name) }
    }

    func deleteWindowSet(_ id: UUID) {
        editLibrary { $0.removeWindowSet(id) }
    }

    // MARK: - 中身をドラッグで直す（ウインドウバーから）

    /// ウインドウをウインドウセットに足す（ウインドウの行をウインドウセットの行の上で離した）
    func addWindow(_ item: WindowItem, toWindowSet id: UUID) {
        addWindows([item], toWindowSet: id)
    }

    /// ウインドウをまとめてウインドウセットに足す（スイッチャーで、印の付いたものをウインドウセットへ落とした）。
    /// もう入っているもの・手がかりのないものは足さない。足した数を返す
    @discardableResult
    func addWindows(_ items: [WindowItem], toWindowSet id: UUID) -> Int {
        let signatures = items.compactMap(\.signature)
        guard !signatures.isEmpty else { return 0 }
        return editLibrary { $0.addMembers(signatures, toWindowSet: id) }
    }

    /// ウインドウセットから中身を外す（見本のアイコンを、ウインドウセットの行の外で離した）。1 つ以下になるなら、解消するか確かめる
    func removeMember(at index: Int, fromWindowSet id: UUID) {
        editMembers { $0.removeMember(at: index, fromWindowSet: id) }
    }

    /// 中身をほかのウインドウセットへ移す（見本のアイコンを、ほかのウインドウセットの行の上で離した）。元のウインドウセットが 1 つ以下になるなら、解消するか確かめる
    func moveMember(at index: Int, from source: UUID, to destination: UUID) {
        editMembers { $0.moveMember(at: index, from: source, to: destination) }
    }

    /// 別のデスクトップにいるメンバーを外す（ウインドウセットの右クリック・分かれた印のメニュー）。1 つ以下になるなら、解消するか確かめる
    func removeStrayMembers(ofWindowSet id: UUID) {
        guard let windowSet = library.windowSet(id: id) else { return }
        let strays = desktopStatus(of: windowSet).strayIndices
        guard !strays.isEmpty else { return }
        editMembers { $0.removeMembers(at: strays, fromWindowSet: id) }
    }

    // MARK: - メンバーが 1 つ以下になったら解消する

    /// ウインドウセットのメンバーを書き換える（外す・移す・編集画面で直す）。メンバーが減って 1 つ以下になるウインドウセットがあれば、
    /// 解消するか 1 回だけ確かめる（決まりは PinstageCore の WindowSetMemberEdit）。
    /// 「解消する」なら、書き換えと解消をまとめて保存する。「キャンセル」なら、どのウインドウセットも変えない（一部だけ外す・一部だけ解消する、はしない）
    /// - Returns: 保存した（変わらなかったときも含む）なら true、キャンセルしたら false
    @discardableResult
    func editMembers(_ change: (inout StageLibrary) -> Void) -> Bool {
        var edited = library
        change(&edited)
        let edit = WindowSetMemberEdit(before: library, edited: edited)
        if edit.needsConfirmation, !confirmDissolution(of: edit.dissolving) { return false }
        editLibrary { $0 = edit.resolved }
        return true
    }

    /// ウインドウセットを解消してよいか確かめる（設定で確かめないことにしていれば、聞かずに解消する）
    private func confirmDissolution(of windowSets: [WindowSet]) -> Bool {
        guard confirmsWindowSetDissolution else { return true }
        let answer = Confirmation.ask(
            title: WindowSetDissolutionText.title(for: windowSets),
            message: WindowSetDissolutionText.message(for: windowSets),
            action: WindowSetDissolutionText.action,
            suppression: WindowSetDissolutionText.suppression
        )
        // チェックを付けて「解消する」を押したら、次からは聞かない（設定の「一般」で戻せる）
        if answer.confirmed, answer.suppressed { confirmsWindowSetDissolution = false }
        return answer.confirmed
    }

    // MARK: - メンバーのいるデスクトップ

    /// ウインドウセットを出せるデスクトップの番号ごとの UUID（フルスクリーンのアプリのデスクトップは除く。ウインドウセットがフルスクリーンへついていかないように）
    private var assignableDesktopUUIDs: [UInt64: String] {
        guard let displays = desktopDisplays else { return desktopUUIDs }
        let fullScreen = Set(displays.flatMap(\.spaces).filter(\.isFullScreen).map(\.id))
        return desktopUUIDs.filter { !fullScreen.contains($0.key) }
    }

    /// 出すデスクトップが決まっているウインドウセットごとに、メンバーのいる所を求め直す（読み直したとき・ウインドウセットを書き換えたとき）
    ///
    /// 当てはめは呼び出しと同じ WindowMatcher（動いているアプリは、見つからなかったメンバーの種類を分けるだけなので渡さない）。
    /// 閉じたものと、× で閉じて隠しただけのものは「分からない」
    func updateWindowSetDesktopStatuses() {
        let windowSets = library.windowSets.filter { $0.desktopID != nil }
        var next: [UUID: WindowSetDesktopStatus] = [:]
        if !windowSets.isEmpty {
            // 候補とデスクトップの UUID は、どのウインドウセットでも同じなので 1 回だけ作る
            let candidates = windowsWithSignature()
            let signatures = candidates.map(\.signature)
            let uuids = assignableDesktopUUIDs
            for windowSet in windowSets {
                let members: [MemberDesktop] = WindowMatcher.match(windowSet.members, candidates: signatures, runningBundleIDs: []).map { match in
                    guard let spaces = windowSpaces, let index = match.windowIndex else { return .unknown }
                    let item = candidates[index].item
                    guard !hiddenWindowIDs.contains(item.id) else { return .unknown }
                    return MemberDesktop(spaces: spaces[item.id], desktopUUIDs: uuids)
                }
                next[windowSet.id] = WindowSetDesktopStatus(desktopID: windowSet.desktopID, members: members)
            }
        }
        if next != windowSetDesktopStatuses { windowSetDesktopStatuses = next }
    }

    /// ウインドウセットのメンバーが、ウインドウセットを出すデスクトップにどれだけいるか（分かれた印・別のデスクトップのメンバーを外す）。
    /// すべてのデスクトップに出すウインドウセットは、いつも分かれていない
    func desktopStatus(of windowSet: WindowSet) -> WindowSetDesktopStatus {
        windowSetDesktopStatuses[windowSet.id] ?? WindowSetDesktopStatus(desktopID: nil, members: [])
    }

    /// デスクトップの UUID から、その名前（「デスクトップ 2」。分からなければ nil）
    func desktopName(forDesktopID desktopID: String) -> String? {
        desktopUUIDs.first { $0.value == desktopID }.flatMap { desktopNames[$0.key]?.title }
    }

    /// ウインドウセットを出すデスクトップを、メンバーのいる所に合わせる（読み直すたびに呼ぶ）
    ///
    /// 行き先の決まりは PinstageCore の WindowSetDesktopRule。ほかのデスクトップのウインドウは遅れて見つかるので、
    /// 同じ行き先が続いたときに初めて合わせる（DesktopFollowStabilizer）。合わせた結果は保存する（アプリを閉じても、移した先に残るように）
    func followMemberDesktops() {
        updateWindowSetDesktopStatuses()
        guard windowSpaces != nil, !desktopUUIDs.isEmpty else { return }
        let now = ProcessInfo.processInfo.systemUptime
        var moves: [(id: UUID, desktopID: String)] = []
        for (id, status) in windowSetDesktopStatuses {
            let destination = WindowSetDesktopRule.destination(current: status.desktopID, members: status.members)
            if let next = desktopFollower.observe(id, current: status.desktopID, destination: destination, now: now) {
                moves.append((id, next))
            }
        }
        desktopFollower.prune(keeping: Set(library.windowSets.map(\.id)))
        guard !moves.isEmpty else { return }
        editLibrary { library in
            for move in moves {
                library.followDesktop(move.desktopID, display: displayID(ofDesktop: move.desktopID), ofWindowSet: move.id)
            }
        }
    }

    /// そのデスクトップのあるディスプレイの UUID（つながっているディスプレイのものだけ。分からなければ nil）
    private func displayID(ofDesktop desktopID: String) -> String? {
        guard let display = desktopDisplays?.first(where: { $0.spaces.contains { $0.uuid == desktopID } }),
              NSScreen.screen(withDisplayUUID: display.identifier) != nil
        else { return nil }
        return display.identifier
    }

    /// ウインドウセットの中身の並び順を変える（見本のアイコンを、同じウインドウセットのほかのアイコンの上で離した）
    func reorderMember(inWindowSet id: UUID, from: Int, to: Int, swap: Bool) {
        editLibrary { $0.reorderMember(inWindowSet: id, from: from, to: to, swap: swap) }
    }

    /// ウインドウセットを出すデスクトップを変える（右クリックの「出すデスクトップ」）
    /// - Parameter space: 出すデスクトップの番号（nil なら、すべてのデスクトップ）
    func setDesktop(_ space: UInt64?, ofWindowSet id: UUID) {
        let desktopID = desktopID(of: space)
        // 番号を渡したのに UUID が分からないときは、変えない（すべてのデスクトップになってしまわないように）
        guard space == nil || desktopID != nil else { return }
        editLibrary { $0.setDesktop(desktopID, ofWindowSet: id) }
    }

    /// そのデスクトップに、ウインドウセットを出すデスクトップとして決められるか（UUID が分かるか）
    func canAssignWindowSets(toDesktop space: UInt64?) -> Bool {
        desktopID(of: space) != nil
    }

    /// ウインドウセットを、そのデスクトップだけに出しているか
    func isWindowSet(_ windowSet: WindowSet, onlyOnDesktop space: UInt64?) -> Bool {
        guard let desktopID = windowSet.desktopID else { return false }
        return self.desktopID(of: space) == desktopID
    }

    // MARK: - ウインドウバーに並べる

    /// そのディスプレイ・デスクトップのウインドウバーに並べるウインドウセット（ウインドウバーが 1 つのときは、ディスプレイでは分けない）
    /// - Parameter space: ウインドウバーのあるデスクトップの番号（分からなければ nil で、デスクトップでは分けない）
    func windowSets(on screen: NSScreen, desktop space: UInt64?) -> [WindowSet] {
        let byDisplay: [WindowSet]
        if separatesDisplays {
            let connected = Set(NSScreen.screens.compactMap(\.displayUUID))
            byDisplay = library.windowSets(forDisplay: screen.displayUUID, connected: connected, isPrimary: screen == NSScreen.primary)
        } else {
            byDisplay = library.windowSets
        }
        // デスクトップごとに分ける（決まりは PinstageCore の WindowSet.isShown）
        let desktop = desktopID(of: space)
        let known = Set(desktopUUIDs.values)
        return byDisplay.filter { $0.isShown(onDesktop: desktop, knownDesktops: known) }
    }

    /// そのディスプレイで、いま表に出ているデスクトップの番号（分からなければ nil。スイッチャーに、そのウインドウバーと同じウインドウセットを出すため）
    /// 画面を描くたびに呼ぶので、読み直しのときに覚えた一覧から引く
    func currentSpace(on screen: NSScreen) -> UInt64? {
        Self.currentSpace(on: screen, in: desktopDisplays)?.id
    }

    /// ウインドウセットをドラッグで並べ替える（ショートカットの番号も変わる）
    /// index・dropIndex は、そのウインドウバーに並べているウインドウセットの番号。
    /// ほかのディスプレイ・デスクトップのウインドウセットの並びは崩さない（並び順はショートカットの番号でもある）
    func moveWindowSet(from index: Int, dropIndex: Int, on screen: NSScreen, desktop space: UInt64?) {
        let visible = windowSets(on: screen, desktop: space).map(\.id)
        editLibrary { $0.moveWindowSet(visible: visible, from: index, dropIndex: dropIndex) }
    }

    /// ウインドウセットを出すディスプレイの名前（ディスプレイが 1 つだけなら出さない）
    func displayName(for windowSet: WindowSet) -> String? {
        guard let id = windowSet.displayID, NSScreen.screens.count > 1 else { return nil }
        return NSScreen.displayName(forDisplayUUID: id)
    }
}

/// ウインドウセットを解消する前の確かめの文（PinstageCore には画面の言葉を置かないので、ここで訳して作る）
enum WindowSetDissolutionText {
    /// 名前を並べる数の上限（多いときは、残りを「ほか 2 つ」にする）
    static let nameLimit = 5

    /// 題名（1 つ:「ウインドウセット「作業」を解消しますか？」。2 つ以上:「3 つのウインドウセットを解消しますか？」）
    static func title(for windowSets: [WindowSet]) -> String {
        if windowSets.count == 1 {
            return String(localized: "ウインドウセット「\(windowSets[0].name)」を解消しますか？")
        }
        return String(localized: "\(windowSets.count) つのウインドウセットを解消しますか？")
    }

    /// 説明（2 つ以上のときは、解消するウインドウセットの名前を並べる）
    static func message(for windowSets: [WindowSet]) -> String {
        if windowSets.count <= 1 {
            return String(localized: "外すと、ウインドウセットのウインドウが 1 つ以下になるので、ウインドウセットを解消します。ウインドウは閉じません。")
        }
        return String(localized: "外すと、次のウインドウセットのウインドウが 1 つ以下になるので、ウインドウセットを解消します。ウインドウは閉じません。")
            + "\n\n" + names(windowSets)
    }

    /// ウインドウセットの名前の並び（「「作業」「調べもの」ほか 2 つ」。英語は「“Work”, “Research” and 2 more」）
    static func names(_ windowSets: [WindowSet]) -> String {
        // かぎかっこで区切る日本語は、間に何も入れない。英語は「, 」で区切る
        let separator = InterfaceLanguage.current == "ja" ? "" : ", "
        let shown = windowSets.prefix(nameLimit).map { String(localized: "「\($0.name)」") }.joined(separator: separator)
        let rest = windowSets.count - nameLimit
        return rest > 0 ? String(localized: "\(shown)ほか \(rest) つ") : shown
    }

    /// 確かめのダイアログのボタン
    static let action: LocalizedStringResource = "解消する"
    /// 「次回からこの確認を出さない」のチェック
    static let suppression: LocalizedStringResource = "次回からこの確認を出さない"
}
