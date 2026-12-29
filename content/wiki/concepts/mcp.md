---
title: "MCP (Model Context Protocol)"
description: "LLM が外部ツール・データベースと通信するためのオープンプロトコル"
date: 2026-04-06
lastmod: 2026-12-29
aliases: ["MCP", "Model Context Protocol"]
related_posts:
  - "/posts/2026/03/openclaw-claude-code-setup/"
  - "/posts/2026/03/sd-202604/"
  - "/posts/2026/08/digital-agency-mcp-ai-ready-data/"
  - "/posts/2026/11/ai-native-data-platform-lightdash-mcp/"
  - "/posts/2026/11/nvidia-auto-ontology/"
  - "/posts/2026/11/data-chatbot-and-data-platform/"
  - "/posts/2026/12/aws-context-ga/"
  - "/posts/2026/12/m365-copilot-chat-external-mcp/"
  - "/posts/2026/12/ai-agent-browser-automation/"
tags: ["mcp", "protocol", "agent", "integration"]
---

## 概要

Anthropic が主導する、AI モデルと外部システムの連携のためのオープンプロトコル。Claude Code、Cursor など主要 AI ツールで採用が進み、AWS、GitHub、Google Workspace など主要プラットフォームが MCP Server を公開。

## 特徴

- ベンダーロックインを避けた相互運用性
- ツール定義の標準化（JSON Schema ベース）
- サブミリ秒レイテンシでの動作

## AI-ready なデータ公開への応用

デジタル庁の行政手続 MCP サーバー（約 75,000 件）は、**LLM に検索・集計条件の指定だけを任せ、算術はサーバー側で実行する** 設計を採る。`dataset.yaml` による意味定義、Parquet 採用、ファジーマッチの適用範囲の限定がポイント。

詳細: [AI-ready データ設計](/blogs/wiki/concepts/ai-ready-data/)

## データ分析基盤の入口としての MCP サーバー

データ基盤で MCP サーバーを作るときの設計の要点。

- **認証はユーザー単位の OAuth** — AI が見られる範囲を、その人が BI で見られる範囲に揃える（PKSHA の Lightdash 向け自前 MCP サーバー）
- **品質はサーバー側で担保** — URL や SQL のような間違えると困るものは LLM に作らせずツールが返す。巨大な応答は LLM 向けに絞り、存在しないフィールドには候補を返して 1 往復で自己修正させる
- **機微な値は返さない** — PII テーブルを参照するクエリは件数・URL・SQL だけを返し、中身は人が自分の権限で確認する
- **読み取り専用のツールに限る** — NVIDIA Auto Ontology の MCP サーバーは `check_answerable`・`ask_question` など読み取り専用ツールだけを持ち、呼び出しはサインインしたユーザーの権限で動く
- **既製の MCP サーバー** — dbt Labs の dbt MCP サーバー、Lightdash の組み込み MCP（Enterprise）など。データ照会チャットボットでは、定型分析の経路をこうした BI / dbt の MCP サーバーに任せる

詳細: [AI ネイティブなデータ分析基盤](/blogs/wiki/concepts/ai-native-data-platform/)、[NVIDIA Auto Ontology](/blogs/wiki/tools/nvidia-auto-ontology/)

## リモート MCP サーバーの認証方式の食い違い

リモートの MCP サーバーは、サーバー側とクライアント側で対応する認証方式が揃っているとは限らない。[AWS Context](/blogs/wiki/tools/aws-context/) の MCP エンドポイントは **AWS SigV4 署名**を求めるが、Claude API の MCP connector はベアラートークン、Managed Agents の vault は OAuth と静的ベアラーしか扱えない。

- **ローカルのクライアント**（Claude Code・Kiro など）: 署名用のローカルプロキシ（`mcp-proxy-for-aws`）を stdio の MCP サーバーとして登録し、手元の AWS 認証情報で署名させる
- **クラウドのクライアント**: 間にゲートウェイ（AgentCore Gateway など）を置き、受け口を OAuth（JWT）で認証して送信先へ署名し直す。ただしサーバーから見える権限はゲートウェイのロールになり、「問い合わせたユーザーの権限で絞る」性質が失われる。受け口がインターネットに公開される点、トークン更新を誰が持つか、長い処理のタイムアウトも設計に入る
- **アプリ側で呼ぶ**: アプリが利用者の権限でサーバーを呼び、結果をツールの実行結果として LLM に渡す。ユーザーごとの権限が要るならこれが素直

## 業務アプリの AI に自社の MCP サーバーをつなぐ

Microsoft 365 の Copilot チャットには、Copilot Studio・宣言型エージェント・フェデレーテッド コネクタの 3 つの方法でつなげる（2026 年 12 月 23 日時点の文書調査）。サーバーを作る側に共通する要件は次のとおり。

- クラウドから呼ばれるので、インターネットから HTTPS で届くエンドポイントが基本。通信は Streamable HTTP にする（Copilot Studio は SSE をサポートしない）
- 利用者ごとに見せるデータを変えるなら、共有の API キーではなく OAuth 2.0 の認可コードフロー。**作った人以外のアカウントで、その人自身のデータが返るか**を確かめる
- IdP が動的なクライアント登録に対応するとは限らない（Entra ID は非対応）。静的な登録も用意する
- 読み取り専用のツールには `readOnlyHint: true` を付ける。書き込みツールの承認の既定はクライアントによって違う
- ツールは名前と説明で選ばれるので、何を返すかを業務の言葉で短く書く

詳細: [Microsoft 365 Copilot](/blogs/wiki/tools/m365-copilot/)

## ローカルの MCP サーバーは安全の境界ではない

ブラウザを操作する Playwright MCP は、自身をセキュリティ境界ではないと明言し、ツールを実行してよいかの確認をクライアント側に委ねている。標準のツール群に任意コード実行（`browser_run_code_unsafe`）が含まれることもあるので、**サーバーを登録するときは、標準で有効なツールの一覧を確かめ、危険なものをクライアントの deny ルールで拒否する**。

ツール定義によるコンテキストの消費は、Claude Code では標準で有効なツール検索が抑える。ツールの実行結果の分は残るので、反復作業では同じ機能の CLI が有利になることがある。

詳細: [AI エージェントのブラウザ操作](/blogs/wiki/guides/ai-agent-browser-automation/)

## 関連ページ

- [AI エージェント](/blogs/wiki/concepts/ai-agent/) — MCP を利用してツール連携するシステム
- [Claude Code](/blogs/wiki/tools/claude-code/) — MCP の主要クライアント実装
- [AI-ready データ設計](/blogs/wiki/concepts/ai-ready-data/) — MCP でデータを公開する設計パターン
- [Lightdash](/blogs/wiki/tools/lightdash/) / [dbt](/blogs/wiki/tools/dbt/) — MCP から定義済み指標を引く BI と変換ツール
- [AWS Context](/blogs/wiki/tools/aws-context/) — SigV4 署名を求めるリモート MCP サーバーの例
- [Microsoft 365 Copilot](/blogs/wiki/tools/m365-copilot/) — 自社の MCP サーバーをつなぐ 3 つの方法
- [Amazon Bedrock AgentCore](/blogs/wiki/tools/amazon-bedrock-agentcore/) — Gateway でツールを MCP としてまとめて公開する
- [Firecrawl](/blogs/wiki/tools/firecrawl/) — `init` でエージェントに MCP 登録できる手元のスクレイパー

## ソース記事

- [SD 2026年4月号](/blogs/posts/2026/03/sd-202604/) — 2026-03
- [デジタル庁の行政手続 MCP サーバーに学ぶ「LLM に計算させない」データ設計](/blogs/posts/2026/08/digital-agency-mcp-ai-ready-data/) — 2026-08-16
- [BigQuery × dbt × Lightdash × MCP で作る AI ネイティブなデータ分析基盤：PKSHA の事例に学ぶ設計](/blogs/posts/2026/11/ai-native-data-platform-lightdash-mcp/) — 2026-11-15
- [NVIDIA Auto Ontology とは — オントロジー自動生成で AI エージェントの Text-to-SQL 精度を上げる](/blogs/posts/2026/11/nvidia-auto-ontology/) — 2026-11-15
- [データ照会チャットボットはデータ分析基盤を作ってから？ツール呼び出し・Text-to-SQL・セマンティックレイヤーの関係と進め方](/blogs/posts/2026/11/data-chatbot-and-data-platform/) — 2026-11-15
- [AWS Context が一般提供開始 — 業務知識をコンテキストグラフにして MCP でエージェントに渡す](/blogs/posts/2026/12/aws-context-ga/) — 2026-12-04
- [自社の MCP サーバーを Microsoft 365 の Copilot チャットから使うには — 3 つの方法と準備・費用](/blogs/posts/2026/12/m365-copilot-chat-external-mcp/) — 2026-12-23
- [AI エージェントにブラウザを操作させる方法：Playwright MCP・CLI・Claude in Chrome の選び方と安全設定](/blogs/posts/2026/12/ai-agent-browser-automation/) — 2026-12-29
