/// ウインドウバーの行を押したときに、何をするかの決まり
///
/// macOS は、続けてすばやく押すと、押した回数を 1・2・3・4…と数え続ける。ダブルクリックを 2 回続けた（4 回押した）ときに、
/// 2・3・4 回目のすべてをダブルクリックとして扱うと、広げる・戻すが 3 回切り替わってしまう（2026-11-30 に作者が気づいた）。
/// そこで、偶数回目だけをダブルクリックとし、3 回目・5 回目…は次のダブルクリックの 1 回目として何もしない
public enum RowClick: Equatable, Sendable {
    /// ⌘＋クリック: ステージに足す・外す
    case toggleOnStage
    /// クリック: そのウインドウだけを出す
    case showOnly
    /// ダブルクリック: ステージいっぱいに広げる・元の大きさに戻す
    case toggleMaximized
    /// 続けて押した 3 回目・5 回目…: 何もしない（次のダブルクリックの 1 回目）
    case none

    /// - Parameters:
    ///   - clickCount: macOS が数えた、続けて押した回数（1 から）
    ///   - command: ⌘ を押しているか
    public static func action(clickCount: Int, command: Bool) -> RowClick {
        if command { return .toggleOnStage }
        if clickCount <= 1 { return .showOnly }
        return clickCount.isMultiple(of: 2) ? .toggleMaximized : .none
    }
}
