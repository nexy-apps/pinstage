import AppKit
import PinstageCore
import SwiftUI
import UniformTypeIdentifiers

/// 「アプリの並び順」のタブ: 全デスクトップ共通の並び（アプリグループと、単独で固定したアプリ）を編集する
///
/// 左の一覧は、ウインドウバーに並ぶ順のまま。グループを選ぶと、右に中のアプリが出る
struct StripAppOrderSettings: View {
    @Bindable var stage: StageController
    @State private var selection: StripAppOrder.ItemID?
    @State private var selectedApp: String?
    @State private var addingTo: AddDestination?
    @State private var editingName = false
    @State private var renamingGroup: UUID?
    @State private var groupName = ""

    /// アプリを選んで足す先
    private enum AddDestination: Identifiable {
        case group(UUID), solo

        var id: StripAppOrder.Section { section }
        var section: StripAppOrder.Section {
            switch self {
            case .group(let id): .group(id)
            case .solo: .solo
            }
        }
    }

    init(stage: StageController) {
        self.stage = stage
        _selection = State(initialValue: stage.stripAppOrder.items.first?.id)
    }

    private var order: StripAppOrder { stage.stripAppOrder }
    private var itemIndex: Int? { order.items.firstIndex { $0.id == selection } }
    private var selectedGroup: StripAppOrder.Group? {
        guard case .group(let id) = selection else { return nil }
        return order.groups.first { $0.id == id }
    }

    var body: some View {
        SettingsPane {
            Section("アプリの並び順") {
                VStack(alignment: .leading, spacing: 8) {
                    SettingsNote("すべてのデスクトップで共通の並び順です。アプリグループと、単独で固定したアプリを、好きな順に混ぜて並べられます。")
                    HStack(spacing: 0) {
                        itemList.frame(width: 195)
                        Divider()
                        Group {
                            if let group = selectedGroup {
                                groupApps(group)
                            } else if case .app(let app) = selection, itemIndex != nil {
                                soloDetail(app)
                            } else {
                                SettingsNote("左の ＋ から、アプリグループか、単独で固定するアプリを足せます。")
                                    .padding()
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(height: 280)
                    .background(.background, in: RoundedRectangle(cornerRadius: 7))
                    .clipShape(.rect(cornerRadius: 7))
                    .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.quaternary).allowsHitTesting(false) }
                }
            }
        }
        .onChange(of: selection) { selectedApp = nil }
        .sheet(item: $addingTo) { destination in
            StripAppPicker(order: order) { id in
                stage.stripAppOrder.move(id, to: destination.section, at: .last)
                switch destination {
                case .group: selectedApp = id
                case .solo: selection = .app(id)
                }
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
                    selection = .group(stage.stripAppOrder.addGroup(name: name))
                }
            }
            .disabled(groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    /// 左: グループと単独で固定したアプリの並び
    private var itemList: some View {
        VStack(alignment: .leading, spacing: 6) {
            List(selection: $selection) {
                ForEach(order.items) { item in
                    switch item {
                    case .group(let group): Label(group.name, systemImage: "folder")
                    case .app(let app): appLabel(app)
                    }
                }
            }
            HStack {
                Menu {
                    Button("アプリグループを追加…") { editName() }
                    Button("アプリを単独で固定…") { addingTo = .solo }
                } label: { Image(systemName: "plus") }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("アプリグループか、単独で固定するアプリを追加")
                .accessibilityLabel("アプリグループか、単独で固定するアプリを追加")
                Menu {
                    if let group = selectedGroup {
                        Button("名前を変更…") { editName(of: group) }
                        Button("アプリグループを削除", role: .destructive) {
                            // 中のアプリは、同じ場所に単独で固定して残る
                            stage.stripAppOrder.removeGroup(group.id)
                            selection = group.apps.first.map { .app($0) }
                        }
                    } else if case .app(let app) = selection {
                        appMenu(app)
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel("選んだ項目を編集")
                .disabled(itemIndex == nil)
                Spacer()
                reorderButtons(index: itemIndex, count: order.items.count) { offset in
                    if let selection { stage.stripAppOrder.moveItem(selection, by: offset) }
                }
            }
            .padding([.horizontal, .bottom], 6)
        }
    }

    /// 右: 選んだグループの中のアプリ
    private func groupApps(_ group: StripAppOrder.Group) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            List(selection: $selectedApp) {
                ForEach(group.apps, id: \.self) { appLabel($0) }
            }
            .overlay {
                if group.apps.isEmpty { SettingsNote("アプリを追加すると、ここに並びます。").allowsHitTesting(false) }
            }
            HStack {
                Button("アプリを追加…") { addingTo = .group(group.id) }
                Menu {
                    if let selectedApp { appMenu(selectedApp) }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel("アプリを編集")
                .disabled(selectedApp == nil)
                Spacer()
                reorderButtons(index: selectedApp.flatMap { group.apps.firstIndex(of: $0) }, count: group.apps.count) { offset in
                    guard let selectedApp, let index = group.apps.firstIndex(of: selectedApp) else { return }
                    let anchor = group.apps[index + offset]
                    stage.stripAppOrder.move(selectedApp, to: .group(group.id), at: offset < 0 ? .before(anchor) : .after(anchor))
                }
            }
            .padding([.horizontal, .bottom], 6)
        }
    }

    /// 右: 単独で固定したアプリを選んだとき
    private func soloDetail(_ app: String) -> some View {
        VStack(spacing: 8) {
            MemberIcon(bundleID: app, size: 48)
            Text(AppIcons.name(for: app)).font(.headline)
            SettingsNote("グループに入れず、単独で固定しています。")
            Menu("移動・解除") { appMenu(app) }
                .fixedSize()
        }
        .padding()
    }

    private func appLabel(_ app: String) -> some View {
        HStack {
            MemberIcon(bundleID: app, size: 18)
            Text(AppIcons.name(for: app)).lineLimit(1)
        }
    }

    /// アプリの所属を変えるメニュー（右のグループの中のアプリと、左の単独で固定したアプリで同じ）
    @ViewBuilder
    private func appMenu(_ app: String) -> some View {
        let section = order.section(of: app)
        ForEach(order.groups.filter { .group($0.id) != section }) { group in
            Button(group.name) {
                stage.stripAppOrder.addApps([app], toGroup: group.id)
                leave(app, to: .group(group.id))
            }
        }
        if section != .solo {
            Button("単独で固定") {
                stage.stripAppOrder.ungroup([app])
                leave(app, to: .app(app))
            }
        }
        Divider()
        Button("固定を解除", role: .destructive) {
            stage.stripAppOrder.remove(app)
            leave(app, to: nil)
        }
    }

    /// 所属を変えたあとの選択。左で選んでいたアプリなら行き先を選び直し、グループの中のアプリなら右の選択だけを外す
    private func leave(_ app: String, to destination: StripAppOrder.ItemID?) {
        if selection == .app(app) { selection = destination }
        selectedApp = nil
    }

    private func editName(of group: StripAppOrder.Group? = nil) {
        renamingGroup = group?.id
        groupName = group?.name ?? ""
        editingName = true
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
