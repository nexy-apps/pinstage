## この版の変更（0.2.3）

<!-- 出すたびに、この版の変更に書き直す（make publish が、リリースの説明の先頭と、アプリの中の更新の画面に入れる） -->

- **「不具合の報告・改善の依頼…」のフォームで、変換中の文字が消えないようにしました。** 日本語などの変換中に、ほかの欄へ移ったり、欄の外をクリックしたり、ほかのウインドウに移ったりすると、変換中の文字が消えることがありました。いまは消えずに確定します。変換中に「送る」を押したときも、確定してから送ります

**English:** Fixed the bug report / feature request form so that text being composed with an input method (such as Japanese) is committed instead of lost when you move to another field, click outside the field, switch windows, or press Send.
