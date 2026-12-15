# Pinstage 開発の決まり

## 構成・姉妹アプリとの統一
- 同じ作者の姉妹アプリ `pinshelf`・`pinshot` の構成と書き方に合わせる（Swift 6・macOS 26・XcodeGen の `project.yml`・`Makefile`・UI 非依存ロジックは `PinstageCore` Swift パッケージ・日本語の `README.md` と `docs/ARCHITECTURE.md` / `docs/TESTING.md`）。
- 新しい仕組み（設定画面・アイコン・配布など）を足すときは、先に `pinshelf` の該当実装を参照してそろえる。

## 禁止事項（他アプリ・作業環境アプリ名）
- コード・コメント・文書・テストの見本値・コミットメッセージ・PR・リリースノートに、ほかのアプリ・競合アプリ・AI の作業環境アプリの名前や環境変数名を書かない。
- 例外: macOS の標準アプリ・機能（Safari・Finder・ステージマネージャ等）、機能・開発で使う外部ライブラリやツール（Sparkle・Xcode・GitHub 等）、同じ作者の Pin シリーズ（Pinshelf・Pinshot）、コミットの `Co-Authored-By`。
- AI の作業環境は「AI の作業環境（砂場）」と書き、例示は一般名、テストの見本 ID は `com.example.…` を使う。コミット・push 前に差分に禁止名が入っていないか読み直す。

## ID・署名・配布
- 共通ノート「Pinシリーズの決まり.html」に従う。
- アプリ ID: 配る版 `app.nexy.Pinstage`、開発 `app.nexy.Pinstage.dev`（`Pinstage Dev`・`pinstage-dev://`）、更新試験 `app.nexy.Pinstage.updatetest`（`pinstage-updatetest://`）。
- 証明書は 2 本で運用: 開発用 `nexy Dev Signing`（ログインキーチェーン）、配る版用 `nexy Release Signing` と Sparkle 更新鍵は鍵付きキーチェーン（金庫。詳細は共通ノート「Pinシリーズの決まり.html」参照）で管理する。版の一覧は `https://nexy-apps.github.io/pinstage/appcast.xml`、Release は `nexy-apps/pinstage`。
- **AI は金庫に触れない（読むだけの `security` コマンドも実行しない）**。アドホック署名は `ADHOC=1` のときのみ。`make dist`・`make publish` は利用者のターミナルで実行する。

## AI の作業環境（砂場）でのビルド・テスト・検証
- ビルド: 開発用証明書（`nexy Dev Signing`）を使う場合は `/usr/bin/make build XCODEBUILD_FLAGS='OTHER_SWIFT_FLAGS=-disable-sandbox'`、仮署名（ad-hoc）でビルド確認するときは `build/DerivedData` を上書きしないよう `/usr/bin/make build ADHOC=1 DERIVED_DATA=build/SandboxDerivedData XCODEBUILD_FLAGS='OTHER_SWIFT_FLAGS=-disable-sandbox'` を使う（`Makefile` 自体は砂場用に書き換えない）。
- **砂場の ad-hoc ビルドは必ず `build/SandboxDerivedData` に作る（`build/DerivedData` を上書きしない）**: `build/DerivedData` を仮署名で上書きすると、利用者の `Pinstage Dev` 署名アプリが壊れて画面収録・アクセシビリティ許可が外れる。直接 `xcodebuild` する場合は `export CLANG_MODULE_CACHE_PATH="$TMPDIR/pinstage-clang-cache"`、`xcodegen generate` のあと `-derivedDataPath build/SandboxDerivedData CODE_SIGN_IDENTITY="-" OTHER_SWIFT_FLAGS='$(inherited) -Xfrontend -disable-sandbox'` を使う。
- テスト: `/usr/bin/make test`（砂場用フラグ込み）。パッケージ単体は `cd PinstageCore && swift test --disable-sandbox`。
- `make dist` の DMG 作成（`diskutil image`）は砂場で失敗する（署名・zip までは確認可）。起動（`open`・`make run`）は利用者へ依頼する。
- 外部パッケージ（`FeedbackKit` 等）の `exactVersion` を上げると砂場では SPM の取り寄せが止まりやすいため、利用者のターミナルで一度 `make build` してもらうのが確実。
- **プレビュー画像と画素比較による見た目検証**:
  - ビューを触る変更（リファクタ・共通化等）は、変更前後のプレビュー画像を Debug 実行ファイルで `$TMPDIR/pinstage-preview/` に描き出し、画素比較で崩れがないか確かめる（`--render-strip-preview "<PNG>" <見た目> <幅> <場面> <辺>`・`--render-view-preview "<PNG>" <groupEditor|layoutEditor|search|layouts>`。`Pinstage/Strip/StripPreview.swift`）。
  - 小サイズのアプリアイコン部分は描画ごとに 40〜100 画素・差 2〜3 の揺れが出るため許容する。ドラッグ中・ホバー中・メニュー内は画像に出ないため利用者へ実機確認を依頼する。
- **動きの不具合調査**: Debug ビルドは `~/Library/Logs/Pinstage/desktops.log` にデスクトップ切替の記録を書くため、最初にこれを確認する。必要に応じて `$TMPDIR` に小さな実験プログラムを書いて切り分ける（添付動画の中身を見られない場合は先に伝える）。

## デスクトップ操作・アプリ一覧（AppSet）の技術前提
- 起動中アプリを別デスクトップへ移す操作はウィンドウ単位ではできず、Dock メニューの「割り当て先 → このデスクトップ」による**アプリ単位のみ**。
- Dock メニューを押した直後に開き直すと閉じかけに触れて失敗するため、**0.6 秒待ってから開き直す**。
- 複数ディスプレイ環境ではメニューの ✓ 表示と実態がずれることがあるため、割り当て確認は `com.apple.spaces` の `app-bindings` で行う。

## Git・PR
- 本家は `nexy-apps/pinstage`。PR 作成・マージ・Release では常に `--repo nexy-apps/pinstage` を渡す。
- PR マージ時は必ず `--delete-branch` を付け、取り込み方（`--rebase`・`--squash`・`--merge`）は PR ごとに判断する（マージ後は `git pull`）。
- 積み重ねた PR は、先を取り込む前に次の PR の向き先を `gh pr edit <次> --base main` で `main` に変えておき、`--merge` で取り込む（`--delete-branch` で元ブランチが消えると後続 PR が閉じるため）。
- 砂場での `git push -u` は `.git/config` へ書けず upstream が記録されないため、`gh pr create --head <ブランチ>` を使う。
