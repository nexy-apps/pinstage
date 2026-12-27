// 画面の言葉の訳の抜け・既定値との食い違いを確かめる（make l10n-check が呼ぶ。Pin シリーズの決まり 16 の節）。
//
// ビルドのときにコンパイラが書き出す「訳す対象の文字の一覧」（*.stringsdata）と、翻訳表（Localizable.xcstrings）を比べて、
// 次のものを並べる。1 つでもあれば、終了コード 1 で終わる。
//   - 翻訳表にない言葉（コードに足したのに、翻訳表に入れていない）
//   - 英語の訳がない・空文字・needs_review の言葉（stringUnit・variations.plural・substitutions をすべて検査）
//   - 複数ファイル間で、同じキーの日本語既定値（defaultValue）が食い違う言葉
//   - 翻訳表の ja がコードの日本語既定値と食い違う言葉（空文字・needs_review・variations・substitutions も検出）
//   - コードで使わなくなった言葉（翻訳表に残っている）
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

// MARK: - コードの言葉（言葉 → 使っているファイル・日本語既定値ごとのファイル）

var codeKeys: [String: Set<String>] = [:]
var expectedJaByKey: [String: [String: Set<String>]] = [:]
for folder in folders {
    let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    for file in files where file.pathExtension == "stringsdata" {
        guard let data = try? Data(contentsOf: file),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tables = json["tables"] as? [String: [[String: Any]]]
        else {
            FileHandle.standardError.write(Data("*.stringsdata を読めません: \(file.path)\n".utf8))
            exit(2)
        }
        let source = (json["source"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent } ?? file.lastPathComponent
        // 翻訳表は Localizable の 1 つだけを使う
        for entry in tables["Localizable"] ?? [] {
            guard let key = entry["key"] as? String else { continue }
            let ja = (entry["value"] as? String) ?? key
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
func checkUnit(_ unit: [String: Any], label: String) -> String? {
    guard let value = unit["value"] as? String,
          !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        return "\(label) が空です"
    }
    if let state = unit["state"] as? String, state != "translated" {
        return "\(label) が \(state) です"
    }
    return nil
}

/// 文字列内の置換参照（%#@name@）の名前を返す
func substitutionNames(in value: String) -> [String] {
    guard let regex = try? NSRegularExpression(pattern: "%#@([A-Za-z0-9_]+)@") else { return [] }
    let range = NSRange(value.startIndex..<value.endIndex, in: value)
    return regex.matches(in: value, range: range).compactMap { match in
        Range(match.range(at: 1), in: value).map { String(value[$0]) }
    }
}

/// 対象言語の訳にある問題（空配列なら問題なし）
/// stringUnit・variations.plural・substitutions 内の variations.plural の存在する要素すべてを独立して検証する
func translationIssues(_ entry: [String: Any], language: String) -> [String] {
    guard let localizations = entry["localizations"] as? [String: Any],
          let localization = localizations[language] as? [String: Any]
    else { return ["訳がありません"] }

    var issues: [String] = []
    if localization["stringUnit"] == nil && localization["variations"] == nil {
        issues.append("stringUnit も variations もありません")
    }
    var referencedSubstitutions: [String] = []
    if let unit = localization["stringUnit"] as? [String: Any] {
        if let issue = checkUnit(unit, label: "stringUnit") {
            issues.append(issue)
        }
        if let value = unit["value"] as? String {
            referencedSubstitutions.append(contentsOf: substitutionNames(in: value))
        }
    } else if localization["stringUnit"] != nil {
        issues.append("stringUnit の形式が不正です")
    }
    if let variations = localization["variations"] as? [String: Any] {
        if let plural = variations["plural"] as? [String: Any] {
            if plural.isEmpty {
                issues.append("variations.plural が空です")
            }
            for category in plural.keys.sorted() {
                if let item = plural[category] as? [String: Any],
                   let unit = item["stringUnit"] as? [String: Any] {
                    if let issue = checkUnit(unit, label: "variations.plural.\(category)") {
                        issues.append(issue)
                    }
                    if let value = unit["value"] as? String {
                        referencedSubstitutions.append(contentsOf: substitutionNames(in: value))
                    }
                } else {
                    issues.append("variations.plural.\(category) に stringUnit がありません")
                }
            }
        } else {
            issues.append("variations.plural がありません")
        }
    } else if localization["variations"] != nil {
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
            if let subVariations = sub["variations"] as? [String: Any],
               let plural = subVariations["plural"] as? [String: Any] {
                if plural.isEmpty {
                    issues.append("substitutions.\(name).variations.plural が空です")
                }
                for category in plural.keys.sorted() {
                    if let item = plural[category] as? [String: Any],
                       let unit = item["stringUnit"] as? [String: Any] {
                        if let issue = checkUnit(unit, label: "substitutions.\(name).variations.plural.\(category)") {
                            issues.append(issue)
                        }
                    } else {
                        issues.append("substitutions.\(name).variations.plural.\(category) に stringUnit がありません")
                    }
                }
            } else {
                issues.append("substitutions.\(name).variations.plural がありません")
            }
        }
    } else if localization["substitutions"] != nil {
        issues.append("substitutions の形式が不正です")
    }
    for name in Set(referencedSubstitutions).sorted() {
        if substitutions?[name] == nil {
            issues.append("substitutions.\(name) がありません")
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
    if let issue = checkUnit(unit, label: "ja.stringUnit") {
        return issue
    }
    let actual = unit["value"] as! String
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
