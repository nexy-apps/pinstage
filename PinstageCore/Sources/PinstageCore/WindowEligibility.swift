import CoreGraphics

/// ストリップに並べる「ふつうのウインドウ」かを決める
///
/// アクセシビリティの API の種類（subrole）が「ふつうのウインドウ」（AXStandardWindow）のものは並べる。
/// 枠を自前で描くウインドウは、見た目はふつうのウインドウでも、種類が「不明」（AXUnknown）や
/// 種類なしになることがあるので、画面のふつうの高さにある・大きさのあるウインドウなら並べる。
/// パネル・ダイアログ・ツールチップ・メニューは並べない。
public enum WindowEligibility {
    /// 種類だけを見た結果
    public enum Verdict: Equatable, Sendable {
        /// ふつうのウインドウ。並べる
        case accept
        /// 種類からは決められない。高さ（レベル）と大きさを確かめる
        case needsGeometry
        /// パネル・ダイアログなど。並べない
        case reject
    }

    /// アクセシビリティの API の、ウインドウの種類の名前（ApplicationServices の kAXStandardWindowSubrole・kAXUnknownSubrole と同じ）
    static let standardSubrole = "AXStandardWindow"
    static let unknownSubrole = "AXUnknown"

    /// これより小さいものは、ふつうのウインドウではないとみなす（pt。タブのバー・メニュー・ツールチップなどの部品）
    public static let minimumSize: CGFloat = 100

    public static func verdict(subrole: String?) -> Verdict {
        switch subrole {
        case standardSubrole: .accept
        case nil, unknownSubrole: .needsGeometry
        default: .reject
        }
    }

    /// ウインドウと言える大きさがあるか
    public static func hasWindowSize(_ size: CGSize) -> Bool {
        size.width >= minimumSize && size.height >= minimumSize
    }

    /// ふつうの高さ（レベル 0。ほかのウインドウの上に浮くパネルではない）にある、大きさのあるウインドウか
    public static func isNormalWindow(layer: Int, size: CGSize) -> Bool {
        layer == 0 && hasWindowSize(size)
    }

    /// 目に見えるウインドウか（透明度が 0 のものは、画面に出ていても見えない。アプリが裏で使う、透明なウインドウ）
    public static func isVisible(alpha: Double) -> Bool {
        alpha > 0
    }

    /// 同じウインドウ（同じ番号）を指す部品が 2 つ以上あるとき、最初の 1 つだけを残す（番号が分からないものは、そのまま残す）
    ///
    /// アプリによっては、同じウインドウのアクセシビリティの部品を作り直すことがあり、
    /// 古い部品も使えるまま残るので、そのままでは同じウインドウがウインドウバーに 2 つ並ぶ
    public static func uniqueByNumber<Item>(_ items: [Item], number: (Item) -> UInt32?) -> [Item] {
        var seen: Set<UInt32> = []
        return items.filter { item in
            guard let number = number(item) else { return true }
            return seen.insert(number).inserted
        }
    }
}
