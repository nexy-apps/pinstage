## この版の変更（0.3.1）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 新しいこと

- **ウインドウバーのダブルクリックで広げたウインドウを、もう一度ダブルクリックすると元の大きさに戻るようにしました。** 広げたあとにウインドウを動かしたり大きさを変えたりしていたら、戻さずにもう一度広げます
- **ウインドウスイッチャーで、すべてのデスクトップに割り当てたウインドウを、いま見ていないデスクトップの欄から選ぶと、そのデスクトップへ移るようにしました。** 前は、いまのデスクトップのまま前に出ていました。行き先のデスクトップにほかのウインドウがなくても移ります

### 変えたこと

- **ウインドウスイッチャーの「デスクトップ別」の並び順を、いつも同じにしました。** 前は、いま見ているデスクトップが先頭に来るので、開くたびに並びが変わっていました。いま見ているデスクトップは、色の付いた枠と「現在」の印で示します
- **ウインドウスイッチャーを開いたとき、いま使っているウインドウが選ばれているようにしました。** すべてのデスクトップに割り当てたウインドウなら、いま見ているデスクトップの欄の行が選ばれます。すばやく ⌥Tab を押して離すと、これまでどおり 1 つ前のウインドウに戻ります

**English:** Double-clicking a window in the Window Bar now toggles: double-click again to restore the size it had before it filled the Stage. In the Window Switcher, choosing a window assigned to all desktops from another desktop's section now switches to that desktop. The Window Switcher now keeps desktops in the same order every time and highlights the current desktop with a colored frame and a "Current" badge, and it opens with the window you are using selected (a quick ⌥Tab still returns to the previous window).
