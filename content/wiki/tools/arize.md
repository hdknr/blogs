---
title: "Arize（Phoenix / AX）"
description: "LLM アプリと AI エージェントのトレース・評価・実験を行う Arize のツール群。セルフホストで無料の Phoenix と、本番監視を加えたマネージド SaaS の Arize AX が OpenInference の計装を共有する"
date: 2026-12-06
lastmod: 2026-12-06
aliases: ["Arize Phoenix", "Phoenix", "Arize AX", "OpenInference"]
related_posts:
  - "/posts/2026/11/arize-phoenix-intro/"
tags: ["Arize", "LLMOps", "オブザーバビリティ", "OpenTelemetry", "Eval"]
---

## 概要

Arize は、LLM アプリや AI エージェントの「中身」を見えるようにし、出力の品質を評価するツールを提供する会社。セルフホストで無料の **Phoenix** と、マネージド SaaS の **Arize AX** の 2 製品があり、どちらも OpenTelemetry 上の計装ライブラリ **OpenInference** でデータを受け取る。計装を書き直さずに送り先を切り替えられるのが最大の特徴。

## 詳細

### なぜ LLM アプリにトレースが要るか

LLM アプリの失敗は、エラーを出さずに回答だけがおかしくなる形で起きやすい（RAG が関係ない文書を拾う、エージェントがツールを取り違える、プロンプトに必要な情報が入っていない）。1 回のリクエストで「何を入力し、何が呼ばれ、何が返ったか」をスパン単位で丸ごと残し、直した結果を評価で数字にする仕組みが要る。Arize の道具はこの「記録して、見て、測る」を受け持つ。

### 製品の構成

![アプリ内の OpenInference の自動計装が LLM やツールの呼び出しをトレースにして OTLP で送り、送り先としてセルフホストの Phoenix と、本番監視・Signal・SLA を加えたマネージド SaaS の Arize AX を選べる構成図](/blogs/images/arize-phoenix-overview.png)

| プロダクト | 提供形態 | ライセンス・料金 |
|---|---|---|
| Phoenix | セルフホスト（ローカル・Docker・自社サーバー） | 無料。Elastic License 2.0（ELv2） |
| Arize AX | マネージド SaaS（Enterprise はセルフホストも可） | Free / Pro / Enterprise |
| OpenInference | 計装ライブラリ（Python・TypeScript・Java） | Apache-2.0 |

OpenInference には OpenAI・Anthropic・Amazon Bedrock・LangChain・LlamaIndex・DSPy などの計装があり、`phoenix.otel` の `register(auto_instrument=True)` を最初に呼ぶだけで、インストール済みの計装が有効になる。

### Phoenix の始め方

- 起動: `uvx arize-phoenix serve`（または `pip install arize-phoenix` → `phoenix serve`、Docker なら `arizephoenix/phoenix`）。ポート 6006 で画面と OTLP/HTTP、4317 で OTLP/gRPC を受ける
- 計装: `pip install arize-phoenix-otel openinference-instrumentation-openai` などを入れ、`register()` を呼んでから普段どおり LLM を呼ぶ
- 送り先の切り替え: 共有の Phoenix へは `PHOENIX_COLLECTOR_ENDPOINT` と `PHOENIX_API_KEY` の環境変数だけ。AX へは `register()` を `arize[otel]` のものに差し替える（公式の「Migrate from Phoenix」に両方へ送って比べる手順がある）

### Phoenix の機能と改善ループ

| 機能 | 内容 |
|---|---|
| トレーシング | リクエストごとの処理をスパン単位で表示（プロンプト・回答・トークン数・時間） |
| 評価 | LLM-as-judge やコードで採点。Ragas などの外部評価や人の注釈とも組み合わせられる |
| データセットと実験 | トレースから評価用データセットを作り、プロンプトやモデルを変えた実験を比較 |
| プロンプト管理 | バージョン管理、Playground、過去のスパンの再実行 |

典型的な回し方は「おかしな回答をトレースで見つける → データセットに加える → プロンプトを直して実験 → スコアの改善を確認 → 本番へ」。「良くなった気がする」を数字に置き換えるのが評価を持つ意味になる。

### Phoenix と AX の使い分け

Arize は 2 つを「無料版と有料版」ではなく運用の形の違いとして説明している。AX だけにあるのは、本番の監視とダッシュボード、繰り返す失敗を本番トレースから見つける **Signal**、ワークスペース管理、サポートと SLA、SOC 2 Type II などの認証対応。ローカルや CI では Phoenix、本番では AX という併用も勧められている。

AX の料金（2026 年 11 月時点）は Free（月 25,000 スパン・1GB・保持 15 日）、Pro（月 50 ドル、50,000 スパン・10GB・30 日）、Enterprise（個別）。どのプランもユーザー数と評価回数は無制限。

### ライセンスの注意

Phoenix は ELv2 で、OSI 承認のオープンソースではない「ソースアベイラブル」。自社アプリの開発・運用やセルフホストは無料だが、**Phoenix 自体をホスティング／マネージドサービスとして第三者に提供することは禁止**。計装の OpenInference は Apache-2.0 なので、法務確認ではこの違いを分けて伝えると早い。

### 類似ツールと、Claude Code の監査機能との違い

同じ領域には Langfuse・LangSmith・Braintrust・MLflow・W&B Weave・Opik がある。Arize の特徴は、OpenTelemetry ベースで特定フレームワークに縛られないことと、Phoenix と AX を同じ計装で行き来できること。

Claude Code の Team / Enterprise の監視・監査も OpenTelemetry を使うが、問いが違う。

| 観点 | Claude Code Enterprise | Phoenix |
|---|---|---|
| 観測対象 | 社員が使う既製の道具（Claude Code） | 自社で作った LLM アプリ・エージェント |
| 主な問い | 誰が何をしたか、コスト、ポリシー順守 | なぜこの回答か、品質は上がったか |
| 強制の仕組み | managed settings でツール・MCP・権限を強制 | なし（観測・評価のみ） |
| 評価・プロンプト管理 | なし | あり |

統制・監査は情シスやコンプライアンスの視点、Phoenix は開発者の視点で、併用が普通。Claude Code のテレメトリ（`CLAUDE_CODE_ENABLE_TELEMETRY=1`）を Phoenix に送る手順は公式にはなく、表示のされ方は未検証。

## 関連ページ

- [AI エージェント設計の 5 レイヤー](/blogs/wiki/concepts/ai-agent-design-layers/) — 評価を設計のどこに置くか
- [RAG](/blogs/wiki/concepts/rag/) — トレースで検索の取り違えを見つける典型的な対象
- [沈黙する失敗](/blogs/wiki/concepts/silent-failure/) — エラーを出さない失敗を中身で検証する考え方
- [Claude Code](/blogs/wiki/tools/claude-code/) — 組織向けの監視・監査機能との対比
- [Grafana](/blogs/wiki/tools/grafana/) — OpenTelemetry 系の汎用オブザーバビリティ

## ソース記事

- [Arize 入門：Phoenix と AX で LLM アプリの「中身」を見えるようにする](/blogs/posts/2026/11/arize-phoenix-intro/) — 2026-11-29
