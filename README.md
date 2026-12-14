# hume.com

[![Lint](https://github.com/shsw228/hume.com/actions/workflows/lint.yml/badge.svg)](https://github.com/shsw228/hume.com/actions/workflows/lint.yml)
[![Deploy](https://github.com/shsw228/hume.com/actions/workflows/deploy.yml/badge.svg)](https://github.com/shsw228/hume.com/actions/workflows/deploy.yml)
![Articles](https://img.shields.io/github/directory-file-count/shsw228/hume.com/articles?type=file&extension=md&label=articles)
![Last commit](https://img.shields.io/github/last-commit/shsw228/hume.com)

技術ブログ（`https://shsw228.github.io/hume.com/`）の記事原稿リポジトリ兼配信元。実装は [shsw228/hume-press](https://github.com/shsw228/hume-press) にある。

## 運用

- `articles/` に Markdown を配置する。ファイル名は `YYYY-MM-DD-slug.md`。
- **記事は PR 経由で入れる。** `main` への直接 push はしない（`main` に入った時点で配信されるため）。
- `main` への push で `deploy.yml` が走り、hume-press を checkout してビルド、GitHub Pages へ配信する。
- 実装側（hume-press）の更新時は hume-press の `dispatch.yml` が `repository_dispatch` を本リポジトリに投げて再ビルドをキックする。

## 記事を書いて出すまで

```sh
make new       # 原稿を生成し cms/articles/<日付>-<slug> ブランチを作る
make preview   # 表示を確認する
make lint      # CI と同じ検査
make pr        # コミット + push + PR 作成
```

`make new` は slug / タイトル / 説明 / タグ / 日付 を順に聞き、`templates/article.md` から `articles/YYYY-MM-DD-slug.md` を作る。

- 日付は Enter で今日。
- 下書きは「PR がマージされていない状態」。マージすると公開される（生成物は `draft: false`）。
- 既存ファイルは上書きしない。`NO_OPEN=1` でエディタ自動起動を、`NO_BRANCH=1` でブランチ作成を抑止。
- `main` にいて作業ツリーが綺麗なときだけブランチを作る。判断が要る状態では作らずに知らせる。
- `make pr` はブランチ名とラベル（`sveltia-cms/draft`）を Web エディタに合わせた draft PR を作るので、CMS の下書き一覧にも出る。続きを CMS で書いて「公開」してよい。CLI からマージするなら先に `gh pr ready`。

## ブラウザから書く

`https://shsw228.github.io/hume.com/admin/` の Web エディタ（[Sveltia CMS](https://github.com/sveltia/sveltia-cms)、設定は hume-press の `public/admin/config.yml`）でも書ける。

- ログインは「Sign In with GitHub」。GitHub App（hume.com だけにインストール、Contents / Pull requests のみ）を、Cloudflare Workers 上の [sveltia-cms-auth](https://github.com/sveltia/sveltia-cms-auth)（`https://sveltia-cms-auth.shsw228.workers.dev`）が仲介する。トークンは 8 時間で失効し自動更新される。
- 保存すると記事ごとに `cms/articles/<slug>` ブランチと PR ができる。ステータスを Ready にして「公開」でマージ。
- 画像はドラッグ＆ドロップで `articles/images/<記事のファイル名>/` に WebP で入り、本文からは `./images/...` で参照される。
- slug（= ファイル名と URL）は作成時にスラッグ欄で `YYYY-MM-DD-英小文字` に直す。タイトルが日本語だと日付だけになる。

## 検査

`make lint` と CI（`lint.yml`）で同じものが走る。

| 見るもの | 中身 |
|---|---|
| `scripts/lint-articles.mjs` | frontmatter の必須項目、`pubDate` とファイル名の一致、description の長さ、タグの重複と表記ゆれ、本文の H1 |
| markdownlint | Markdown の構造。設定は `.markdownlint-cli2.jsonc`（行長と表の体裁は見ない） |
| 実装側でのビルド | hume-press を checkout して `npm run build`。zod スキーマ違反や壊れた記法はここで出る |

`draft: true`（main に入っても表示しない）は指摘として出るが、エラーにはしない。普段は使わない。

## ローカルプレビュー

sibling repo として `../hume-press` が存在することを前提に、Makefile から実装側の dev server を起動できる:

```sh
make preview                # localhost:4321 で起動 + ブラウザ自動オープン
make preview NO_OPEN=1      # ブラウザを開かない
HUME_PRESS=/path/to/hume-press make preview   # 実装側パスを上書き
```

依存が未インストールなら自動で `npm install` を実行する。停止は Ctrl+C。

## frontmatter スキーマ

```yaml
---
title: 記事タイトル
description: 一覧やOGPに使う短い説明
pubDate: 2026-05-27
updatedDate: 2026-05-28   # 任意
tags: [Rust, 競プロ]
draft: false              # true のあいだは公開されない
---
```

## リポジトリ設定

- Settings → Pages → Source を **GitHub Actions** に設定する。
- `main` はブランチ保護済み。PR 必須（承認は不要）で、`markdown` と `build` の 2 つが required status check。管理者はバイパスできるので、詰まったら自分で押し切れる。

## 必要なシークレット

なし（`GITHUB_TOKEN` で配信完結）。実装側 hume-press が本リポジトリにディスパッチを投げる際の PAT は hume-press 側のシークレット。
