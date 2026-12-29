---
title: "OWASP LLM Top 10 と GenAI Security Project"
description: "LLM アプリの重大リスク 10 項目（2026 年版）と、エージェント版 Top 10、対策ガイドや演習環境を公開する OWASP GenAI Security Project の全体像"
date: 2026-12-29
lastmod: 2026-12-29
aliases: ["OWASP Top 10 for LLM", "LLM Top 10", "OWASP GenAI Security Project", "OWASP Top 10 for Agentic Applications", "ASI", "FinBot CTF", "AIBOM Generator", "Agent Control Standard", "ACS"]
related_posts:
  - "/posts/2026/12/owasp-genai-security-project-overview/"
  - "/posts/2026/12/owasp-llm01-2026-prompt-injection/"
  - "/posts/2026/12/owasp-llm02-2026-sensitive-information-disclosure/"
  - "/posts/2026/12/owasp-llm03-2026-excessive-agency/"
  - "/posts/2026/12/owasp-llm04-2026-supply-chain/"
  - "/posts/2026/12/owasp-llm05-2026-data-model-poisoning/"
  - "/posts/2026/12/owasp-llm06-2026-unbounded-consumption/"
  - "/posts/2026/12/owasp-llm07-2026-misinformation/"
  - "/posts/2026/12/owasp-llm08-2026-hidden-context-exposure/"
  - "/posts/2026/12/owasp-llm10-2026-improper-output-handling/"
tags: ["owasp", "security", "llm", "agent"]
---

## 概要

OWASP GenAI Security Project は、生成 AI のセキュリティの手引きをコミュニティで作り、無償で公開するプロジェクト。2023 年 5 月に始まった LLM アプリ向けの Top 10 を起点に、対策ガイド、検証手法、ガバナンスまで範囲を広げた。中心は **LLM Top 10** と**エージェント版 Top 10** の 2 つのリスク一覧。以下は 2026 年 12 月 29 日時点の情報。

## LLM Top 10 2026

2026 年 8 月公開。

| ID | 項目 | 要点 |
|---|---|---|
| LLM01 | [Prompt Injection](/blogs/wiki/concepts/prompt-injection/) | 入力に紛れた指示で AI が操られる |
| LLM02 | [Sensitive Information Disclosure](/blogs/wiki/concepts/sensitive-information-disclosure/) | 機密情報や個人情報が漏れる |
| LLM03 | [Excessive Agency](/blogs/wiki/concepts/excessive-agency/) | AI に権限や自律性を与えすぎる |
| LLM04 | [Supply Chain](/blogs/wiki/concepts/llm-supply-chain/) | 外部のモデルや部品に問題がある |
| LLM05 | [Data and Model Poisoning](/blogs/wiki/concepts/data-model-poisoning/) | データやモデルが汚染される |
| LLM06 | [Unbounded Consumption](/blogs/wiki/concepts/unbounded-consumption/) | 使われすぎて費用や資源が尽きる |
| LLM07 | [Misinformation](/blogs/wiki/concepts/misinformation/) | もっともらしい誤りを信じてしまう |
| LLM08 | [Hidden Context Exposure](/blogs/wiki/concepts/hidden-context-exposure/) | システムプロンプトなど裏側の文脈が見える |
| LLM09 | Vector and Embedding Weaknesses | RAG などのベクトル検索まわりの弱点 |
| LLM10 | [Improper Output Handling](/blogs/wiki/concepts/improper-output-handling/) | 出力を検証せずに後続処理へ渡す |

### 番号は年まで書く

同じ番号でも年によって項目が違う。`LLM03` は 2025 年版では Supply Chain、2026 年版では Excessive Agency を指す。引用するときは **`LLM03:2026` のように年まで書く**。

| 項目 | 2025 年版 | 2026 年版 |
|---|---|---|
| Prompt Injection | LLM01 | LLM01 |
| Sensitive Information Disclosure | LLM02 | LLM02 |
| Excessive Agency | LLM06 | LLM03 |
| Supply Chain | LLM03 | LLM04 |
| Data and Model Poisoning | LLM04 | LLM05 |
| Unbounded Consumption | LLM10 | LLM06 |
| Misinformation | LLM09 | LLM07 |
| Hidden Context Exposure（旧 System Prompt Leakage） | LLM07 | LLM08 |
| Improper Output Handling | LLM05 | LLM10 |

順位の決め方は、Help Net Security によると、専門家の投票が 75%、実際のインシデント 6,639 件のデータが 25%。

### 似た項目の見分け方

- **入ってくる** → LLM01、**出ていく** → LLM02、**大きな操作ができてしまう** → LLM03、**外部のものを信用して取り込む** → LLM04、**汚染が残り続ける** → LLM05、**使われすぎて尽きる** → LLM06、**誤りを信じて動く** → LLM07、**裏側の仕組みが知られる** → LLM08、**出力を確かめずに渡す** → LLM10
- 実際の事故では、複数の項目がつながることがある。例：間接インジェクション（LLM01）を入口に、過剰な送信権限（LLM03）を使って、情報が漏れる（LLM02）

## エージェント版 Top 10

正式名は OWASP Top 10 for Agentic Applications for 2026（2025 年 12 月公開）。ツールを使い、複数の手順を自分で進める AI エージェントに絞ったリスト。

| ID | 項目 | ID | 項目 |
|---|---|---|---|
| ASI01 | Agent Goal Hijack | ASI06 | Memory & Context Poisoning |
| ASI02 | Tool Misuse and Exploitation | ASI07 | Insecure Inter-Agent Communication |
| ASI03 | Identity and Privilege Abuse | ASI08 | Cascading Failures |
| ASI04 | Agentic Supply Chain Vulnerabilities | ASI09 | Human-Agent Trust Exploitation |
| ASI05 | Unexpected Code Execution (RCE) | ASI10 | Rogue Agents |

チャットボットや要約機能なら LLM 版から読む。メール送信やコード実行まで任せるなら、エージェント版も合わせて読む。

## 無料で使えるツールと資料

| 名前 | 用途 | 注意点 |
|---|---|---|
| FinBot CTF | 脆弱に作られた架空の金融システムで、エージェントへの攻撃を学ぶ | 課題の番号は 2025 年版に対応 |
| AIBOM Generator | Hugging Face のモデルの部品表を CycloneDX 1.6 の JSON で作る | Python 3.12 以上が必要 |
| Agent Control Standard（ACS） | エージェントの操作を実行前に確認する通信仕様 | 参照実装は、確認役が判断を返せないと**操作を通すのが既定**。止めるなら `ACS_ON_DECISION_FAILURE=deny` |
| GenAI Security Crosswalk | リスクを NIST・ISO・EU AI Act などの管理策に対応づける | 担当者の署名までは未レビュー。監査に使う前に原典を確認する |

### 立場別の入口

- **LLM アプリの開発者**: LLM Top 10 2026 → GenAI Data Security Best Practices v2.0
- **エージェントの開発者**: エージェント版 Top 10 → FinBot CTF、安全な MCP サーバー開発ガイド
- **セキュリティ担当者**: GenAI Red Teaming Manual v1.0 → GenAI Incident Response Guide
- **管理職・CISO**: ガバナンスチェックリスト → CoE ガイド、Crosswalk

## 使うときの注意

- 啓発文書であり、網羅的なチェックリストではない。10 項目に対応しても安全は保証されない
- 公式サイトの `/llm-top-10/` は、確認時点で 2025 年版を表示していた。版を確かめてから使う
- 製品ディレクトリは推薦リストではない。評価は自分で行う

## 関連ページ

- [プロンプトインジェクション](/blogs/wiki/concepts/prompt-injection/) — LLM01
- [機密情報漏洩](/blogs/wiki/concepts/sensitive-information-disclosure/) — LLM02
- [過剰な代理権](/blogs/wiki/concepts/excessive-agency/) — LLM03
- [LLM サプライチェーンリスク](/blogs/wiki/concepts/llm-supply-chain/) — LLM04
- [データポイズニング](/blogs/wiki/concepts/data-model-poisoning/) — LLM05
- [際限のない消費](/blogs/wiki/concepts/unbounded-consumption/) — LLM06
- [誤情報](/blogs/wiki/concepts/misinformation/) — LLM07
- [隠れた文脈の露出](/blogs/wiki/concepts/hidden-context-exposure/) — LLM08
- [不適切な出力処理](/blogs/wiki/concepts/improper-output-handling/) — LLM10
- [AI エージェント](/blogs/wiki/concepts/ai-agent/) — エージェント版 Top 10 の対象
- [セキュリティ体制](/blogs/wiki/concepts/security-governance/) — 組織で回すための役割分担

## ソース記事

- [OWASP GenAI Security Project とは？ LLM Top 10 だけではない 8 つの活動をわかりやすく解説](/blogs/posts/2026/12/owasp-genai-security-project-overview/) — 2026-12-29
- [Prompt Injection とは？ OWASP LLM01:2026 の手口と対策](/blogs/posts/2026/12/owasp-llm01-2026-prompt-injection/) — 2026-12-29
- [Sensitive Information Disclosure とは？ OWASP LLM02:2026 の原因と対策](/blogs/posts/2026/12/owasp-llm02-2026-sensitive-information-disclosure/) — 2026-12-29
- [Excessive Agency とは？ OWASP LLM03:2026 の原因と7つの対策](/blogs/posts/2026/12/owasp-llm03-2026-excessive-agency/) — 2026-12-29
- [LLM のサプライチェーンリスクとは？ OWASP LLM04:2026 Supply Chain の手口と対策](/blogs/posts/2026/12/owasp-llm04-2026-supply-chain/) — 2026-12-29
- [Data and Model Poisoning とは？ OWASP LLM05:2026 の手口と対策](/blogs/posts/2026/12/owasp-llm05-2026-data-model-poisoning/) — 2026-12-29
- [Unbounded Consumption とは？ OWASP LLM06:2026 の原因と対策](/blogs/posts/2026/12/owasp-llm06-2026-unbounded-consumption/) — 2026-12-29
- [Misinformation とは？ OWASP LLM07:2026 の実例と対策](/blogs/posts/2026/12/owasp-llm07-2026-misinformation/) — 2026-12-29
- [Hidden Context Exposure とは？ OWASP LLM08:2026 システムプロンプト漏洩の対策](/blogs/posts/2026/12/owasp-llm08-2026-hidden-context-exposure/) — 2026-12-29
- [Improper Output Handling とは？ OWASP LLM10:2026 の原因と対策](/blogs/posts/2026/12/owasp-llm10-2026-improper-output-handling/) — 2026-12-29
