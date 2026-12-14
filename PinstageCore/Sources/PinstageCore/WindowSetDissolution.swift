import Foundation

/// ウインドウセットのメンバーを書き換えたとき、1 つ以下になるウインドウセットを解消する決まり
///
/// ウインドウセットは 2 つ以上のウインドウを並べるためのものなので、メンバーを外して 1 つ以下になったら、ウインドウセットを解消する
/// （ウインドウには何もしない）。外し方は問わない（見本のアイコンをドラッグで外す・ほかのウインドウセットへ移す・
/// 別のデスクトップのメンバーを外す・編集画面で外す）。
///
/// ウインドウセットはウインドウを抱え込まないので、同じウインドウが複数のウインドウセットに入っていることがある。
/// 1 回の操作で複数のウインドウセットが 1 つ以下になるときも、確かめるのは 1 回だけで、まとめて解消するか、どれも変えないかのどちらか。
public struct WindowSetMemberEdit: Sendable {
    /// 解消するウインドウセット（書き換えたあとの中身。並び順は全体のまま）
    public let dissolving: [WindowSet]
    /// 「解消する」を選んだときに保存する中身（解消するウインドウセットを除く。メンバーが減るだけのウインドウセットは、減ったまま）。
    /// 「キャンセル」なら、呼ぶ側は何も保存しない
    public let resolved: StageLibrary

    /// - Parameters:
    ///   - before: 書き換える前
    ///   - edited: 1 回の操作で書き換えたあと（解消するかどうかは、ここで決める）
    public init(before: StageLibrary, edited: StageLibrary) {
        dissolving = Self.dissolvingWindowSets(before: before, after: edited)
        let ids = Set(dissolving.map(\.id))
        var library = edited
        library.windowSets.removeAll { ids.contains($0.id) }
        resolved = library
    }

    /// 確かめてから保存するか（解消するウインドウセットがあるか）
    public var needsConfirmation: Bool {
        !dissolving.isEmpty
    }

    /// メンバーが減って 1 つ以下になったウインドウセット
    ///
    /// もともと 1 つ以下のウインドウセットでも、減ったら解消する（最後の 1 つを外したとき）。
    /// 減っていないウインドウセット（並べ替え・並べ方だけを変えた・1 つだけで保存したもの）や、この操作で足した・消したウインドウセットは解消しない。
    static func dissolvingWindowSets(before: StageLibrary, after: StageLibrary) -> [WindowSet] {
        let previousCounts = Dictionary(before.windowSets.map { ($0.id, $0.members.count) }, uniquingKeysWith: { first, _ in first })
        return after.windowSets.filter { windowSet in
            guard let previous = previousCounts[windowSet.id] else { return false }
            return windowSet.members.count <= 1 && windowSet.members.count < previous
        }
    }
}

/// ウインドウセットを解消する前に確かめるか（設定。既定はオン）
public enum WindowSetDissolutionSetting {
    static let key = "groups.confirmsDissolution"
    /// 初期設定（確かめる）
    public static let initialValue = true

    public static func confirms(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: key) as? Bool ?? initialValue
    }

    public static func save(_ confirms: Bool, to defaults: UserDefaults) {
        defaults.set(confirms, forKey: key)
    }
}
