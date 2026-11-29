## この版の変更（0.3.0）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 新しいこと

- **英語の画面で使えるようにしました。** Mac のいちばん上の言語が日本語なら日本語、それ以外なら英語で出ます。メニュー・設定・ウインドウバー・ウインドウスイッチャー・検索・編集画面のほか、不具合の報告・改善の依頼のフォームと、「ショートカット」アプリの操作も英語になります
- **設定で画面の言語を選べるようにしました。** 設定の「一般」→「言語」で、「自動」「日本語」「English」から選べます。変えると、選んだ言語で「開き直す」の案内が出て、押すとその言語で開き直します（ウインドウバー・グループ・ウインドウの並び順はそのまま残ります）

### 変えたこと

- **名前を入れずに保存したグループ・型の仮の名前を、画面の言語に合わせるようにしました。** 英語の画面では「Group 1」「My Layout 1」のようになります。すでに付いている名前は、そのまま残ります

### 直したこと

- **アイコンの並びのウインドウバーで、タイルの間が大きく空いたり、同じアプリのまとまりの枠が途中で欠けたりすることがあったのを直しました。** ウインドウを開け閉めしたり、並べ替えたりしたあとに起きていました
- **ソースからビルドするときの `make stop` の知らせで、pid が文字化けしていたのを直しました。**

**English:** Pinstage is now available in English. It uses Japanese if your Mac's primary language is Japanese, and English otherwise — including the bug report / feature request form and the Shortcuts app actions. You can also choose the language in Settings > General > Language; click "Reopen" to switch (your Window Bar, groups, and window order are kept). Groups and layouts saved without a name are now named in the interface language ("Group 1", "My Layout 1"); existing names are kept. Fixed large gaps and broken outlines that could appear in the Window Bar's icon grid after opening, closing, or reordering windows.
