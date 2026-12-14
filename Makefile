# 記事プレビュー用 Makefile
# sibling repo として hume-press (実装側) があることを前提に、その dev server を
# このリポジトリの articles/ を読み込ませて起動する。
#
# 使い方:
#   make preview          # localhost:4321 で dev server 起動 + ブラウザ自動オープン
#   make preview NO_OPEN=1 # ブラウザを開かない
#   HUME_PRESS=/path/to/hume-press make preview  # 実装側のパスを上書き
#   make new              # 対話形式で記事を生成し cms/articles/<日付>-<slug> ブランチを作る
#   make lint             # frontmatter と Markdown を検査（CI と同じもの）
#   make pr               # lint → コミット → push → PR 作成

HUME_COM   := $(CURDIR)
HUME_PRESS ?= $(HUME_COM)/../hume-press
ASTRO_ARGS := $(if $(NO_OPEN),,--open)

# CI (.github/workflows/lint.yml, deploy.yml) と同じ版を使う。上げるときは全部直す。
MARKDOWNLINT := markdownlint-cli2@0.23.2

.DEFAULT_GOAL := preview

.PHONY: preview deps new lint pr

preview: deps
	cd $(HUME_PRESS) && ARTICLES_DIR=$(HUME_COM)/articles npm run dev -- $(ASTRO_ARGS)

# 新しい記事の原稿を対話形式で生成する。
new:
	@$(HUME_COM)/scripts/new-article.sh

# CI で走るものと同じ。frontmatter が先（こちらの方が指摘が具体的）。
lint:
	@node $(HUME_COM)/scripts/lint-articles.mjs
	@npx --yes $(MARKDOWNLINT)

# 記事を PR にする。lint が落ちたらここで止まる。
pr: lint
	@$(HUME_COM)/scripts/submit-article.sh

deps:
	@if [ ! -d $(HUME_PRESS) ]; then \
		echo "hume-press not found at $(HUME_PRESS)"; \
		echo "ghq get github.com/shsw228/hume-press でクローンするか、HUME_PRESS=/path/to/hume-press で指定してください。"; \
		exit 1; \
	fi
	@if [ ! -d $(HUME_PRESS)/node_modules ]; then \
		echo "Installing hume-press dependencies..."; \
		cd $(HUME_PRESS) && npm install; \
	fi
