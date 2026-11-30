## この版の変更（0.4.0）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 新しいこと

- **ウインドウスイッチャーで、グループを選んで呼び出せるようにしました。** 「デスクトップ別」では各デスクトップの欄のいちばん下に、そのデスクトップのウインドウバーに並ぶグループを、ウインドウとは分けて並べます。矢印キー・Tab で選んで ↩ かクリックで呼び出します。いま見ていないデスクトップのグループなら、先にそのデスクトップへ移ります。設定の「ウインドウスイッチャー」→「グループを表示」か、スイッチャーの右上のボタンで隠せます
- **ウインドウスイッチャーで、⌘＋クリックでもウインドウを選べるようにしました。** スペースと同じく ✓ が付き、↩ で選んだウインドウをまとめてステージに並べます
- **グループの右クリックの「並べ方」に「新しい型…」を足しました。** 型を作って保存すると、そのままそのグループの並べ方になります

### 変えたこと

- **ウインドウスイッチャーの下の「ステージ」を、並べたいウインドウを集める所にしました。** ウインドウを落とすと ✓ が付き、スイッチャーは開いたままです。続けて落とすか ⌘＋クリック・スペースで足して、↩ でまとめて並べます。選んだウインドウは「ステージ」の右にアイコンで並び、押すと外せます。一覧の何もない所をクリックすると、Finder と同じくすべて外れます。前は、落とすたびにそのウインドウだけを並べて閉じていました
- **ウインドウスイッチャーの下の帯から、グループを外しました。** ウインドウをグループに足すときは、各デスクトップの欄のグループに落とします
- **ウインドウスイッチャーの大きさの初期値を「小」にしました。** 大きさを一度でも変えた人は、そのままです

**English:** The Window Switcher now lists your groups at the bottom of each desktop's section, so you can pick and recall a group from the keyboard (hide them in Settings or with the button at the top right). You can now ⌘-click windows in the Window Switcher to check them, like pressing space. The Stage at the bottom of the Window Switcher now collects windows: dropping a window checks it and keeps the switcher open, checked windows appear as icons next to the Stage (click one to uncheck it, or click an empty area to uncheck all), and ↩ arranges them all. Groups were removed from the bottom bar; drop windows onto a group in a desktop's section instead. The Window Switcher's default size is now Small. A group's Layout menu now has "New Layout…", which creates a layout and applies it to the group.
