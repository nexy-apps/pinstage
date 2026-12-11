## この版の変更（0.6.0）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 新しいこと

- **ウインドウバーの出し方に「常に隠す」を足しました。** 画面の端にポインタを寄せても出さず、⌃⌥S かメニューで出したときだけ出します（ポインタを一度ウインドウバーに入れて離すと隠れます）。ステージは画面いっぱいになります。メニューバーのアイコンか、設定の「ウインドウバー」→「出し方」で選べます

### 直したこと

- **新しいウインドウを開いていないのに、同じアプリのアイコンがウインドウバーに 2 つ並ぶことがある問題に手を入れました。** アプリが裏で使う透明なウインドウは並べず、同じウインドウを 2 回数えないようにしました

**English:** Added an “Always hide” option for the Window Bar: it never appears at the screen edge and shows only when you press Control-Option-S or use the menu. Addressed an app’s icon sometimes appearing twice in the Window Bar even though no new window was opened.
