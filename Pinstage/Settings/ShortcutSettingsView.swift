import AppKit
import Carbon.HIToolbox
import PinstageCore
import SwiftUI

/// 「ショートカット」のタブ
struct ShortcutSettingsView: View {
    let shortcuts: ShortcutCenter
    let recorder: ShortcutRecorderModel
    /// グループの名前を添えるため（何番目のグループが、いまどのグループか）
    let stage: StageController

    var body: some View {
        VStack(spacing: 0) {
            // 行が多いので、ほかのタブと同じ上限を超えた分は中でスクロールする（下の帯の分だけ上限を下げる）
            SettingsPane(reservedHeight: Self.footerHeight) {
                Section {
                    rows(for: ShortcutAction.stageActions)
                } header: {
                    SettingTitle("操作", info: "ボタンをクリックしてからキーを押すと割り当てられます（⌘・⌥・⌃ のいずれかと組み合わせます）。どのアプリを使っていても有効です。")
                }
                Section {
                    rows(for: ShortcutAction.cycleActions)
                } header: {
                    SettingTitle("切り替え", info: "「次／前のウインドウセット」は、最後に呼び出したウインドウセットの前後を順に呼び出します。「次／前のウインドウ」は、ポインタのあるディスプレイで、いま前に出ているウインドウの前後（ウインドウバーの並び順）だけを出します。先頭と末尾はつながっています。")
                }
                Section {
                    rows(for: ShortcutAction.windowSetActions)
                } header: {
                    SettingTitle("ウインドウセット", info: "ウインドウバーのウインドウセットの、上から数えた番号です（かっこの中は、いまその番号にあるウインドウセット）。ウインドウセットはウインドウバーでドラッグするか、右クリックして並べ替えられます。")
                }
            }
            Divider()
            // スクロールしなくても押せるよう、一覧の外（タブの下の端）にいつも出す
            HStack {
                Spacer()
                // このタブのショートカットをすべて戻す（ウインドウスイッチャーのタブにある、開くショートカットも含む）
                Button("ショートカットをすべて初期設定に戻す") {
                    recorder.stop()
                    shortcuts.resetToDefaults()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(width: SettingsPane<EmptyView>.width)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    /// 下の帯（初期設定に戻すボタン）と区切りの線の高さ
    static let footerHeight: CGFloat = 49

    private func rows(for actions: [ShortcutAction]) -> some View {
        ForEach(actions) { action in
            LabeledContent {
                ShortcutRecorder(shortcuts: shortcuts, model: recorder, action: action)
            } label: {
                HStack(spacing: 4) {
                    Text(action.title)
                    if let name = windowSetName(for: action) {
                        Text("（\(name)）")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    /// グループを呼び出す操作なら、いまその番号にあるグループの名前（ほかの操作・その番号のグループがなければ nil）
    private func windowSetName(for action: ShortcutAction) -> String? {
        guard let index = action.windowSetIndex, stage.library.windowSets.indices.contains(index) else { return nil }
        return stage.library.windowSets[index].name
    }
}

/// クリックしてからキーを押すと、そのキーをショートカットとして記録する
struct ShortcutRecorder: View {
    let shortcuts: ShortcutCenter
    let model: ShortcutRecorderModel
    let action: ShortcutAction

    private var isRecording: Bool { shortcuts.recordingAction == action }
    private var current: Shortcut? { shortcuts.shortcut(for: action) }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                Button {
                    model.toggle(action)
                } label: {
                    Group {
                        if isRecording {
                            Text("キーを押してください…")
                        } else if let current {
                            Text(verbatim: current.displayString)
                        } else {
                            Text("なし")
                        }
                    }
                        .foregroundStyle(current == nil && !isRecording ? .secondary : .primary)
                        .frame(minWidth: 130)
                }
                Button {
                    shortcuts.set(nil, for: action)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("ショートカットを解除")
                .disabled(current == nil)
                .opacity(current == nil ? 0.3 : 1)
            }
            if let message = model.message, message.action == action {
                Text(message.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if shortcuts.unavailable.contains(action), !isRecording {
                // ほかのアプリが同じキーを使っていると、登録できない
                Label("ほかのアプリで使用中のため使えません", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .onDisappear { model.stop() }
    }
}

/// ショートカットの記録（Pinshot と同じ作り）
@Observable
final class ShortcutRecorderModel {
    /// 記録の案内や、ほかの操作から外したことを知らせる文（どの操作の行に出すか）
    private(set) var message: (action: ShortcutAction, text: LocalizedStringResource)?
    /// 設定のウインドウ。記録するのは、このウインドウで押したキーだけ（ほかのウインドウのキーは横取りしない）
    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored private let shortcuts: ShortcutCenter
    @ObservationIgnored private var monitor: Any?

    init(shortcuts: ShortcutCenter) {
        self.shortcuts = shortcuts
    }

    func toggle(_ action: ShortcutAction) {
        if shortcuts.recordingAction == action {
            stop()
        } else {
            start(action)
        }
    }

    func start(_ action: ShortcutAction) {
        stop()
        shortcuts.recordingAction = action
        // いま割り当てているキーを押しても、ここに届くよう、記録している間は止める
        shortcuts.pause()
        message = (action, "esc でキャンセル")
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // キーを受け取ったら nil を返して、ほかへは渡さない
            let consumed = MainActor.assumeIsolated { self?.handle(event, for: action) ?? false }
            return consumed ? nil : event
        }
    }

    /// 記録中に押されたキーを受け取る（受け取ったら true）
    private func handle(_ event: NSEvent, for action: ShortcutAction) -> Bool {
        if let window, event.window !== window { return false }
        if Int(event.keyCode) == kVK_Escape {
            stop()
            return true
        }
        guard let shortcut = Shortcut(event: event) else {
            message = (action, "⌘・⌥・⌃ のいずれかと一緒に押してください")
            return true
        }
        stop()
        if let removed = shortcuts.set(shortcut, for: action) {
            message = (action, "「\(String(localized: removed.title))」から解除して、ここに割り当てました")
        }
        return true
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        let wasRecording = shortcuts.recordingAction != nil
        monitor = nil
        message = nil
        shortcuts.recordingAction = nil
        if wasRecording { shortcuts.resume() }
    }
}
