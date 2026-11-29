import AppKit

/// 名前を入力してもらう小さなダイアログ
enum TextPrompt {
    /// 入力された文字（キャンセルしたら nil）
    static func ask(title: LocalizedStringResource, defaultValue: String) -> String? {
        // メニューバーだけに常駐しているので、前面に出してから聞く（入力欄にキーが届くように）
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = String(localized: title)
        alert.addButton(withTitle: String(localized: "OK"))
        alert.addButton(withTitle: String(localized: "キャンセル"))
        let field = NSTextField(string: defaultValue)
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return field.stringValue
    }
}

/// してよいかを確かめるダイアログ
enum Confirmation {
    /// 「次回からこの確認を出さない」のようなチェック（suppression）を添えて確かめる
    /// - Returns: confirmed は「action」を押したか、suppressed はチェックを付けたか
    static func ask(title: String, message: String, action: LocalizedStringResource, suppression: LocalizedStringResource) -> (confirmed: Bool, suppressed: Bool) {
        // メニューバーだけに常駐しているので、前面に出してから聞く
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: String(localized: action))
        alert.addButton(withTitle: String(localized: "キャンセル"))
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = String(localized: suppression)
        let confirmed = alert.runModal() == .alertFirstButtonReturn
        return (confirmed, alert.suppressionButton?.state == .on)
    }
}
