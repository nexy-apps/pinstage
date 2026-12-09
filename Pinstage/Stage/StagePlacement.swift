import AppKit
import PinstageCore

/// ステージに選ばれたウインドウの枠を変える。選択や、どのウインドウを前に出すかは StageController が受け持つ。
final class StagePlacement {
    /// ディスプレイごとの、並べたあとに枠を確かめ直す仕事
    private var checks: [String: Task<Void, Never>] = [:]
    /// ダブルクリックで広げたウインドウを、元に戻すための覚え書き
    private var maximizeMemories: [AXUIElement: MaximizeToggle.Memory] = [:]
    /// ダブルクリックの 1 回目で並べ直す前の枠
    private var frameBeforeClick: (id: AXUIElement, frame: CGRect, at: TimeInterval)?

    func rememberFrameBeforeClick(_ item: WindowItem) {
        frameBeforeClick = AXWindow.frame(of: item.id).map { (item.id, $0, ProcessInfo.processInfo.systemUptime) }
    }

    /// ステージいっぱいに広げるか、広げる前の枠へ戻す（決まりは PinstageCore の MaximizeToggle）
    func toggleMaximized(_ item: WindowItem, in area: CGRect, keeping windows: [WindowItem]) {
        // ダブルクリックの前の枠（1 回目のクリックで並べ直す前。取っておいたものがなければ、いまの枠）
        let now = ProcessInfo.processInfo.systemUptime
        let before = frameBeforeClick.flatMap { $0.id == item.id && now - $0.at <= NSEvent.doubleClickInterval ? $0.frame : nil }
            ?? AXWindow.frame(of: item.id)
        frameBeforeClick = nil
        // 閉じたウインドウの覚え書きは捨てる
        maximizeMemories = maximizeMemories.filter { id, _ in windows.contains { $0.id == id } }
        // 枠が読めないときは広げるだけ（覚え書きは残さない）
        let (target, memory) = before.map { MaximizeToggle.toggle(current: $0, memory: maximizeMemories[item.id], stage: area) }
            ?? (area, nil)
        maximizeMemories[item.id] = memory
        AXWindow.prepareToShow(item.id, pid: item.pid)
        AXWindow.setFrame(item.id, pid: item.pid, to: target)
    }

    func arrange(
        _ items: [WindowItem], in area: CGRect, layout: LayoutChoice,
        customLayouts: [CustomLayout], singleWindowSize: SingleWindowSize, displayKey: String
    ) {
        // ほかのウインドウと一緒に並べたら、ダブルクリックで広げた状態を終える。
        // ほかのウインドウを 1 枚だけ出して戻ってきたときは、広げたまま。
        if items.count > 1 {
            for item in items { maximizeMemories[item.id] = nil }
        }
        let restored = Set(items.filter { AXWindow.prepareToShow($0.id, pid: $0.pid) }.map(\.id))
        let frames = frames(for: items, in: area, layout: layout, customLayouts: customLayouts, singleWindowSize: singleWindowSize)
        let placements = Array(zip(items, frames))
        for (item, frame) in placements {
            AXWindow.setFrame(item.id, pid: item.pid, to: frame)
        }
        checkPlacements(placements, restored: restored, displayKey: displayKey)
    }

    /// 並べたあとの確かめ直しをやめる（別の枠にしたとき。ダブルクリックで広げたときなど）
    func cancelCheck(for displayKey: String) {
        checks.removeValue(forKey: displayKey)?.cancel()
    }

    func cancelChecks() {
        checks.values.forEach { $0.cancel() }
        checks.removeAll()
    }

    /// ウインドウごとの枠（アクセシビリティの座標）
    private func frames(
        for items: [WindowItem], in area: CGRect, layout: LayoutChoice,
        customLayouts: [CustomLayout], singleWindowSize: SingleWindowSize
    ) -> [CGRect] {
        // ダブルクリックで広げたウインドウを 1 枚だけ出すときは、並べ方や設定によらずステージいっぱいにする
        if items.count == 1, maximizeMemories[items[0].id] != nil {
            return [area]
        }
        // 1 枚だけのときは、設定の大きさで前に出す（そのまま・縦いっぱい・ステージいっぱい）
        if items.count == 1, !layout.resizesSingleWindow {
            guard let current = AXWindow.frame(of: items[0].id) else { return [] }
            return [StageLayout.singleFrame(current: current, in: area, size: singleWindowSize)]
        }
        return layout.frames(count: items.count, in: area, customLayouts: customLayouts)
    }

    /// 並べたあと、少し待って実際の枠を読み直し、ずれていたら合わせ直す
    ///
    /// - しまってあったウインドウは、戻るアニメーションの間に枠を変えても効かないことがある
    /// - アプリによっては、頼んだ大きさを遅れて当てたり、途中で元に戻したりすることがある
    /// 合わせ直してもずれたままのもの（アプリがそれより小さくできない・大きさを刻みでしか変えないなど）は、原因を確かめるために記録に残す
    private func checkPlacements(_ placements: [(WindowItem, CGRect)], restored: Set<AXUIElement>, displayKey: String) {
        cancelCheck(for: displayKey)
        checks[displayKey] = Task { [weak self] in
            // 同じディスプレイで並べ直した場合、前の仕事が新しい仕事を消さないようにする
            defer { if !Task.isCancelled { self?.checks[displayKey] = nil } }
            try? await Task.sleep(for: .milliseconds(restored.isEmpty ? 300 : 450))
            // 利用者がウインドウをつかんで動かしている間は、合わせ直さない（動かした先を戻してしまうため）
            guard !Task.isCancelled, NSEvent.pressedMouseButtons == 0 else { return }
            var retried: [(WindowItem, CGRect)] = []
            for (item, frame) in placements {
                guard restored.contains(item.id) || !(AXWindow.frame(of: item.id).map { StageLayout.isPlaced($0, at: frame) } ?? true) else { continue }
                AXWindow.setFrame(item.id, pid: item.pid, to: frame)
                retried.append((item, frame))
            }
            guard !retried.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            for (item, frame) in retried {
                guard let actual = AXWindow.frame(of: item.id), !StageLayout.isPlaced(actual, at: frame) else { continue }
                DesktopTrace.log("並べたときのずれ", "\(item.bundleID ?? item.appName): 枠 \(frame.integral) → 実際 \(actual.integral)")
            }
        }
    }
}
