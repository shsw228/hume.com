#!/usr/bin/env node
// 記事原稿の frontmatter とファイル名を検査する。依存なしで動く。
//
// markdownlint は Markdown の書き方を見るが、この配信の仕組みで実際に事故になるのは
// 「スキーマは通るが表示が欠ける」類（description 空・pubDate とファイル名の不一致・
// タグの表記ゆれ）なので、そこをここで潰す。
//
//   node scripts/lint-articles.mjs           # articles/ を全部見る
//   node scripts/lint-articles.mjs a.md b.md # ファイル指定
//
// 終了コードは error があれば 1。warning だけなら 0。

import { readdirSync, readFileSync } from "node:fs";
import { basename, join } from "node:path";

const ARTICLES = "articles";
const REQUIRED = ["title", "description", "pubDate", "tags", "draft"];
const FILENAME = /^(\d{4}-\d{2}-\d{2})-[a-z0-9]+(-[a-z0-9]+)*\.md$/;
const DESCRIPTION_MAX = 160; // OGP と一覧で切られない長さ
const DESCRIPTION_MIN = 20;

const ci = Boolean(process.env.GITHUB_ACTIONS);
const problems = [];

const report = (level, file, line, message) => {
  problems.push({ level, file, line, message });
};

/** frontmatter を行単位で読む。ネストは使わない運用なので YAML パーサは入れない。 */
const parseFrontmatter = (text, file) => {
  const lines = text.split("\n");
  if (lines[0] !== "---") {
    report("error", file, 1, "frontmatter が --- で始まっていません");
    return null;
  }
  const end = lines.indexOf("---", 1);
  if (end === -1) {
    report("error", file, 1, "frontmatter が閉じられていません");
    return null;
  }

  const fields = new Map();
  for (let i = 1; i < end; i += 1) {
    const raw = lines[i];
    if (raw.trim() === "" || raw.trimStart().startsWith("#")) continue;
    // ブロック形式の配列（Web エディタはタグをこの形で書く）は 1 行の [A, B] に寄せて扱う。
    const item = /^\s+-\s*(.*)$/.exec(raw);
    const last = [...fields.values()].at(-1);
    if (item && last && (last.value === "" || last.block)) {
      last.items = [...(last.items ?? []), item[1].replace(/\s+#.*$/, "").trim()];
      last.value = `[${last.items.join(", ")}]`;
      last.block = true;
      continue;
    }
    const match = /^([A-Za-z][\w-]*):\s*(.*)$/.exec(raw);
    if (!match) {
      report("error", file, i + 1, `frontmatter として読めない行: ${raw}`);
      continue;
    }
    // 行末コメントを落とす（値が引用符に入っている場合は触らない）。
    let value = match[2].trim();
    if (!/^["']/.test(value)) value = value.replace(/\s+#.*$/, "").trim();
    fields.set(match[1], { value, line: i + 1 });
  }
  return { fields, bodyStart: end + 1, body: lines.slice(end + 1) };
};

const unquote = (value) =>
  /^(["']).*\1$/.test(value) ? value.slice(1, -1) : value;

const parseTags = (value) => {
  if (!value.startsWith("[") || !value.endsWith("]")) return null;
  const inner = value.slice(1, -1).trim();
  if (inner === "") return [];
  return inner.split(",").map((t) => unquote(t.trim()));
};

const checkArticle = (path, knownTags) => {
  const file = basename(path);
  const text = readFileSync(path, "utf8");

  const nameMatch = FILENAME.exec(file);
  if (!nameMatch) {
    report(
      "error",
      file,
      1,
      "ファイル名は YYYY-MM-DD-slug.md（slug は英小文字・数字・ハイフン）にしてください"
    );
  }

  const parsed = parseFrontmatter(text, file);
  if (!parsed) return;
  const { fields, bodyStart, body } = parsed;

  for (const key of REQUIRED) {
    if (!fields.has(key)) report("error", file, 1, `frontmatter に ${key} がありません`);
  }

  const title = fields.get("title");
  if (title && unquote(title.value) === "") {
    report("error", file, title.line, "title が空です");
  }

  const description = fields.get("description");
  if (description) {
    const summary = unquote(description.value);
    if (summary === "") {
      report("error", file, description.line, "description が空です（OGP と一覧に出ます）");
    } else if (summary.length > DESCRIPTION_MAX) {
      report(
        "warning",
        file,
        description.line,
        `description が ${summary.length} 文字。${DESCRIPTION_MAX} 文字を超えると一覧と OGP で切られます`
      );
    } else if (summary.length < DESCRIPTION_MIN) {
      report("warning", file, description.line, `description が短すぎます（${summary.length} 文字）`);
    }
  }

  const pubDate = fields.get("pubDate");
  if (pubDate) {
    const value = unquote(pubDate.value);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) {
      report("error", file, pubDate.line, `pubDate は YYYY-MM-DD で書いてください: ${value}`);
    } else if (nameMatch && value !== nameMatch[1]) {
      report(
        "error",
        file,
        pubDate.line,
        `pubDate (${value}) がファイル名の日付 (${nameMatch[1]}) と違います`
      );
    }
  }

  const draft = fields.get("draft");
  if (draft && !["true", "false"].includes(draft.value)) {
    report("error", file, draft.line, `draft は true / false のどちらかです: ${draft.value}`);
  }
  if (draft && draft.value === "true") {
    report("notice", file, draft.line, "draft: true のままです（公開されません）");
  }

  const tags = fields.get("tags");
  if (tags) {
    const list = parseTags(tags.value);
    if (list === null) {
      report("error", file, tags.line, "tags は [A, B] か、1 行 1 つの - A 形式で書いてください");
    } else if (list.length === 0) {
      report("error", file, tags.line, "tags が空です");
    } else {
      const seen = new Set();
      for (const tag of list) {
        if (seen.has(tag)) report("error", file, tags.line, `tags に ${tag} が重複しています`);
        seen.add(tag);
        // 大文字小文字だけ違うタグは別のタグページになってしまう。
        const collision = knownTags.get(tag.toLowerCase());
        if (collision && collision !== tag) {
          report(
            "warning",
            file,
            tags.line,
            `タグの表記ゆれ: ${tag} は他の記事では ${collision} です`
          );
        }
      }
    }
  }

  // 本文の H1。frontmatter の title が H1 になるので二重になる。
  let fenced = false;
  body.forEach((line, index) => {
    if (/^\s*(```|~~~)/.test(line)) fenced = !fenced;
    if (fenced) return;
    if (/^#\s/.test(line)) {
      report(
        "error",
        file,
        bodyStart + index + 1,
        "本文に H1 があります。見出しは H2 (##) から始めてください"
      );
    }
  });
};

/** ファイルごとのタグ一覧。表記ゆれ検出の基準に使う。 */
const tagsOf = (path) => {
  const silenced = problems.length;
  const parsed = parseFrontmatter(readFileSync(path, "utf8"), basename(path));
  problems.length = silenced; // 基準作りで出た指摘は捨てる（本検査で改めて出る）
  const tags = parsed?.fields.get("tags");
  return (tags ? parseTags(tags.value) : null) ?? [];
};

const all = readdirSync(ARTICLES)
  .filter((f) => f.endsWith(".md"))
  .map((f) => join(ARTICLES, f));

const targets = process.argv.length > 2 ? process.argv.slice(2) : all;

if (targets.length === 0) {
  console.log("記事がありません。");
  process.exit(0);
}

const tagsByPath = new Map(all.map((path) => [path, tagsOf(path)]));

for (const path of targets) {
  // 基準は「自分以外の記事」。自分のタグと自分を比べても表記ゆれは出ない。
  const known = new Map();
  for (const [other, tags] of tagsByPath) {
    if (other === path) continue;
    for (const tag of tags) {
      if (!known.has(tag.toLowerCase())) known.set(tag.toLowerCase(), tag);
    }
  }
  checkArticle(path, known);
}

for (const { level, file, line, message } of problems) {
  if (ci) {
    console.log(`::${level} file=${ARTICLES}/${file},line=${line}::${message}`);
  } else {
    const mark = level === "error" ? "✗" : level === "warning" ? "!" : "-";
    console.log(`${mark} ${file}:${line} ${message}`);
  }
}

const errors = problems.filter((p) => p.level === "error").length;
const warnings = problems.filter((p) => p.level === "warning").length;
console.log(`\n${targets.length} 記事 / エラー ${errors} / 警告 ${warnings}`);
process.exit(errors > 0 ? 1 : 0);
