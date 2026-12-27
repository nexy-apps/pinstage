// 画面の言葉の訳の抜け・既定値との食い違いを確かめる（make l10n-check が呼ぶ。Pin シリーズの決まり 16 の節）。
//
// ビルドのときにコンパイラが書き出す「訳す対象の文字の一覧」（*.stringsdata）と、翻訳表（Localizable.xcstrings）を比べて、
// 次のものを並べる。1 つでもあれば、終了コード 1 で終わる。
//   - 翻訳表にない言葉（コードに足したのに、翻訳表に入れていない）
//   - 英語の訳がない・空文字（空白のみを含む）・state が translated でない・構造が不正な言葉（stringUnit・variations・substitutions・%#@name@ 参照整合をすべて検査。shouldTranslate == false は除く）
//   - 複数ファイル間で、同じキーの日本語既定値（defaultValue）が食い違う言葉
//   - 翻訳表の ja がコードの日本語既定値と食い違う言葉（空文字・needs_review／stale などの異常 state・variations・substitutions・形式不正も検出。Xcode 自動生成の state == "new" は既定値一致なら許容）
//   - コードで使わなくなった言葉（翻訳表に残っている）
// フォルダや *.stringsdata・翻訳表が読めない、または *.stringsdata の構造が壊れているときは、標準エラーに出して終了コード 2 で終わる。
//
// Xcode の画面でビルドすると、翻訳表に新しい言葉や ja が自動で足されるが、make build（xcodebuild）では足されない。
// そのため、言葉を足したり変えたりしたら、このスクリプトで抜けと食い違いを見つける。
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

/// 訳す言語（元の言語の日本語は *.stringsdata の期待値と照合する）
let targetLanguages = ["en"]

/// 置換参照（%#@name@）を抜き出す正規表現。%%#@name@ のようなエスケープは除外する
let substitutionRegex = try! NSRegularExpression(pattern: "(?<!%)(?:%%)*%#@([A-Za-z0-9_]+)@")

// MARK: - コードの言葉（言葉 → 使っているファイル・日本語既定値ごとのファイル）

var codeKeys: [String: Set<String>] = [:]
var expectedJaByKey: [String: [String: Set<String>]] = [:]
for folder in folders {
    let files: [URL]
    do {
        files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    } catch {
        FileHandle.standardError.write(Data("フォルダを読めません: \(folder.path)\n".utf8))
        exit(2)
    }
    for file in files where file.pathExtension == "stringsdata" {
        guard let data = try? Data(contentsOf: file),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tables = json["tables"] as? [String: Any]
        else {
            FileHandle.standardError.write(Data("*.stringsdata を読めません: \(file.path)\n".utf8))
            exit(2)
        }
        let source = (json["source"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent } ?? file.lastPathComponent
        // 翻訳表は Localizable の 1 つだけを使う（無関係な他テーブルの形式では落とさない）
        guard let rawLocalizable = tables["Localizable"] else { continue }
        guard let entries = rawLocalizable as? [[String: Any]] else {
            FileHandle.standardError.write(Data("*.stringsdata の Localizable テーブルが不正です: \(file.path)\n".utf8))
            exit(2)
        }
        for entry in entries {
            guard let key = entry["key"] as? String else {
                FileHandle.standardError.write(Data("*.stringsdata の key が不正です: \(file.path)\n".utf8))
                exit(2)
            }
            let ja: String
            if let rawValue = entry["value"], !(rawValue is NSNull) {
                guard let str = rawValue as? String else {
                    FileHandle.standardError.write(Data("*.stringsdata の value が不正です: \(file.path)\n".utf8))
                    exit(2)
                }
                ja = str
            } else {
                ja = key
            }
            codeKeys[key, default: []].insert(source)
            expectedJaByKey[key, default: [:]][ja, default: []].insert(source)
        }
    }
}
guard !codeKeys.isEmpty else {
    FileHandle.standardError.write(Data("訳す対象の文字の一覧（*.stringsdata）が見つかりません。先に make build を実行してください。\n".utf8))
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

/// 翻訳表の stringUnit 1 件に問題がないか確かめる
func checkUnit(
    _ unit: [String: Any],
    label: String,
    requireState: Bool = true,
    allowedStates: Set<String> = ["translated"]
) -> String? {
    guard let value = unit["value"] as? String,
          !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        return "\(label) が空です"
    }
    if let rawState = unit["state"] {
        guard let state = rawState as? String else {
            return "\(label) の state の形式が不正です"
        }
        if !allowedStates.contains(state) {
            return "\(label) が \(state) です"
        }
    } else if requireState {
        return "\(label) に state がありません"
    }
    return nil
}

/// 文字列内の置換参照（%#@name@）の名前を返す
func substitutionNames(in value: String) -> [String] {
    let range = NSRange(value.startIndex..<value.endIndex, in: value)
    return substitutionRegex.matches(in: value, range: range).compactMap { match in
        Range(match.range(at: 1), in: value).map { String(value[$0]) }
    }
}

/// variations（plural・device およびそのネスト）を再帰的に検証する
func checkVariations(
    _ variations: [String: Any],
    label: String,
    referencedSubstitutions: inout [String],
    issues: inout [String]
) {
    if variations.isEmpty {
        issues.append("\(label) が空です")
        return
    }
    for kind in variations.keys.sorted() {
        guard let cases = variations[kind] as? [String: Any], !cases.isEmpty else {
            issues.append("\(label).\(kind) が空か形式が不正です")
            continue
        }
        for category in cases.keys.sorted() {
            let itemLabel = "\(label).\(kind).\(category)"
            guard let item = cases[category] as? [String: Any] else {
                issues.append("\(itemLabel) の形式が不正です")
                continue
            }
            let hasUnit = item["stringUnit"] != nil
            let hasVariations = item["variations"] != nil
            if !hasUnit && !hasVariations {
                issues.append("\(itemLabel) に stringUnit も variations もありません")
                continue
            }
            if hasUnit && hasVariations {
                issues.append("\(itemLabel) に stringUnit と variations が同時にあります")
            }
            if let unit = item["stringUnit"] as? [String: Any] {
                if let issue = checkUnit(unit, label: itemLabel) {
                    issues.append(issue)
                }
                if let value = unit["value"] as? String {
                    referencedSubstitutions.append(contentsOf: substitutionNames(in: value))
                }
            } else if hasUnit {
                issues.append("\(itemLabel).stringUnit の形式が不正です")
            }
            if let nested = item["variations"] as? [String: Any] {
                checkVariations(nested, label: "\(itemLabel).variations", referencedSubstitutions: &referencedSubstitutions, issues: &issues)
            } else if hasVariations {
                issues.append("\(itemLabel).variations の形式が不正です")
            }
        }
    }
}

/// 対象言語の訳にある問題（空配列なら問題なし）
/// stringUnit・variations・substitutions 内のすべての分岐と %#@name@ 参照整合を検証する
func translationIssues(_ entry: [String: Any], language: String) -> [String] {
    if (entry["shouldTranslate"] as? Bool) == false {
        return []
    }
    guard let localizations = entry["localizations"] as? [String: Any],
          let localization = localizations[language] as? [String: Any]
    else { return ["訳がありません"] }

    var issues: [String] = []
    let hasUnit = localization["stringUnit"] != nil
    let hasVariations = localization["variations"] != nil
    if !hasUnit && !hasVariations {
        issues.append("stringUnit も variations もありません")
    }
    if hasUnit && hasVariations {
        issues.append("stringUnit と variations が同時にあります")
    }
    var referencedSubstitutions: [String] = []
    if let unit = localization["stringUnit"] as? [String: Any] {
        if let issue = checkUnit(unit, label: "stringUnit") {
            issues.append(issue)
        }
        if let value = unit["value"] as? String {
            referencedSubstitutions.append(contentsOf: substitutionNames(in: value))
        }
    } else if hasUnit {
        issues.append("stringUnit の形式が不正です")
    }
    if let variations = localization["variations"] as? [String: Any] {
        checkVariations(variations, label: "variations", referencedSubstitutions: &referencedSubstitutions, issues: &issues)
    } else if hasVariations {
        issues.append("variations の形式が不正です")
    }
    let substitutions = localization["substitutions"] as? [String: Any]
    if let substitutions {
        if substitutions.isEmpty {
            issues.append("substitutions が空です")
        }
        for name in substitutions.keys.sorted() {
            guard let sub = substitutions[name] as? [String: Any] else {
                issues.append("substitutions.\(name) の形式が不正です")
                continue
            }
            let subHasUnit = sub["stringUnit"] != nil
            let subHasVariations = sub["variations"] != nil
            if !subHasUnit && !subHasVariations {
                issues.append("substitutions.\(name) に stringUnit も variations もありません")
                continue
            }
            if subHasUnit && subHasVariations {
                issues.append("substitutions.\(name) に stringUnit と variations が同時にあります")
            }
            if let unit = sub["stringUnit"] as? [String: Any] {
                if let issue = checkUnit(unit, label: "substitutions.\(name).stringUnit") {
                    issues.append(issue)
                }
                if let value = unit["value"] as? String {
                    referencedSubstitutions.append(contentsOf: substitutionNames(in: value))
                }
            } else if subHasUnit {
                issues.append("substitutions.\(name).stringUnit の形式が不正です")
            }
            if let subVariations = sub["variations"] as? [String: Any] {
                checkVariations(subVariations, label: "substitutions.\(name).variations", referencedSubstitutions: &referencedSubstitutions, issues: &issues)
            } else if subHasVariations {
                issues.append("substitutions.\(name).variations の形式が不正です")
            }
        }
    } else if localization["substitutions"] != nil {
        issues.append("substitutions の形式が不正です")
    }
    let usedSubstitutions = Set(referencedSubstitutions)
    for name in usedSubstitutions.sorted() {
        if substitutions?[name] == nil {
            issues.append("substitutions.\(name) がありません")
        }
    }
    if let substitutions {
        for name in substitutions.keys.sorted() where !usedSubstitutions.contains(name) {
            issues.append("substitutions.\(name) が使われていません")
        }
    }
    return issues
}

/// 翻訳表の ja がコードの既定値と一致しているか確かめる（ja がなければ nil）
func jaOverrideIssue(_ entry: [String: Any], expected: String) -> String? {
    guard let localizations = entry["localizations"] as? [String: Any],
          let rawJa = localizations["ja"]
    else { return nil }
    guard let ja = rawJa as? [String: Any] else {
        return "ja の形式が不正です"
    }
    if ja["variations"] != nil || ja["substitutions"] != nil {
        return "ja に variations または substitutions が含まれています"
    }
    guard let unit = ja["stringUnit"] as? [String: Any] else {
        return "ja に stringUnit がありません"
    }
    // Xcode 自動生成の ja（state: "new"）は既定値一致なら許容する
    if let issue = checkUnit(unit, label: "ja.stringUnit", requireState: false, allowedStates: ["translated", "new"]) {
        return issue
    }
    guard let actual = unit["value"] as? String else {
        return "ja.stringUnit が空です"
    }
    if actual != expected {
        return "ja がコードの既定値と食い違っています（翻訳表: \"\(actual)\" / コード: \"\(expected)\"）"
    }
    return nil
}

// MARK: - 比べる

/// コードの言葉と、使っているファイル
func describe(_ key: String) -> String {
    "  \(key)  （\(codeKeys[key, default: []].sorted().joined(separator: ", "))）"
}

var problems = 0

let jaConflicts = expectedJaByKey.filter { $0.value.count > 1 }.keys.sorted()
if !jaConflicts.isEmpty {
    print("コード内で同じキーの日本語既定値（defaultValue）が食い違っています（\(jaConflicts.count) 件）:")
    for key in jaConflicts {
        let details = expectedJaByKey[key]!.keys.sorted().map { value in
            let sources = expectedJaByKey[key]![value]!.sorted().joined(separator: ", ")
            return "\"\(value)\"（\(sources)）"
        }.joined(separator: " / ")
        print("  \(key)  → \(details)")
    }
    problems += jaConflicts.count
}

let notInCatalog = codeKeys.keys.filter { strings[$0] == nil }.sorted()
if !notInCatalog.isEmpty {
    print("翻訳表にない言葉（\(notInCatalog.count) 件）:")
    notInCatalog.forEach { print(describe($0)) }
    problems += notInCatalog.count
}

let jaMismatches: [(String, String)] = codeKeys.keys.sorted().compactMap { key in
    guard let entry = strings[key],
          let variants = expectedJaByKey[key],
          variants.count == 1,
          let expected = variants.keys.first,
          let issue = jaOverrideIssue(entry, expected: expected)
    else { return nil }
    return (key, issue)
}
if !jaMismatches.isEmpty {
    print("ja の上書きに問題がある言葉（\(jaMismatches.count) 件）:")
    for (key, issue) in jaMismatches {
        print("\(describe(key))  → \(issue)")
    }
    problems += jaMismatches.count
}

for language in targetLanguages {
    let issuesByKey: [(String, [String])] = codeKeys.keys.sorted().compactMap { key in
        guard let entry = strings[key] else { return nil }
        let issues = translationIssues(entry, language: language)
        return issues.isEmpty ? nil : (key, issues)
    }
    guard !issuesByKey.isEmpty else { continue }
    print("\(language) の訳がない・不完全な言葉（\(issuesByKey.count) 件）:")
    for (key, issues) in issuesByKey {
        print("\(describe(key))  → \(issues.joined(separator: "、"))")
    }
    problems += issuesByKey.count
}

let unused = strings.keys.filter { codeKeys[$0] == nil }.sorted()
if !unused.isEmpty {
    print("コードで使わなくなった言葉（\(unused.count) 件。翻訳表から消す）:")
    unused.forEach { print("  \($0)") }
    problems += unused.count
}

if problems == 0 {
    print("訳の抜け・既定値との食い違いはありません（\(codeKeys.count) 件）。")
} else {
    exit(1)
}
