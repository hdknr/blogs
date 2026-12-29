---
title: "Claude Code をクラウドで動かす（on the web・self-hosted・AWS）"
description: "人の PC から離して Claude Code をヘッドレスで動かす 3 つの置き場所の比較。Claude Code on the web の隔離 VM と GitHub プロキシ、self-hosted environment、Bedrock と claude -p --bare・AgentCore で組む AWS 構成、権限と費用の管理"
date: 2026-12-16
lastmod: 2026-12-16
aliases: ["Claude Code on the web", "claude --cloud", "claude --teleport", "self-hosted environment", "Routines", "cloud scheduled tasks", "CLAUDE_CODE_USE_BEDROCK"]
related_posts:
  - "/posts/2026/12/claude-code-headless-cloud-vs-aws/"
tags: ["claude-code", "aws", "Amazon Bedrock", "コーディングエージェント", "AIエージェント"]
---

## 概要

コーディングエージェントを手元の PC で何体も並列に走らせる使い方は、見張りの手間とセキュリティの面で限界がある。次の段階は、**クラウド上で人が張り付かずに（ヘッドレスで）動かす**形。Claude Code の置き場所は、A. Anthropic ホストのクラウドセッション、B. self-hosted environment、C. AWS 上の自前構成の 3 つで、二者択一ではなく**エージェントが何に触るか**で選び分ける。

## 詳細

### 3 つの置き場所の比較（2026 年 12 月時点）

| | A. Anthropic ホスト | B. self-hosted environment | C. AWS 上に自前 |
|---|---|---|---|
| 実行場所 | Anthropic 管理の隔離 VM | 自社ネットワーク内のランナー | 自社 AWS アカウント |
| モデル | Anthropic API | Anthropic API または Bedrock | Bedrock |
| 社内リソース | 前提にしない | 届く | 届く |
| 起動 | Web・モバイル・`claude --cloud`・Routines | A と同じ入り口 | EventBridge などで自前 |
| 手間 | ほぼなし | ランナーの運用 | すべて自前 |
| 費用 | プランの使用量に含まれる | 組織の使用量に含まれる（Team / Enterprise） | Bedrock のトークン料金＋実行環境 |

### A. Claude Code on the web

タスクごとに隔離 VM が用意され、リポジトリの clone → 環境のセットアップスクリプト → ネットワーク設定の適用 → 作業して push の順に進む。タブを閉じても止まらない。

- **環境（environment）**: セットアップスクリプト（実行後のファイルシステムはキャッシュされるので 5 分程度に収める）、環境変数（使う人なら誰でも読めるので秘密は置かない）、ネットワークシークレット（VM の外に保管し、指定ホストへの通信にだけプロキシが付与）をまとめた単位
- **ネットワーク**: None / Limited（既定。パッケージレジストリや GitHub の許可リスト＋自分で足したドメイン）/ Full の 3 段階。外向き通信はすべてセキュリティプロキシを通る
- **GitHub の認証は VM に入らない**: VM 内の `GH_TOKEN` は `proxy-injected` という代わりの値で、VM 外の GitHub プロキシが本物を付ける。ブランチ削除やタグへの push は拒否され、GraphQL が使えないので `gh pr` などは失敗し REST の `gh api` を使う。更新できるブランチまでは制限しないので、保護したいブランチは GitHub 側で保護する
- **起動**: `claude --cloud "..."` で現在のブランチ（push 済み）をクラウドに渡し、`claude --teleport` で手元に引き取る（一方通行）。人の指示なしに起動するなら Routines（現在の名称は cloud scheduled tasks）で、スケジュール・API（`/fire`）・GitHub イベントがきっかけになる
- **制約**: Bedrock や Google Cloud のモデルを使う設定では `--cloud` が使えない。Zero Data Retention・HIPAA・CMEK の組織では使えない

### B. self-hosted environment

操作感はクラウドセッションのまま、**実行だけを自社ネットワーク内のランナーに移す**（Team / Enterprise のパブリックベータ、既定はオフ）。ランナーは Anthropic へ外向き通信だけを張るので、社内 DB や内部 API に届き、推論先に Bedrock も選べる。コードや成果物は自社側に残るが、**会話の記録は Anthropic に送られる**。AWS の VPC 内にランナーを置けば、起動と画面は Anthropic に任せたまま AWS の資源を触らせられる。

### C. AWS 上に自前で組む

データ・課金・権限を AWS の中で完結させたい場合。インシデントの一次調査のように、イベントをきっかけに AWS の資源を読みに行く用途が典型。

**Bedrock に切り替える**: `CLAUDE_CODE_USE_BEDROCK=1`、`AWS_REGION`、`ANTHROPIC_MODEL`（推論プロファイルの ID か ARN）を設定する。モデルを固定しないと既定モデルの高い単価で課金されうる。認証は AWS SDK の標準チェーンなので、ECS タスクロールや EC2 インスタンスプロファイルがそのまま使え、長期のアクセスキーは不要。IAM は `bedrock:InvokeModel` 系と推論プロファイルの参照を許可し、本番では `Resource` を使う推論プロファイルに絞る。専用の AWS アカウントを分けることも推奨されている。

**ヘッドレス実行**: `claude -p` に `--bare`・`--output-format json`・`--allowedTools`・`--permission-mode dontAsk`・`--max-budget-usd` を組み合わせる。オプションの詳細は [claude -p によるヘッドレス実行](/blogs/wiki/guides/claude-p-headless/)。コードで手順を組むなら Claude Agent SDK（内部で `claude` を子プロセスとして起動するので Bedrock の環境変数がそのまま効く）。

**実行環境**:

| 実行環境 | 向く用途 | 注意点 |
|---|---|---|
| AgentCore Runtime | タスクごとに使い捨て | セッションごとの専用 microVM。既定でアイドル 15 分か合計 8 時間で終了。VPC モードあり |
| ECS Fargate | 長めの調査 | タスクロールで権限を絞れる |
| CodeBuild | リポジトリを触るバッチ | タイムアウト最大 36 時間 |
| Lambda | 受け付けと振り分け | 実行時間に上限があるので本体より起動役 |

起動の基本形は、CloudWatch アラームや EventBridge ルール → Lambda / SQS → ECS タスクや AgentCore セッション。結果は Slack 報告か GitHub の PR にして**最終判断は人がする**。

**セキュリティの勘所**: 長期キーを使わずロールで認証、用途ごとに IAM ロールを分け調査用は読み取り専用、プライベートサブネット＋ドメイン許可リスト付きプロキシ、秘密は外側のプロキシや AgentCore Identity で付与、タスクごとに使い捨ての実行環境、Bedrock のモデル呼び出しログ（既定オフ）を有効化。A の「GitHub トークンを VM の外に置く」作りを AWS の部品で組み直すイメージ（[AI エージェント時代のシークレット管理](/blogs/wiki/guides/ai-agent-secret-management/)）。

### 費用と認証

C は API の従量課金が前提。Bedrock なら IAM ロールで認証でき、費用と呼び出しログも AWS 内で管理できる。管理の手段は、`ANTHROPIC_MODEL` によるモデル固定、`--max-budget-usd`（SDK なら `maxBudgetUsd`・`maxTurns`。推定値で判定するので余裕を持たせる）、プロンプトキャッシュ（Bedrock でも自動で使われるがリージョン依存）。

サブスクリプションとの関係:

- `--bare` はサブスクリプションのログインも `CLAUDE_CODE_OAUTH_TOKEN` も使わない
- `claude setup-token` の長期トークンを `CLAUDE_CODE_OAUTH_TOKEN` で渡せば `--bare` なしの `claude -p` はサブスクリプションで動くが、5 時間枠や週次上限で止まりうる
- Agent SDK で作ったエージェントを第三者に提供する場合、claude.ai のログインや利用枠は使えず API キー認証が案内されている
- サブスクリプションの枠で無人実行を回したいなら A か B

### 選び方と段階

| やりたいこと | 置き場所 |
|---|---|
| GitHub 上のコードだけで済む作業（Issue 対応・リファクタ・テスト追加） | A |
| 社内の DB や内部 API も触らせたいが、起動や画面は Anthropic に任せたい | B |
| データ・課金・権限を AWS で完結させたい、イベント起点で動かしたい | C |

1. A で始め、無人に任せられる範囲と PR レビューの流れを固める
2. 社内資源が要るようになったら B か C で、インシデント調査のような**読み取り専用の作業**から試す
3. 書き込み権限は最後に渡し、ブランチ保護と人のレビューを必ず通す

## 関連ページ

- [claude -p によるヘッドレス実行](/blogs/wiki/guides/claude-p-headless/) — `--bare` などオプションの詳細
- [Claude Code](/blogs/wiki/tools/claude-code/)
- [Claude Code Remote Control](/blogs/wiki/guides/claude-code-remote-control/) — 手元のセッションを外から操作する別ルート
- [Claude Managed Agents](/blogs/wiki/tools/claude-managed-agents/) — Anthropic がホストするエージェント実行基盤
- [AI エージェント時代のシークレット管理](/blogs/wiki/guides/ai-agent-secret-management/) — 資格情報を実行環境の外で差し込む
- [AWS Context](/blogs/wiki/tools/aws-context/) — AgentCore から引く業務知識のグラフ
- [インシデント対応](/blogs/wiki/guides/incident-response/) — イベント起点の一次調査
- [Amazon Bedrock AgentCore](/blogs/wiki/tools/amazon-bedrock-agentcore/) — Runtime の仕組み・料金・上限値

## ソース記事

- [Claude Code をヘッドレスで動かす 3 つの置き場所 — on the web の仕組みと AWS 上の構成](/blogs/posts/2026/12/claude-code-headless-cloud-vs-aws/) — 2026-12-14
