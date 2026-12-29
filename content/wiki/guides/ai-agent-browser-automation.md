---
title: "AI エージェントのブラウザ操作"
description: "Playwright MCP・CLI・Claude in Chrome・Firefox MCP・Safari MCP の使い分けと、任意コード実行を防ぐ権限設定"
date: 2026-12-29
lastmod: 2026-12-29
aliases: ["ブラウザ操作", "ブラウザ自動化", "Playwright MCP", "Playwright CLI", "playwright-cli", "Claude in Chrome", "Firefox MCP", "Safari MCP", "browser_run_code_unsafe"]
related_posts:
  - "/posts/2026/12/ai-agent-browser-automation/"
tags: ["claude-code", "playwright", "mcp", "ブラウザ自動化", "security"]
---

## 概要

Claude Code などの AI エージェントにブラウザを操作させる手段は、**どのブラウザのどのログイン状態を触らせるか**と、**トークン消費と安全性をどう管理するか**で選ぶ。Web ページは信頼できない入力なので、手段を問わず、危険な操作はエージェントの外側（権限ルールと人の承認）で止める。

## 詳細

### 手段の使い分け

| 状況 | 手段 | 要点 |
|---|---|---|
| 普段の Chrome のログイン状態が必要 | Claude in Chrome | `claude --chrome` で起動。Anthropic の有料プランが必要で、API キー認証・Bedrock などの外部プロバイダー・WSL は非対応 |
| 手順が固まっていて毎回同じ | Playwright スクリプト | 実行時に LLM を呼ばないので、トークンを使わず CI に載る |
| シェルを使えるエージェントで反復する | Playwright CLI | ツール定義やページ構造をコンテキストに常駐させない |
| ページ構造を見ながら探索する | Playwright MCP | 操作のたびにページ構造が返るため、遷移が増えるとトークンを消費する |
| 実物の Firefox を操作する | Firefox MCP（Mozilla） | Firefox 153 以降 |
| 実物の Safari を操作する | Safari MCP サーバー（Apple） | Safari 27 以降に内蔵。用途は動作確認とデバッグ |

- Claude Code はツール検索が標準で有効なので、MCP の**ツール定義**による消費は抑えられる。残る差は、操作ごとに返る**ページ構造**の分
- Playwright が動かす Firefox と WebKit は独自の変更を加えたもので、市販版の Firefox や Safari は操作できない
- Claude in Chrome の対応ブラウザは、公式ページ同士で説明が食い違う（2026-12-29 時点）。Claude Code のドキュメントは Edge や Brave なども挙げるが、拡張機能のヘルプは Chrome 以外を対象外とする。確実なのは Google Chrome

### 登録コマンド

```bash
# Playwright MCP
claude mcp add playwright -- npx @playwright/mcp@latest

# Playwright CLI（Claude Code 用のスキルも入れる）
npm install -g @playwright/cli@latest
playwright-cli install --skills=claude

# Firefox MCP
claude mcp add firefox -- npx @mozilla/firefox-mcp@latest

# Safari MCP（先に Safari の設定で開発者向け機能と外部エージェントを許可する）
claude mcp add safari-mcp -- "/usr/bin/safaridriver" --mcp
```

### 任意コード実行を拒否する

Playwright MCP の `browser_run_code_unsafe` は、公式が「RCE 相当」と説明するツールだが、**標準のツール群に含まれている**。追加オプションで有効になるものではないので、明示的に拒否する。

CLI にも同じ働きの `run-code` がある。CLI のスキルは `playwright-cli` と `npx playwright` を事前に許可しているため、`npx` 経由も含めて拒否する。

```json
{
  "permissions": {
    "deny": [
      "mcp__playwright__browser_run_code_unsafe",
      "Bash(playwright-cli run-code *)",
      "Bash(playwright-cli * run-code *)",
      "Bash(npx *playwright* run-code *)"
    ]
  }
}
```

`Bash(...)` のルールはコマンドの文字列を見るだけなので、フルパスでの呼び出しなどには一致しない。外部サイトを触るなら、クリック・入力・アップロード・ページ内 JavaScript の実行も `ask` に入れる。

### 境界と誤操作対策を混同しない

- Playwright MCP は**セキュリティ境界ではない**と公式が明言している。ページに誘導されたツール呼び出しを止めるのは MCP クライアントの役割
- `--allowed-origins` と `--blocked-origins` はモデルの誤操作対策で、攻撃は防げない。リダイレクトにも効かない
- 送金・削除・外部送信などの取り消せない操作は、人が承認する

### プロファイルの分離

- 銀行・決済・医療などにログインしたプロファイルは触らせず、専用プロファイルを使う
- Playwright MCP の永続プロファイルは、同時に 1 つのブラウザからしか使えない。並列実行では `--isolated` か、別々の `--user-data-dir` を指定する。CLI は `-s=名前` でセッションを分ける
- Firefox MCP は `--connect-existing` で起動中の Firefox にも接続できるが、Mozilla は普段のプロファイルで使わないよう警告している

## 関連ページ

- [プロンプトインジェクション](/blogs/wiki/concepts/prompt-injection/) — ページ内の文章が指示として実行される攻撃と、その防御
- [MCP](/blogs/wiki/concepts/mcp/) — Playwright MCP などが使う共通プロトコル
- [Claude Code](/blogs/wiki/tools/claude-code/) — 権限ルールとツール検索を備えたクライアント
- [AI エージェントのシークレット管理](/blogs/wiki/guides/ai-agent-secret-management/) — 侵害されたときの被害を小さくする
- [Firecrawl](/blogs/wiki/tools/firecrawl/) — 操作ではなく、ページ内容の取得が目的の場合
- [プロパティベーステスト](/blogs/wiki/concepts/property-based-testing/) — Playwright と Hypothesis で画面のモンキーテストをする

## ソース記事

- [AI エージェントにブラウザを操作させる方法：Playwright MCP・CLI・Claude in Chrome の選び方と安全設定](/blogs/posts/2026/12/ai-agent-browser-automation/) — 2026-12-29
