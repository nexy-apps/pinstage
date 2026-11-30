import CoreGraphics

/// ウインドウバーのダブルクリック（ステージいっぱいに広げる・広げたままもう一度ダブルクリックしたら元の大きさに戻す）の決まり。
/// タイトルバーのダブルクリックの覚え書き（StripAvoidance.ZoomMemory・resolve）と同じ考え方と形
public enum MaximizeToggle {
    /// 広げたときの覚え書き
    public struct Memory: Equatable, Sendable {
        /// 広げる前の枠（もう一度ダブルクリックしたら、ここへ戻す）
        public let restore: CGRect
        /// 広げた枠（ウインドウがこの枠のままなら、広げたままの状態）
        public let maximized: CGRect

        public init(restore: CGRect, maximized: CGRect) {
            self.restore = restore
            self.maximized = maximized
        }
    }

    /// ダブルクリックしたときに、どこへ動かすか
    ///
    /// - 広げた枠のまま（利用者が動かしたり大きさを変えたりしていない）なら、広げる前の枠に戻し、覚え書きを消す
    /// - それ以外（広げていない・広げたあとに動かした）なら、ステージいっぱいに広げ、いまの枠を「元の大きさ」として覚える
    /// - Parameters:
    ///   - current: ダブルクリックする前の枠（1 回目のクリックで並べ直す前の枠）
    ///   - memory: 前に広げたときの覚え書き
    ///   - stage: ステージの範囲（広げる枠）
    /// - Returns: 動かす先と、新しい覚え書き（戻したときは nil）
    public static func toggle(current: CGRect, memory: Memory?, stage: CGRect) -> (target: CGRect, memory: Memory?) {
        if let memory, StageLayout.isPlaced(current, at: memory.maximized),
           !StageLayout.isPlaced(memory.restore, at: memory.maximized) {
            return (memory.restore, nil)
        }
        return (stage, Memory(restore: current, maximized: stage))
    }
}
