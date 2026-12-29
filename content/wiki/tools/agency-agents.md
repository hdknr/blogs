---
title: "agency-agents（The Agency）"
description: "職種ごとの専門家ペルソナを Markdown のサブエージェント定義として部門別に集めた OSS。Claude Code・Cursor・Codex などに入れて使う 230 超のエージェント集"
date: 2026-12-16
lastmod: 2026-12-16
aliases: ["agency-agents", "The Agency", "Agency Agents", "msitarzewski/agency-agents", "専門家ペルソナ"]
related_posts:
  - "/posts/2026/12/agency-agents-ai-agent-personas/"
tags: ["claude-code", "サブエージェント", "agent", "Cursor", "Codex"]
---

## 概要

agency-agents（README 上の名前は「The Agency」、msitarzewski/agency-agents、MIT）は、フロントエンド開発者・コードレビュアー・グロースハッカー・財務アナリストなど職種ごとの「専門家ペルソナ」を集めたエージェント集。中身は YAML フロントマター付きの Markdown で、Claude Code なら `~/.claude/agents/` に置くだけでサブエージェントとして読み込まれる。README 上は 230 以上（2026 年 12 月時点でスター約 17.5 万）。紹介ツイートの「173 万スター」「140+」は実際の値と食い違っていたので、数字は一次情報で確かめたい。

## 詳細

### 構成

- 部門（division）ごとのフォルダ: engineering・design・marketing・testing・security・finance・sales・product・game-development・specialized ほか、academic・healthcare・support など
- `strategy` フォルダはエージェントではなく、複数エージェントを組み合わせて動かすプレイブック・ランブックの置き場
- 各ファイルは「あなたはコードレビュアーです」の 1 行ではなく、Identity・Core Mission・Critical Rules・チェックリスト・出力書式・Communication Style まで書き込んだシステムプロンプト。例えば Code Reviewer は正しさ・セキュリティ・保守性・性能・テストの 5 観点と、blocker / suggestion / nit の優先度付けを持つ。README は「汎用のプロンプトテンプレートではなく、成果物と評価指標を持った専門家」と説明しており、自前のサブエージェントを書くときのお手本にもなる

### 入れ方

| 方法 | 内容 |
|---|---|
| デスクトップアプリ（README の推奨） | Agency Agents アプリで一覧を見てワンクリックで各ツールへ。Mac は Homebrew cask で入る |
| `scripts/install.sh` | `--tool claude-code` で全部、`--division engineering,security` で部門、`--agent` で個別に指定。`--list teams`・`--dry-run` もある。引数なしは対話式ウィザード |
| 手でコピー | `engineering/*.md` などを `~/.claude/agents/` へ |

Claude Code と GitHub Copilot は変換不要。Cursor（`.mdc` ルール）・Codex（TOML のカスタムエージェント）・Gemini CLI・OpenCode・Aider（`CONVENTIONS.md`）・Windsurf などは `convert.sh` で各形式に変換して入れる（現行の `install.sh` は未変換なら自動で変換する）。出力先が `~/` 配下ならユーザー全体、`.cursor/rules/` のようなプロジェクト内パスならプロジェクト単位になる。

### 使い方の例

- README の「チーム編成」例: MVP 開発なら Frontend Developer・Backend Architect・Growth Hacker・Rapid Prototyper・Reality Checker の 5 体を組み合わせる
- CEO・マーケティング責任者・財務担当などを別ウィンドウで立て、同じ問いを投げて視点の違いを比べる。1 つのモデルに「いろいろな立場で」と頼むより、役割ごとに前提と判断基準を固定したほうが論点の違いが出やすい

### 注意点

- **全部入れない** — Claude Code はサブエージェントの `description` を見て委譲先を選ぶので、候補が多すぎると意図しないエージェントが選ばれやすくなる。`--division` / `--agent` で普段の作業に関係する部門に絞る。OpenCode は約 119 個までしか登録できず、超過分は警告なしに無視される
- **ペルソナは専門家の代わりではない** — 弁護士や財務アナリストのペルソナは論点整理には便利だが、法的・財務的な判断そのものは人が確かめる
- **中身を読んでから入れる** — ファイルはシステムプロンプトとしてそのまま効き、ツールの使い方や作業手順まで指示しているものもある。自分の規約やレビュー基準と合わない部分は書き換えて使う（MIT なので改変は自由）

## 関連ページ

- [マルチエージェント調整パターン](/blogs/wiki/concepts/multi-agent-coordination-patterns/) — 役割別エージェントを組み合わせるときの構成
- [エージェントスキルの設計原則](/blogs/wiki/concepts/agent-skill-design/) — 発火の予測可能性（description が多すぎると選択がぶれる）
- [AI エージェント](/blogs/wiki/concepts/ai-agent/)
- [Claude Code](/blogs/wiki/tools/claude-code/) — サブエージェントの読み込み先

## ソース記事

- [agency-agents とは？ Claude Code や Cursor に入れて使う 230 超の専門家エージェント集](/blogs/posts/2026/12/agency-agents-ai-agent-personas/) — 2026-12-14
