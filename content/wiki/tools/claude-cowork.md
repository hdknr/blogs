---
title: "Claude Cowork と Record a skill"
description: "開発者でない人向けに業務を任せる Claude のデスクトップの作業スペース。作業を録画して Agent Skill にする Record a skill と、小規模事業者向けの Claude for Small Business などの業務プラグイン"
date: 2026-07-28
lastmod: 2026-12-06
aliases: ["Claude Cowork", "Record a skill", "スキルの録画", "Agent Skills", "Claude for Small Business", "Claude プラグイン"]
related_posts:
  - "/posts/2026/07/claude-cowork-record-a-skill/"
  - "/posts/2026/11/claude-plugins-small-business-vs-meta-muse/"
tags: ["claude", "anthropic", "Agent Skills", "業務自動化", "Cowork"]
---

## 概要

Anthropic が 2026 年 7 月 21 日、Claude のデスクトップ向け製品「Claude Cowork」に **Record a skill（スキルの録画）** を追加した。一見すると単なる画面録画機能だが、本質は「Claude に仕事を文章（プロンプト）で説明する時代」から「一度見せた仕事を覚えさせる時代」への転換にある。

## 使い方

1. 画面録画を開始する
2. いつも通り作業をこなす。その際に「いま何を確認しているか」「なぜこの順番で進めるのか」を**声で説明（ナレーション）**する
3. 録画を停止する
4. Claude がその録画を解析し、**再利用可能な Skill** としてまとめる

つまり「AI に毎回同じ指示を出すための機能」ではなく、**「一度教えた仕事を、次から任せるための機能」**である。

## プロンプト運用の限界を超える

これまでは同じ作業を任せるたびに「このファイルを開いて」「この列を削除して」「日付順に並べて」「最後にここへ貼り付けて」と毎回プロンプトを書く必要があった。一度きりなら問題ないが、毎週・毎日繰り返す定型作業では同じ説明を延々と書き続けることになる。**プロンプトは「その場かぎりの指示書」であって「蓄積される資産」にはなりにくかった。**

Record a skill は作業の**やり方そのもの**を録画とナレーションでキャプチャするので、手順が「使い捨ての指示」から「再利用できるスキル」に変わる。

## 提供範囲

| 項目 | 内容 |
|---|---|
| 対象製品 | Claude Cowork（デスクトップアプリ） |
| 起動場所 | アプリの `+` メニューから「Record a skill」 |
| 対象プラン | Pro / Max / Team |
| プラットフォーム | デスクトップアプリのみ（Web 版・モバイルアプリは対象外） |
| 提供開始 | 2026 年 7 月 21 日 |

**Team プラン**では録画して作った Skill を組織内で共有できる。個人の暗黙知だった業務手順を、チーム全体で使える形に変換できる点が大きい。

## 背景にある Agent Skills

Record a skill は突然出てきた機能ではなく、Anthropic が進めてきた **Agent Skills** の枠組みの上に乗っている。

- **2025 年 10 月 16 日** — Anthropic が Agent Skills を発表。Claude を「会話がうまい相手」から「複雑な多段タスクを実行できる担当者」へ拡張する仕組み
- **2025 年 12 月 18 日** — Agent Skills を**オープン標準**として公開

従来 Skill を作るには、マークダウンで手順を書きツールを紐付けるといった記述が必要だった。Record a skill はその入り口を**「作業を録画して喋るだけ」**まで下げた。非エンジニアでも Skill を作れるようになった点が新しさである。

## 注意点：一回の録画と汎用的なスキルは違う

録画は「ある一回、こう操作した」という事実の記録にすぎない。有用な Skill にするには、その一回を超えて**別のファイル・顧客・日付・案件でも通用するよう一般化**されている必要がある。録画時のナレーションで「なぜこの順番なのか」を語るのは、この一般化のための材料を残す作業でもある。作った Skill は必ず別の入力で検証する。

## プラグインと Claude for Small Business

Claude の**プラグイン**は、スキル・コネクタ（中身は MCP サーバー）・スラッシュコマンド・サブエージェント・フックを 1 回でインストールできるようにまとめた拡張パッケージ。Web の Claude Marketplace には 2026 年 11 月時点で 500 を超えるプラグインが並び、Canva・Shopify・HubSpot・Stripe などは各社が自分で配布している。開発者向けは Claude Code の `/plugin install <名前>@claude-plugins-official` で、業務向けは Cowork から入れる。

### 小規模事業者向けの本命

2026 年 5 月 13 日に発表された **Claude for Small Business** は Cowork 用のプラグインで、ばらばらのプラグインを集めるより先に検討すべきもの。

- `/monday-brief`（現金・売上・パイプライン・予定を 1 ページに）、`/close-month`（帳簿と決済記録を突き合わせ月次資料を作る）、`/plan-payroll`、`/speed-to-lead`（夜間・週末の問い合わせに面談候補を添えて返信）など、発表時の 15 から 43 のワークフローに増えている
- QuickBooks・Xero・Gusto・Stripe・Square・Shopify・HubSpot・Salesforce・Google Workspace・Slack など 37 のコネクタ
- 毎週手でやっている作業をワークフローにする `build-agent` もある
- 1099 や Gusto など**米国の商習慣が前提**の部分が多く、日本でそのまま効くのは営業・マーケティング・デザインまわりが中心

### 承認モードと費用

どのワークフローも最初は**承認モード**で、Claude は下書きと準備まで。送信・投稿・支払いは利用者が許可するまで実行されず、信頼できたものだけスケジュール実行に切り替える。

「プラグインは 0 ドル」は半分だけ正しい。Claude の有料プラン（Pro・Max・Team）、各サービスの契約（上位プラン前提の機能もある）が別に要る。Team・Enterprise のデータは既定で学習に使われないが、個人向けの Pro・Max で業務データを扱うなら学習の設定を確認する。

### 「532 個で月 3.8 万ドルのチームが不要」という言説

X で拡散した「CEO が選んだ 7 つのプラグインで月 38,400 ドルのチームが不要」は、プラグイン数はおおむね正しいが、選定の出典も金額の根拠もない。7 つのうち Stripe と Shopify は自社サービス上でアプリを作る**開発者向け**が中心で、店の運営者の代わりにはならない。LegalZoom の契約レビューも「法的助言ではない」と明記している。

役に立つのは最後の助言「まず 1 つ、毎朝開いているツールのものから」。GTD と同じく向きを逆にし、毎週の作業とそのとき開くツールを書き出す → そのツールのプラグインを探す → 承認付きで 1 週間使う → 週次レビューで手戻りと承認待ちの滞留を見て次の 1 つを決める。

## 関連ページ

- [Claude Code](/blogs/wiki/tools/claude-code/) — Skills を扱うもう一つのハーネス
- [ハーネスエンジニアリング](/blogs/wiki/concepts/harness-engineering/) — 手順を規約として注入する考え方
- [計画と実装を分ける承認ゲート設計](/blogs/wiki/concepts/orchestrator-coder-split/) — Skill として設計を配布する例
- [Meta Muse](/blogs/wiki/tools/meta-muse/) — 使い方を利用者が見つける汎用エージェント。プラグインとの対比
- [MCP](/blogs/wiki/concepts/mcp/) — プラグインのコネクタの中身

## ソース記事

- [Claude Cowork「Record a skill」——プロンプトで説明する時代から、仕事を覚えさせる時代へ](/blogs/posts/2026/07/claude-cowork-record-a-skill/) — 2026-07-24
- [「Claude プラグイン 532 個で月 3.8 万ドルのチームが不要」を検証する — Claude for Small Business と Meta Muse の比較](/blogs/posts/2026/11/claude-plugins-small-business-vs-meta-muse/) — 2026-11-21
