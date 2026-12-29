---
title: "agency-agents とは？ Claude Code や Cursor に入れて使う 230 超の専門家エージェント集"
date: 2026-12-14
lastmod: 2026-12-14
slug: "agency-agents-ai-agent-personas"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7688458894"
categories: ["AI/LLM"]
tags: ["claude-code", "サブエージェント", "agent", "Cursor", "Codex"]
---

## はじめに

[agency-agents](https://github.com/msitarzewski/agency-agents)（README 上の名前は「The Agency」）は、フロントエンド開発者・コードレビュアー・グロースハッカー・財務アナリストなど、職種ごとの「専門家ペルソナ」をまとめた OSS のエージェント集です。中身はサブエージェント定義の Markdown で、Claude Code なら `~/.claude/agents/` に置くだけで使えます。ただし全部入れるより、必要な部門に絞るほうが扱いやすくなります。

この記事では、agency-agents の中身、Claude Code などへの入れ方、使うときの注意点をまとめます。

2026 年 12 月 14 日時点で GitHub のスター数は約 17.5 万、フォークは約 2.9 万、ライセンスは MIT です。きっかけは、X で「CEO・弁護士・プログラマーなど 140 以上の専門家エージェントが無料で使える」と紹介されていたことです。そのツイートでは「173 万スター」とされていました。しかし GitHub API で確認した値は 175,234 で、桁が 1 つ違います。エージェント数もツイートの「140+」に対し、README では「230+」と書かれています。

## 用語とプロダクト

| 名前 | 説明 |
|---|---|
| agency-agents | 専門家ペルソナの Markdown ファイルを部門別に集めたリポジトリ（`msitarzewski/agency-agents`） |
| Agency Agents（アプリ） | エージェント一覧を閲覧し、各ツールへワンクリックで入れるデスクトップアプリ（macOS / Linux / Windows） |
| ペルソナ（エージェント） | 1 つの役割を定義した Markdown ファイル。人格・使命・手順・成果物・評価指標を書いたシステムプロンプト |
| 部門（division） | エンジニアリング、デザイン、マーケティングなど、エージェントをまとめたフォルダ |
| サブエージェント | Claude Code で `~/.claude/agents/` に置いた Markdown から作られる専用エージェント |

## 何が入っているのか

リポジトリのトップには部門ごとのフォルダが並んでいます。

| 部門 | 主なエージェントの例 |
|---|---|
| engineering | Frontend Developer、Backend Architect、AI Engineer、DevOps Automator、Code Reviewer |
| design | UI Designer、UX Researcher、Brand Guardian、Whimsy Injector |
| marketing | Growth Hacker、Content Creator、Reddit Community Builder |
| testing | Reality Checker、API Tester |
| security | Penetration Tester、Incident Responder |
| finance | Financial Analyst |
| sales | Outbound Strategist、Deal Strategist、Sales Engineer |
| product | Product Manager、Sprint Prioritizer、Trend Researcher |
| game-development | Game Designer、Unity Architect |
| specialized | Agents Orchestrator、MCP Builder など分類しにくいもの |

ほかに academic、gis、healthcare、paid-media、project-management、research、spatial-computing、support の部門もあります。`strategy` フォルダはエージェントではなく、複数のエージェントを組み合わせて動かすためのプレイブックやランブックの置き場です。

### エージェントファイルの中身

各エージェントは 1 つの Markdown ファイルで、YAML フロントマターと本文からなります。`engineering/engineering-code-reviewer.md` の冒頭は次のとおりです。

```markdown
---
name: Code Reviewer
description: Expert code reviewer who provides constructive, actionable feedback focused on correctness, maintainability, security, and performance — not style preferences.
color: purple
emoji: 👁️
vibe: Reviews code like a mentor, not a gatekeeper. Every comment teaches something.
---

# Code Reviewer Agent

You are **Code Reviewer**, an expert who provides thorough, constructive code reviews. ...
```

本文には、次のような項目が見出しごとに書かれています。

- **Identity & Memory**: 役割と性格
- **Core Mission**: 正しさ、セキュリティ、保守性、性能、テストの 5 観点
- **Critical Rules**: 「具体的に書く」「理由を説明する」「🔴 blocker / 🟡 suggestion / 💭 nit で優先度を付ける」など
- **Review Checklist**: 必ず直すもの・直すべきもの・あればよいものの一覧
- **Review Comment Format**: 指摘コメントの書式例
- **Communication Style**: 要約から入り、次のアクションで締める

「あなたはコードレビュアーです」のような 1 行だけのロール指定ではなく、判断基準や出力形式まで決めてあるのが特徴です。README でも、汎用的なプロンプトテンプレートではなく、成果物と評価指標を持った専門家だと説明しています。自分でサブエージェントを書くときの参考にもなります。

## インストール方法

### 方法 1: デスクトップアプリ（README の推奨）

README で推奨されているのは、デスクトップアプリ [Agency Agents](https://agencyagents.app) です。エージェント一覧を閲覧し、Claude Code、Cursor、Codex、Gemini CLI などに入れられます。Mac では Homebrew でインストールできます。

```bash
brew install --cask msitarzewski/agency-agents/agency-agents
```

### 方法 2: Claude Code にスクリプトで入れる

リポジトリを clone して、付属のスクリプトを実行します。

```bash
git clone https://github.com/msitarzewski/agency-agents.git
cd agency-agents

# 全エージェントを Claude Code に入れる
./scripts/install.sh --tool claude-code

# 1 部門だけ手でコピーする場合
mkdir -p ~/.claude/agents
cp engineering/*.md ~/.claude/agents/
```

Claude Code はフロントマター付きの Markdown をそのままサブエージェントとして読み込みます。変換は不要です。入れたあとは、セッション内で「Code Reviewer エージェントでこの差分をレビューして」のように役割を指定して呼び出します。

#### 部門やエージェントを絞って入れる

全部入れる必要はありません。`install.sh` には絞り込みのオプションがあります。以下はリポジトリのルート（`agency-agents/`）で実行します。

```bash
# 対話式ウィザード（ツールと部門を選ぶ）
./scripts/install.sh

# 部門を指定
./scripts/install.sh --tool claude-code --division engineering,security

# エージェントを個別に指定
./scripts/install.sh --tool cursor --agent frontend-developer,ui-designer

# 部門ごとのエージェント数を確認
./scripts/install.sh --list teams

# 実際には書き込まずに確認（dry run）
./scripts/install.sh --tool opencode --division engineering --dry-run
```

### 方法 3: Claude Code 以外のツール

Cursor や Codex などは、各ツール向けの形式に変換したファイルを入れます。README の手順では `convert.sh` で変換してから `install.sh` を実行します。現行の `install.sh` は、変換済みのファイルがなければ自動で `convert.sh` を実行します。

```bash
# 各ツール向けのファイルを生成
./scripts/convert.sh

# インストール（入っているツールを自動検出して選択画面を出す）
./scripts/install.sh

# ツールを直接指定する例
./scripts/install.sh --tool cursor
./scripts/install.sh --tool codex
./scripts/install.sh --tool gemini-cli
```

README に載っている主な対応ツールと出力先は次のとおりです。

| ツール | 形式 | 出力先 |
|---|---|---|
| Claude Code | `.md` エージェント（変換不要） | `~/.claude/agents/` |
| GitHub Copilot | `.md` エージェント（変換不要） | `~/.github/agents/` と `~/.copilot/agents/` |
| Cursor | `.mdc` ルールファイル | `.cursor/rules/` |
| Codex | TOML のカスタムエージェント | `~/.codex/agents/` |
| Gemini CLI | `.md` エージェント | `~/.gemini/agents/` |
| OpenCode | `.md` エージェント | `.opencode/agents/` |
| Aider | 規約ファイル（Markdown） | `./CONVENTIONS.md` |
| Windsurf | `.windsurfrules` | `./.windsurfrules` |

出力先が `~/` のものはユーザー全体に、`.cursor/rules/` や `./CONVENTIONS.md` のようにプロジェクト内のパスのものはプロジェクト単位で配置されます。このほか Antigravity、OpenClaw、Qwen Code、Kimi Code、Osaurus、Hermes、DeepSeek Harness なども対象に挙がっています。

## 使い方の例

README には、複数のエージェントを組み合わせる「チーム編成」の例が載っています。たとえばスタートアップの MVP 開発なら次の 5 つです。

1. **Frontend Developer**: React アプリを作る
2. **Backend Architect**: API とデータベースを設計する
3. **Growth Hacker**: ユーザー獲得の計画を立てる
4. **Rapid Prototyper**: 短いサイクルで試作を回す
5. **Reality Checker**: リリース前に品質を確かめる

紹介ツイートでは、CEO・マーケティング責任者・財務担当など複数のエージェントを別ウィンドウで立ち上げ、同じ問いを投げて視点の違いを比べる使い方が勧められていました。1 つのモデルに「いろいろな立場から考えて」と頼むより、役割ごとに前提と判断基準を固定するほうがよいと考えられます。論点の違いがはっきり出やすくなるためです。

## 使うときの注意点

### 全部入れると選択肢が多すぎる

Claude Code はサブエージェントの `description` を見て、どれに任せるかを判断します。230 以上のエージェントを一度に入れると候補が多くなり、意図しないエージェントが選ばれやすくなると考えられます。まずは `--division` や `--agent` で、普段の作業に関係する部門だけ入れるのがおすすめです。

README には、OpenCode について次の注意書きもあります。OpenCode は現状約 119 個までしかエージェントを登録できず、超えた分は警告なしに無視されます。そのため `--division` で絞ることが推奨されています（インストーラーは上限を超えそうな場合に警告を出します）。

### ペルソナは専門家の代わりではない

ツイートの投稿者も「ビジネス系の役割は予想以上によく答えるが、専門的な判断は人間が確かめるべき」と書いています。弁護士や財務アナリストのペルソナは、契約条項や数字の読み方を整理するのには便利ですが、法的・財務的な判断そのものを任せるものではありません。

### 中身を読んでから入れる

エージェントファイルはシステムプロンプトとしてそのまま効きます。ツールの使い方や作業の進め方まで指示しているものもあるので、入れる前に一度目を通しましょう。自分のプロジェクトの方針（コーディング規約、レビュー基準など）と合わない部分は、書き換えて使うのが安全です。MIT ライセンスなので、自分用に改変するのは自由です。

## まとめ

- agency-agents は、職種ごとの専門家ペルソナを Markdown で定義した OSS のエージェント集（MIT ライセンス、README 上は 230 以上）
- Claude Code なら `~/.claude/agents/` に置くだけでサブエージェントとして使える。Cursor や Codex などには各ツール向けの形式に変換して入れる
- 全部入れるより、`--division` / `--agent` で必要な部門だけ入れるほうが扱いやすい
- 判断基準や出力形式まで書かれているので、自分でサブエージェントを書くときのお手本としても読む価値がある

## 参考リンク

- [msitarzewski/agency-agents（GitHub）](https://github.com/msitarzewski/agency-agents)
- [Agency Agents アプリ](https://agencyagents.app)
- [紹介ツイート（@SolhawkGo）](https://x.com/solhawkgo/status/2132014386772578331)
