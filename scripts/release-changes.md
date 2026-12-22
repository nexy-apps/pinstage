## この版の変更（0.10.1）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

0.10.0 の説明が正しく出ていなかったため、0.10.0 の変更も一緒に載せています。

### 新しいこと

- **グループとグループの間に、アプリを単独で固定できるようにしました。** ウインドウバーでもウインドウスイッチャーでも、アプリをグループの枠のすぐ外（上・間・下）へドラッグすると、線の位置に固定されます。設定の「アプリの並び順」でも、グループと単独で固定したアプリを好きな順に混ぜて並べられます。
- **ドラッグだけで、グループから外す・固定をやめることができます。** 点線の先へ落とすと、固定なしに戻ります。落とす場所が見えていないときは、ドラッグ中だけ下に落とし先が出ます。
- **同じアプリのウインドウを、1 つだけ別のディスプレイへ移せるようにしました。** 「同じアプリのウインドウをまとめる」がオンでも、別のディスプレイのウインドウバーへドラッグすると、つかんだウインドウだけが移ります。

### 変えたこと

- **幅の狭いウインドウバーで、ドラッグ中に下へ出る落とし先を分かりやすくしました。** 枠の上に「ここへ」と見出しを付け、グループの名前を長く見せるようにしました。
- **並び順の呼び名を分かりやすくしました。** 「グループ未所属」を「単独で固定」に、「未固定」を「固定なし」に変えました。いまの並び順は、同じ見た目のまま引き継ぎます。
- **同じアプリのウインドウを、ディスプレイごとにまとめるようにしました。** 片方のウインドウバーで並べ替えても、もう片方の並びは変わりません。

### 直したこと

- **ウインドウスイッチャーで固定をやめたアプリが、線の位置に並ぶようにしました。** これまでは、固定なしのウインドウの前後へ落としても、線とは違う位置に並ぶことがありました。

**English:** In a narrow Window Bar, the drop targets shown at the bottom while dragging now have a “Drop here” heading and show more of each group's name. The 0.10.0 notes were not shown correctly, so here are its changes too: drag an app just outside a group frame in the Window Bar or Window Switcher to fix it on its own between groups, or mix groups and individual apps in any order in Settings. Drag an app past the dashed divider to make it “Not Fixed” again. Dragging a window to another display's Window Bar now moves only that window, even when windows of the same app are grouped. Windows of the same app are now grouped per display, so reordering one bar no longer changes the other. Apps dropped among “Not Fixed” windows in the Window Switcher now land at the insertion line.
