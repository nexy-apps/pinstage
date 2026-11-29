import Foundation
import Testing
@testable import PinstageCore

@Suite("画面の言語")
struct AppLanguageTests {
    /// テストごとに別の設定の置き場所を作り、終わったら消す
    private func withSetting(_ body: (AppLanguageSetting, UserDefaults, String) -> Void) {
        let suite = "app.nexy.Pinstage.tests.language.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        body(AppLanguageSetting(defaults: defaults, domain: suite), defaults, suite)
    }

    @Test("初めは自動（アプリの設定に何も書いていない）")
    func defaultIsAutomatic() {
        withSetting { setting, _, _ in
            #expect(setting.value == .automatic)
        }
    }

    @Test("日本語・English を選ぶと AppleLanguages に書き、自動にすると消す")
    func store() {
        withSetting { setting, defaults, suite in
            setting.value = .english
            #expect(defaults.persistentDomain(forName: suite)?[AppLanguageSetting.key] as? [String] == ["en"])
            #expect(setting.value == .english)

            setting.value = .japanese
            #expect(setting.value == .japanese)

            setting.value = .automatic
            #expect(defaults.persistentDomain(forName: suite)?[AppLanguageSetting.key] == nil)
            #expect(setting.value == .automatic)
        }
    }

    @Test("システム設定でアプリごとに選んだ言語（「en-US」など）も読める。ほかの言語は自動の扱い")
    func readsSystemSettingsValues() {
        #expect(AppLanguage(appleLanguages: ["en-US"]) == .english)
        #expect(AppLanguage(appleLanguages: ["ja-JP", "en-US"]) == .japanese)
        #expect(AppLanguage(appleLanguages: ["en_GB"]) == .english)
        #expect(AppLanguage(appleLanguages: ["fr-FR"]) == .automatic)
        #expect(AppLanguage(appleLanguages: []) == .automatic)
        #expect(AppLanguage(appleLanguages: nil) == .automatic)
    }

    @Test("自動: Mac のいちばん上の言語が日本語なら日本語、ほかは英語（2 番目より下は見ない）")
    func automaticInterfaceLanguage() {
        #expect(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["ja-JP"]) == "ja")
        #expect(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["ja-JP", "en-US"]) == "ja")
        #expect(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["en-US"]) == "en")
        #expect(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["en-JP", "ja-JP"]) == "en")
        #expect(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["fr-FR"]) == "en")
        #expect(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["zh-Hans-CN"]) == "en")
        #expect(AppLanguage.automatic.interfaceLanguage(systemLanguages: ["de-DE", "ja-JP"]) == "en")
        #expect(AppLanguage.automatic.interfaceLanguage(systemLanguages: []) == "en")
    }

    @Test("日本語・English を選んでいれば、Mac の言語によらずその言語")
    func chosenInterfaceLanguage() {
        #expect(AppLanguage.japanese.interfaceLanguage(systemLanguages: ["en-US"]) == "ja")
        #expect(AppLanguage.english.interfaceLanguage(systemLanguages: ["ja-JP"]) == "en")
    }
}
