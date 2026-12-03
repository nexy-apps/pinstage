import AppKit
import ApplicationServices
import PinstageCore

/// ほかのデスクトップにあるアプリのウインドウを、いま見ているデスクトップへ連れてくる（Dock の「割り当て先」を使う）
///
/// ほかのアプリのウインドウをデスクトップへ移す API はない（非公開の関数も、ほかのアプリのウインドウには効かない）。
/// そこで、行き先のデスクトップで、Dock の項目の右クリック →「オプション」→「割り当て先: このデスクトップ」を押し、
/// ウインドウが移ってきたら「なし」に戻す（戻してもウインドウはそのまま残る）。そのアプリのウインドウは全部移る。
/// 2026-12-03 に実機（macOS 27）で確かめた形をそのまま使う。項目の見分け方は PinstageCore の DockAssignmentMenu。
///
/// - Dock の項目は、アプリの場所（AXURL）で探す（名前は言語で変わるため）
/// - もう割り当て先を決めてあるアプリは、元に戻せないので触らない
/// - 押している間、Dock のメニューが一瞬見える
enum DockAssignment {
    enum Result: Equatable {
        /// 連れてきて、割り当て先を「なし」に戻した
        case moved
        /// Dock に項目がない（Dock に出ないアプリ）・メニューの形が違う・移ってこなかった
        case failed
        /// もう割り当て先を決めてあるので、触らなかった
        case alreadyAssigned
        /// 連れてきたが、割り当て先を「なし」に戻せなかった（このデスクトップに割り当てたまま）
        case stillAssigned
    }

    /// メニューが開くのを待つ上限
    private static let menuLimit: Duration = .seconds(1)
    /// ウインドウが移ってくるのを待つ上限
    private static let arrivalLimit: Duration = .seconds(2)
    /// メニューの項目を押してから、次にメニューを開くまでの間（閉じる途中のメニューに触らないように）
    private static let settleTime: Duration = .milliseconds(600)
    /// 「なし」に戻すのを試す回数
    private static let retryCount = 3

    /// そのアプリのウインドウを、いま見ているデスクトップ（desktop）へ連れてくる
    @MainActor
    static func bring(_ app: NSRunningApplication, to desktop: UInt64) async -> Result {
        guard let bundleURL = app.bundleURL, let item = dockItem(for: bundleURL) else { return .failed }
        let opened = await openAssignment(item)
        guard let section = opened, !section.isAssigned else {
            closeMenu(of: item)
            return opened?.isAssigned == true ? .alreadyAssigned : .failed
        }
        guard press(section.items[section.found.thisDesktop]) else {
            closeMenu(of: item)
            return .failed
        }
        let arrived = await Waiting.until(limit: arrivalLimit, interval: .milliseconds(100)) {
            hasWindow(of: app, on: desktop)
        }
        // 移ってこなくても、割り当ては「なし」に戻す
        let unassigned = await unassign(item)
        if !unassigned { return .stillAssigned }
        return arrived ? .moved : .failed
    }

    /// 割り当て先を「なし」に戻し、戻ったことを確かめる（✓ が「なし」に付いている）。戻せたら true
    ///
    /// 押した直後のメニューは閉じる途中で、すぐ開き直すと、閉じかけのメニューに触って失敗する（実機で確かめた）。
    /// 少し待ってから開き直し、うまくいかなければ何回か試す
    @MainActor
    private static func unassign(_ item: AXUIElement) async -> Bool {
        for _ in 0..<retryCount {
            try? await Task.sleep(for: settleTime)
            guard let opened = await openAssignment(item) else {
                closeMenu(of: item)
                continue
            }
            guard opened.isAssigned else {
                closeMenu(of: item)
                return true
            }
            if !press(opened.items[opened.found.none]) { closeMenu(of: item) }
        }
        // 最後に押した「なし」が効いたかを確かめる
        try? await Task.sleep(for: settleTime)
        let checked = await openAssignment(item)
        closeMenu(of: item)
        return checked?.isAssigned == false
    }

    // MARK: - Dock の項目とメニュー

    private struct OpenedSection {
        let items: [AXUIElement]
        let found: DockAssignmentMenu.Section
        var isAssigned: Bool { found.isAssigned }
    }

    /// そのアプリの Dock の項目（アプリの場所で探す）
    private static func dockItem(for bundleURL: URL) -> AXUIElement? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
        let wanted = bundleURL.standardizedFileURL.path(percentEncoded: false).trimmingSuffix("/")
        let lists = children(of: AXUIElementCreateApplication(dock.processIdentifier)).filter { role(of: $0) == kAXListRole }
        return lists.flatMap(children(of:)).first { element in
            string(element, kAXSubroleAttribute) == "AXApplicationDockItem"
                && (value(element, kAXURLAttribute) as? URL)?.standardizedFileURL.path(percentEncoded: false).trimmingSuffix("/") == wanted
        }
    }

    /// 項目のメニューを開き、「オプション」の中の「割り当て先」を見つける（見つからなければ nil。メニューは開いたまま）
    @MainActor
    private static func openAssignment(_ item: AXUIElement) async -> OpenedSection? {
        guard AXUIElementPerformAction(item, kAXShowMenuAction as CFString) == .success else { return nil }
        var menu: AXUIElement?
        _ = await Waiting.until(limit: menuLimit, interval: .milliseconds(50)) {
            menu = children(of: item).first { role(of: $0) == kAXMenuRole }
            return menu != nil
        }
        // 「オプション」は、メニューの中で、子のメニューを持つ項目
        guard let menu,
              let options = children(of: menu).lazy.compactMap({ entry in children(of: entry).first { role(of: $0) == kAXMenuRole } }).first
        else { return nil }
        let items = children(of: options).filter { role(of: $0) == kAXMenuItemRole }
        let described = items.map { element in
            DockAssignmentMenu.Item(
                title: string(element, kAXTitleAttribute),
                isEnabled: (value(element, kAXEnabledAttribute) as? Bool) ?? false,
                isChecked: !string(element, kAXMenuItemMarkCharAttribute).isEmpty
            )
        }
        return DockAssignmentMenu.section(in: described).map { OpenedSection(items: items, found: $0) }
    }

    /// 開いたままのメニューを閉じる
    private static func closeMenu(of item: AXUIElement) {
        for menu in children(of: item) where role(of: menu) == kAXMenuRole {
            AXUIElementPerformAction(menu, kAXCancelAction as CFString)
        }
    }

    private static func press(_ element: AXUIElement) -> Bool {
        AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
    }

    // MARK: - ウインドウ

    /// そのアプリのふつうのウインドウが、そのデスクトップにあるか
    private static func hasWindow(of app: NSRunningApplication, on desktop: UInt64) -> Bool {
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.contains { info in
            guard (info[kCGWindowOwnerPID as String] as? pid_t) == app.processIdentifier,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  let number = info[kCGWindowNumber as String] as? Int
            else { return false }
            return SkyLight.spaces(ofWindow: CGWindowID(number)).contains(desktop)
        }
    }

    // MARK: - アクセシビリティ

    private static func value(_ element: AXUIElement, _ attribute: String) -> AnyObject? {
        var result: AnyObject?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success ? result : nil
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String {
        (value(element, attribute) as? String) ?? ""
    }

    private static func role(of element: AXUIElement) -> String {
        string(element, kAXRoleAttribute)
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        (value(element, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    }
}

private extension String {
    func trimmingSuffix(_ suffix: String) -> String {
        hasSuffix(suffix) && count > 1 ? String(dropLast(suffix.count)) : self
    }
}
