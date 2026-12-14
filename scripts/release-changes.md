## この版の変更（0.8.0）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 新しいこと

- **ウインドウバーから直接アプリをグループ化し、グループごと並べ替えられるようにしました。** 右クリックの「アプリグループに入れる」や ⌘＋クリックで複数選んだアプリのドラッグ＆ドロップでグループを作成・追加できます。グループ化したアプリは角丸の枠と見出しでまとまり、見出しのドラッグでグループごと順番を動かせます
- **ウインドウスイッチャーでもアプリグループと固定順を連動させました。** 「デスクトップ別」「まとめて表示」のどちらでもバーと同じ順に並び、アプリグループを枠付きで表示します。アイコン・サムネイル表示ではグループ枠と未登録アプリを横並びでコンパクトに詰め、スイッチャー内からもドラッグ＆ドロップでウインドウやグループの順番を変更できます

### 変えたこと

- **未登録アプリとの境目を、控えめな点線仕切りに統一しました。** ウインドウバーとウインドウスイッチャーのすべての表示形式で、ふだんは文字のない静かな点線にし、ドラッグ中だけ「未固定」の案内を出します。グループ未所属の上に入っていた区切り線も取り除きました
- **設定の「アプリの並び順」を独立したタブに分けました。** 「ウインドウバー」タブの縦幅をすっきりさせ、グループやアプリの固定順を広い一覧で編集できるようにしました

**English:** Create and manage app groups directly from the Window Bar via the context menu or multi-select drag and drop, with framed group cards and whole-group reordering. The Window Switcher now follows the same fixed app order and group framing in a compact horizontal flow layout with in-switcher drag reordering. Replaced unregistered-app labels with a quiet Dock-style dashed divider (highlighting while dragging) across all view modes, and moved App Order into its own Settings tab.
