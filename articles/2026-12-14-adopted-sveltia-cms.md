---
title: ブログに Web エディタ（Sveltia CMS）を入れた
description: ブラウザから記事を書いて出せるように、GitHub Pages のブログに Sveltia CMS を入れた。認証、下書きの扱い、画像で考えたことを残しておく。
pubDate: 2026-12-14
# updatedDate: 2026-12-14   # 更新したとき任意で入れる
tags: [Astro, Sveltia CMS, GitHub Pages, Cloudflare]
draft: false              # PR をマージすると公開。main に入れても隠したいときだけ true
---

ブログ（このサイト）に Web エディタを入れた。`/admin/` を開いて GitHub でログインすれば、ブラウザだけで記事を書いて PR にして、そのまま公開まで持っていける。中身は [Sveltia CMS](https://github.com/sveltia/sveltia-cms)。

## 背景

このブログは記事と実装でリポジトリを分けていて、記事は `hume.com` に Markdown で置いている。書くときは `make new` で原稿とブランチを作り、`make pr` で PR にする流れ。

これ自体は気に入っているけど、書くたびに手元の環境が要るのが地味に重かった。リポジトリを clone して、依存を入れて、プレビューを立てて……とやっていると、書く前に気力が尽きる。画像も imgur に上げてリンクを貼っていて、これも面倒だった。

なので「ブラウザでログインして、さっと書いて出せる」ものが欲しかった。

## 選んだもの

Git ベースの CMS をいくつか見て、Sveltia CMS にした。

- Decap CMS（旧 Netlify CMS）の後継的な位置づけで、設定ファイルの形もほぼ同じ
- HTML 1 枚と `config.yml` を静的サイトに置くだけで動く。GitHub Pages のままでいい
- 保存ごとに PR を作る editorial workflow がある

ホスト型の Pages CMS も候補だったけど、外部サービスにリポジトリの書き込み権限を渡すのが気になってやめた。

## 認証は GitHub App + Cloudflare Workers

最初は Personal Access Token でログインする形にした。サーバーが要らないので楽だけど、トークンの発行と更新を自分でやる必要がある。

GitHub ログインにするには、OAuth の client secret を持つサーバーがどうしても要る（ブラウザに secret は置けない）。そこで Sveltia 公式の [sveltia-cms-auth](https://github.com/sveltia/sveltia-cms-auth) を Cloudflare Workers に置いた。Worker が関わるのはログインとトークン更新の瞬間だけで、記事のデータは通らない。

ここで OAuth App ではなく GitHub App を使うのがポイントで、

- `hume.com` だけにインストールして、権限も Contents と Pull requests だけに絞れる
- ユーザートークンは 8 時間で切れて、CMS が裏で更新してくれる

OAuth App だと `repo` スコープで全リポジトリに書き込めるトークンになってしまうので、ここは GitHub App 一択だった。

一度ハマったのが、App を登録しただけでインストールしていなかったこと。保存すると `Resource not accessible by integration` が出る。App の設定ページから hume.com にインストールしたら通った。

## 下書きは「マージされていない PR」

editorial workflow では、保存すると `cms/articles/<slug>` ブランチに commit されて draft PR ができる。PR の上で lint とビルドが走って、CMS で「公開」を押すとマージされて deploy される。

困ったのが、frontmatter の `draft` と二重管理になること。PR が未マージなら公開されないのに、`draft: true` のままマージすると「公開したのに出ていない」が起きる。

なので下書きは PR の状態だけで表すことにして、CMS では `draft` を隠して常に `false` で保存するようにした。手元から書くときも同じで、`make new` が作るブランチ名を `cms/articles/<日付>-<slug>` に、`make pr` が作る PR を `sveltia-cms/draft` ラベル付きの draft にした。こうすると手元で書き始めた記事も CMS の下書き一覧に並ぶ。この記事もそうやって出している。

## 画像

CMS で画像をドラッグ＆ドロップすると、`articles/images/<記事のファイル名>/` に WebP で入り、本文からは `./images/...` で参照される。imgur に上げていた古い画像も同じ形に移した。

ひとつ想定外だったのが、Astro がビルド時に Markdown の画像を全部非可逆の WebP に変換し直すこと。CMS がアップロード時に一度変換しているので二重になるし、文字の多いスクショだと元より大きくなる（63KB の可逆 WebP が 572KB になった）。

Astro が変換するのは相対パスの画像だけなので、remark プラグインで `./images/...` を元ファイルを配信する URL に差し替えて、変換させないようにした。幅と高さはプラグインで読み取って付けている。

## まとめ

- Sveltia CMS を `/admin/` に置いて、ブラウザから書いて PR → 公開までできるようにした
- 認証は GitHub App を Workers 上の sveltia-cms-auth で仲介。権限は hume.com だけ
- 下書きは未マージの PR に一本化。手元から出した記事も CMS に並ぶ
- 画像はリポジトリに置いて、Astro には変換させない

あとはこれで実際に書く頻度が上がるかどうか。
