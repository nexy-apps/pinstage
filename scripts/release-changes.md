## この版の変更（0.5.1）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 直したこと

- **ウインドウスイッチャーで、グループ名やアプリ一覧の名前だけが合うときも、検索結果を表示します。** グループだけが合うときは Enter でも呼び出せます
- **× で閉じても隠れるだけのウインドウが、検索やすばやい ⌥Tab の候補に残るのを直しました。** 外したディスプレイのステージの印も、スイッチャーには出なくなります
- **アプリ一覧でウインドウを連れてくるときは、Dock の割り当てを変える直前に行き先を確かめます。** 待っている間に別のデスクトップに移っていたら、そのアプリの移動を中止します
- **検索・ウインドウスイッチャー・アプリ一覧の表示や、キーボードでの操作をそろえました。** ウインドウバーなどの操作ボタンに VoiceOver 用の名前も補いました

**English:** The Window Switcher now shows results that match only a group or App Set name. Windows that merely hide when closed no longer appear in search or interrupt a quick Option-Tab. The switcher no longer marks windows as staged on a disconnected display. App Sets recheck the destination before using the Dock to move windows. Panel appearance, keyboard handling, and VoiceOver labels are more consistent.
