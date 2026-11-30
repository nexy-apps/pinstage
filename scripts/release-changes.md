## この版の変更（0.4.3）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 直したこと

- **ウインドウバーでダブルクリックを続けると、広げる・戻すが余計に切り替わっていたのを直しました。** ダブルクリックを 2 回続けると、広がってから元の大きさに戻ります。前は、広がる・戻る・また広がる、と 3 回切り替わっていました

**English:** Fixed: double-clicking a window in the Window Bar twice in a row toggled filling the Stage three times. It now fills the Stage and then restores the original size, as expected.
