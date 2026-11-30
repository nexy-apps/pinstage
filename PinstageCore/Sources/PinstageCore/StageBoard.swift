/// ディスプレイごとのステージ
///
/// ディスプレイごとに、最前面に出すウインドウの組み合わせと並べ方を持つ。
/// 1 つのウインドウは 1 か所にしか置けないので、あるディスプレイのステージに入れたら、ほかのディスプレイのステージからは外す。
public struct StageBoard<ID: Hashable>: Equatable {
    /// 1 つのディスプレイのステージ
    public struct Stage: Equatable {
        public var selection = StageSelection<ID>()
        public var layout: LayoutChoice = .builtIn(.auto)

        public init() {}
    }

    /// ディスプレイの UUID ごとのステージ
    public private(set) var stages: [String: Stage] = [:]

    public init() {}

    public func stage(on display: String) -> Stage {
        stages[display] ?? Stage()
    }

    /// あるディスプレイのステージを変える。変えたあとに入っているウインドウは、ほかのディスプレイのステージから外す
    /// - Returns: ウインドウが外れた、ほかのディスプレイ（残りを、空いたところを詰めて並べ直すため）
    @discardableResult
    public mutating func update(on display: String, _ change: (inout Stage) -> Void) -> Set<String> {
        var stage = self.stage(on: display)
        change(&stage)
        stages[display] = stage
        let members = Set(stage.selection.members)
        var pruned: Set<String> = []
        for key in stages.keys where key != display {
            guard var other = stages[key] else { continue }
            // prune は外すだけなので、数が減ったら外れた
            let count = other.selection.members.count
            other.selection.prune(keeping: Set(other.selection.members).subtracting(members))
            if other.selection.members.count != count { pruned.insert(key) }
            stages[key] = other
        }
        return pruned
    }

    /// 使い始めたウインドウ（外で前に出した・クリックした）に、選択だけを合わせる（並べ方・ウインドウの位置は変えない）。
    ///
    /// Finder の選択と同じく、組み合わせて出しているウインドウの 1 つを使い始めても、複数の選択を解いて、そのウインドウだけを選ぶ
    /// （どこかのディスプレイの組み合わせに入っていれば、そのディスプレイで。入っていなければ display で）。
    /// すでにそのウインドウだけを選んでいれば、何もしない
    /// - Returns: 選択が変わったか
    @discardableResult
    public mutating func followFocus(of id: ID, on display: String) -> Bool {
        let key = key(containing: id) ?? display
        guard stage(on: key).selection.members != [id] else { return false }
        update(on: key) { $0.selection.showOnly(id) }
        return true
    }

    /// そのウインドウが、どこかのディスプレイの組み合わせに入っているか
    public func contains(_ id: ID) -> Bool {
        key(containing: id) != nil
    }

    /// そのウインドウを組み合わせに入れているディスプレイ（1 つのウインドウは 1 か所だけ）
    private func key(containing id: ID) -> String? {
        stages.first { $0.value.selection.contains(id) }?.key
    }

    /// そのディスプレイの選択を空にする（ウインドウは動かさない）
    /// - Returns: 選択が変わったか
    @discardableResult
    public mutating func clearSelection(on display: String) -> Bool {
        guard !stage(on: display).selection.isEmpty else { return false }
        update(on: display) { $0.selection.replace(with: []) }
        return true
    }

    /// 閉じたウインドウを、すべてのステージから外す
    public mutating func prune(keeping existing: Set<ID>) {
        for key in stages.keys {
            stages[key]?.selection.prune(keeping: existing)
        }
    }
}
