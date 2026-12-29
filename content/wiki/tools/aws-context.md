---
title: "AWS Context"
description: "社内のデータと文書から業務知識をコンテキストグラフにまとめ、MCP で任意の AI エージェントに渡す AWS のマネージドサービス。changeset とキュレーションポリシーで変更を統制し、問い合わせたユーザーの権限で回答する"
date: 2026-12-06
lastmod: 2026-12-06
aliases: ["Agent Context", "コンテキストグラフ", "context-mcp", "mcp-proxy-for-aws"]
related_posts:
  - "/posts/2026/12/aws-context-ga/"
tags: ["aws", "mcp", "AIエージェント", "セマンティックレイヤー", "オントロジー"]
---

## 概要

AWS Context は 2026 年 12 月 1 日に GA となった、業務知識を**コンテキストグラフ**として構築・管理するサービス。「売上をどう計算するか」「この用語は何を指すか」といった、テーブルを読めるだけでは分からない「データの意味」の層を AWS 側で持ち、MCP 経由で Bedrock AgentCore・AWS Quick だけでなく Claude Code や Kiro からも同じ知識を引けるようにする。マネージドな[セマンティックレイヤー](/blogs/wiki/concepts/semantic-layer/)兼[オントロジー](/blogs/wiki/concepts/ontology/)の基盤と見られる。

## 詳細

### 用語

| 用語 | 意味 |
|---|---|
| Agent Context | エージェントが問い合わせるリソース。データ領域ごとに作り ARN を持つ（1 アカウント最大 20 個、ID は `ac-` で始まる） |
| コンテキストグラフ | 用語・計算方法・業務ルールと、実データ（テーブル・文書）の対応をつないだグラフ |
| Connection | Agent Context とソースシステムをつなぐ再利用可能なリソース |
| changeset | グラフへの変更案。AWS Context はグラフに直接書かず、すべて changeset として提案する |
| キュレーションポリシー | changeset を自動適用・レビュー待ち・破棄のどれにするかのルール |

### 仕組み：取り込む・整える・使う

![データソースから取り込んだ変更案がキュレーションポリシーを経てコンテキストグラフに反映され、MCP ツールと Agentic Search API を通じて Bedrock AgentCore・AWS Quick・Claude Code・Kiro から参照される構成図](/blogs/images/aws-context-ga-architecture.png)

1. **取り込む**: Connection でソースをつなぎ、取り込み・非構造化テキストからの抽出・オントロジーと実データのリンク付けを行う
2. **整える**: changeset をキュレーションポリシーが振り分け、承認分だけグラフに入る。「完全自動」から「完全手動」まで選べるので、用語定義の変更だけは必ず人が見る運用ができる
3. **使う**: エージェントが MCP ツールで検索・探索する

MCP ツールは、Search and traverse（Amazon Neptune ベース）、Agentic retrieval（ストリーミング版あり）、Data query（DuckDB ベースの SQL）、Feedback（実行トレースの送信・保存、プレビュー）の 4 種。品質はアサーション形式の**評価シナリオ**で測れ、グラフを更新したら評価を回すというテストに近い運用になる。

オントロジー（プレビュー）は Enterprise / Business Process / Data の 3 種のシステムオントロジーがあり、自社のものを OWL / RDF（Turtle）で持ち込むことも、自動生成させることもできる。

### 権限とトレーサビリティ

- アクセスは問い合わせたユーザーの権限に従う（IdP / SAML、IAM Identity Center、OIDC で ID を伝搬）。非構造化データでも ACL に対応
- 回答に出典が付き、操作は CloudTrail に記録。クロスアカウント（リソースベースポリシー）と PrivateLink に対応

「エージェントが見てはいけない数字を答える」問題を、知識の層で権限を引き継いで防ぐ設計。

### 対応データソース

| 区分 | 例 |
|---|---|
| 構造化（GA） | Glue Data Catalog、S3（汎用 / テーブルバケット）、Redshift、Athena、Aurora PostgreSQL、RDS for Oracle、DynamoDB |
| 構造化（プレビュー） | RDS for PostgreSQL / MySQL / MariaDB / SQL Server、SageMaker AI、Kinesis、MSK、Data Firehose |
| 非構造化 | SharePoint、OneDrive、Google Drive、S3、Confluence、Web Crawler、ServiceNow、Zendesk、Box、Salesforce |
| 外部カタログ（プレビュー） | Databricks Unity Catalog、Snowflake Horizon Catalog |

### Claude Code・Kiro からの接続

MCP サーバーはリモートで動き、**AWS SigV4 署名**を求める。ローカルでは `uvx mcp-proxy-for-aws <エンドポイント> --service context-mcp --region <リージョン>` を MCP サーバーとして登録し、AWS 認証情報で署名させる（`claude mcp add agent-context --env AWS_PROFILE=... -- uvx mcp-proxy-for-aws ...`）。

IAM は `context:SearchAgentContext`・`TraverseAgentContext`・`AgenticRetrieve`・`AgenticRetrieveStream` が最小で、SQL を実行させるなら `context:ExecuteSql` を足す。`Resource` を個別の Agent Context の ARN にすれば「経理エージェントは会計の Agent Context だけ」と分けられる。

### Claude Platform on AWS からは直接つなげない

Claude API の MCP connector はベアラートークン、Managed Agents の vault は `mcp_oauth` / `static_bearer` しか持たず、SigV4 を作れない。Claude を呼ぶ IAM 認証も MCP 接続には引き継がれない。間に何かを置く。

| 構成 | 内容 | 注意 |
|---|---|---|
| アプリ側で呼ぶ | アプリが IAM ロール（または利用者の権限）で AWS Context を呼び、結果をツール結果として渡す | ユーザーごとの権限を効かせるならこれが素直 |
| AgentCore Gateway で中継 | 受け口を OAuth（JWT）で認証し、ターゲットへは `GATEWAY_IAM_ROLE`・`service: context-mcp` で SigV4 署名し直す | 公式の対応先例にはなく要検証。誰が聞いても Gateway のロールの権限になる |
| Managed Agents のセルフホスト環境 | ツールを自社 AWS で実行して IAM で呼ぶ | 実行環境ごと自社に置く |

Gateway 構成では、IdP（Cognito など）とトークン更新の管理、インターネットに公開される受け口の認証、Agentic retrieval のタイムアウトが設計のポイントになる。また Claude Platform on AWS のデータ処理者は Anthropic なので、AWS の中で閉じる必要があるなら Bedrock と AgentCore を選ぶ。

### リージョンと料金（GA 時点）

- リージョン: バージニア北部・オレゴン・アイルランド。東京は未対応
- 対応 AWS 構造化データ（Aurora・RDS・DynamoDB・Redshift・Athena・S3）のグラフ作成・保存は無料
- エージェント操作は $0.04 / エージェントユニット（初回 30 日に 3,750 ユニットのトライアル）
- それ以外のソースのストレージは $5 / GB-月。文書を大量に取り込むと効いてくる

オントロジー・フィードバックループ・Databricks / Snowflake 連携はプレビューなので、本番では GA 機能の範囲を確認する。

## 関連ページ

- [セマンティックレイヤー](/blogs/wiki/concepts/semantic-layer/) — AWS Context がマネージドで提供する意味の層
- [オントロジー](/blogs/wiki/concepts/ontology/) — OWL / RDF での持ち込みと自動生成
- [MCP](/blogs/wiki/concepts/mcp/) — エージェントへの提供経路と認証方式の違い
- [Kiro](/blogs/wiki/tools/kiro/) — 接続できる AWS の AI 開発環境
- [Claude Managed Agents](/blogs/wiki/tools/claude-managed-agents/) — SigV4 を作れないため中継が要る側
- [NVIDIA Auto Ontology](/blogs/wiki/tools/nvidia-auto-ontology/) — メタデータからオントロジーを作る別のアプローチ
- [Amazon Redshift](/blogs/wiki/tools/amazon-redshift/) — 無料対象の構造化データソース
- [Amazon Bedrock AgentCore](/blogs/wiki/tools/amazon-bedrock-agentcore/) — グラフを引くエージェントの実行環境

## ソース記事

- [AWS Context が一般提供開始 — 業務知識をコンテキストグラフにして MCP でエージェントに渡す](/blogs/posts/2026/12/aws-context-ga/) — 2026-12-04
