import Foundation

/// 画面の言語（設定の「一般」→「言語」。Pin シリーズの決まり 16 の節）
///
/// 選んだ言語は、アプリの設定の `AppleLanguages` に書く。macOS のシステム設定の「言語と地域」で
/// アプリごとに選んだ言語と同じ置き場所なので、どちらで変えても食い違わない。
/// 画面の言語は起動したときに決める（`interfaceLanguage`）ので、変えた言語はアプリを開き直してから効く。
public enum AppLanguage: String, CaseIterable, Sendable {
    /// 自動（Mac のいちばん上の言語が日本語なら日本語、ほかは英語。アプリの設定に `AppleLanguages` を書かない）
    case automatic
    case japanese
    case english

    /// アプリの設定に書く `AppleLanguages`（自動は書かない）
    public var appleLanguages: [String]? {
        switch self {
        case .automatic: nil
        case .japanese: ["ja"]
        case .english: ["en"]
        }
    }

    /// アプリの設定の `AppleLanguages` から読む。どれにも当たらなければ（書いていない・ほかの言語）、自動
    public init(appleLanguages: [String]?) {
        switch appleLanguages?.first.flatMap(Self.languageCode) {
        case "ja": self = .japanese
        case "en": self = .english
        default: self = .automatic
        }
    }

    /// 画面に出す言語（「ja」か「en」）。
    /// 日本語・英語を選んでいればその言語。自動なら、Mac のいちばん上の言語が日本語なら日本語、ほかは英語
    /// （2 番目より下の言語は見ない。macOS の標準の選び方だと「ドイツ語、日本語」の人は日本語になるが、英語にする）
    /// - Parameter systemLanguages: Mac 全体の言語の設定（優先する順）
    public func interfaceLanguage(systemLanguages: [String]) -> String {
        let first = appleLanguages?.first ?? systemLanguages.first
        return first.flatMap(Self.languageCode) == "ja" ? "ja" : "en"
    }

    /// 「en-US」「zh-Hans-CN」のような言語の名前から、頭の言語の部分（「en」「zh」）を取り出す
    static func languageCode(_ identifier: String) -> String? {
        Locale.Language(identifier: identifier).languageCode?.identifier
    }
}

/// 画面の言語の設定の読み書き
public struct AppLanguageSetting {
    /// macOS が言語を決めるときに見る設定の名前
    public static let key = "AppleLanguages"

    private let defaults: UserDefaults
    private let domain: String

    /// - Parameters:
    ///   - defaults: 書き込む先（アプリでは .standard）
    ///   - domain: アプリの設定の名前（バンドル ID）。Mac 全体の言語の設定と分けて、アプリの設定だけを読むために使う
    public init(defaults: UserDefaults, domain: String) {
        self.defaults = defaults
        self.domain = domain
    }

    /// いま選んでいる言語（アプリの設定だけを見る。Mac 全体の言語の設定は見ない）
    public var value: AppLanguage {
        get {
            AppLanguage(appleLanguages: defaults.persistentDomain(forName: domain)?[Self.key] as? [String])
        }
        nonmutating set {
            if let languages = newValue.appleLanguages {
                defaults.set(languages, forKey: Self.key)
            } else {
                defaults.removeObject(forKey: Self.key)
            }
        }
    }
}
