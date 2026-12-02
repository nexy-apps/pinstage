import AppKit
import ApplicationServices

/// Dock に並ぶアプリの項目（アクセシビリティで読む。DockBadges・DockAssignment が使う）
enum DockItems {
    struct Item {
        /// Dock の項目（右クリックのメニュー・バッジの文字を読むのに使う）
        let element: AXUIElement
        /// 項目のアプリの場所
        let bundleURL: URL
    }

    /// Dock に並ぶアプリの項目（Dock が動いていない・応えないときは空。書類・フォルダ・ゴミ箱などは入らない）
    static func applications() -> [Item] {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return [] }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        // Dock が応えないときに、待ち続けない
        AXUIElementSetMessagingTimeout(app, 0.2)
        let lists = children(of: app).filter { AXWindow.attribute($0, kAXRoleAttribute) as String? == kAXListRole }
        return lists.flatMap(children(of:)).compactMap { element in
            guard AXWindow.attribute(element, kAXSubroleAttribute) as String? == "AXApplicationDockItem",
                  let url = bundleURL(of: element)
            else { return nil }
            return Item(element: element, bundleURL: url)
        }
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        AXWindow.attribute(element, kAXChildrenAttribute) ?? []
    }

    /// Dock のアイコンのアプリの場所
    private static func bundleURL(of item: AXUIElement) -> URL? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(item, kAXURLAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == CFURLGetTypeID()
        else { return nil }
        return (value as! CFURL) as URL
    }
}
