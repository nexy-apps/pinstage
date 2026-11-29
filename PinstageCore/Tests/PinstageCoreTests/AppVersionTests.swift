import PinstageCore
import Testing

@Suite("アプリの版")
struct AppVersionTests {
    @Test("1.0.0 より前は β 版（設定画面の「（β 版）」は、アプリの側で訳して付ける）")
    func beta() {
        #expect(AppVersion.isBeta("0.1.0"))
        #expect(AppVersion.isBeta("0.2.6"))
    }

    @Test("1.0.0 からは正式版で、版だけを出す")
    func release() {
        #expect(!AppVersion.isBeta("1.0.0"))
        #expect(!AppVersion.isBeta("2.3.1"))
    }

    @Test("版が読めないときは、β 版としない")
    func unreadable() {
        #expect(!AppVersion.isBeta("—"))
    }
}
