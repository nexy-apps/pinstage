import AppKit
import os

/// Pinstage を開き直す（設定の「一般」で言語を変えたとき。macOS は起動したときに言語を決めるため）
///
/// 新しい Pinstage を開いてから、いまの Pinstage を終了する（終了するときにウインドウの並び順を保存する）。
/// 新しい Pinstage は、前の Pinstage が終わるのを待ってから動き始める（保存し終える前の並び順を読まないように。
/// ショートカット・ウインドウバー・メニューバーのアイコンも、2 つが同時に動かないように）。
enum AppRelaunch {
    private static let logger = Logger(pinstage: "app")

    /// 新しい Pinstage に、待つ相手（いまの Pinstage のプロセス番号）を伝える起動の引数
    private static let waitArgument = "--wait-for-pid"

    /// 前の Pinstage を待つ長さの上限（終了が止まっても、いつまでも動き出さないことがないように）
    private static let waitLimit: Duration = .seconds(10)

    /// 新しい Pinstage を開いて、いまの Pinstage を終了する
    @MainActor
    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.arguments = [waitArgument, String(ProcessInfo.processInfo.processIdentifier)]
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            DispatchQueue.main.async {
                if let error {
                    // 開けなかったときは終了しない（ウインドウバーが消えたように見えないように）
                    logger.error("開き直せませんでした: \(error.localizedDescription, privacy: .public)")
                    NSSound.beep()
                    return
                }
                NSApp.terminate(nil)
            }
        }
    }

    /// 開き直したときは、前の Pinstage が終わるまで待つ（ふつうに開いたときは、すぐ戻る）
    @MainActor
    static func waitForPreviousInstance() async {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: waitArgument),
              index + 1 < arguments.count,
              let pid = pid_t(arguments[index + 1])
        else { return }

        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: waitLimit)
        while let previous = NSRunningApplication(processIdentifier: pid), !previous.isTerminated {
            guard clock.now < deadline else {
                logger.error("前の Pinstage が終わらないまま、開き直しました")
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
