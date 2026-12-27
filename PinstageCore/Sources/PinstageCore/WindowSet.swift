import Foundation

/// 保存したウインドウセット（どのウインドウを、どの型で、どのディスプレイに並べるか。どのデスクトップのウインドウバーに出すか）
///
/// ウインドウセットはウインドウを抱え込まないので、同じウインドウを複数のウインドウセットに入れられる。
public struct WindowSet: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    /// 出す順番に並べたウインドウ（後ろほど前面）
    public var members: [WindowSignature]
    public var layout: LayoutChoice
    /// 出すディスプレイ（ディスプレイの UUID）。つながっていなければ、ストリップのあるディスプレイに出す
    public var displayID: String?
    /// 出すデスクトップ（macOS のデスクトップの UUID。再起動しても変わらない）。nil なら、すべてのデスクトップのウインドウバーに出す。
    /// 前の版で保存したウインドウセットは nil（すべてのデスクトップ）
    public var desktopID: String?

    public init(
        id: UUID = UUID(),
        name: String,
        members: [WindowSignature],
        layout: LayoutChoice,
        displayID: String?,
        desktopID: String? = nil
    ) {
        self.id = id
        self.name = name
        self.members = members
        self.layout = layout
        self.displayID = displayID
        self.desktopID = desktopID
    }

    /// そのデスクトップのウインドウバーに出すか
    ///
    /// - すべてのデスクトップに出すウインドウセット: 出す
    /// - そのデスクトップに出すウインドウセット: 出す
    /// - 覚えたデスクトップがもうないウインドウセット（デスクトップを消した・ディスプレイを外した）: どこにでも出す（呼び出せなくならないように）
    /// - ウインドウバーのデスクトップが分からないとき（非公開の API が使えない）: すべて出す
    /// - Parameters:
    ///   - desktop: ウインドウバーのあるデスクトップの UUID
    ///   - knownDesktops: いまあるデスクトップの UUID
    public func isShown(onDesktop desktop: String?, knownDesktops: Set<String>) -> Bool {
        guard let desktopID, let desktop else { return true }
        return desktopID == desktop || !knownDesktops.contains(desktopID)
    }
}

/// 保存する中身（ウインドウセットと登録した型・アプリの一覧）
public struct StageLibrary: Codable, Equatable, Sendable {
    /// 保存の形式の版（形式を変えたときに、古いファイルを読み替えるため）
    public var version: Int
    public var windowSets: [WindowSet]
    public var customLayouts: [CustomLayout]
    /// 登録したアプリの一覧（前の版で保存したファイルにはないので、空として読む）
    public var appSets: [AppSet]

    public static let currentVersion = 1

    public init(windowSets: [WindowSet] = [], customLayouts: [CustomLayout] = [], appSets: [AppSet] = []) {
        version = Self.currentVersion
        self.windowSets = windowSets
        self.customLayouts = customLayouts
        self.appSets = appSets
    }

    private enum CodingKeys: String, CodingKey {
        case version, customLayouts, appSets
        // 前の版も同じファイルを読めるよう、保存する項目名はそのまま使う。
        case windowSets = "groups"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        windowSets = try container.decode([WindowSet].self, forKey: .windowSets)
        customLayouts = try container.decode([CustomLayout].self, forKey: .customLayouts)
        // アプリの一覧は、足したばかりの項目なので、ない（前の版のファイル）なら空にする（保存の形式の版は上げない）
        appSets = try container.decodeIfPresent([AppSet].self, forKey: .appSets) ?? []
    }
}

/// ウインドウセットと型を JSON ファイルに読み書きする
public struct StageLibraryStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// 既定の保存場所（Application Support/Pinstage/library.json）
    public static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appending(path: "Pinstage", directoryHint: .isDirectory).appending(path: "library.json")
    }

    /// 読み込む。まだ保存していなければ空
    public func load() throws -> StageLibrary {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return StageLibrary() }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode(StageLibrary.self, from: data)
    }

    /// 保存する（途中で落ちても壊れないよう、書き終えてから置き換える）
    public func save(_ library: StageLibrary) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(library).write(to: fileURL, options: .atomic)
    }

    /// 読めなかったファイルを脇へ移す（次の保存で上書きして失わないように）
    @discardableResult
    public func moveAsideUnreadable() -> URL? {
        let stamp = Int(Date().timeIntervalSince1970)
        let destination = fileURL.deletingPathExtension().appendingPathExtension("broken-\(stamp).json")
        do {
            try FileManager.default.moveItem(at: fileURL, to: destination)
            return destination
        } catch {
            return nil
        }
    }
}

extension WindowSet {
    /// ウインドウセットの中身（どのウインドウを、どの型で、どのディスプレイに並べるか）。名前と並び順のほかのすべて
    ///
    /// いまのステージから作る・見えている画面を記録して作る、のどちらも、この形にしてからウインドウセットに入れる。
    public struct Content: Equatable, Sendable {
        public var members: [WindowSignature]
        public var layout: LayoutChoice
        public var displayID: String?
        /// 出すデスクトップ（保存したときのデスクトップ。nil ならすべてのデスクトップ）
        public var desktopID: String?

        public init(members: [WindowSignature], layout: LayoutChoice, displayID: String?, desktopID: String? = nil) {
            self.members = members
            self.layout = layout
            self.displayID = displayID
            self.desktopID = desktopID
        }
    }

    public var content: Content {
        get { Content(members: members, layout: layout, displayID: displayID, desktopID: desktopID) }
        set {
            members = newValue.members
            layout = newValue.layout
            displayID = newValue.displayID
            desktopID = newValue.desktopID
        }
    }

}

extension StageLibrary {
    public func windowSet(id: UUID) -> WindowSet? {
        windowSets.first { $0.id == id }
    }

    public func windowSetIndex(id: UUID) -> Int? {
        windowSets.firstIndex { $0.id == id }
    }

    public func customLayout(id: UUID) -> CustomLayout? {
        customLayouts.first { $0.id == id }
    }

    /// ウインドウセットを足す（名前が空なら「ウインドウセット 1」のような仮の名前）。足したウインドウセットを返す
    /// - Parameter defaultPrefix: 仮の名前の頭（アプリの側で、画面の言語に訳したもの）
    @discardableResult
    public mutating func addWindowSet(name: String?, defaultPrefix: SavedItemNaming.Prefix, content: WindowSet.Content) -> WindowSet {
        let windowSet = WindowSet(
            name: name.flatMap(SavedItemNaming.normalized) ?? SavedItemNaming.nextName(prefix: defaultPrefix, existing: windowSets.map(\.name)),
            members: content.members,
            layout: content.layout,
            displayID: content.displayID,
            desktopID: content.desktopID
        )
        windowSets.append(windowSet)
        return windowSet
    }

    /// ウインドウセットの中身を入れ替える（名前と並び順はそのまま）。入れ替えたら true
    @discardableResult
    public mutating func setContent(_ content: WindowSet.Content, ofWindowSet id: UUID) -> Bool {
        guard let index = windowSetIndex(id: id) else { return false }
        windowSets[index].content = content
        return true
    }

    /// ウインドウセットを出すデスクトップを変える（nil なら、すべてのデスクトップ）。変えたら true
    @discardableResult
    public mutating func setDesktop(_ desktopID: String?, ofWindowSet id: UUID) -> Bool {
        guard let index = windowSetIndex(id: id), windowSets[index].desktopID != desktopID else { return false }
        windowSets[index].desktopID = desktopID
        return true
    }

    /// 編集したウインドウセットで、同じ ID のウインドウセットを置き換える（名前が空なら、前の名前のまま）。置き換えたら true
    ///
    /// 出すデスクトップは、いまの値のまま（右クリックの「出すデスクトップ」と、メンバーについていくときだけ変える。
    /// 編集画面を開いている間についていった先を、開いたときの値に戻さないように）
    @discardableResult
    public mutating func updateWindowSet(_ windowSet: WindowSet) -> Bool {
        guard let index = windowSetIndex(id: windowSet.id) else { return false }
        var edited = windowSet
        edited.name = SavedItemNaming.normalized(windowSet.name) ?? windowSets[index].name
        edited.desktopID = windowSets[index].desktopID
        windowSets[index] = edited
        return true
    }

    /// ウインドウセットの名前を変える（空の名前には変えない）。変えたら true
    @discardableResult
    public mutating func renameWindowSet(_ id: UUID, to name: String) -> Bool {
        guard let name = SavedItemNaming.normalized(name), let index = windowSetIndex(id: id) else { return false }
        windowSets[index].name = name
        return true
    }

    public mutating func removeWindowSet(_ id: UUID) {
        windowSets.removeAll { $0.id == id }
    }

    /// 一部のウインドウセットだけを見せている一覧（そのディスプレイのストリップ）で並べ替える。見えていないウインドウセットの並びは崩さない
    /// - Parameters:
    ///   - visible: 見えているウインドウセット（全体と同じ順番）
    ///   - from: 見えている中での番号
    ///   - dropIndex: 見えている中での、落とす位置（その番号の前）
    public mutating func moveWindowSet(visible: [UUID], from: Int, dropIndex: Int) {
        let order = ListReorder.movedSubset(all: windowSets.map(\.id), visible: visible, from: from, dropIndex: dropIndex)
        let byID = Dictionary(windowSets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        windowSets = order.compactMap { byID[$0] }
    }
}

extension StageLibrary {
    /// 仮の型の名前（並べ方の型 1・並べ方の型 2 …）
    /// - Parameter prefix: 仮の名前の頭（アプリの側で、画面の言語に訳したもの）
    public func nextCustomLayoutName(prefix: SavedItemNaming.Prefix) -> String {
        SavedItemNaming.nextName(prefix: prefix, existing: customLayouts.map(\.name))
    }

    /// 枠の並びを、仮の名前の型として登録する。登録した型を返す
    @discardableResult
    public mutating func addCustomLayout(slots: [UnitRect], defaultPrefix: SavedItemNaming.Prefix) -> CustomLayout {
        let layout = CustomLayout(name: nextCustomLayoutName(prefix: defaultPrefix), slots: slots)
        customLayouts.append(layout)
        return layout
    }

    /// 作った・直した型を入れる（同じ ID があれば置き換える。名前が空なら、前の名前のまま）
    public mutating func saveCustomLayout(_ layout: CustomLayout) {
        if let index = customLayouts.firstIndex(where: { $0.id == layout.id }) {
            var edited = layout
            edited.name = SavedItemNaming.normalized(layout.name) ?? customLayouts[index].name
            customLayouts[index] = edited
        } else {
            customLayouts.append(layout)
        }
    }

    /// 型の名前を変える（空の名前には変えない）。変えたら true
    @discardableResult
    public mutating func renameCustomLayout(_ id: UUID, to name: String) -> Bool {
        guard let name = SavedItemNaming.normalized(name), let index = customLayouts.firstIndex(where: { $0.id == id }) else { return false }
        customLayouts[index].name = name
        return true
    }

    /// 型を消す。その型を使っていたウインドウセットは「自動」にする
    public mutating func removeCustomLayout(_ id: UUID) {
        customLayouts.removeAll { $0.id == id }
        for index in windowSets.indices where windowSets[index].layout == .custom(id) {
            windowSets[index].layout = .builtIn(.auto)
        }
    }
}

extension StageLibrary {
    /// ウインドウセットに中身を足す（もう入っていれば何もしない）。足したら true
    @discardableResult
    public mutating func addMember(_ member: WindowSignature, toWindowSet id: UUID) -> Bool {
        guard let index = windowSetIndex(id: id), !windowSets[index].members.contains(member) else { return false }
        windowSets[index].members.append(member)
        return true
    }

    /// ウインドウセットに、いくつかの中身をまとめて足す（もう入っているもの・重なったものは足さない。運んだ順）。足した数を返す
    @discardableResult
    public mutating func addMembers(_ members: [WindowSignature], toWindowSet id: UUID) -> Int {
        members.filter { addMember($0, toWindowSet: id) }.count
    }

    /// ウインドウセットから中身を外す。外したものを返す
    @discardableResult
    public mutating func removeMember(at memberIndex: Int, fromWindowSet id: UUID) -> WindowSignature? {
        guard let index = windowSetIndex(id: id), windowSets[index].members.indices.contains(memberIndex) else { return nil }
        return windowSets[index].members.remove(at: memberIndex)
    }

    /// 中身をほかのウインドウセットへ移す（移す先にもう入っていれば、元から外すだけ）。移したら true
    @discardableResult
    public mutating func moveMember(at memberIndex: Int, from source: UUID, to destination: UUID) -> Bool {
        guard source != destination,
              windowSet(id: destination) != nil,
              let member = removeMember(at: memberIndex, fromWindowSet: source)
        else { return false }
        addMember(member, toWindowSet: destination)
        return true
    }
}

extension StageLibrary {
    /// ウインドウセットの中身の並び順を変える（並び順は、呼び出したときに並べる順番。型の枠の番号と同じ）
    ///
    /// - swap が true: from と to を入れ替える（並びの見本・2×2 のように、場所で並んでいるとき）
    /// - swap が false: from を to の位置へ差し込む（横 1 列のように、順に並んでいるとき）
    @discardableResult
    public mutating func reorderMember(inWindowSet id: UUID, from: Int, to: Int, swap: Bool) -> Bool {
        guard let index = windowSetIndex(id: id),
              windowSets[index].members.indices.contains(from),
              windowSets[index].members.indices.contains(to),
              from != to
        else { return false }
        if swap {
            windowSets[index].members.swapAt(from, to)
        } else {
            // to の位置にちょうど入るよう、後ろへ移すときは 1 つ後ろに落とす
            windowSets[index].members = ListReorder.moved(windowSets[index].members, from: from, dropIndex: to > from ? to + 1 : to)
        }
        return true
    }
}

extension StageLibrary {
    /// そのディスプレイのストリップに並べるウインドウセット（並び順は全体のまま）
    ///
    /// - ディスプレイを決めていないウインドウセット（ポインタのあるディスプレイに出す）: どのストリップにも並べる
    /// - そのディスプレイに出すウインドウセット: 並べる
    /// - 覚えたディスプレイがつながっていないウインドウセット: メインのディスプレイのストリップに並べる（呼び出せなくならないように）
    /// - Parameters:
    ///   - displayID: ストリップのあるディスプレイの UUID
    ///   - connected: つながっているディスプレイの UUID
    ///   - isPrimary: ストリップのあるディスプレイが、メインのディスプレイか
    public func windowSets(forDisplay displayID: String?, connected: Set<String>, isPrimary: Bool) -> [WindowSet] {
        windowSets.filter { windowSet in
            guard let assignedDisplay = windowSet.displayID else { return true }
            if assignedDisplay == displayID { return true }
            return !connected.contains(assignedDisplay) && isPrimary
        }
    }
}
