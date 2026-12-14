#!/usr/bin/env bash
#
# 書いた記事を PR にする。
#
#   scripts/submit-article.sh      # または make pr
#
# cms/articles/<日付>-<slug> ブランチにいることを前提に、未コミットの記事をコミットして push し、
# draft PR を作る。既に PR があれば何もしない（追記は普通に commit + push すればいい）。
# ブランチ名とラベルを Web エディタ（Sveltia CMS）に合わせているので、CMS の下書き一覧に出る。
#
# lint は Makefile 側（make pr）で先に走らせている。CI でも同じものが走る。

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

command -v gh >/dev/null 2>&1 || { echo "gh コマンドが要ります。" >&2; exit 1; }

BRANCH="$(git branch --show-current)"
case "$BRANCH" in
  cms/articles/*) ;;
  *)
    echo "cms/articles/<日付>-<slug> ブランチで実行してください（今は ${BRANCH}）。" >&2
    echo "make new でブランチごと作れます。" >&2
    exit 1
    ;;
esac

# 対象の記事を特定する。main との差分と、まだコミットしていない分の両方。
git fetch --quiet origin main
ARTICLES="$(
  {
    git diff --name-only origin/main...HEAD -- articles/
    git status --porcelain articles/ | awk '{print $NF}'
  } | sort -u | grep -E '^articles/.*\.md$' || true
)"

if [ -z "$ARTICLES" ]; then
  echo "articles/ に変更がありません。" >&2
  exit 1
fi

COUNT="$(printf '%s\n' "$ARTICLES" | wc -l | tr -d ' ')"

# frontmatter の title を PR のタイトルに使う。複数あるならブランチ名で代用する。
if [ "$COUNT" = "1" ]; then
  TITLE="$(awk '/^title: /{sub(/^title: /,""); print; exit}' "$ARTICLES")"
else
  TITLE="${BRANCH#cms/articles/}"
fi

if [ -n "$(git status --porcelain articles/)" ]; then
  git add articles/
  git commit -m "[docs] ${TITLE} の記事を追加"
  echo "コミットしました。"
fi

git push -u origin "$BRANCH"

if gh pr view "$BRANCH" >/dev/null 2>&1; then
  echo "PR は既にあります: $(gh pr view "$BRANCH" --json url --jq .url)"
  exit 0
fi

DRAFTS="$(printf '%s\n' "$ARTICLES" | xargs grep -l '^draft: true' 2>/dev/null || true)"
LIST="$(printf '%s\n' "$ARTICLES" | sed 's/^/- `/; s/$/`/')"
BODY=$(printf '%s\n' \
  "## 記事" \
  "" \
  "$LIST" \
  "" \
  "## 確認" \
  "" \
  "- [ ] \`make preview\` で表示を見た" \
  "" \
  "${DRAFTS:+> draft: true のまま入っている記事があります（マージしても配信されません）。}")

gh pr create --base main --head "$BRANCH" --draft --label sveltia-cms/draft --title "[docs] ${TITLE}" --body "$BODY"
