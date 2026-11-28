import Foundation
import os
import PinstageCore

extension Logger {
    /// Pinstage の記録（Console や make update-test-log では、subsystem「app.nexy.Pinstage」で探す）
    ///
    /// subsystem は、試験用アプリ（ID が違う）でも同じにしておく（記録を同じ条件で探せるように）。
    init(pinstage category: String) {
        self.init(subsystem: "app.nexy.Pinstage", category: category)
    }
}

extension Bundle {
    /// 版（CFBundleShortVersionString。例: 0.3.0）
    var shortVersion: String? {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    /// ビルド番号（CFBundleVersion。Sparkle は、これで新旧を比べる）
    var buildNumber: String? {
        object(forInfoDictionaryKey: "CFBundleVersion") as? String
    }

    /// このアプリの URL スキーム（Info.plist の CFBundleURLTypes。配る版は pinstage、開発のビルドは pinstage-dev。
    /// 設定の「自動化」に出す URL は、動いているアプリのものにする）
    var urlScheme: String {
        let types = object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
        let schemes = types?.first?["CFBundleURLSchemes"] as? [String]
        return schemes?.first ?? PinstageURL.scheme
    }

    /// 不具合の報告・改善の依頼の中継の URL（Info.plist の NexyFeedbackEndpoint）。空のビルドでは nil
    var feedbackEndpoint: URL? {
        guard let text = object(forInfoDictionaryKey: "NexyFeedbackEndpoint") as? String,
              !text.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        return URL(string: text)
    }

    /// 新しい版を自動で確かめるかの初期設定（Info.plist の SUEnableAutomaticChecks。Sparkle と同じく、なければオフ）
    var checksForUpdatesAutomaticallyByDefault: Bool {
        object(forInfoDictionaryKey: "SUEnableAutomaticChecks") as? Bool ?? false
    }
}
