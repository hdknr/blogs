---
title: "インシデント対応の5フェーズ"
description: "準備→検知→対応→振り返り→恒久対応のフレームワーク。指揮と実作業の分離、少人数組織での兼務 CSIRT の割り当て、重大度の基準とプレイブック"
date: 2026-04-06
lastmod: 2026-12-16
aliases: ["インシデント対応", "インシデントレスポンス", "Incident Commander", "ポストモーテム", "プレイブック"]
related_posts:
  - "/posts/2026/03/eedc66063d009b77e7289cb9e639f2a2/"
  - "/posts/2026/03/797ce8bd21e6176bfd761e2f003dc580/"
  - "/posts/2026/05/grafana-oncall-irm-incident-response/"
  - "/posts/2026/11/cto-absent-security-governance/"
  - "/posts/2026/12/claude-code-headless-cloud-vs-aws/"
tags: ["SRE", "インシデント管理", "DevOps"]
---

## 概要

IC（Incident Commander）は修復作業をせず指揮・コーディネーションに専念。ポストモーテムは「非難のない文化」で仕組みの問題として捉える。MTTD/MTTA/MTTR を TTAssemble/TTInvestigate/TTFix に分解して改善ポイントを具体化。

## 少人数組織での割り当て

専任のセキュリティチームがない組織では、平時は情シス・総務・法務が兼務し、検知したときだけ CSIRT として動く。役割は IC にあたる**コマンダー**（重大度の判定と隔離の即時判断）、**PoC**（法務・広報・外部機関との窓口）、**ハンドラー**（調査と復旧の実作業）に分ける。情シスが 1〜2 人でも、判断する人と手を動かす人は分ける。

- **準備**フェーズで、コマンダーに「隔離までは自分で決めてよい」権限を渡しておく。前提として SSO＋MFA、MDM＋EDR、台帳、監査ログ、バックアップが要る
- 本番環境に手を出せるよう、CSIRT に開発側を 1 人入れる
- プレイブックは最初から網羅せず、アカウント乗っ取り・マルウェア感染・情報漏えいの 3 本から書き、机上演習で回す
- 重大度は高・中・低の 3 段階で、それぞれ判断者と経営層への報告タイミングを決める。個人データ漏えいの報告期限（速報おおむね 3〜5 日、確報 30 日・不正目的なら 60 日）から逆算して、PoC が弁護士に連絡するまでの流れを書いておく

体制全体は [セキュリティ体制（CTO 不在組織の 3 層構造）](/blogs/wiki/concepts/security-governance/) を参照。

## AI エージェントに一次調査を任せる

検知フェーズの一次調査（ログを読んで原因の候補をまとめる）は、ヘッドレスのコーディングエージェントに任せやすい。AWS なら CloudWatch アラームや EventBridge ルールを起点に Lambda / SQS から ECS タスクや AgentCore のセッションを起動し、`claude -p` で調べさせて結果を Slack か GitHub の PR に返す。

- エージェントの IAM ロールは**読み取り専用**から始める（書き込み権限は最後に渡す）
- 1 回あたりの費用上限（`--max-budget-usd`）と、確認の要る操作を聞かずに拒否する `--permission-mode dontAsk` を付ける
- 修正の判断はハンドラー（人）が行い、AI の出力は根拠つきの下書きとして扱う

構成の詳細は [Claude Code をクラウドで動かす](/blogs/wiki/guides/claude-code-cloud-execution/) を参照。

## 関連ページ

- [セキュリティ体制（CTO 不在組織の 3 層構造）](/blogs/wiki/concepts/security-governance/) — 経営層・情シス・兼務 CSIRT の役割分担
- [Grafana](/blogs/wiki/tools/grafana/) — OnCall / IRM によるアラートとエスカレーション
- [Claude Code をクラウドで動かす](/blogs/wiki/guides/claude-code-cloud-execution/) — イベント起点で AI に一次調査させる構成

## ソース記事

- [CTO不在でも回るセキュリティ体制の作り方：経営層・情シス・兼務CSIRTの3層と100人規模の構築例](/blogs/posts/2026/11/cto-absent-security-governance/) — 2026-11-21
- [Claude Code をヘッドレスで動かす 3 つの置き場所 — on the web の仕組みと AWS 上の構成](/blogs/posts/2026/12/claude-code-headless-cloud-vs-aws/) — 2026-12-14
