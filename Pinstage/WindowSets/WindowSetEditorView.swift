import AppKit
import PinstageCore
import SwiftUI

/// ウインドウセットの編集画面（名前・中身・並べ方・出すディスプレイ）
///
/// 中身の並び順は、並べたときの順番（後ろほど前面。型の枠の番号と同じ）。
struct WindowSetEditorView: View {
    let stage: StageController
    let onSave: (WindowSet) -> Void
    let onCancel: () -> Void
    @State private var windowSet: WindowSet
    /// 開いたときのメンバーの数（外して空にしたときは、保存でウインドウセットを解消するので、保存できるようにする）
    private let originalMemberCount: Int

    init(windowSet: WindowSet, stage: StageController, onSave: @escaping (WindowSet) -> Void, onCancel: @escaping () -> Void) {
        _windowSet = State(initialValue: windowSet)
        originalMemberCount = windowSet.members.count
        self.stage = stage
        self.onSave = onSave
        self.onCancel = onCancel
    }

    /// 足せるウインドウ（いま開いていて、まだ中身に入っていないもの。隠されたウインドウは除く）
    private var addableWindows: [WindowItem] {
        stage.visibleWindows.filter { window in
            guard let signature = window.signature else { return false }
            return !windowSet.members.contains(signature)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("ウインドウセットの名前", text: $windowSet.name)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)

            HStack(alignment: .top, spacing: 16) {
                members
                    .frame(minWidth: 320)
                VStack(alignment: .leading, spacing: 10) {
                    Text("並びの見本").font(.caption).foregroundStyle(.secondary)
                    WindowSetMap(
                        slots: WindowSetPreview.slots(for: windowSet, customLayouts: stage.library.customLayouts),
                        members: windowSet.members,
                        running: stage.runningBundleIDs
                    )
                    .frame(width: 200, height: 125)
                    layoutControls
                }
                .frame(width: 220)
            }

            EditorFooter(canSave: !windowSet.members.isEmpty || originalMemberCount > 0, onCancel: onCancel) { onSave(windowSet) }
        }
        .padding(16)
        .frame(width: 600)
    }

    /// 中身の一覧（並べ替え・外す・足す）
    private var members: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("中身（上から順に並べる。下ほど前面）").font(.caption).foregroundStyle(.secondary)
            List {
                ForEach(Array(windowSet.members.enumerated()), id: \.offset) { index, member in
                    HStack(spacing: 8) {
                        Text("\(index + 1)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 16)
                        MemberIcon(bundleID: member.bundleID, size: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(AppIcons.name(for: member.bundleID)).lineLimit(1)
                            if !member.title.isEmpty {
                                Text(member.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        Button {
                            windowSet.members.remove(at: index)
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("ウインドウセットから外す")
                    }
                }
                .onMove { source, destination in
                    windowSet.members.move(fromOffsets: source, toOffset: destination)
                }
            }
            .frame(height: 220)
            .overlay {
                if windowSet.members.isEmpty {
                    Text("ウインドウがありません").foregroundStyle(.secondary)
                }
            }

            Menu {
                if addableWindows.isEmpty {
                    Text("足せるウインドウがありません")
                }
                ForEach(addableWindows) { window in
                    Button {
                        if let signature = window.signature { windowSet.members.append(signature) }
                    } label: {
                        if let icon = window.icon {
                            Label { Text("\(window.displayTitle)（\(window.appName)）") } icon: { Image(nsImage: icon) }
                        } else {
                            Text("\(window.displayTitle)（\(window.appName)）")
                        }
                    }
                }
            } label: {
                Label("ウインドウを足す", systemImage: "plus")
            }
            .fixedSize()
            Text("ドラッグで並べ替えられます。閉じているアプリのウインドウは、呼び出したときに起動し直します。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 並べ方・出すディスプレイ
    private var layoutControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("並べ方", selection: $windowSet.layout) {
                ForEach(LayoutKind.allCases) { kind in
                    Text(kind.title).tag(LayoutChoice.builtIn(kind))
                }
                if !stage.library.customLayouts.isEmpty {
                    Divider()
                    ForEach(stage.library.customLayouts) { custom in
                        Text(custom.name).tag(LayoutChoice.custom(custom.id))
                    }
                }
                // 見えている画面を記録したウインドウセットは、その配置のまま選べるようにしておく
                if case .recorded = windowSet.layout {
                    Divider()
                    Text(LayoutChoice.recordedTitle).tag(windowSet.layout)
                }
            }
            Picker("ディスプレイ", selection: $windowSet.displayID) {
                Text("ポインタのあるディスプレイ").tag(String?.none)
                ForEach(NSScreen.screens, id: \.displayUUID) { screen in
                    Text(screen.localizedName).tag(screen.displayUUID)
                }
                // 覚えているディスプレイがつながっていなければ、そのまま選べるようにしておく
                if let id = windowSet.displayID, NSScreen.screen(withDisplayUUID: id) == nil {
                    Text(NSScreen.displayName(forDisplayUUID: id)).tag(String?.some(id))
                }
            }
        }
    }
}

/// ウインドウセットの編集画面のウインドウ（一度に 1 つ。開いている間は Dock に出す）
final class WindowSetEditorWindowController {
    private let stage: StageController
    private let window = EditorWindow()

    init(stage: StageController) {
        self.stage = stage
    }

    func edit(_ windowSet: WindowSet) {
        let view = WindowSetEditorView(
            windowSet: windowSet,
            stage: stage,
            onSave: { [weak self] edited in
                // 外して 1 つ以下になるときは、解消するか確かめる。キャンセルしたら、編集画面を開いたままにする
                // 出すデスクトップは、開いている間についていった先のまま（決まりは PinstageCore の updateWindowSet）
                guard let self, stage.updateWindowSet(edited) else { return }
                window.close()
            },
            onCancel: { [weak self] in self?.window.close() }
        )
        window.present(title: "ウインドウセットを編集", rootView: view)
    }
}
