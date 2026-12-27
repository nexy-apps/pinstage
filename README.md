<p align="center">
  <img src="Pinstage/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="128" alt="Pinstage のアイコン">
</p>

<h1 align="center">Pinstage</h1>

<p align="center">
  見たいウインドウだけを、ウインドウセットを作らずにその場で並べて最前面に出せる macOS のメニューバーアプリ
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-PolyForm%20Shield%201.0.0-blue.svg" alt="PolyForm Shield License 1.0.0"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-lightgrey.svg" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6-orange.svg" alt="Swift 6">
</p>

<p align="center">
  <img src="docs/images/hero.png" width="800" alt="画面の左端のウインドウバーに、Safari・メール・Finder・ターミナルのウインドウとウインドウセット「開発」「資料作り」が並び、青い枠の付いた Safari と Finder のウインドウが、ステージに左右に並んでいる様子">
</p>

> [!NOTE]
> **いまは β版です**（最新の版は [Releases](https://github.com/nexy-apps/pinstage/releases) を見てください）。思わぬ不具合があるかもしれません。見つけたら、メニューバーのアイコン →「不具合の報告・改善の依頼…」から教えてください（GitHub のアカウントは要りません）。操作や設定の保存形式は、正式版までに変わることがあります。

> **English:** Pinstage is a macOS menu bar app that lets you pick just the windows you want to see and tile them in front, without first sorting them into groups. A window bar on any edge of the screen lists your windows; click, ⌘-click, or drag them out to bring them to the front and arrange them side by side. Save combinations as window sets and recall them later.
>
> - **Languages:** English and Japanese. By default, Pinstage uses Japanese if your Mac's primary language is Japanese, and English otherwise. You can also choose a language in Settings > General > Language (Pinstage reopens to switch).
> - **Download:** Get `Pinstage-<version>.dmg` from [Releases](https://github.com/nexy-apps/pinstage/releases) and drag Pinstage to Applications. Requires macOS 26 or later (Apple silicon and Intel). After that, Pinstage updates itself from the menu bar.
> - **First launch:** Pinstage is not notarized, so macOS blocks it the first time. Click "Done", then go to System Settings > Privacy & Security and click "Open Anyway". When Pinstage asks for Accessibility permission, turn on Pinstage in System Settings (it's used to move other apps' windows). Screen Recording permission is needed only for thumbnails.
> - **Feedback:** Choose "Report a Bug or Request a Feature…" from the menu bar icon (no GitHub account needed). Reports are posted to [Issues](https://github.com/nexy-apps/pinstage/issues), which are public.

## ステージマネージャとの違い

ステージマネージャでは、ウインドウはどれか 1 つのグループに属します。横に並べて比べるには、先にグループにまとめる必要があり、まとめると元のグループから抜けてしまいます。

Pinstage では、ウインドウバーで選んだウインドウが、そのまま**ステージ**に出て並びます。ウインドウはどのウインドウセットにも縛られません。比べたいウインドウを選ぶだけで並べられ、保存したウインドウセットは変わりません。ステージは、ウインドウを並べる場所で、画面からメニューバー・Dock・ウインドウバーを除いた残りです。

## 使い方

1. **出す**：ウインドウバーの行をクリックすると、そのウインドウだけがステージに出ます。⌘＋クリックすると横に足して、選んだウインドウを並べます（行をウインドウバーの外へドラッグしても足せます）。ステージに出ているウインドウの行には、青い枠が付きます

   <p align="center">
     <img src="docs/images/arrange.gif" width="800" alt="ウインドウバーの Safari の行をクリックするとステージに Safari だけが出て、⌘ を押しながら Finder の行をクリックすると、Finder が横に足されて 2 枚が左右に並ぶ様子">
   </p>

2. **とっておく**：並べた組み合わせは、ウインドウセットの見出しの ＋ から「ウインドウセットとして保存…」すると、並べ方と一緒に保存できます。ウインドウバーのウインドウセットの行をクリックするか、⌃⌥1〜9 で呼び出せます

   <p align="center">
     <img src="docs/images/groups.gif" width="800" alt="Safari と Finder を並べた状態で、ウインドウセットの見出しの ＋ から「ウインドウセットとして保存…」を選ぶとウインドウセット「ウインドウセット 1」が増え、ウインドウセット「開発」の行をクリックすると Safari とメールに切り替わり、⌃⌥3 を押すと保存した Safari と Finder の組み合わせに戻る様子">
   </p>

3. **切り替える**：⌥Tab で、ウインドウスイッチャーが開きます。デスクトップごとにウインドウが並び、選ぶまではデスクトップを切り替えません。スペースか ⌘＋クリックで複数を選んで ↩ を押すと、選んだウインドウをステージに並べます

   <p align="center">
     <img src="docs/images/switcher.gif" width="800" alt="⌥Tab で画面の真ん中にウインドウスイッチャーが開き、Tab でメールへ移ってスペースで選び、Tab でターミナルへ移ってスペースで選び、↩ を押すと閉じて、メールとターミナルがステージに左右に並ぶ様子">
   </p>

## できること

- **ウインドウバー**：画面の端（左・右・上・下）に、いまのデスクトップのウインドウとウインドウセットを並べます。見た目はアイコンの並び・一覧・サムネイルから選べ、「常に出す」「自動で隠す」「常に隠す（⌃⌥S・メニューで出したときだけ出す）」にできます
- **その場で並べる**：クリックでそのウインドウだけを出し、⌘＋クリックかウインドウバーの外へのドラッグで横に足します。ダブルクリックでステージいっぱいに広げ、もう一度ダブルクリックすると元の大きさに戻ります
- **並べ方**：自動・左右・上下・4 分割・6 分割・左を大きく、から選べます。編集画面で、自分の型も作れます
- **ウインドウセット**：組み合わせを並べ方と一緒に保存し、ウインドウバーや ⌃⌥1〜9 で呼び出せます。自分で整えた画面を、位置・大きさごと記録することもできます
- **アプリ一覧**：デスクトップのウインドウバーに並ぶアプリを一覧として登録し、どのデスクトップでも呼び出して揃えられます（起動していないアプリは起動し、ほかのデスクトップのアプリはこのデスクトップへ移します）。メニューバー・「ショートカット」アプリ・URL からも呼び出せます
- **ウインドウスイッチャー**：⌥Tab で、デスクトップごとにウインドウを並べた切り替え画面を開きます。複数を選んで、まとめてステージに並べることもできます。各デスクトップの欄の下に、そのデスクトップのウインドウセットも並び、選ぶと呼び出せます
- **検索**：⌃⌥Space で、ウインドウ名・アプリ名・ウインドウセット名から探せます
- **デスクトップ・ディスプレイごと**：ウインドウバーとステージは、デスクトップ・ディスプレイごとに分かれます。行を別のディスプレイのウインドウバーへドラッグすると、そのディスプレイへ移せます
- **アプリのバッジ**：未読数などの Dock のバッジを、ウインドウバーとウインドウスイッチャーにも出します。アプリ独自のバッジも出せます（[docs/BADGES.md](docs/BADGES.md)）
- **ショートカットと自動化**：ショートカットは設定で割り当て直せます。macOS の「ショートカット」アプリや、`pinstage://` の URL からも操作できます
- **再起動しても残す**：ウインドウセット・型・アプリ一覧・ウインドウの並び順を覚えておきます。ログイン時に起動もできます
- **アップデート**：新しいバージョンを 1 時間に 1 回確認し、メニューバーのアイコンの印とメニューで知らせます（画面には割り込みません）。メニューから、そのまま更新でき、許可も取り直さずに済みます
- **日本語と英語**：初めは「自動」で、Mac のいちばん上の言語が日本語なら日本語、ほかは English で出ます。設定の「一般」→「言語」で、日本語か English を選ぶこともできます（開き直すと切り替わります）

くわしい操作は [docs/USAGE.md](docs/USAGE.md)、くわしい構成は [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)、手で確かめる項目は [docs/TESTING.md](docs/TESTING.md) を見てください。

## ダウンロード

[Releases](https://github.com/nexy-apps/pinstage/releases) から `Pinstage-<バージョン>.dmg` をダウンロードして開き、`Pinstage` を `Applications`（アプリケーションフォルダ）へドラッグしてください（`.zip` もあります。展開して `Pinstage.app` を入れる形で、中身は同じです）。macOS 26 以降で、Intel と Apple Silicon のどちらの Mac でも動きます。

**本物の Pinstage は、この [Releases](https://github.com/nexy-apps/pinstage/releases) からだけ配っています。** ほかの場所で配られているものは、作者が作ったものではありません。

作者が自分で作った証明書（nexy Release Signing）で署名していますが、Apple の公証は受けていないので、初めて開くときに macOS に止められます。「"Pinstage.app"は開いていません」「Apple は、"Pinstage.app"に Mac に損害を与えたり、プライバシーを侵害する可能性のあるマルウェアが含まれていないことを検証できませんでした。」と出て、「ゴミ箱に入れる」と「完了」のボタンが並びます。

次のどちらかで開けます。一度開けば、次からは止められません。

**システム設定から（おすすめ）**

1. 「完了」を押す（「ゴミ箱に入れる」は押さない。押すと、アプリがゴミ箱に移ります）
2. システム設定 →「プライバシーとセキュリティ」を開き、下のほうへスクロールする
3. 「"Pinstage.app"は開いていません…」の横の「このまま開く」を押す
4. パスワードか Touch ID で確認したら、もう一度 Pinstage を開く

**ターミナルから**

1. 「完了」を押す
2. ターミナルで次を実行する

   ```bash
   xattr -dr com.apple.quarantine /Applications/Pinstage.app
   ```

3. Pinstage を開く

開くと「アクセシビリティ」の許可を求められます。システム設定で Pinstage をオンにしてください（ほかのアプリのウインドウを動かす・前に出すために使います）。表示形式を「サムネイル」にしたときだけ、「画面収録」の許可も求められます。

入れたあとは、アプリの中から新しいバージョンに更新できます（メニューバーのアイコン →「アップデートを確認…」。自動でも確認します）。更新のときは、「このまま開く」も、許可の取り直しも要りません。

2026-11 に、アプリの ID と署名を変えて、版を 0.1.0 から出し直しました。それより前の β版（ID `app.pinstage.Pinstage`）からは更新できないので、使っていた場合は、ここから入れ直し、アクセシビリティ（と画面収録）の許可も取り直してください（一覧の古い Pinstage を「−」で消してから、もう一度許可します）。ウインドウセット・登録した型・アプリ一覧は、そのまま引き継がれます。

メニューバーに Pinstage のアイコンが出て（Dock には出ません）、画面の左端にウインドウバーが出ます。macOS のステージマネージャはオフにしてください（オンだと、並べたとおりになりません）。

## ソースからビルド

### 用意するもの

- macOS 26 以降
- Xcode 26 以降
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）

### 手順

```bash
git clone https://github.com/nexy-apps/pinstage.git
cd pinstage
make cert   # 開発用の署名の証明書を作る（最初に 1 回だけ。Mac のログインパスワードを聞かれる）
make setup  # push の前に自動テストを実行する git hooks を有効にする（最初に 1 回だけ）
make run    # ビルドして /Applications/Pinstage Dev.app に置き、起動する
```

自分でビルドしたものは「Pinstage Dev」という名前の開発のビルドです（ID は `app.nexy.Pinstage.dev`、URL スキームは `pinstage-dev://`）。`make run`・`make install` のどちらも、`/Applications/Pinstage Dev.app` に置きます（開発版のアプリはいつも 1 つで、システム設定の許可の一覧にも「Pinstage Dev.app」と出るので、配る版の「Pinstage.app」と見分けられます）。配る版の Pinstage とは別のアプリとして扱われ、更新の確認はしません。ウインドウセット・登録した型・アプリ一覧（`library.json`）は、配る版と同じファイルを使います。

初めて起動すると、アクセシビリティの許可を求められます。ほかのアプリのウインドウを動かすために使います。システム設定 →「プライバシーとセキュリティ」→「アクセシビリティ」で Pinstage Dev をオンにしてください。

表示形式を「サムネイル」にしたとき（ウインドウバー上部の「見た目」ボタンか、メニューバー → 設定… →「ウインドウバー」→「表示形式」）は、画面収録の許可も求められます。許可したあと、Pinstage Dev を開き直してください。

### 署名について

macOS は、アプリが同じものかを「アプリの ID ＋ 署名の証明書」で見分けます。証明書なし（アドホック署名）では、ビルドし直すたびに別のアプリと見なされ、アクセシビリティと画面収録の許可を取り直すことになります。そこで、開発のビルド（`make run`・`make install`・`make update-test`）は、`make cert` で作る開発用の証明書（`nexy Dev Signing`。作者以外は `DEV_CERT="〇〇 Dev Signing"` で自分の名前にできる）で署名します。初めてビルドするときに、codesign が鍵を使ってよいかを聞かれたら「常に許可」を押します。証明書がないと止まって `make cert` を案内します。証明書なしでビルドしたいときだけ、`ADHOC=1` を付けます（例：`make run ADHOC=1`）。

配る版は、作者だけが持つ別の証明書（`nexy Release Signing`）で署名します。この証明書と、更新ファイルの署名の鍵は、ふだんは閉まっている鍵付きのキーチェーン（金庫）に入っていて、`make dist`・`make publish` のときだけ、その場でパスワードを聞いて開けます。

初めてビルドするときに、更新の仕組み（[Sparkle](https://sparkle-project.org)）の配布物を GitHub から取り寄せて、`Vendor/Sparkle` に置きます（ネットワークが要ります。取り寄せたファイルは、決めてある SHA-256 と合うことを確認してから使います）。

| コマンド | すること |
|---|---|
| `make cert` | 開発用の証明書（`nexy Dev Signing`）を作る（最初に一度だけ。作者以外は `DEV_CERT="〇〇 Dev Signing"` で自分の名前にできる） |
| `make setup` | push の前に自動テストを実行する git hooks を有効にする（最初に一度だけ） |
| `make run` | 開発用（Debug。速くビルドできる）にビルドし、動いている Pinstage Dev を終了して、`/Applications/Pinstage Dev.app` に置き換えて起動する（コードを直しては試すときに） |
| `make test` | PinstageCore のテストを動かす |
| `make l10n-check` | 開発用にビルドして、画面の言葉の訳の抜け・既定値との食い違いを確認する（日本語を元にして、英語の訳を [Pinstage/Localizable.xcstrings](Pinstage/Localizable.xcstrings) に書く。言葉を足したり変えたりしたら実行する。英語の画面は、Xcode のスキームの App Language を English にするか、`-AppleLanguages "(en)"` を付けて起動すると見られる） |
| `make install` | 配る版と同じ設定でビルドし、`make run` と同じ `/Applications/Pinstage Dev.app` に入れる（起動はしない。配る版に近い形で動きを確認するときに。配る版の Pinstage とは別のアプリとして並ぶ） |
| `make uninstall` | `/Applications/Pinstage Dev.app` を削除する（`make run`・`make install` のどちらで入れたものも。ウインドウセットと設定は残る） |
| `make dist` | Releases に置く DMG と zip（`dist/Pinstage-<バージョン>.dmg`・`.zip`・`.sha256`）を作る（作者だけ。金庫を開けて、配る版用の証明書で署名する。パスワードを聞かれる） |
| `make publish` | DMG と zip を作り、GitHub に Release（タグ `v<版>`）を作ってアップロードする（作者だけ）。β版は `make publish BETA=1`（タグ `v<版>-beta.1`・プレリリース）。zip に金庫の中の鍵で署名し、版の一覧（`appcast.xml`）を作って、版の一覧の置き場所（[nexy-apps.github.io](https://github.com/nexy-apps/nexy-apps.github.io)）に送る（コミット済みで、GitHub の main と同じ状態からだけ動く） |
| `make update-test` | 更新を、手元で通しで試す（別の ID の試験用アプリ Pinstage UpdateTest を、開発用の証明書で 2 つの版に作り、手元のサーバーから配る。[docs/TESTING.md](docs/TESTING.md)） |
| `make update-test-log` | 更新の試験のあいだの macOS の記録を、`build/update-test/system.log` に書き出す（許可が引き継がれたかの裏取り・うまくいかないときの手がかり） |
| `make stop` | 動いている Pinstage Dev を終了する（何を止めたかを出す。8 秒たっても終わらなければ強制終了する。配る版の Pinstage は止めない） |
| `make preview` | ウインドウバー・編集画面・検索・設定の見た目を、見本のデータで画像に描き出す（`build/preview`。本物の設定は読まない・書き換えない） |
| `make readme-images` | README の見本の画像（`docs/images/`）を作り直す（ウインドウバー・ウインドウスイッチャーの見た目を変えたとき。見本のデータで描くので、画面には何も出ない） |
| `make icon` | アイコンを描き直す（`scripts/make-app-icon.swift` を変えたとき） |

不具合の報告や改善の依頼は、アプリのメニューバーのアイコン →「不具合の報告・改善の依頼…」から送れます（GitHub のアカウントは要りません）。送った内容は [Issues](https://github.com/nexy-apps/pinstage/issues) に届き、返事や経過もそこに書きます。GitHub のアカウントがあれば、Issues に直接書いてもかまいません。

## 必要な許可とプライバシー

- アクセシビリティの許可を、ほかのアプリのウインドウを読む・動かす・前に出すために使います。画面収録の許可は、ウインドウバーとウインドウスイッチャーをサムネイルで表示するときだけ使い、撮った画像は保存も送信もしません
- ネットワークに接続するのは、新しいバージョンの確認と、その更新のダウンロードのとき、それと「不具合の報告・改善の依頼…」で送ったときだけです。接続先は GitHub（版の一覧 `https://nexy-apps.github.io/pinstage/appcast.xml` と、Releases の更新ファイル）で、ウインドウ・ウインドウセット・使い方・Mac の情報は送りません（GitHub には、接続元の IP アドレスと、アプリの名前と版が伝わります）。自動の確認は、設定の「一般」→「アップデートを自動で確認」で止められます
- 「不具合の報告・改善の依頼…」で送ると、書いた内容と、送る前にフォームに表示した情報（Pinstage の版・macOS の版・Mac の種類・アクセシビリティと画面収録の許可・ステージマネージャ・ウインドウバーの位置と出し方と表示形式・初期値から変えた設定・ディスプレイとデスクトップの数・Dock とメニューバーの出し方・ウインドウとウインドウセットと型とアプリ一覧の数）を、中継（`https://feedback.nexy-apps.workers.dev`）を通して [Issues](https://github.com/nexy-apps/pinstage/issues) に送ります。**Issues は公開されます。** 添付した画像は公開されず、作者だけが見られる場所に置きます。ウインドウの題名・アプリ・ウインドウセット・型・デスクトップの名前・メールアドレスは送りません。回数の上限を数えるために、送るたびに同じ、ランダムな ID（このアプリの中で作ったもの）も送ります
- 更新ファイルは、作者の鍵（EdDSA）の署名を確認してから入れます。合わないものは入れません
- ウインドウセット・登録した型・アプリ一覧は、`~/Library/Application Support/Pinstage/library.json` に保存します

## ライセンス

[PolyForm Shield License 1.0.0](LICENSE)

Pinstage のソースコードは公開していますが、オープンソースのライセンスではありません。使う・改変する・配ることはできますが、Pinstage と競合する製品（または、作者が Pinstage を使って提供する製品と競合する製品）を提供するために使うことはできません。正確な条件は、[ライセンスの本文](LICENSE)（英語）を見てください。

アップデートの仕組みには、[Sparkle](https://sparkle-project.org)（MIT ライセンスなど）を使っています。ライセンスの全文は [Pinstage/Licenses/Sparkle.txt](Pinstage/Licenses/Sparkle.txt) にあり、アプリにも同梱しています。
