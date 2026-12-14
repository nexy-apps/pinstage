import AppKit
import PinstageCore

/// 外から頼まれた操作（URL・「ショートカット」アプリ）を行う
///
/// どちらから頼まれても、同じ操作はここを通す。
final class AutomationCenter {
    /// 動いている Pinstage の、操作を行う役（「ショートカット」アプリの操作から使う）
    static weak var shared: AutomationCenter?

    private let stage: StageController
    private let strips: StripManager
    private let search: SearchController

    init(stage: StageController, strips: StripManager, search: SearchController) {
        self.stage = stage
        self.strips = strips
        self.search = search
    }

    /// 「ショートカット」アプリの、選ぶ欄に出す一覧（グループ・アプリの一覧）。
    /// Pinstage が動いていない・まだ読み込んでいなければ、保存したファイルから読む
    static func savedItems<Item>(_ items: KeyPath<StageLibrary, [Item]>) -> [Item] {
        let running = shared?.stage.library[keyPath: items] ?? []
        guard running.isEmpty else { return running }
        return (try? StageLibraryStore(fileURL: StageLibraryStore.defaultFileURL()).load()[keyPath: items]) ?? []
    }

    /// 操作を行う。グループが見つからない・ステージが空のときは、理由を投げる
    func perform(_ command: PinstageCommand) async throws {
        switch command {
        case .recallWindowSet(let key):
            guard let windowSet = stage.library.windowSet(matching: key) else { throw AutomationError.windowSetNotFound(key) }
            await stage.recall(windowSet, fallback: StageController.screenUnderPointer)
        case .nextWindowSet:
            stage.recallAdjacentWindowSet(forward: true)
        case .previousWindowSet:
            stage.recallAdjacentWindowSet(forward: false)
        case .strip(let visibility):
            switch visibility {
            case .show: strips.setShown(true)
            case .hide: strips.setShown(false)
            case .toggle: strips.toggle()
            }
        case .search:
            search.show()
        case .saveStageAsWindowSet(let name):
            guard let screen = StageController.screenUnderPointer,
                  stage.saveStageAsWindowSet(on: screen, name: name) != nil
            else { throw AutomationError.emptyStage }
        case .recallAppSet(let key):
            guard let set = stage.library.appSet(matching: key) else { throw AutomationError.appSetNotFound(key) }
            guard let screen = StageController.screenUnderPointer else { return }
            // ポインタのあるディスプレイの、いま見ているデスクトップに揃える（揃え終えるまで待つ）
            await stage.recallAppSet(set, onDesktop: nil, screen: screen)?.value
        }
    }

    /// URL で頼まれた操作を行う（読めない URL・できなかった操作は、何もしない）
    func open(_ url: URL) {
        guard let command = PinstageURL.parse(url, scheme: Bundle.main.urlScheme) else { return }
        Task { try? await perform(command) }
    }

    /// 動いている Pinstage の操作を行う役。「ショートカット」アプリから Pinstage を起動したばかりのときは、用意ができるまで少し待つ
    static func waitForShared() async throws -> AutomationCenter {
        for _ in 0..<40 {
            if let shared { return shared }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw AutomationError.notReady
    }
}

/// 自動化で頼まれた操作ができなかった理由（「ショートカット」アプリに出す）
enum AutomationError: LocalizedError {
    case windowSetNotFound(String)
    case appSetNotFound(String)
    case emptyStage
    case notReady

    var errorDescription: String? {
        switch self {
        case .windowSetNotFound(let key): String(localized: "ウインドウセット「\(key)」が見つかりません。")
        case .appSetNotFound(let key): String(localized: "アプリ一覧「\(key)」が見つかりません。")
        case .emptyStage: String(localized: "ステージにウインドウがありません。ウインドウバーでウインドウを選んでから保存してください。")
        case .notReady: String(localized: "Pinstage の用意ができていません。少し待ってから、もう一度お試しください。")
        }
    }
}
