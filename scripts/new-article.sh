#!/usr/bin/env bash
#
# 新しい記事の原稿を templates/article.md から対話形式で生成する。
#
# 使い方:
#   scripts/new-article.sh
#
# 実行すると slug / タイトル / 説明 / タグ / 日付 を順に聞くので、
# 入力すると articles/YYYY-MM-DD-<slug>.md が生成される。
#
# - 日付は Enter で今日。
# - 既存ファイルは上書きしない。
# - macOS なら生成後にエディタ（$EDITOR、無ければ open）で開く。開かない場合は NO_OPEN=1。

set -euo pipefail

# リポジトリルート（このスクリプトの1つ上）を基準にする
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPLATE="$ROOT/templates/article.md"
ARTICLES_DIR="$ROOT/articles"

[ -f "$TEMPLATE" ] || { echo "テンプレートが見つかりません: $TEMPLATE" >&2; exit 1; }
[ -t 0 ] || { echo "対話入力できる端末で実行してください。" >&2; exit 1; }

# 必須項目を、妥当な値が入るまで繰り返し聞く
SLUG=""
while :; do
  read -r -p "slug（英小文字・数字・ハイフン、例: rust-async-basics）: " SLUG
  if printf '%s' "$SLUG" | grep -Eq '^[a-z0-9][a-z0-9-]*$'; then break; fi
  echo "  → 英小文字・数字・ハイフンで入力してください。"
done

read -r -p "タイトル: " TITLE
read -r -p "説明（一覧やOGPに使う短い文）: " DESCRIPTION
read -r -p "タグ（カンマ区切り、例: Rust, async）: " TAGS

TODAY="$(date +%Y-%m-%d)"
DATE=""
while :; do
  read -r -p "日付 [YYYY-MM-DD, Enter=${TODAY}]: " DATE
  DATE="${DATE:-$TODAY}"
  if printf '%s' "$DATE" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'; then break; fi
  echo "  → YYYY-MM-DD 形式で入力してください。"
done

OUT="$ARTICLES_DIR/${DATE}-${SLUG}.md"
if [ -e "$OUT" ]; then
  echo "既に存在します（上書きしません）: $OUT" >&2
  exit 1
fi

# 未入力のプレースホルダは埋めやすいよう TODO を残す
[ -n "$TITLE" ]       || TITLE="TODO: タイトル"
[ -n "$DESCRIPTION" ] || DESCRIPTION="TODO: 一覧やOGPに使う短い説明"

# awk でプレースホルダを安全に置換（sed のエスケープ問題を避ける）
mkdir -p "$ARTICLES_DIR"
awk -v title="$TITLE" -v desc="$DESCRIPTION" -v date="$DATE" -v tags="$TAGS" '
{
  gsub(/\{\{TITLE\}\}/, title)
  gsub(/\{\{DESCRIPTION\}\}/, desc)
  gsub(/\{\{DATE\}\}/, date)
  gsub(/\{\{TAGS\}\}/, tags)
  print
}' "$TEMPLATE" > "$OUT"

echo "作成しました: $OUT"

# 記事は PR 経由で入れるので、原稿と同時に作業ブランチも作る（NO_BRANCH=1 で抑止）。
# main にいて、かつ作業ツリーが綺麗なときだけ。判断が要る状況では触らない。
# ブランチ名は Web エディタ（Sveltia CMS）の下書きと同じ形にして、CMS の下書き一覧にも出す。
if [ "${NO_BRANCH:-0}" != "1" ] && command -v git >/dev/null 2>&1; then
  BRANCH="cms/articles/${DATE}-${SLUG}"
  CURRENT="$(git -C "$ROOT" branch --show-current 2>/dev/null || true)"
  if [ "$CURRENT" != "main" ]; then
    echo "ブランチは作りませんでした（main ではなく ${CURRENT} にいます）。"
  elif [ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no)" ]; then
    echo "ブランチは作りませんでした（コミットしていない変更があります）。"
  elif git -C "$ROOT" show-ref --quiet "refs/heads/${BRANCH}"; then
    echo "ブランチは作りませんでした（${BRANCH} が既にあります）。"
  else
    git -C "$ROOT" switch -c "$BRANCH" >/dev/null
    echo "ブランチを作りました: ${BRANCH}"
  fi
fi

# エディタで開く（NO_OPEN=1 で抑止）
if [ "${NO_OPEN:-0}" != "1" ]; then
  if [ -n "${EDITOR:-}" ]; then
    "$EDITOR" "$OUT" || true
  elif command -v open >/dev/null 2>&1; then
    open "$OUT" || true
  fi
fi
