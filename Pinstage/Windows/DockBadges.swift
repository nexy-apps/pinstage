import AppKit
import ApplicationServices

/// Dock のアプリのアイコンに付いている、macOS 標準のバッジ（赤い点・メールの未読の数など）を読む。
///
/// Dock は、アイコンごとのバッジの文字を、アクセシビリティの情報（AXStatusLabel）として出している。
/// Pinstage はアクセシビリティの許可を持っているので、それを読む（メニューバーにバッジを出すアプリと同じやり方）。
/// アプリが自分のアイコンの絵に描き込んだ印（角に描いた丸など）は、絵の一部なので読めない
enum DockBadges {
    /// アプリ（bundle ID）ごとのバッジの文字（"•"・"3" など）。Dock に出ていないアプリ・バッジのないアプリは入らない
    static func read() -> [String: String] {
        var badges: [String: String] = [:]
        for item in DockItems.applications() {
            guard let label: String = AXWindow.attribute(item.element, "AXStatusLabel"), !label.isEmpty,
                  let bundleID = Bundle(url: item.bundleURL)?.bundleIdentifier
            else { continue }
            badges[bundleID] = label
        }
        return badges
    }
}
