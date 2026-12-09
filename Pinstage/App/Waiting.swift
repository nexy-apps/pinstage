import Foundation

/// 条件がそろうまで、少しずつ確かめながら待つ（開き直したときの前の Pinstage の終わり・スイッチャーからのデスクトップの切り替えなど）
enum Waiting {
    /// 条件がそろうまで待つ。そろったら true、上限まで待ってもそろわなければ false
    /// - Parameters:
    ///   - limit: 待つ長さの上限（止まったままにならないように）
    ///   - interval: 確かめる間隔
    ///   - condition: そろったか
    @MainActor
    static func until(limit: Duration, interval: Duration, _ condition: () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: limit)
        while !condition() {
            guard !Task.isCancelled, clock.now < deadline else { return false }
            do {
                try await Task.sleep(for: interval)
            } catch {
                return false
            }
        }
        return true
    }
}
