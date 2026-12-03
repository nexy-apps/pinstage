import AppKit
import Observation
import PinstageCore
import SwiftUI

/// アプリの一覧の画面の中身（選んでいる一覧・呼び出す先・押したときにすること）
@Observable
final class AppSetPanelModel {
    /// 選んでいる一覧（nil か、なくなっていたら先頭）。番号で覚えると、消したときに違う一覧を指してしまう
    var selectedID: UUID?

    /// 呼び出す先のデスクトップを相手にした、登録・呼び出し・編集（右クリックのメニューと同じもの）
    @ObservationIgnored let editor: AppSetEditor
    @ObservationIgnored var onClose: () -> Void = {}
    /// 一覧の数が変わったとき（パネルの大きさを合わせる）
    @ObservationIgnored var onSetsChanged: () -> Void = {}
    /// ダイアログ（名前の入力）を出す間、パネルを下げておく
    @ObservationIgnored var whilePrompting: (() -> Void) -> Void = { $0() }

    /// 1 行に並べるカードの数
    static let columns = 3

    init(editor: AppSetEditor) {
        self.editor = editor
    }

    var sets: [AppSet] { editor.stage.library.appSets }

    /// 選んでいる一覧の番号（選んでいたものがなくなっていたら先頭。一覧がなければ nil）
    var selectedIndex: Int? {
        let sets = self.sets
        guard !sets.isEmpty else { return nil }
        return selectedID.flatMap { id in sets.firstIndex { $0.id == id } } ?? 0
    }

    /// 選んでいる一覧
    var selectedSet: AppSet? {
        selectedIndex.map { sets[$0] }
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
        editor.recall(set)
    }

    /// 名前を聞いてから登録し、登録した一覧を選ぶ
    func register() {
        guard let saved = editor.register(whilePrompting: whilePrompting) else { return }
        selectedID = saved.id
        onSetsChanged()
    }

    func overwrite(_ set: AppSet) {
        editor.overwrite(set)
    }

    func rename(_ set: AppSet) {
        editor.rename(set, whilePrompting: whilePrompting)
    }

    /// 消して、隣の一覧を選ぶ
    func delete(_ set: AppSet) {
        let sets = self.sets
        if let index = sets.firstIndex(where: { $0.id == set.id }) {
            let rest = sets.filter { $0.id != set.id }
            selectedID = rest.isEmpty ? nil : rest[min(index, rest.count - 1)].id
        }
        editor.delete(set)
        onSetsChanged()
    }

    /// 押したキー（受け取ったら true）。←→↑↓ で選び、↩ で呼び出し、⌘⌫ で消し、esc で閉じる
    func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 123: move(-1) // ←
        case 124: move(1) // →
        case 125: move(Self.columns) // ↓
        case 126: move(-Self.columns) // ↑
        case 36, 76: // ↩・テンキーの enter
            if let set = selectedSet { recall(set) }
        case 51 where event.modifierFlags.contains(.command): // ⌘⌫
            if let set = selectedSet { delete(set) }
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
        let model = AppSetPanelModel(editor: AppSetEditor(stage: stage, desktop: desktop, desktopTitle: desktopTitle, screen: screen))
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
        let visible = model.editor.screen.visibleFrame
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
