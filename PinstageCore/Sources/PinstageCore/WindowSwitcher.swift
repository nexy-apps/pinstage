import CoreGraphics
import Foundation

/// ウインドウスイッチャーの表示と操作の設定（ウインドウバーとは別）。
public struct WindowSwitcherSettings: Equatable, Sendable {
    public enum Grouping: String, CaseIterable, Sendable {
        case byDesktop
        case flat

        /// もう一方のグループ分け（切り替え画面の中の ⌘G で入れ替える）
        public var toggled: Self {
            self == .byDesktop ? .flat : .byDesktop
        }
    }

    public enum Appearance: String, CaseIterable, Sendable {
        case list
        case icons
        case thumbnails

        /// 切り替え画面の中で選ぶときの印（ウインドウバーの形式の印と同じ形）
        public var symbolName: String {
            switch self {
            case .list: "list.bullet.rectangle"
            case .icons: "square.grid.3x2"
            case .thumbnails: "photo"
            }
        }

        /// 切り替え画面の中で、⌘＋数字で選ぶときの見た目（⌘1 一覧・⌘2 アイコンだけ・⌘3 サムネイル）
        public init?(shortcutNumber: Int) {
            let all = Self.allCases
            guard (1...all.count).contains(shortcutNumber) else { return nil }
            self = all[shortcutNumber - 1]
        }

        /// 設定は残したまま、画面収録の許可のない間だけ、サムネイルの代わりにアイコンだけで表示する（格子のまま、許可が要らない）
        public func displayed(hasScreenCapturePermission: Bool) -> Self {
            self == .thumbnails && !hasScreenCapturePermission ? .icons : self
        }
    }

    public enum DisplaySize: String, CaseIterable, Sendable {
        case small
        case medium
        case large

        fileprivate func scaled(_ value: CGFloat) -> CGFloat {
            switch self {
            case .small: (value * 0.75).rounded()
            case .medium: value
            case .large: (value * 1.25).rounded()
            }
        }
    }

    public enum Confirmation: String, CaseIterable, Sendable {
        case onModifierRelease
        case explicit
    }

    public var grouping: Grouping = .byDesktop
    public var appearance: Appearance = .icons
    /// アイコン・一覧の行・サムネイルの大きさ（初期値は小）
    public var displaySize: DisplaySize = .small
    public var confirmation: Confirmation = .onModifierRelease
    /// 各デスクトップの欄の最下部に、グループを並べるか（初期値は並べる）
    public var showsWindowSets = true
    /// 各デスクトップの欄の最下部に、登録したアプリの一覧をアイコンだけで並べるか（初期値は並べる）
    public var showsAppSets = true

    public init() {}

    public init(defaults: UserDefaults) {
        grouping = defaults.string(forKey: "windowSwitcher.grouping").flatMap(Grouping.init(rawValue:)) ?? .byDesktop
        appearance = defaults.string(forKey: "windowSwitcher.appearance").flatMap(Appearance.init(rawValue:)) ?? .icons
        displaySize = defaults.string(forKey: "windowSwitcher.displaySize").flatMap(DisplaySize.init(rawValue:)) ?? .small
        confirmation = defaults.string(forKey: "windowSwitcher.confirmation").flatMap(Confirmation.init(rawValue:)) ?? .onModifierRelease
        showsWindowSets = defaults.object(forKey: "windowSwitcher.showsGroups") as? Bool ?? true
        showsAppSets = defaults.object(forKey: "windowSwitcher.showsAppSets") as? Bool ?? true
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(grouping.rawValue, forKey: "windowSwitcher.grouping")
        defaults.set(appearance.rawValue, forKey: "windowSwitcher.appearance")
        defaults.set(displaySize.rawValue, forKey: "windowSwitcher.displaySize")
        defaults.set(confirmation.rawValue, forKey: "windowSwitcher.confirmation")
        defaults.set(showsWindowSets, forKey: "windowSwitcher.showsGroups")
        defaults.set(showsAppSets, forKey: "windowSwitcher.showsAppSets")
    }
}

/// 開いた回に自動確定を待つ修飾キー。キーのイベントと表示直後の確認が両方来ても、一度しか確定しない。
public struct WindowSwitcherRelease<Modifiers: OptionSet> {
    private var pending: Modifiers

    public init(confirmation: WindowSwitcherSettings.Confirmation, shortcutModifiers: Modifiers?) {
        pending = confirmation == .onModifierRelease ? shortcutModifiers ?? [] : []
    }

    public var isWaiting: Bool { !pending.isEmpty }

    public mutating func cancel() { pending = [] }

    public mutating func consumeIfReleased(_ held: Modifiers) -> Bool {
        guard isWaiting, held.isDisjoint(with: pending) else { return false }
        cancel()
        return true
    }
}

/// 格子の見た目とキーで移動するときの列数・画面の大きさがずれないよう、同じ値から決める。
public enum WindowSwitcherLayout {
    public typealias DisplaySize = WindowSwitcherSettings.DisplaySize
    public static let inset: CGFloat = 16
    public static let tileSpacing: CGFloat = 10

    // MARK: 画面の大きさ（画面に合わせて大きく出す）

    /// 画面に対する、切り替え画面の幅・高さの上限の割合
    public static let maximumWidthShare: CGFloat = 0.72
    public static let maximumHeightShare: CGFloat = 0.8

    /// 見た目ごとの、ちょうどよい幅（画面が狭ければ、画面の割合で止める）
    public static func preferredWidth(for appearance: WindowSwitcherSettings.Appearance) -> CGFloat {
        switch appearance {
        case .list: 760
        case .icons: 1040
        case .thumbnails: 1240
        }
    }

    /// 切り替え画面の幅（画面の使える範囲の幅から）
    public static func overviewWidth(for appearance: WindowSwitcherSettings.Appearance, visibleWidth: CGFloat) -> CGFloat {
        min(preferredWidth(for: appearance), (visibleWidth * maximumWidthShare).rounded(.down))
    }

    /// 開き方に関係なく、対象ディスプレイの表示領域の中央に収める（AppKit の画面座標）。
    public static func panelFrame(size: CGSize, in visible: CGRect) -> CGRect {
        let width = min(size.width, visible.width)
        let height = min(size.height, visible.height)
        return CGRect(x: visible.midX - width / 2, y: visible.midY - height / 2, width: width, height: height)
    }

    // MARK: 中身の寸法（画面の高さを中身に合わせるため。ビューも同じ値で描く）

    /// 上の見出し（題・絞り込み・表示の切り替え）の高さ
    public static let headerHeight: CGFloat = 28
    /// 見出し・一覧・下の案内の間
    public static let blockSpacing: CGFloat = 10
    /// デスクトップの見出しの高さと、その下の間
    public static let sectionTitleHeight: CGFloat = 20
    public static let sectionTitleSpacing: CGFloat = 6
    /// ディスプレイごとの枠。単一のディスプレイや「まとめて表示」では使わない。
    public static let displayGroupInset: CGFloat = 12
    public static let displayTitleHeight: CGFloat = 20
    public static let displayTitleSpacing: CGFloat = 8
    /// デスクトップとデスクトップの間
    public static let sectionSpacing: CGFloat = 14
    /// 一覧の行の間
    public static let listRowSpacing: CGFloat = 4
    /// 「ウインドウはありません」の高さ
    public static let emptySectionHeight: CGFloat = 18
    /// 画面収録の許可の案内の高さ
    public static let noticeHeight: CGFloat = 16
    /// 下の「選んでいるウインドウの名前」「選んだ数」の高さ（区切りの線と、その下の間を含む）
    public static let footerSpacing: CGFloat = 10
    public static let footerContentHeight: CGFloat = 20
    public static let footerHeight: CGFloat = 1 + footerSpacing + footerContentHeight
    /// 下の操作の案内の高さ
    public static let hintsHeight: CGFloat = 16
    /// 下の帯（ドラッグで落とす先: ステージと、保存したグループ）の高さ
    public static let dropBarHeight: CGFloat = 34
    /// いちばん低い高さ（ウインドウが少なくても、見出しと案内が窮屈にならないように）
    public static let minimumOverviewHeight: CGFloat = 220
    /// アプリグループの枠（ウインドウバーと同じく、グループ化したアプリを角丸の枠と見出しでまとめる）
    public static let appGroupInset: CGFloat = 6
    public static let appGroupTitleHeight: CGFloat = 16
    public static let appGroupTitleSpacing: CGFloat = 4
    public static let appGroupSpacing: CGFloat = 8
    public static let unregisteredDividerHeight: CGFloat = 14
    /// 横並びで同じ行に固定なしを置くときの、縦の点線仕切りの幅
    public static let unregisteredSeparatorWidth: CGFloat = 14

    /// 1 つのデスクトップ内のアプリグループ／単独で固定／固定なしのまとまり（高さ計算用）
    public struct AppGroupBlock: Equatable, Sendable {
        public let count: Int
        public let isFramedGroup: Bool
        public let hasDivider: Bool

        public init(count: Int, isFramedGroup: Bool, hasDivider: Bool = false) {
            self.count = count
            self.isFramedGroup = isFramedGroup
            self.hasDivider = hasDivider
        }
    }

    /// アイコン・サムネイル表示で、固定なしブロックを同じ行に横並びするか、次の行へ折り返すかの配置結果
    public struct FlowPlacement: Equatable, Sendable {
        public let tileWidth: CGFloat
        /// 各ブロックが同じ行の続きに収まるか（true なら左に縦点線、false なら改行して上に横点線）
        public let inlineUnregistered: Bool
        /// 固定なしブロックより前にグループ枠（見出し付き）があるか（横並び時にアイコン高さを揃えるため）
        public let alignsToGroupHeader: Bool
        /// 枠のないブロック（単独で固定・固定なし）ごとに、同じ行にグループ枠があり、アイコンの高さを揃えるか（枠のあるブロックは false）
        public let alignedBlocks: [Bool]
        /// 各ブロックの列数と幅
        public let blockMetrics: [(columns: Int, width: CGFloat)]

        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.tileWidth == rhs.tileWidth
                && lhs.inlineUnregistered == rhs.inlineUnregistered
                && lhs.alignsToGroupHeader == rhs.alignsToGroupHeader
                && lhs.alignedBlocks == rhs.alignedBlocks
                && lhs.blockMetrics.count == rhs.blockMetrics.count
                && zip(lhs.blockMetrics, rhs.blockMetrics).allSatisfy { $0.columns == $1.columns && $0.width == $1.width }
        }
    }

    /// デスクトップの欄の最下部に並べるグループ: ウインドウとの間・「グループ」の小見出しの高さと、その下の間
    public static let windowSetBlockSpacing: CGFloat = 10
    public static let windowSetTitleHeight: CGFloat = 16
    public static let windowSetTitleSpacing: CGFloat = 6

    /// デスクトップの欄の最下部に並べるアプリの一覧（アイコンだけの小さな札を 1 行に）: グループ・ウインドウとの間
    public static let appSetBlockSpacing: CGFloat = 8

    /// アプリの一覧の行の高さ（見た目によらず同じ形）
    public static func appSetRowHeight(for size: DisplaySize) -> CGFloat { size.scaled(44) }

    /// アプリの一覧のアイコンの大きさ
    public static func appSetIconSize(for size: DisplaySize) -> CGFloat { size.scaled(30) }

    /// デスクトップの欄の最下部のアプリの一覧の高さ（上の間を含む。並べなければ 0）
    public static func appSetsHeight(size: DisplaySize, shows: Bool) -> CGFloat {
        shows ? appSetBlockSpacing + appSetRowHeight(for: size) : 0
    }

    /// グループ 1 つの高さ（中身のアイコンと名前を 1 行に並べる。見た目によらず同じ形）
    public static func windowSetTileHeight(for size: DisplaySize) -> CGFloat { size.scaled(44) }

    /// グループの格子の列の数（見た目によらず、グループのいちばん狭い幅で決める）
    public static func windowSetColumns(size: DisplaySize = .medium, panelWidth: CGFloat, showsDisplayGroups: Bool = false) -> Int {
        let minimum = size.scaled(210)
        let usable = max(0, panelWidth - 2 * (inset + (showsDisplayGroups ? displayGroupInset : 0)))
        return max(1, Int((usable + tileSpacing) / (minimum + tileSpacing)))
    }

    public static func listRowHeight(for size: DisplaySize) -> CGFloat { size.scaled(46) }
    public static func listIconSize(for size: DisplaySize) -> CGFloat { size.scaled(30) }
    public static func iconSize(for size: DisplaySize) -> CGFloat { size.scaled(64) }
    public static func thumbnailImageHeight(for size: DisplaySize) -> CGFloat { size.scaled(150) }
    public static func thumbnailFallbackIconSize(for size: DisplaySize) -> CGFloat { size.scaled(56) }

    public static let tileContentSpacing: CGFloat = 6

    public static func tileCaptionHeight(for appearance: WindowSwitcherSettings.Appearance) -> CGFloat {
        appearance == .thumbnails ? 18 : 16
    }

    public static func tileVerticalPadding(for appearance: WindowSwitcherSettings.Appearance) -> CGFloat {
        appearance == .thumbnails ? 8 : 10
    }

    /// 格子のタイル 1 つの高さ（一覧では、1 行の高さ）
    public static func tileHeight(for appearance: WindowSwitcherSettings.Appearance, size: DisplaySize = .medium) -> CGFloat {
        guard appearance != .list else { return listRowHeight(for: size) }
        let imageHeight = appearance == .thumbnails ? thumbnailImageHeight(for: size) : iconSize(for: size)
        return imageHeight + tileContentSpacing + tileCaptionHeight(for: appearance) + 2 * tileVerticalPadding(for: appearance)
    }

    /// 格子のタイルのいちばん狭い幅
    private static func minimumTileWidth(for appearance: WindowSwitcherSettings.Appearance, size: DisplaySize) -> CGFloat {
        switch appearance {
        case .list: 0
        case .icons: size.scaled(110)
        case .thumbnails: size.scaled(250)
        }
    }

    /// パネルの中でウインドウを並べられる横幅
    public static func usableWidth(panelWidth: CGFloat, showsDisplayGroups: Bool = false) -> CGFloat {
        max(0, panelWidth - 2 * (inset + (showsDisplayGroups ? displayGroupInset : 0)))
    }

    /// 格子のタイル 1 つ分の幅（グループ枠内でも通常グリッドと同じ幅に揃える）
    public static func tileWidth(
        for appearance: WindowSwitcherSettings.Appearance, size: DisplaySize = .medium,
        panelWidth: CGFloat, showsDisplayGroups: Bool = false, columns: Int
    ) -> CGFloat {
        let usable = usableWidth(panelWidth: panelWidth, showsDisplayGroups: showsDisplayGroups)
        let count = max(1, columns)
        let width = ((usable - CGFloat(count - 1) * tileSpacing) / CGFloat(count)).rounded(.down)
        return max(40, width)
    }

    /// アイコン・サムネイル表示で、1 つのアプリグループ枠に横に並べる列数と枠の幅
    public static func appGroupMetrics(
        count: Int, tileWidth: CGFloat, availableWidth: CGFloat, framed: Bool = true
    ) -> (columns: Int, width: CGFloat) {
        let padding = framed ? 2 * appGroupInset : 0
        let maxInner = max(tileWidth, availableWidth - padding)
        let maxColumns = max(1, Int((maxInner + tileSpacing) / (tileWidth + tileSpacing)))
        let cols = min(max(1, count), maxColumns)
        let width = min(availableWidth, CGFloat(cols) * tileWidth + CGFloat(cols - 1) * tileSpacing + padding)
        return (cols, max(width, tileWidth + padding))
    }

    /// アイコン・サムネイル表示のフロー配置（固定なしブロックが同じ行に収まるか、改行されるかをビューと高さ計算で共有する）
    public static func flowPlacement(
        blocks: [AppGroupBlock], columns: Int, availableWidth: CGFloat
    ) -> FlowPlacement {
        let count = max(1, columns)
        let tileW = max(40, ((availableWidth - CGFloat(count - 1) * tileSpacing) / CGFloat(count)).rounded(.down))
        let hasFramed = blocks.contains(where: \.isFramedGroup)
        var rowWidth: CGFloat = 0
        var hasInRow = false
        var rowHasFramed = false
        var inlineUnregistered = false
        var alignsToGroupHeader = false
        var metrics: [(columns: Int, width: CGFloat)] = []
        // ブロックごとの行の番号と、グループ枠のある行
        var row = 0
        var blockRows: [Int] = []
        var framedRows: Set<Int> = []

        for block in blocks {
            let m = appGroupMetrics(count: block.count, tileWidth: tileW, availableWidth: availableWidth, framed: block.isFramedGroup)
            if block.hasDivider {
                let needed = unregisteredSeparatorWidth + appGroupSpacing + m.width
                if hasInRow && rowWidth + appGroupSpacing + needed <= availableWidth + 0.5 {
                    inlineUnregistered = true
                    alignsToGroupHeader = rowHasFramed
                    rowWidth += appGroupSpacing + needed
                } else {
                    inlineUnregistered = false
                    alignsToGroupHeader = false
                    rowWidth = m.width
                    rowHasFramed = false
                    row += 1
                }
                hasInRow = true
                metrics.append(m)
            } else {
                if hasInRow && rowWidth + appGroupSpacing + m.width > availableWidth + 0.5 {
                    rowWidth = 0
                    hasInRow = false
                    rowHasFramed = false
                    row += 1
                }
                rowWidth = hasInRow ? rowWidth + appGroupSpacing + m.width : m.width
                hasInRow = true
                if block.isFramedGroup {
                    rowHasFramed = true
                    framedRows.insert(row)
                }
                metrics.append(m)
            }
            blockRows.append(row)
        }
        return FlowPlacement(
            tileWidth: tileW,
            inlineUnregistered: inlineUnregistered,
            alignsToGroupHeader: hasFramed && alignsToGroupHeader,
            alignedBlocks: zip(blocks, blockRows).map { !$0.isFramedGroup && framedRows.contains($1) },
            blockMetrics: metrics
        )
    }

    /// 切り替え画面の高さ。中身（見出し・各デスクトップの見出しと行・下の名前・案内）に合わせ、
    /// いちばん低い高さと、上限（画面の高さの割合）の間に収める（多いときはスクロール）
    /// - Parameters:
    ///   - sectionCounts: デスクトップごとのウインドウの数（まとめて表示なら 1 つ）
    ///   - titledSections: デスクトップの見出しを出すか（まとめて表示では出さない）
    ///   - columns: 格子の列の数
    ///   - maximumHeight: 高さの上限（画面の使える範囲の高さ × 割合）
    ///   - displayGroupCount: ディスプレイ名付きの枠を出すグループの数
    ///   - showsNotice: 画面収録の許可の案内を出すか
    ///   - showsFooter: 下に、選んでいるウインドウの名前・選んだ数を出すか
    ///   - showsDropBar: 下に、ドラッグで落とす先の帯（ステージ・グループ）を出すか
    ///   - windowSetCounts: デスクトップごとの、欄の最下部に並べるグループの数（sectionCounts と同じ順。なければ 0）
    ///   - windowSetColumns: グループの格子の列の数
    ///   - appSetSections: デスクトップごとの、欄の最下部にアプリの一覧を並べるか（sectionCounts と同じ順。なければ並べない）
    ///   - appGroupBlocks: デスクトップごとのアプリグループ・単独で固定・固定なしのまとまり
    ///   - availableWidth: アイコン・サムネイルでグループ枠を横に並べて折り返すときの横幅（0 なら縦積み）
    public static func overviewHeight(
        for appearance: WindowSwitcherSettings.Appearance, size: DisplaySize = .medium, sectionCounts: [Int], titledSections: Bool,
        columns: Int, maximumHeight: CGFloat, displayGroupCount: Int = 0, showsNotice: Bool = false, showsFooter: Bool = true,
        showsDropBar: Bool = false, windowSetCounts: [Int] = [], windowSetColumns: Int = 1, appSetSections: [Bool] = [],
        appGroupBlocks: [[AppGroupBlock]] = [], availableWidth: CGFloat = 0
    ) -> CGFloat {
        var content = CGFloat(displayGroupCount) * (2 * displayGroupInset + displayTitleHeight + displayTitleSpacing)
        for (index, count) in sectionCounts.enumerated() {
            if index > 0 { content += sectionSpacing }
            if titledSections { content += sectionTitleHeight + sectionTitleSpacing }
            let blocks = appGroupBlocks.indices.contains(index) ? appGroupBlocks[index] : []
            if !blocks.isEmpty {
                content += groupedBodyHeight(
                    for: appearance, size: size, blocks: blocks, columns: columns, availableWidth: availableWidth
                )
            } else {
                content += bodyHeight(for: appearance, size: size, count: count, columns: columns)
            }
            let windowSetCount = windowSetCounts.indices.contains(index) ? windowSetCounts[index] : 0
            content += windowSetsHeight(size: size, count: windowSetCount, columns: windowSetColumns)
            content += appSetsHeight(size: size, shows: appSetSections.indices.contains(index) && appSetSections[index])
        }
        var height = inset * 2 + headerHeight + blockSpacing + content
        if showsNotice { height += blockSpacing + noticeHeight }
        if showsFooter { height += blockSpacing + footerHeight }
        if showsDropBar { height += blockSpacing + dropBarHeight }
        height += blockSpacing + hintsHeight
        return min(max(height.rounded(.up), minimumOverviewHeight), max(minimumOverviewHeight, maximumHeight))
    }

    /// アプリグループ枠・区切りを含む 1 つのデスクトップの中身の高さ
    private static func groupedBodyHeight(
        for appearance: WindowSwitcherSettings.Appearance, size: DisplaySize, blocks: [AppGroupBlock],
        columns: Int, availableWidth: CGFloat
    ) -> CGFloat {
        // アイコン・サムネイルで横幅が与えられたときは、グループ枠・単独で固定・固定なしを中身に合わせた幅で横に並べて折り返す
        if appearance != .list, availableWidth > 0 {
            let placement = flowPlacement(blocks: blocks, columns: columns, availableWidth: availableWidth)
            var total: CGFloat = 0
            var rowWidth: CGFloat = 0
            var rowHeight: CGFloat = 0
            var hasFlowRow = false
            var hasOutput = false
            func flushFlowRow() {
                guard hasFlowRow else { return }
                if hasOutput { total += appGroupSpacing }
                total += rowHeight
                hasOutput = true
                rowWidth = 0
                rowHeight = 0
                hasFlowRow = false
            }
            for (index, block) in blocks.enumerated() {
                let metrics = placement.blockMetrics[index]
                if block.hasDivider {
                    if placement.inlineUnregistered {
                        let inner = bodyHeight(for: appearance, size: size, count: block.count, columns: metrics.columns)
                        let headerOffset = placement.alignsToGroupHeader ? (appGroupInset + appGroupTitleHeight + appGroupTitleSpacing) : 0
                        let h = headerOffset + inner + (placement.alignsToGroupHeader ? appGroupInset : 0)
                        rowWidth += appGroupSpacing + unregisteredSeparatorWidth + appGroupSpacing + metrics.width
                        rowHeight = max(rowHeight, h)
                    } else {
                        flushFlowRow()
                        if hasOutput { total += appGroupSpacing }
                        total += unregisteredDividerHeight + appGroupTitleSpacing
                        total += bodyHeight(for: appearance, size: size, count: block.count, columns: columns)
                        hasOutput = true
                    }
                } else {
                    let inner = bodyHeight(for: appearance, size: size, count: block.count, columns: metrics.columns)
                    // 枠のないブロックも、同じ行にグループ枠があれば、アイコンの高さを揃える分だけ高くなる
                    let cardHeight = block.isFramedGroup || placement.alignedBlocks[index]
                        ? 2 * appGroupInset + appGroupTitleHeight + appGroupTitleSpacing + inner
                        : inner
                    if hasFlowRow && rowWidth + appGroupSpacing + metrics.width > availableWidth + 0.5 {
                        flushFlowRow()
                    }
                    rowWidth = hasFlowRow ? rowWidth + appGroupSpacing + metrics.width : metrics.width
                    rowHeight = max(rowHeight, cardHeight)
                    hasFlowRow = true
                }
            }
            flushFlowRow()
            return total
        }

        var total: CGFloat = 0
        for (index, block) in blocks.enumerated() {
            if index > 0 { total += appGroupSpacing }
            if block.hasDivider { total += unregisteredDividerHeight + appGroupTitleSpacing }
            let inner = bodyHeight(for: appearance, size: size, count: block.count, columns: columns)
            if block.isFramedGroup {
                total += 2 * appGroupInset + appGroupTitleHeight + appGroupTitleSpacing + inner
            } else {
                total += inner
            }
        }
        return total
    }

    /// 1 つのデスクトップの中身の高さ（見出しを除く）
    private static func bodyHeight(
        for appearance: WindowSwitcherSettings.Appearance, size: DisplaySize, count: Int, columns: Int
    ) -> CGFloat {
        guard count > 0 else { return emptySectionHeight }
        if appearance == .list {
            return CGFloat(count) * listRowHeight(for: size) + CGFloat(count - 1) * listRowSpacing
        }
        let rows = (count + max(1, columns) - 1) / max(1, columns)
        return CGFloat(rows) * tileHeight(for: appearance, size: size) + CGFloat(rows - 1) * tileSpacing
    }

    /// デスクトップの欄の最下部のグループの高さ（ウインドウとの間・小見出しを含む。グループがなければ 0）
    public static func windowSetsHeight(size: DisplaySize, count: Int, columns: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        let rows = (count + max(1, columns) - 1) / max(1, columns)
        return windowSetBlockSpacing + windowSetTitleHeight + windowSetTitleSpacing
            + CGFloat(rows) * windowSetTileHeight(for: size) + CGFloat(rows - 1) * tileSpacing
    }

    public static func columns(
        for appearance: WindowSwitcherSettings.Appearance, size: DisplaySize = .medium, panelWidth: CGFloat,
        showsDisplayGroups: Bool = false
    ) -> Int {
        guard appearance != .list else { return 1 }
        let minimum = minimumTileWidth(for: appearance, size: size)
        let usable = max(0, panelWidth - 2 * (inset + (showsDisplayGroups ? displayGroupInset : 0)))
        return max(1, Int((usable + tileSpacing) / (minimum + tileSpacing)))
    }
}

/// 切り替え画面で、文字を打って絞り込む（ウインドウ名かアプリ名に、打った言葉がすべて含まれるもの。決まりは検索と同じ）
public struct WindowSwitcherFilter: Sendable {
    private let terms: [String]

    public init(query: String) {
        terms = SearchMatcher.terms(query)
    }

    public func matches(title: String, appName: String) -> Bool {
        guard !terms.isEmpty else { return true }
        return SearchMatcher.score(SearchItem(id: 0, title: title, subtitle: appName), terms: terms) != nil
    }
}

/// 切り替え画面で選んでいる行。格子で上下に移るときは、できるだけ同じ列に置く。
public enum WindowSwitcherNavigation {
    public struct Position: Equatable {
        public let section: Int
        public let item: Int

        public init(section: Int, item: Int) {
            self.section = section
            self.item = item
        }
    }

    public enum Direction {
        case left, right, up, down
    }

    /// Tab（forward）・⇧Tab で、並びの順に 1 つ進める・戻す。最後の次は最初、最初の前は最後（空のデスクトップは飛ばす）
    public static func stepping(from current: Position?, forward: Bool, counts: [Int]) -> Position? {
        let all = counts.indices.flatMap { section in (0..<max(0, counts[section])).map { Position(section: section, item: $0) } }
        guard !all.isEmpty else { return nil }
        guard let current, let index = all.firstIndex(of: current) else { return forward ? all.first : all.last }
        return all[(index + (forward ? 1 : all.count - 1)) % all.count]
    }

    public static func moving(
        from current: Position, _ direction: Direction, counts: [Int], columns: Int
    ) -> Position {
        moving(from: current, direction, counts: counts, columns: Array(repeating: columns, count: counts.count))
    }

    /// 欄ごとに列の数が違うとき（ウインドウの格子と、その下のグループの格子など）。ほかの欄へ移るときは、移った先の列の数で同じ列に置く
    public static func moving(
        from current: Position, _ direction: Direction, counts: [Int], columns: [Int]
    ) -> Position {
        let section = current.section
        let item = current.item
        guard counts.indices.contains(section), (0..<max(0, counts[section])).contains(item) else { return current }
        let widthOf = { (index: Int) in max(1, columns.indices.contains(index) ? columns[index] : 1) }
        let width = widthOf(section)
        let forward = direction == .right || direction == .down
        let vertical = direction == .up || direction == .down
        let next = item + (forward ? 1 : -1) * (vertical ? width : 1)
        let count = counts[section]
        if (0..<count).contains(next) { return Position(section: section, item: next) }
        // 次の行が途中までしかないときは、その行の右端で止まる。
        if direction == .down, item / width < (count - 1) / width {
            return Position(section: section, item: count - 1)
        }
        let filled = counts.indices.filter { counts[$0] > 0 }
        let other = forward ? filled.first { $0 > section } : filled.last { $0 < section }
        guard let other else { return current }
        let last = counts[other] - 1
        let otherWidth = widthOf(other)
        let offset = vertical ? min(item % width, otherWidth - 1) : 0
        let firstInRow = forward ? 0 : vertical ? (last / otherWidth) * otherWidth : last
        return Position(section: other, item: min(firstInRow + offset, last))
    }
}

/// ウインドウスイッチャーを開いているときに使えるキーの説明。画面の下の案内と、⌘/ で出すすべてのキーの一覧を、この 1 つから作る（片方だけ直してずれないように）。
/// キー・説明の言葉は、アプリの側で訳して出す
public enum WindowSwitcherKeyGuide {
    public enum Entry: CaseIterable, Sendable {
        /// ↑↓←→・Tab で選ぶ
        case select
        /// ↩ で開く
        case open
        /// space で選んで並べる
        case pick
        /// ドラッグでステージ・グループへ
        case drag
        /// 文字で絞り込む
        case filter
        /// 1〜9 でデスクトップへ
        case desktop
        /// esc で閉じる
        case close
        /// ⌘W でウインドウを閉じる
        case closeWindow
        /// ⌘Q でアプリを終了する
        case quitApp
        /// ⌘M でウインドウをしまう
        case minimize
        /// ⌘G でグループ分けを切り替える
        case grouping
        /// ⌘1〜3 で見た目を変える
        case appearance
        /// ⌘/ ですべてのキーの一覧を出す・閉じる
        case keyList

        /// 画面の下の案内では、右寄せの組（⌘ との組み合わせ）
        public var isCommand: Bool {
            switch self {
            case .closeWindow, .quitApp, .minimize, .grouping, .appearance, .keyList: true
            default: false
            }
        }

        /// 画面の下の案内にも出すか（幅が足りないので、一覧だけに出すものがある。⌘/ は案内の右端に押せる形で別に出す）
        public var showsInHints: Bool {
            switch self {
            case .drag, .desktop, .keyList: false
            default: true
            }
        }
    }

    /// 画面の下の案内に出すもの（左の組・右の組。⌘/ の一覧には Entry.allCases をすべて並べる）
    public static var hints: (leading: [Entry], trailing: [Entry]) {
        let shown = Entry.allCases.filter(\.showsInHints)
        return (shown.filter { !$0.isCommand }, shown.filter(\.isCommand))
    }
}
