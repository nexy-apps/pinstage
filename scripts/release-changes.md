## この版の変更（0.5.0）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->
<!-- 書き方は Pin シリーズで共通（共通のノート「Pinシリーズの決まり」の 7 の節）：小見出しは「新しいこと → 変えたこと → 直したこと」のうちあるものだけ。各行は「**一言。** くわしい説明」。最後に **English:** で変更だけを短く（この行から後ろは、英語の人のアプリの更新の画面にも出る）。更新のしかた・「設定は残る」は書かない（release-notes.md にある） -->

### 新しいこと

- **デスクトップで使うアプリを「アプリ一覧」として登録し、どのデスクトップでも呼び出せるようにしました。** ウインドウバーのデスクトップのボタンの右クリック →「このデスクトップのアプリ一覧を登録…」で、そのデスクトップのウインドウバーに並ぶアプリを、名前を付けて覚えます。「アプリ一覧を呼び出す」で選ぶと、起動していないアプリは起動し、ほかのデスクトップで開いているアプリは Dock の「割り当て先」を使って連れてきます（そのアプリのウインドウは全部移ります）。一覧にないアプリはそのまま残します
- **アプリ一覧の画面を足しました。** 右クリックかメニューバーのメニューの「アプリ一覧を開く…」で、登録した一覧をカード（名前と、中身のアプリのアイコン・名前）で並べた画面が開きます。矢印キーと ↩・クリックで呼び出し、カードの右クリックで上書き・名前の変更・削除ができます。右クリックとメニューバーのメニューでも、一覧の名前の下に中身のアプリの名前が出ます
- **ウインドウスイッチャーにアプリ一覧を並べました。** 各デスクトップの欄のいちばん下に、中身のアプリのアイコンだけの札で並び、押すとそのデスクトップにアプリを揃えます。設定の「ウインドウスイッチャー」→「アプリ一覧を表示」で隠せます
- **アプリ一覧は、メニューバーのアイコンのメニュー・「ショートカット」アプリ・`pinstage://apps/名前` の URL からも呼び出せます。** ポインタのあるディスプレイの、いま見ているデスクトップに揃えます
- **揃えられなかったアプリは、理由ごとに分けて知らせます。** Dock で割り当て先を決めてあるアプリ（「すべてのデスクトップ」を含む）は、元の割り当てを変えないよう連れてきません

### 直したこと

- **ウインドウスイッチャーの幅が狭いとき、上の見出しや下の操作の案内がはみ出し、表示が崩れることがあったのを直しました。** 入りきらないときは、題・確定方法の切り替え・案内の一部を省きます

**English:** New: App Sets. Save the apps shown in a desktop's Window Bar as a named set (right-click a desktop button in the Window Bar), then recall it on any desktop: Pinstage launches apps that aren't running and brings apps open on other desktops using the Dock's "Assign To" option. Browse and recall sets in the new App Sets panel, from the menu bar, from the Window Switcher (shown at the bottom of each desktop; can be hidden in Settings), from Shortcuts, or with `pinstage://apps/name`. Apps that couldn't be brought are listed by reason. Fixed: the Window Switcher's header and key hints could overflow and break the layout when the panel was narrow.
