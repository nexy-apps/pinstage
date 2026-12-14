import Foundation
import Testing
@testable import PinstageCore

@Suite("アプリの一覧")
struct AppSetTests {
    let prefix = SavedItemNaming.Prefix(current: "アプリ一覧", counted: ["アプリ一覧", "App Set"])

    @Test("ウインドウバーで先に出てきた順に、同じアプリは 1 つにまとめる。識別名のないアプリと、除くアプリは入れない")
    func appsFromWindows() {
        let apps = AppSet.apps(
            from: [
                (bundleID: "com.apple.Safari", appName: "Safari"),
                (bundleID: "app.nexy.Pinstage", appName: "Pinstage"),
                (bundleID: nil, appName: "名前のないアプリ"),
                (bundleID: "com.apple.mail", appName: "メール"),
                (bundleID: "com.apple.Safari", appName: "Safari"),
            ],
            excluding: ["app.nexy.Pinstage"]
        )
        #expect(apps == [
            AppSet.App(bundleID: "com.apple.Safari", name: "Safari"),
            AppSet.App(bundleID: "com.apple.mail", name: "メール"),
        ])
    }

    @Test("起動していなければ起動、ここにウインドウがあれば何もしない、ほかのデスクトップにだけあれば連れてこられない、ウインドウがなければ開き直す")
    func recallActions() {
        #expect(AppSetRecall.action(isRunning: false, hasWindowHere: false, hasWindowAnywhere: false) == .launch)
        #expect(AppSetRecall.action(isRunning: true, hasWindowHere: true, hasWindowAnywhere: true) == .present)
        #expect(AppSetRecall.action(isRunning: true, hasWindowHere: false, hasWindowAnywhere: true) == .elsewhere)
        #expect(AppSetRecall.action(isRunning: true, hasWindowHere: false, hasWindowAnywhere: false) == .reopen)
    }

    @Test("名前がなければ仮の名前を付け、どの言語で付いた名前も数える")
    func addWithDefaultName() {
        var library = StageLibrary(appSets: [AppSet(name: "App Set 1", apps: [])])
        let added = library.addAppSet(name: "  ", defaultPrefix: prefix, apps: [AppSet.App(bundleID: "com.apple.Safari", name: "Safari")])
        #expect(added.name == "アプリ一覧 2")
        #expect(library.appSets.map(\.name) == ["App Set 1", "アプリ一覧 2"])
        let named = library.addAppSet(name: " 開発 ", defaultPrefix: prefix, apps: [])
        #expect(named.name == "開発")
    }

    @Test("アプリの入れ替え・名前の変更（空の名前には変えない）・削除")
    func editing() {
        var library = StageLibrary()
        let set = library.addAppSet(name: "開発", defaultPrefix: prefix, apps: [])
        let mail = AppSet.App(bundleID: "com.apple.mail", name: "メール")
        let replaced = library.setApps([mail], ofAppSet: set.id)
        #expect(replaced)
        #expect(library.appSet(id: set.id)?.apps == [mail])
        let renamedToBlank = library.renameAppSet(set.id, to: " ")
        #expect(!renamedToBlank)
        let renamed = library.renameAppSet(set.id, to: "資料作り")
        #expect(renamed)
        #expect(library.appSet(id: set.id)?.name == "資料作り")
        library.removeAppSet(set.id)
        #expect(library.appSets.isEmpty)
        let replacedRemoved = library.setApps([mail], ofAppSet: set.id)
        #expect(!replacedRemoved)
    }

    @Test("前の版のファイル（アプリの一覧がない）も読め、書いて読み戻すと同じになる")
    func persistence() throws {
        let old = #"{"version":1,"groups":[],"customLayouts":[]}"#
        let decoded = try JSONDecoder().decode(StageLibrary.self, from: Data(old.utf8))
        #expect(decoded == StageLibrary())

        let library = StageLibrary(appSets: [AppSet(name: "開発", apps: [AppSet.App(bundleID: "com.apple.Safari", name: "Safari")])])
        let data = try JSONEncoder().encode(library)
        #expect(try JSONDecoder().decode(StageLibrary.self, from: data) == library)
    }

    @Test("名前か ID で探す（ID → ぴったり同じ名前 → 大文字小文字・全角半角・ひらがなカタカナの違いを除いた名前）")
    func matching() {
        let dev = AppSet(name: "Dev", apps: [])
        let docs = AppSet(name: "しりょう", apps: [])
        let library = StageLibrary(appSets: [dev, docs])
        #expect(library.appSet(matching: dev.id.uuidString)?.id == dev.id)
        #expect(library.appSet(matching: " Dev ")?.id == dev.id)
        #expect(library.appSet(matching: "ｄｅｖ")?.id == dev.id)
        #expect(library.appSet(matching: "シリョウ")?.id == docs.id)
        #expect(library.appSet(matching: "ない") == nil)
        #expect(library.appSet(matching: "") == nil)
    }
}
