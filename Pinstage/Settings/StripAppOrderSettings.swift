import AppKit
import PinstageCore
import SwiftUI
import UniformTypeIdentifiers

/// 「アプリの並び順」のタブ: 全デスクトップ共通のアプリグループとアプリの固定順を編集する
struct StripAppOrderSettings: View {
    @Bindable var stage: StageController
    @State private var section: StripAppOrder.Section
    @State private var selectedApp: String?
    @State private var addingApps = false
    @State private var editingName = false
    @State private var renamingGroup: UUID?
    @State private var groupName = ""

    init(stage: StageController) {
        self.stage = stage
        _section = State(initialValue: stage.stripAppOrder.groups.first.map { .group($0.id) } ?? .ungrouped)
    }

    private var order: StripAppOrder { stage.stripAppOrder }
    private var apps: [String] { order.apps(in: section) }
    private var groupIndex: Int? {
        guard case .group(let id) = section else { return nil }
        return order.groups.firstIndex { $0.id == id }
    }

    var body: some View {
        SettingsPane {
            Section("アプリの並び順") {
                VStack(alignment: .leading, spacing: 8) {
                    SettingsNote("すべてのデスクトップで共通の並び順です。")
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 6) {
                            List(selection: $section) {
                                ForEach(order.groups) { group in
                                    Label(group.name, systemImage: "folder").tag(StripAppOrder.Section.group(group.id))
                                }
                                Text("グループ未所属").tag(StripAppOrder.Section.ungrouped)
                            }
                            HStack {
                                Button { editName() } label: { Image(systemName: "plus") }
                                    .help("アプリグループを追加")
                                    .accessibilityLabel("アプリグループを追加")
                                Menu {
                                    Button("名前を変更…") {
                                        if let index = groupIndex { editName(of: order.groups[index]) }
                                    }
                                    Button("アプリグループを削除", role: .destructive) {
                                        if let index = groupIndex {
                                            let id = order.groups[index].id
                                            section = .ungrouped
                                            stage.stripAppOrder.removeGroup(id)
                                        }
                                    }
                                } label: { Image(systemName: "ellipsis.circle") }
                                .menuStyle(.borderlessButton)
                                .fixedSize()
                                .accessibilityLabel("アプリグループを編集")
                                .disabled(groupIndex == nil)
                                Spacer()
                                reorderButtons(index: groupIndex, count: order.groups.count) { offset in
                                    if case .group(let id) = section { stage.stripAppOrder.moveGroup(id, by: offset) }
                                }
                            }
                            .padding([.horizontal, .bottom], 6)
                        }
                        .frame(width: 195)
                        Divider()
                        VStack(alignment: .leading, spacing: 6) {
                            List(selection: $selectedApp) {
                                ForEach(apps, id: \.self) { app in
                                    HStack {
                                        MemberIcon(bundleID: app, size: 18)
                                        Text(AppIcons.name(for: app)).lineLimit(1)
                                    }
                                    .tag(app)
                                }
                            }
                            .overlay {
                                if apps.isEmpty { SettingsNote("アプリを追加すると、ここに並びます。").allowsHitTesting(false) }
                            }
                            HStack {
                                Button("アプリを追加…") { addingApps = true }
                                Menu {
                                    ForEach(order.groups.filter { .group($0.id) != section }) { group in
                                        Button(group.name) { moveSelected(to: .group(group.id)) }
                                    }
                                    if section != .ungrouped {
                                        Button("グループ未所属") { moveSelected(to: .ungrouped) }
                                    }
                                    Divider()
                                    Button("並び順の固定を解除", role: .destructive) {
                                        if let selectedApp { stage.stripAppOrder.remove(selectedApp) }
                                        selectedApp = nil
                                    }
                                } label: { Image(systemName: "ellipsis.circle") }
                                .menuStyle(.borderlessButton)
                                .fixedSize()
                                .accessibilityLabel("アプリを編集")
                                .disabled(selectedApp == nil)
                                Spacer()
                                reorderButtons(index: selectedApp.flatMap { apps.firstIndex(of: $0) }, count: apps.count) { offset in
                                    guard let selectedApp, let index = apps.firstIndex(of: selectedApp) else { return }
                                    let anchor = apps[index + offset]
                                    stage.stripAppOrder.move(selectedApp, to: section, at: offset < 0 ? .before(anchor) : .after(anchor))
                                }
                            }
                            .padding([.horizontal, .bottom], 6)
                        }
                    }
                    .frame(height: 280)
                    .background(.background, in: RoundedRectangle(cornerRadius: 7))
                    .clipShape(.rect(cornerRadius: 7))
                    .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.quaternary).allowsHitTesting(false) }
                }
            }
        }
        .onChange(of: section) { selectedApp = nil }
        .sheet(isPresented: $addingApps) {
            StripAppPicker(order: order) { id in
                stage.stripAppOrder.move(id, to: section, at: .last)
                selectedApp = id
            }
        }
        .alert(renamingGroup == nil ? "アプリグループを追加" : "名前を変更", isPresented: $editingName) {
            TextField("アプリグループ名", text: $groupName)
            Button("キャンセル", role: .cancel) {}
            Button("保存") {
                let name = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                if let id = renamingGroup {
                    stage.stripAppOrder.renameGroup(id, to: name)
                } else {
                    section = .group(stage.stripAppOrder.addGroup(name: name))
                }
            }
            .disabled(groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func editName(of group: StripAppOrder.Group? = nil) {
        renamingGroup = group?.id
        groupName = group?.name ?? ""
        editingName = true
    }

    private func moveSelected(to destination: StripAppOrder.Section) {
        guard let selectedApp else { return }
        stage.stripAppOrder.move(selectedApp, to: destination, at: .last)
        self.selectedApp = nil
    }

    private func reorderButtons(index: Int?, count: Int, move: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 3) {
            Button { move(-1) } label: { Image(systemName: "chevron.up") }
                .disabled(index.map { $0 == 0 } ?? true)
                .accessibilityLabel("上に移動")
            Button { move(1) } label: { Image(systemName: "chevron.down") }
                .disabled(index.map { $0 + 1 == count } ?? true)
                .accessibilityLabel("下に移動")
        }
        .controlSize(.small)
    }
}

private struct StripAppPicker: View {
    let order: StripAppOrder
    let onAdd: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var apps: [InstalledApp] = []
    @State private var selection: String?
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("アプリを追加").font(.headline)
            TextField("アプリを検索", text: $query)
            List(selection: $selection) {
                ForEach(apps.filter { query.isEmpty || $0.name.localizedStandardContains(query) }) { app in
                    HStack {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                            .resizable().frame(width: 20, height: 20)
                        Text(app.name)
                    }
                    .tag(app.id)
                }
            }
            HStack {
                Button("別の場所から選ぶ…", action: chooseApp)
                Spacer()
                Button("キャンセル") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("追加") {
                    if let selection { add(selection) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selection == nil)
            }
        }
        .padding(16)
        .frame(width: 430, height: 350)
        .task {
            let registered = order
            apps = await Task.detached { InstalledApp.available() }.value
                .filter { registered.section(of: $0.id) == .unregistered }
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url, let app = InstalledApp(url: url) { add(app.id) }
    }

    private func add(_ id: String) {
        guard order.section(of: id) == .unregistered else { return }
        onAdd(id)
        dismiss()
    }
}

private nonisolated struct InstalledApp: Identifiable, Sendable {
    let id: String
    let name: String
    let url: URL

    init?(url: URL) {
        guard url.pathExtension.caseInsensitiveCompare("app") == .orderedSame,
              let id = Bundle(url: url)?.bundleIdentifier else { return nil }
        self.id = id
        self.url = url
        self.name = (FileManager.default.displayName(atPath: url.path) as NSString).deletingPathExtension
    }

    static func available() -> [InstalledApp] {
        let manager = FileManager.default
        let directories = manager.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask, .systemDomainMask])
            + [URL(fileURLWithPath: "/System/Applications")]
        var seen: Set<String> = []
        var result: [InstalledApp] = []
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder"),
           let finder = InstalledApp(url: url), seen.insert(finder.id).inserted { result.append(finder) }
        for directory in directories {
            guard let entries = manager.enumerator(at: directory, includingPropertiesForKeys: nil,
                                                   options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for case let url as URL in entries {
                if let app = InstalledApp(url: url), seen.insert(app.id).inserted { result.append(app) }
            }
        }
        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
