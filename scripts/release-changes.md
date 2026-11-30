## この版の変更（0.4.2）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 変えたこと

- **ウインドウバーで何個か選んだあと、並べたウインドウの 1 つを使い始めると、そのウインドウだけが選ばれるようにしました。** Finder と同じ動きです。ウインドウは動きません。前は、並べた組み合わせの中のウインドウなら、選択はそのままでした
- **ウインドウバーの何もない所をクリックすると、複数の選択が解け、いま使っているウインドウだけが選ばれるようにしました。** ⌘ を押しながらのクリックでは解けません

### 直したこと

- **ダブルクリックで広げたウインドウが、ほかのウインドウを出して戻ってくると、広げた状態ではなくなっていたのを直しました。** もう一度ダブルクリックするまで、そのウインドウだけを出すとステージいっぱいに広がります。⌘＋クリックなどでほかのウインドウと一緒に並べたときは、広げた状態が終わります

**English:** In the Window Bar, when you start using one of several arranged windows, only that window is now selected, just like in Finder (the windows don't move). Clicking an empty area of the Window Bar now also clears a multiple selection and selects only the window you're using (⌘-click doesn't). Fixed: a window you double-clicked to fill the Stage lost that state after you showed another window and came back. It now stays filled whenever it's shown alone until you double-click it again; arranging it together with other windows ends it.
