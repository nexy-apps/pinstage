// 画面の言葉の訳の抜けを確かめる（make l10n-check が呼ぶ。Pin シリーズの決まり 16 の節）。
//
// ビルドのときにコンパイラが書き出す「訳す対象の文字の一覧」（*.stringsdata）と、翻訳表（Localizable.xcstrings）を比べて、
// 次のものを並べる。1 つでもあれば、終了コード 1 で終わる。
//   - 翻訳表にない言葉（コードに足したのに、翻訳表に入れていない）
//   - 英語の訳がない言葉
//   - コードで使わなくなった言葉（翻訳表に残っている）
//
// Xcode の画面でビルドすると、翻訳表に新しい言葉が自動で足されるが、make build（xcodebuild）では足されない。
// そのため、言葉を足したら、このスクリプトで抜けを見つけて、翻訳表に英語の訳と一緒に書き足す。
//
// 使い方: check-localizations <*.stringsdata のあるフォルダ>… <Localizable.xcstrings>

import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else {
    FileHandle.standardError.write(Data("使い方: check-localizations <*.stringsdata のあるフォルダ>… <Localizable.xcstrings>\n".utf8))
    exit(2)
}
let catalogURL = URL(fileURLWithPath: arguments.last!)
let folders = arguments.dropLast().map { URL(fileURLWithPath: $0) }

/// 訳す言語（元の言語の日本語は、キーそのものなので要らない）
let targetLanguages = ["en"]

// MARK: - コードの言葉（言葉 → 使っているファイル）

var codeKeys: [String: Set<String>] = [:]
for folder in folders {
    let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    for file in files where file.pathExtension == "stringsdata" {
        guard let data = try? Data(contentsOf: file),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tables = json["tables"] as? [String: [[String: Any]]]
        else { continue }
        let source = (json["source"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent } ?? file.lastPathComponent
        // 翻訳表は Localizable の 1 つだけを使う
        for entry in tables["Localizable"] ?? [] {
            guard let key = entry["key"] as? String else { continue }
            codeKeys[key, default: []].insert(source)
        }
    }
}
guard !codeKeys.isEmpty else {
    FileHandle.standardError.write(Data("訳す対象の文字の一覧（*.stringsdata）が見つかりません。先に make build を流してください。\n".utf8))
    exit(2)
}

// MARK: - 翻訳表の言葉

guard let catalogData = try? Data(contentsOf: catalogURL),
      let catalog = try? JSONSerialization.jsonObject(with: catalogData) as? [String: Any],
      let strings = catalog["strings"] as? [String: [String: Any]]
else {
    FileHandle.standardError.write(Data("翻訳表を読めません: \(catalogURL.path)\n".utf8))
    exit(2)
}

/// その言語の訳があるか（ふつうの訳か、複数形などの書き分け）
func hasTranslation(_ entry: [String: Any], language: String) -> Bool {
    guard let localizations = entry["localizations"] as? [String: Any],
          let localization = localizations[language] as? [String: Any]
    else { return false }
    return localization["stringUnit"] != nil || localization["variations"] != nil
}

// MARK: - 比べる

func describe(_ key: String) -> String {
    let sources = codeKeys[key].map { $0.sorted().joined(separator: ", ") } ?? ""
    return sources.isEmpty ? "  \(key)" : "  \(key)  （\(sources)）"
}

let notInCatalog = codeKeys.keys.filter { strings[$0] == nil }.sorted()
var untranslated: [String: [String]] = [:]
for language in targetLanguages {
    untranslated[language] = codeKeys.keys
        .filter { key in strings[key].map { !hasTranslation($0, language: language) } ?? false }
        .sorted()
}
let unused = strings.keys.filter { codeKeys[$0] == nil }.sorted()

var problems = 0
if !notInCatalog.isEmpty {
    print("翻訳表にない言葉（\(notInCatalog.count) 件）:")
    notInCatalog.forEach { print(describe($0)) }
    problems += notInCatalog.count
}
for language in targetLanguages {
    let keys = untranslated[language] ?? []
    guard !keys.isEmpty else { continue }
    print("\(language) の訳がない言葉（\(keys.count) 件）:")
    keys.forEach { print(describe($0)) }
    problems += keys.count
}
if !unused.isEmpty {
    print("コードで使わなくなった言葉（\(unused.count) 件。翻訳表から消す）:")
    unused.forEach { print("  \($0)") }
    problems += unused.count
}

if problems == 0 {
    print("訳の抜けはありません（\(codeKeys.count) 件）。")
} else {
    exit(1)
}
