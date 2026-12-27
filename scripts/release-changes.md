## この版の変更（0.10.2）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 変えたこと

- **画面全体の日本語と英語の表現を見直しました。** 設定画面・ウインドウバー・ウインドウスイッチャー・編集画面・ダイアログ・「ショートカット」アプリ連携の言葉を自然な表現に整え、ウインドウの数え方を「枚」、アプリとウインドウセットの数え方を「個」に統一しました。macOS の設定名も「ログイン項目と機能拡張」に合わせています。
- **登録した型の仮の名前を「並べ方の型 1」に変えました。** これまでの「マイ型 1」など保存済みの名前はそのまま残り、新しく作るときも既存の番号と重なりません。

### 直したこと

- **名前を入れずにウインドウセットを保存したとき、仮の名前が「グループ 1」になっていたのを直しました。** 「ウインドウセット 1」と付くようになります。
- **型の編集画面で名前を空にして保存したとき、番号なしの「並べ方の型」になっていたのを直しました。** ウインドウセットの編集画面と同じく、開いたときの名前を保ちます。

**English:** Polished wording across Settings, the Window Bar, the Window Switcher, editors, dialogs, and Shortcuts actions, and updated the Login Items reference to “Login Items & Extensions”. Renamed the default custom layout prefix to “並べ方の型 1” in Japanese (“Layout 1” in English) while keeping existing saved names and numbering. Fixed the default window set name in Japanese (“ウインドウセット 1” instead of “グループ 1”) and preserved a layout's previous name when saved with an empty name field.
