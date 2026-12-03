import AppKit
import Observation
import PinstageCore
import SwiftUI

/// アプリの一覧の画面の中身（選んでいる一覧・呼び出す先・押したときにすること）
@Observable
final class AppSetPanelModel {
    /// 選んでいる一覧（nil か、なくなっていたら先頭）。番号で覚えると、消したときに違う一覧を指してしまう
    var selectedID: UUID?

    @ObservationIgnored let stage: StageController
    /// 呼び出す先のデスクトップ（nil なら、いま見ているデスクトップ）
    @ObservationIgnored let desktop: UInt64?
    /// 呼び出す先のデスクトップの名前（「デスクトップ 2」。いま見ているデスクトップなら nil）
    @ObservationIgnored let desktopTitle: String?
    /// 呼び出す先のディスプレイ
    @ObservationIgnored let screen: NSScreen
    @ObservationIgnored var onClose: () -> Void = {}
    /// 一覧の数が変わったとき（パネルの大きさを合わせる）
    @ObservationIgnored var onSetsChanged: () -> Void = {}
    /// ダイアログ（名前の入力）を出す間、パネルを下げておく
    @ObservationIgnored var whilePrompting: (() -> Void) -> Void = { $0() }

    /// 1 行に並べるカードの数
    static let columns = 3

    init(stage: StageController, desktop: UInt64?, desktopTitle: String?, screen: NSScreen) {
        self.stage = stage
        self.desktop = desktop
        self.desktopTitle = desktopTitle
        self.screen = screen
    }

    var sets: [AppSet] { stage.library.appSets }

    /// 選んでいる一覧の番号（選んでいたものがなくなっていたら先頭。一覧がなければ nil）
    var selectedIndex: Int? {
        let sets = self.sets
        guard !sets.isEmpty else { return nil }
        return selectedID.flatMap { id in sets.firstIndex { $0.id == id } } ?? 0
    }

    /// 呼び出す先のデスクトップのウインドウバーに並ぶアプリ（登録すると一覧になるもの）
    var currentApps: [AppSet.App] {
        stage.appSetApps(onDesktop: desktop, screen: screen)
    }

    /// 選ぶカードを動かす（端で止める）
    func move(_ delta: Int) {
        let sets = self.sets
        guard let index = selectedIndex else { return }
        selectedID = sets[min(max(index + delta, 0), sets.count - 1)].id
    }

    /// 一覧を呼び出す（パネルを閉じてから）
    func recall(_ set: AppSet) {
        onClose()
        stage.recallAppSet(set, onDesktop: desktop, screen: screen)
    }

    /// 名前を聞いてから、ウインドウバーに並ぶアプリを一覧として登録する（アプリがなければ、警告音だけ）
    func register() {
        guard !currentApps.isEmpty else {
            NSSound.beep()
            return
        }
        var name: String?
        whilePrompting {
            name = TextPrompt.ask(title: "アプリ一覧の名前", defaultValue: stage.library.nextAppSetName(prefix: .appSet))
        }
        guard let name, let saved = stage.saveAppSet(onDesktop: desktop, screen: screen, name: name) else { return }
        selectedID = saved.id
        onSetsChanged()
    }

    /// 一覧のアプリを、ウインドウバーに並ぶアプリで上書きする（アプリがなければ、警告音だけ）
    func overwrite(_ set: AppSet) {
        guard !currentApps.isEmpty else {
            NSSound.beep()
            return
        }
        stage.overwriteAppSet(set.id, onDesktop: desktop, screen: screen)
    }

    func rename(_ set: AppSet) {
        var name: String?
        whilePrompting {
            name = TextPrompt.ask(title: "アプリ一覧の名前", defaultValue: set.name)
        }
        if let name { stage.renameAppSet(set.id, to: name) }
    }

    /// 消して、隣の一覧を選ぶ
    func delete(_ set: AppSet) {
        let sets = self.sets
        if let index = sets.firstIndex(where: { $0.id == set.id }) {
            let rest = sets.filter { $0.id != set.id }
            selectedID = rest.isEmpty ? nil : rest[min(index, rest.count - 1)].id
        }
        stage.deleteAppSet(set.id)
        onSetsChanged()
    }

    /// 押したキー（受け取ったら true）。←→↑↓ で選び、↩ で呼び出し、⌘⌫ で消し、esc で閉じる
    func handleKey(_ event: NSEvent) -> Bool {
        let selected = selectedIndex.map { sets[$0] }
        switch event.keyCode {
        case 123: move(-1) // ←
        case 124: move(1) // →
        case 125: move(Self.columns) // ↓
        case 126: move(-Self.columns) // ↑
        case 36, 76: // ↩・テンキーの enter
            if let selected { recall(selected) }
        case 51 where event.modifierFlags.contains(.command): // ⌘⌫
            if let selected { delete(selected) }
        case 53: // esc
            onClose()
        default:
            return false
        }
        return true
    }
}

/// アプリの一覧の画面を出す・閉じる（ウインドウバーのデスクトップのボタンの右クリック・メニューバーから）
///
/// ウインドウスイッチャーと同じく、前面のアプリを変えないパネルを、呼び出す先のディスプレイの真ん中に出す。
/// 登録した一覧をカード（名前・アプリのアイコンと名前）で並べ、選ぶとそのデスクトップに呼び出す
final class AppSetPanelController: NSObject, NSWindowDelegate {
    private let stage: StageController
    private var panel: KeyboardPanel?
    private var model: AppSetPanelModel?
    /// ダイアログを出している間（キーウインドウでなくなっても閉じない）
    private var isPrompting = false

    init(stage: StageController) {
        self.stage = stage
    }

    /// そのデスクトップに呼び出す画面を出す
    /// - Parameters:
    ///   - desktop: 呼び出す先のデスクトップ（nil なら、いま見ているデスクトップ）
    ///   - desktopTitle: 呼び出す先のデスクトップの名前（いま見ているデスクトップなら nil）
    ///   - screen: 呼び出す先のディスプレイ
    func show(desktop: UInt64?, desktopTitle: String?, screen: NSScreen) {
        close()
        stage.refresh()
        let model = AppSetPanelModel(stage: stage, desktop: desktop, desktopTitle: desktopTitle, screen: screen)
        model.onClose = { [weak self] in self?.close() }
        model.onSetsChanged = { [weak self] in self?.fitSize() }
        model.whilePrompting = { [weak self] body in self?.prompting(body) }

        let panel = KeyboardPanel()
        panel.keyHandler = { event in model.handleKey(event) }
        panel.contentView = NSHostingView(rootView: AppSetPanelView(model: model))
        panel.delegate = self
        self.panel = panel
        self.model = model
        fitSize()
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        guard let panel else { return }
        self.panel = nil
        model = nil
        panel.delegate = nil
        panel.orderOut(nil)
        // ↩・クリックの処理の途中で呼ばれるので、中身を手放すのは、その処理を終えてから
        DispatchQueue.main.async {
            panel.contentView = nil
        }
    }

    /// 一覧の数に合わせた大きさにし、ディスプレイの真ん中に置く
    private func fitSize() {
        guard let panel, let model else { return }
        let size = AppSetPanelView.size(setCount: model.sets.count)
        let visible = model.screen.visibleFrame
        let origin = CGPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        panel.setFrame(CGRect(origin: origin, size: size), display: true)
    }

    /// ダイアログを出す間はパネルを下げ（ダイアログが隠れないように）、閉じたら戻す
    private func prompting(_ body: () -> Void) {
        isPrompting = true
        panel?.orderOut(nil)
        body()
        isPrompting = false
        panel?.makeKeyAndOrderFront(nil)
    }

    /// ほかをクリックしたら閉じる
    func windowDidResignKey(_ notification: Notification) {
        guard !isPrompting else { return }
        close()
    }
}
