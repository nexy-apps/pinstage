#!/bin/bash
# 版の一覧（appcast.xml）を作る（make publish・make update-test が呼ぶ）。
#
# Sparkle の道具（generate_appcast）が、更新ファイル（zip）に EdDSA の鍵で署名し、zip の中のアプリから版を読み、
# この版の変更（Markdown）を埋め込んで、appcast.xml を書き出す。載せるのは、いちばん新しい版だけ（Sparkle が見るのは、それで足りる）。
#
# 更新の画面の説明は、日本語と英語を出し分ける（Pin シリーズの決まり 16 の節）。この版の変更の「**English:**」の行から後ろを英語の説明に、
# その前を日本語の説明にして、それぞれ xml:lang を付けて載せる。アプリの側の Sparkle が、使う人の言語に合うほうを選ぶ
# （日本語・英語のどちらにも合わない人には英語）。「**English:**」の行がなければ、全文を 1 つの説明として載せる（言語を問わず出る）。
#
# 使い方: make-appcast.sh <更新ファイル.zip> <この版の変更.md> <ダウンロード元の URL の頭> <書き出す appcast.xml>
#   環境変数 SPARKLE_KEY_FILE: 秘密鍵のファイル（make update-test の試験用の鍵）
#   環境変数 SPARKLE_ACCOUNT: キーチェーンの中の鍵のアカウント名（make publish は、金庫の中の nexy-release）
#   どちらもなければ、Sparkle の道具の既定のアカウントの鍵を使う
set -euo pipefail

ZIP="$1"
NOTES="$2"
URL_PREFIX="$3"
OUTPUT="$4"
BIN="Vendor/Sparkle/bin"

STAGE="$(mktemp -d)"
trap 'rm -rf "${STAGE}"' EXIT

NAME="$(basename "${ZIP}" .zip)"
cp "${ZIP}" "${STAGE}/${NAME}.zip"
# この版の変更から、HTML のコメント（書き方の覚え書き）の行を除いて、zip と同じ名前で置く（generate_appcast が、同じ名前の .md を拾う）。
# 「**English:**」の行があれば、その前（日本語）だけを置き、後ろ（英語）は別のファイルにして、版の一覧を作ったあとで足す
CLEAN_NOTES="${STAGE}/notes.md"
grep -v '^<!--.*-->$' "${NOTES}" > "${CLEAN_NOTES}"
ENGLISH_LINE="$(grep -n '^\*\*English:\*\*' "${CLEAN_NOTES}" | head -n 1 | cut -d: -f1 || true)"
ENGLISH_FILE=""
if [ -n "${ENGLISH_LINE}" ]; then
  head -n "$((ENGLISH_LINE - 1))" "${CLEAN_NOTES}" > "${STAGE}/${NAME}.md"
  # 見出しの版は、日本語の見出し「## この版の変更（0.1.9）」から取る
  VERSION_TEXT="$(sed -n 's/^## この版の変更（\(.*\)）.*$/\1/p' "${CLEAN_NOTES}" | head -n 1)"
  ENGLISH_FILE="${STAGE}/english.md"
  {
    if [ -n "${VERSION_TEXT}" ]; then echo "## What’s New in ${VERSION_TEXT}"; else echo "## What’s New"; fi
    echo
    tail -n "+${ENGLISH_LINE}" "${CLEAN_NOTES}" | sed '1s/^\*\*English:\*\* *//'
  } > "${ENGLISH_FILE}"
  if grep -q ']]>' "${ENGLISH_FILE}"; then
    echo "英語の説明に「]]>」があると、版の一覧に埋め込めません。" >&2
    exit 1
  fi
else
  cp "${CLEAN_NOTES}" "${STAGE}/${NAME}.md"
fi

KEY_ARGS=()
if [ -n "${SPARKLE_KEY_FILE:-}" ]; then
  KEY_ARGS=(--ed-key-file "${SPARKLE_KEY_FILE}")
elif [ -n "${SPARKLE_ACCOUNT:-}" ]; then
  KEY_ARGS=(--account "${SPARKLE_ACCOUNT}")
fi

# macOS の bash（3.2）は、空の配列をそのまま展開すると止まるので、あるときだけ展開する
"${BIN}/generate_appcast" ${KEY_ARGS[@]+"${KEY_ARGS[@]}"} \
  --download-url-prefix "${URL_PREFIX}" --embed-release-notes --link "https://github.com/nexy-apps/pinstage" \
  -o "${STAGE}/appcast.xml" "${STAGE}"

# 英語の説明を足す（generate_appcast が埋め込んだ日本語の説明に xml:lang="ja" を付け、そのすぐ後ろに xml:lang="en" の説明を置く）
if [ -n "${ENGLISH_FILE}" ]; then
  awk -v english="${ENGLISH_FILE}" '
    !done && /<description sparkle:format="markdown">/ {
      # 英語の説明も、日本語の説明と同じ字下げで置く
      match($0, /^[ ]*/)
      indent = substr($0, 1, RLENGTH)
      sub(/<description sparkle:format="markdown">/, "<description xml:lang=\"ja\" sparkle:format=\"markdown\">")
    }
    { print }
    !done && /\]\]><\/description>/ {
      printf "%s<description xml:lang=\"en\" sparkle:format=\"markdown\"><![CDATA[", indent
      while ((getline line < english) > 0) print line
      print "]]></description>"
      done = 1
    }
  ' "${STAGE}/appcast.xml" > "${STAGE}/appcast-localized.xml"
  if ! grep -q '<description xml:lang="ja"' "${STAGE}/appcast-localized.xml" || ! grep -q '<description xml:lang="en"' "${STAGE}/appcast-localized.xml"; then
    echo "appcast.xml に、日本語と英語の説明を入れられませんでした。" >&2
    exit 1
  fi
  mv "${STAGE}/appcast-localized.xml" "${STAGE}/appcast.xml"
fi

# 署名とダウンロード元が入ったことを確かめてから、書き出す
if ! grep -q 'sparkle:edSignature="' "${STAGE}/appcast.xml" || ! grep -q "url=\"${URL_PREFIX}${NAME}.zip\"" "${STAGE}/appcast.xml"; then
  echo "appcast.xml に、署名かダウンロード元が入りませんでした。" >&2
  exit 1
fi
cp "${STAGE}/appcast.xml" "${OUTPUT}"
echo "版の一覧を書き出しました: ${OUTPUT}"
