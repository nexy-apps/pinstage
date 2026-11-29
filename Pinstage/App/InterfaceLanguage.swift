import Foundation
import PinstageCore

/// 画面の言語を、起動したときに決める（Pin シリーズの決まり 16 の節）
///
/// 設定の「言語」が自動なら、Mac のいちばん上の言語が日本語なら日本語、ほかは英語にする。
/// macOS に任せると、「ドイツ語、日本語」のように対応していない言語の次に日本語を置いた人も日本語になるため、
/// 起動したときだけ効く設定（引数のドメイン。保存はしない）に、決めた言語を入れる。画面の言葉を読む前に呼ぶ。
enum InterfaceLanguage {
    /// 画面の言語の設定（アプリの設定の AppleLanguages）
    static var setting: AppLanguageSetting {
        AppLanguageSetting(defaults: .standard, domain: Bundle.main.bundleIdentifier ?? "")
    }

    /// Mac 全体の言語の設定（優先する順。アプリの設定・起動の引数は含めない）
    static var systemLanguages: [String] {
        CFPreferencesCopyValue(
            AppLanguageSetting.key as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost
        ) as? [String] ?? Locale.preferredLanguages
    }

    /// いま画面に出ている言語（「ja」か「en」）
    static var current: String? {
        Bundle.main.preferredLocalizations.first
    }

    /// その言語を選んで開き直したときに、画面に出る言語（「ja」か「en」）
    static func next(for language: AppLanguage) -> String {
        language.interfaceLanguage(systemLanguages: systemLanguages)
    }

    /// その言語で、アプリの翻訳表から言葉を引く（開き直す案内を、いまの言語ではなく選んだ言語で出すため。
    /// 選んだ人はその言語を読めるので。引き方はフォームの部品と同じ）
    /// - Parameter language: 「ja」か「en」（next(for:) で求めたもの）
    static func localized(_ key: String.LocalizationValue, in language: String) -> String {
        String(localized: LocalizedStringResource(key, locale: Locale(identifier: language), bundle: .atURL(Bundle.main.bundleURL)))
    }

    /// 起動したときに、画面の言語を決める（main の最初に呼ぶ）
    static func apply() {
        // 起動の引数で言語を指定したとき（-AppleLanguages "(en)" で英語の画面を確かめるときなど）は、そちらを使う
        guard !ProcessInfo.processInfo.arguments.contains("-AppleLanguages") else { return }
        let defaults = UserDefaults.standard
        var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments[AppLanguageSetting.key] = [next(for: setting.value)]
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }
}
