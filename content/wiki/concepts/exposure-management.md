---
title: "Exposure Management"
description: "脆弱性×資産重要度×攻撃可能性を統合的に評価する新しいセキュリティアプローチ"
date: 2026-04-06
lastmod: 2026-12-16
aliases: ["エクスポージャー管理", "KEV", "EPSS", "VEX"]
related_posts:
  - "/posts/2026/03/exposure-management/"
  - "/posts/2026/12/claude-vulnerability-impact-triage/"
tags: ["脆弱性管理", "リスク評価", "セキュリティ"]
---

## 概要

従来は CVSS スコアで脆弱性の深刻度を数値化していたが、「実際に攻撃されるか」というビジネスリスクとは乖離。Exposure Management は脆弱性+資産重要度+攻撃可能性+脅威情報+攻撃経路を統合評価し、数万件から「今すぐ対処すべき数十件」を見極める。

## 実務で使う指標と形式

| 名前 | 中身 | 使いどころ |
|---|---|---|
| KEV | 米 CISA の「実際に悪用が確認された脆弱性」のカタログ | 該当すれば最優先 |
| EPSS | 今後 30 日以内に悪用される確率の推定スコア | CVSS と並べて「攻撃されそうか」を見る |
| VEX | 製品が脆弱性の影響を受けるかを表明する形式（`not_affected` / `affected` / `fixed` / `under_investigation`） | 「使っていない」「到達しない」を記録して数を減らす |

数を絞る最後の一歩は「その脆弱な機能を本番で使っているか」の判定で、ここはコードを読まないと答えが出ない。照合は osv-scanner と KEV・EPSS で機械的に行い、使い方の判定だけを LLM に下書きさせ、人が決める運用例は [Claude Code でセキュリティ監査をする](/blogs/wiki/guides/security-audit-with-claude-code/) を参照。

## 関連ページ

- [Claude Code でセキュリティ監査をする](/blogs/wiki/guides/security-audit-with-claude-code/) — 脆弱性の影響判定を毎朝回す運用
- [エアギャップ攻撃](/blogs/wiki/concepts/air-gap-attack/) — ネットワークを持たない環境から電磁波・音響などで漏えいさせる攻撃経路

## ソース記事

- [Exposure Management](/blogs/posts/2026/03/exposure-management/) — 2026-03
- [脆弱性の「うちは影響ある？」を毎朝 Claude に下書きさせる — 照合は機械、判定は AI、決めるのは人](/blogs/posts/2026/12/claude-vulnerability-impact-triage/) — 2026-12-15
