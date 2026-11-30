import CoreGraphics

/// ウインドウバーのダブルクリック（ステージいっぱいに広げる・もう一度ダブルクリックしたら元の大きさに戻す）の決まり。
///
/// 広げた状態は、もう一度ダブルクリックするか、ほかのウインドウと一緒に並べるまで覚えておく
/// （覚え書きがあるウインドウを 1 枚だけで出すときは、いつもステージいっぱいにする。ほかと並べたら覚え書きを消す。アプリの StageController）。
/// 2026-11-30 までは、ウインドウが広げた枠のままのときだけ広げた状態とみなしていたので、ほかのウインドウと並べるなどして枠が変わると、外れていた
public enum MaximizeToggle {
    /// 広げたときの覚え書き
    public struct Memory: Equatable, Sendable {
        /// 広げる前の枠（もう一度ダブルクリックしたら、ここへ戻す）
        public let restore: CGRect
        /// 広げたときのステージの範囲（広げる前からステージいっぱいだったかを見分ける）
        public let maximized: CGRect

        public init(restore: CGRect, maximized: CGRect) {
            self.restore = restore
            self.maximized = maximized
        }
    }

    /// ダブルクリックしたときに、どこへ動かすか
    ///
    /// - 広げた覚え書きがあれば（あいだに動かした・大きさを変えたときも）、広げる前の枠に戻し、覚え書きを消す
    /// - なければ、ステージいっぱいに広げ、いまの枠を「元の大きさ」として覚える
    /// - 広げる前からステージいっぱいだったときは、戻す先がないので、広げたままにする
    /// - Parameters:
    ///   - current: ダブルクリックする前の枠（1 回目のクリックで並べ直す前の枠）
    ///   - memory: 前に広げたときの覚え書き
    ///   - stage: ステージの範囲（広げる枠）
    /// - Returns: 動かす先と、新しい覚え書き（戻したときは nil）
    public static func toggle(current: CGRect, memory: Memory?, stage: CGRect) -> (target: CGRect, memory: Memory?) {
        if let memory, !StageLayout.isPlaced(memory.restore, at: memory.maximized) {
            return (memory.restore, nil)
        }
        return (stage, Memory(restore: current, maximized: stage))
    }
}
