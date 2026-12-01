import Foundation

/// ほかのデスクトップのウインドウ（アクセシビリティの API の一覧に出てこないもの）を、拾うか・残すかの決まり
///
/// 多くのアプリは、いま見ているデスクトップのウインドウしか一覧に返さないので、ほかのデスクトップのウインドウは
/// 画面のウインドウの一覧（CGWindowList）と、ウインドウのあるデスクトップ（SkyLight）から探して足す。
///
/// 隠しているだけのウインドウ（アプリが作ったまま画面に出していないもの）は、ふつうはどのデスクトップにも属さないが、
/// 「すべてのデスクトップ」に割り当てたアプリでは、隠しているだけのものも、すべてのデスクトップに属する。
/// すべてのデスクトップに属するウインドウは、いま見ているデスクトップにもあるので、本物ならアクセシビリティの一覧に出てくる。
/// そこで、2 つ以上のデスクトップに属しているのに画面に出ていないものは、探して拾わない。
/// 最小化したもの・隠したアプリ（⌘H）のものも、画面に出ず、すべてのデスクトップに属する（値だけでは見分けられない）が、
/// これらはアクセシビリティの一覧に出てくるので、拾わなくても並ぶ。
public enum OtherSpaceWindows {
    /// すべてのデスクトップに属するのに、画面に出ていないウインドウか（隠しているだけのものか、最小化したもの・隠したアプリのもの）
    public static func isOutOfSightOnAllDesktops(spaces: Set<UInt64>, isOnScreen: Bool) -> Bool {
        WindowSpaces.isOnAllDesktops(spaces) && !isOnScreen
    }

    /// ほかのデスクトップのウインドウとして探して拾うか（ふつうの高さの・大きさのあるウインドウだと確かめたあとに使う）
    /// - Parameters:
    ///   - spaces: ウインドウのあるデスクトップ（隠しているだけのものは、ふつうは空）
    ///   - isOnScreen: いま画面に出ているか
    public static func isDiscoverable(spaces: Set<UInt64>, isOnScreen: Bool) -> Bool {
        !spaces.isEmpty && !isOutOfSightOnAllDesktops(spaces: spaces, isOnScreen: isOnScreen)
    }

    /// 画面のウインドウの一覧での、そのウインドウのようす
    public enum Presence: Equatable, Sendable {
        /// ウインドウの番号が分からない（照らし合わせられない）
        case unknownNumber
        /// 一覧にない（閉じた）
        case gone
        /// 一覧にある
        case listed(spaces: Set<UInt64>, isOnScreen: Bool)
    }

    /// 前に並べていて、いまアクセシビリティの一覧に出てこないウインドウを、残すか
    /// （アクセシビリティの部品がまだ使えると確かめたあとに使う）
    /// - Parameters:
    ///   - presence: 画面のウインドウの一覧でのようす
    ///   - isMinimizedOrHidden: 最小化したもの・隠したアプリのものか（要るときだけ読む）
    public static func keepsUnlisted(presence: Presence, isMinimizedOrHidden: @autoclosure () -> Bool) -> Bool {
        switch presence {
        case .unknownNumber:
            return true
        case .gone:
            return false
        case let .listed(spaces, isOnScreen):
            // すべてのデスクトップに属するのに画面に出ていないものは、最小化したもの・隠したアプリのものだけ残す
            // （隠しているだけのものを、拾ったり、残したりしない）
            return !isOutOfSightOnAllDesktops(spaces: spaces, isOnScreen: isOnScreen) || isMinimizedOrHidden()
        }
    }
}
