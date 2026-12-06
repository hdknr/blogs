---
title: "Firecrawl"
description: "Web ページを LLM が読みやすい Markdown に変換するサービス。Rust バイナリ 1 本で手元で動く Firecrawl Local と、全機能の Cloud・フル構成のセルフホスト版の使い分け、Cloud に出ていく通信と SSRF 対策の既定値"
date: 2026-12-06
lastmod: 2026-12-06
aliases: ["Firecrawl Local", "firecrawl-local", "Firecrawl Cloud", "firecrawl-mcp"]
related_posts:
  - "/posts/2026/11/firecrawl-local/"
tags: ["Firecrawl", "スクレイピング", "mcp", "rust", "AIエージェント"]
---

## 概要

Firecrawl は、Web ページ（PDF・Office 文書を含む）を LLM が扱いやすい Markdown や構造化データに変換するサービス。AI エージェントに「Web を読む手段」を持たせる用途で使われ、MCP サーバーと SDK が用意されている。2026 年 11 月 18 日に、DB・キュー・コンテナなしで動く単一バイナリの **Firecrawl Local** が加わり、Cloud とフル構成のセルフホスト版の間を埋める選択肢になった。

## 詳細

### 3 つの提供形態

| 形態 | 中身 | 向いている用途 |
|---|---|---|
| Firecrawl Cloud | firecrawl.dev のホスティング版。検索・構造化 JSON・要約・スクリーンショット・ブラウザ操作まで全機能 | 構造化抽出やページ操作を本格的に使う |
| Firecrawl Local | `firecrawl-local` という Rust 製のバイナリ 1 本。scrape・crawl・map・batch scrape を手元で処理 | 個人の AI エージェントにスクレイピングを持たせる、既存の連携コードを手元で試す |
| セルフホスト版 | `apps/api` のフルサーバー。Redis・PostgreSQL・ブラウザサービスを Docker Compose で動かす | 社内インフラで全機能を大規模に運用する |

Firecrawl Local は Cloud と同じ HTML クリーニングのコード（`apps/api/native/src`）をコンパイルしているので、Markdown への変換結果は Cloud と揃う。発表では従来のセルフホスト版より 37 倍速く、メモリは 230 分の 1（待機時 11MB）とされる。リポジトリは主に AGPL-3.0（SDK と一部 UI は MIT）。

### Firecrawl Local の使い方

`cargo install firecrawl-local` で入れる（Rust と C コンパイラが必要）。使い方は 3 通り。

- **CLI**: `scrape`（1 ページ）・`crawl`（サイトを 1 ページ 1 ファイルの Markdown に）・`map`（URL 一覧）。`--format` で `markdown`・`html`・`rawHtml`・`links` を選べる
- **MCP**: `firecrawl-local init` が Claude Code・Claude Desktop・Cursor・Windsurf・Gemini CLI・Codex を探して MCP サーバーとして登録する（書き換え前にバックアップ、`--dry-run` あり）。内部ではループバックのローカル API を立て、npm の `firecrawl-mcp` を向けるので、エージェントから見えるツールは通常の Firecrawl MCP と同じ（Node.js 22 以上が必要）
- **API 互換サーバー**: `firecrawl-local serve` が Firecrawl v2 API を `localhost:3002` で提供する。既存の SDK は `api_url` を差し替えるだけで動き、API キーも要らない。v0・v1 のエンドポイントはない

JavaScript が必要なページは、手元にある Chrome / Chromium でレンダリングする。ブラウザがなければ静的ページだけ取得し、レンダリングが必要な旨の警告を付けて返す。

### 「Local」でも Cloud に出ていくもの

導入前にいちばん押さえるべき線引き。

![Firecrawl Local の処理の振り分けを示す図。scrape・crawl・map・batch scrape と PDF/Office 文書の解析は手元で処理され、検索、手元からは取得できなかったページ、Alexandria のデータプロバイダーは Firecrawl Cloud に送られる。FIRECRAWL_CLOUD=off でクラウドへの送信を止められる](/blogs/images/firecrawl-local-what-runs-where.png)

- **手元で処理**: scrape・crawl・map・batch scrape、PDF・Office 文書の解析
- **Cloud に転送**: 検索（`/v2/search` など他の `/v2`）、手元から取得できなかったページの代理取得（結果に `"source": "firecrawl-cloud"` が付く）、Alexandria（550 以上のデータプロバイダー。`login` が必要）
- **ローカルでは非対応**: 構造化 JSON・要約の形式（警告付きでスキップ）、ブラウザの `actions`、Interact / Agent / Monitor

Cloud への送信は環境変数 `FIRECRAWL_CLOUD` で決まる。既定の `auto` はすべて有効、`search` は検索だけ、`off` は何も送らない（認識できない値も `off` 扱い）。Cloud への呼び出しにはランダムなインストール ID と呼び出し元のツール名が付く。**機密を扱う環境では `FIRECRAWL_CLOUD=off` を明示する**のが基本。

### SSRF とプロンプトインジェクションへの既定値

AI エージェントにスクレイパーを持たせると、悪意あるページの隠し指示で内部 URL を開かされる経路ができる（[プロンプトインジェクション](/blogs/wiki/concepts/prompt-injection/)）。Firecrawl Local の既定は次のとおり。

| モード | localhost・プライベートアドレス |
|---|---|
| `scrape`・`crawl`・`map`・`mcp` | 本人が使う前提で許可。`--public-only` で拒否できる（`map` を除く） |
| `serve` | `127.0.0.1` で待ち受け、`--allow-private` がない限り拒否。別アドレスへのバインドには `--token` が必須 |
| どのモードでも | リンクローカルとクラウドのメタデータアドレス（`169.254.169.254` など）はリダイレクト・DNS 解決後も含めて常に拒否 |

信頼できないサイトを読ませるエージェントでは、MCP を `["mcp", "--public-only"]` で登録する。Chrome はヘッドレス・サンドボックス有効・使い捨てプロファイルで起動し、内部のループバックプロキシがサブリソースや WebSocket まで全接続を検査する。Docker で動かすときは、Chrome のサンドボックスが使うユーザー名前空間を許可した seccomp プロファイル（Playwright 公開のもの）を使い、`seccomp=unconfined` は避ける。

### 使い始めのチェックリスト

1. `cargo install firecrawl-local` → `firecrawl-local init --dry-run` で変更内容を確認
2. 機密データを扱うなら `FIRECRAWL_CLOUD=off`
3. 外部サイトを読ませるなら `--public-only`
4. 構造化 JSON やページ操作が要る処理だけ Cloud を使う

## 関連ページ

- [MCP](/blogs/wiki/concepts/mcp/) — Firecrawl をエージェントにつなぐプロトコル
- [Exa](/blogs/wiki/tools/exa/) — LLM 向けの検索エンジン。「探す」側の道具
- [プロンプトインジェクション](/blogs/wiki/concepts/prompt-injection/) — スクレイパーを持つエージェントの主な脅威
- [Claude Code](/blogs/wiki/tools/claude-code/) — `init` が登録する MCP クライアントの 1 つ
- [AI エージェント](/blogs/wiki/concepts/ai-agent/) — Web 取得をツールとして使う主体

## ソース記事

- [Firecrawl Local：AI エージェントのスクレイピングを手元の Rust バイナリ 1 本で動かす](/blogs/posts/2026/11/firecrawl-local/) — 2026-11-22
