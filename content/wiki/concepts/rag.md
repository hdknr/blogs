---
title: "RAG (Retrieval-Augmented Generation)"
description: "外部データベースから情報検索し、それを基に LLM が応答を生成する技術"
date: 2026-04-06
lastmod: 2026-12-29
aliases: ["RAG", "検索拡張生成", "Agentic RAG", "CRAG"]
related_posts:
  - "/posts/2026/04/karpathy-llm-wiki/"
  - "/posts/2026/03/rag-adaptive-search-strategy/"
  - "/posts/2026/06/agentic-rag-patterns/"
  - "/posts/2026/11/business-system-data-chatbot/"
  - "/posts/2026/12/llm-grounding/"
  - "/posts/2026/12/llm-hallucination-mechanism/"
tags: ["RAG", "llm", "ベクトル検索", "ナレッジマネジメント", "アダプティブ検索", "Agentic RAG"]
---

## 概要

最新のドキュメントやナレッジベースをベクトル DB に保存し、クエリ時に関連文書を検索して LLM に供与する手法。LLM の知識カットオフを補い、ハルシネーション低減に効果的。

## 仕組み

1. ドキュメントをチャンクに分割
2. Embeddings でベクトル化してベクトル DB に格納
3. クエリ時に類似ベクトルを検索
4. 検索結果をコンテキストとして LLM に渡す

## グラウンディングの中での位置づけ

RAG は、回答を外部の根拠に結びつける[グラウンディング](/blogs/wiki/concepts/grounding/)の代表的な実装。答えが社内の文章にあるときに向き、DB の値や計算の結果ならツール / API、公開情報なら Web 検索を選ぶ。文体や出力形式を整えたいならファインチューニングが向く。

RAG でも[ハルシネーション](/blogs/wiki/concepts/hallucination/)は残る。資料の誤りや古さ、検索漏れ、読み違いは防げない。次の点を設計に入れる。

- 質問者が読めない文書と期限切れの版は、LLM に渡す前にコードや検索フィルタで除く
- 検索結果が 0 件のときの振る舞い（「分かりません」と返す、LLM を呼ばずに定型文を返す）を決めておく
- 引用が原文にあるかをコードで照合する。主張を支えているかは人か別のモデルが確かめる

## RAG の限界と LLM Wiki

Karpathy は RAG を「毎日同じ本を初めて読む人に質問を投げるようなもの」と評し、知識を積み上げる LLM Wiki パターンを提案した。RAG は都度検索、LLM Wiki は事前コンパイル。

## アダプティブ検索 RAG（新手法）

従来の RAG は検索戦略が固定されているため、クエリに合わない場合は精度が著しく低下する。**モデル自身が検索方法を選択・組み合わせる**アダプティブ RAG は、この問題に対応する新手法。

### 3つの検索戦略

| 検索戦略 | 向いているケース |
|----------|-----------------|
| **キーワード検索** | 固有名詞・型番・コマンドなど特定語句の検索 |
| **意味検索（セマンティック）** | 概念的な質問、言い換えが多い文書 |
| **チャンク全文読み** | 文脈・前後関係が重要な長文 |

モデルの推論能力が高いほど検索戦略の判断精度が向上するため、モデル進化と共に RAG 全体の性能が自然にスケールする構造となっている。読み込むテキスト量は従来と同等以下でも回答精度は向上する。

## Agentic RAG の3つのパターン

従来の「検索 → 生成」の一方通行を超え、LLM がエージェントとして検索・評価・再検索を自律的に繰り返すのが **Agentic RAG**。代表的な3パターンは組み合わせても使える。

| パターン | 解決する課題 | キーワード |
|---|---|---|
| **Router** | 検索先が単一で最適な情報源を使えない | 質問を分類し社内DB・Web・API・SQL へ振り分け |
| **Self-Correction（CRAG）** | 取得ドキュメントの関連性を保証できない | 関連性を評価し低ければクエリを改善して再検索 |
| **Multi-step Retrieval** | 複雑な質問を一度の検索で解決できない | 質問を分解し並列検索して Synthesizer が統合 |

実装は **LangGraph**（グラフ・サイクルの表現が得意、Router/Self-Correction 向き）と **LlamaIndex Workflows**（イベント駆動・並列、Multi-step 向き）が代表的。

### 構造化データへの応用

RAG の対象はテキスト文書に限らない。金融取引履歴・株価のような構造化・数値・時系列データは、ベクトルの意味的類似度では正確に取れないため、**集計・フィルタ・結合はクエリエンジンに任せる**のが正解。Agentic RAG の「検索」の実体はエージェントが呼ぶ**ツール**で、SQL クエリでも DataFrame 操作でもよい。PostgreSQL（`pgvector` でハイブリッド）には Text-to-SQL、Arrow/Parquet には DuckDB/Polars を使う。実務上は「計算は LLM にさせず SQL/DataFrame に任せる」「Text-to-SQL は read-only・タイムアウト・行数上限で囲う」がハルシネーション・安全性の要点。

業務システムのデータ照会では、権限と計算の正本がアプリにあるため、SQL を生成させるより既存ロジックを照会ツールとして呼ばせる構成を中核にする。一方、操作方法の質問ならマニュアルや仕様書を対象にした RAG が向く。詳細は [Text-to-SQL](/blogs/wiki/concepts/text-to-sql/)。

### バックエンド LLM の使い分け

Agentic RAG は1質問で LLM を何度も呼ぶ（Router 判定 → クエリ生成 → 関連性評価 → 統合）ため、役割ごとにモデルを使い分けるのが定石。軽い分類・スコアリングは安価な小型モデル、SQL/クエリ生成は中位、Planner/Synthesizer は中〜上位、と割り当てるとコスト効率と品質が両立する。

## 関連ページ

- [グラウンディング](/blogs/wiki/concepts/grounding/) — RAG を含む 4 つの方式の選び方
- [ハルシネーション](/blogs/wiki/concepts/hallucination/) — RAG で防げる範囲と防げない範囲
- [LLM Wiki パターン](/blogs/wiki/concepts/llm-wiki-pattern/) — RAG の限界を超える知識積み上げ型アプローチ
- [AI エージェント](/blogs/wiki/concepts/ai-agent/) — RAG を内部で利用するシステム
- [MemPalace](/blogs/wiki/tools/mempalace/) — ベクトル検索による永続メモリシステム
- [Text-to-SQL](/blogs/wiki/concepts/text-to-sql/) — 構造化データへの問い合わせとツール呼び出しとの使い分け
- [Exa](/blogs/wiki/tools/exa/) — 意味検索に特化した検索 API。MCP 経由でエージェントの検索ツールになる
- [Onyx（旧 Danswer）](/blogs/wiki/tools/onyx/) — 社内ドキュメントを横断検索するセルフホスト型の RAG 基盤
- [Open Notebook](/blogs/wiki/tools/open-notebook/) — NotebookLM のオープンソース代替。手元の資料に対する RAG
- [データポイズニング](/blogs/wiki/concepts/data-model-poisoning/) — 検索対象の文書が汚染されるリスク
- [LLM からの機密情報漏洩](/blogs/wiki/concepts/sensitive-information-disclosure/) — 検索の前に権限で絞る

## ソース記事

- [Karpathy の LLM Wiki](/blogs/posts/2026/04/karpathy-llm-wiki/) — 2026-04
- [AIが自分で調べ方を選ぶRAG — モデル推論能力でスケールする新手法](/blogs/posts/2026/03/rag-adaptive-search-strategy/) — 2026-03-17
- [Agentic RAG の3つのパターン：Router、Self-Correction、Multi-step Retrieval](/blogs/posts/2026/06/agentic-rag-patterns/) — 2026-06-24
- [Text-to-SQL vs ツール呼び出し — 権限管理のある業務システムに AI データ照会を組み込む](/blogs/posts/2026/11/business-system-data-chatbot/) — 2026-11-15
- [グラウンディングとは？ LLM の回答を根拠に結びつける 4 つの方式と RAG との違い](/blogs/posts/2026/12/llm-grounding/) — 2026-12-27
- [LLM のハルシネーションはなぜ起きるのか — 4 つの原因と対策、RAG で防げる範囲](/blogs/posts/2026/12/llm-hallucination-mechanism/) — 2026-12-27
