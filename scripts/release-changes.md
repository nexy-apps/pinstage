## この版の変更（0.4.4）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 直したこと

- **「すべてのデスクトップ」に割り当てたアプリで、ウインドウは 1 つなのに、ウインドウバーのアイコンが 2 つ、3 つと増えていくことがあったのを直しました。** 同じウインドウを何度も並べないようにしました。アプリが作ったまま隠しているだけのウインドウも拾いません
- **「すべてのデスクトップ」に割り当てたアプリのウインドウを最小化すると、ウインドウバーの行が出たり消えたりすることがあったのを直しました。** 最小化している間も、行は薄くなって残ります

**English:** Fixed: for an app assigned to All Desktops, the Window Bar could show the same window more and more times. Each window now appears once, and windows the app keeps hidden are no longer picked up. Also fixed: minimizing a window of such an app could make its row flicker in and out; it now stays, dimmed.
