#!/bin/bash
# 版の一覧（appcast.xml）を、置き場所のリポジトリ（nexy-apps.github.io）に送る（make publish が呼ぶ）。
#
# 置き場所は Pin シリーズの 3 つのアプリで共有する。make publish は初めに置き場所を取ってきてから、ビルドと署名に
# 数分かけるので、その間にほかのアプリが送っていると、そのまま送ると「手元が古い」と断られて止まる
# （Release は出たのに版の一覧が古いまま、になる。2026-11 に 2 回起きた）。
# そこで、送る直前に置き場所の最新を取り直し、その上にこのアプリの版の一覧だけを置き直してから送る。
# 断られたら（その間にまた誰かが送ったら）、取り直しからやり直す（3 回まで）。
# 各アプリは自分のフォルダのファイルしか書き換えないので、置き直しで中身がぶつかることはない。
#
# 使い方: push-appcast.sh <置き場所の作業フォルダ> <版の一覧のファイル（作業フォルダからの場所）> <コミットの説明>
# 途中で止まったときは、同じ引数でもう一度流せばよい（作業フォルダの版の一覧を、そのまま置き直して送る）。
#
# 変数のすぐ後ろに全角の文字を続けるときは、${NAME} と波かっこで囲む（create-signing-cert.sh と同じ理由）。
set -euo pipefail

SITE="$1"
FILE="$2"
MESSAGE="$3"

# 作った版の一覧を控える（取り直すと、作業フォルダのファイルは置き場所の中身に戻るため）
SAVED="$(mktemp)"
trap 'rm -f "${SAVED}"' EXIT
cp "${SITE}/${FILE}" "${SAVED}"

for attempt in 1 2 3; do
  # 置き場所の最新に、main のブランチごと合わせる（ブランチから外れた状態で送り損ねないように）
  git -C "${SITE}" fetch -q --depth 1 origin main
  git -C "${SITE}" checkout -q -f --no-track -B main origin/main
  cp "${SAVED}" "${SITE}/${FILE}"
  git -C "${SITE}" add "${FILE}"
  if git -C "${SITE}" diff --cached --quiet; then
    echo "版の一覧（${FILE}）は、置き場所のものと同じです。送るものはありません。"
    exit 0
  fi
  git -C "${SITE}" commit -q -m "${MESSAGE}" -- "${FILE}"
  if git -C "${SITE}" push -q origin main; then
    exit 0
  fi
  echo "版の一覧を送れませんでした（${attempt} 回目。ほかのアプリが先に送った可能性があります）。取り直して、もう一度送ります。" >&2
  sleep 3
done

echo "版の一覧を送れませんでした。Release はもう出ているので、少し待ってから、次をもう一度流してください:" >&2
echo "  $0 \"${SITE}\" \"${FILE}\" \"${MESSAGE}\"" >&2
exit 1
