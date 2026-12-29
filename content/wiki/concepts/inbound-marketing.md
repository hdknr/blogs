---
title: "インバウンドマーケティング"
description: "顧客に発見・選択してもらう設計思想と、それを支える CRM/MA/CMS の運用パターン"
date: 2026-04-15
lastmod: 2026-04-28
aliases: ["inbound marketing", "インバウンド"]
related_posts:
  - "/posts/2026/04/inbound-marketing-guide/"
  - "/posts/2026/04/hubspot-pro-merits/"
  - "/posts/2026/04/hubspot-hscachebuster/"
tags: ["マーケティング", "ma", "crm", "コンテンツマーケティング", "SEO"]
---

## 概要

インバウンドマーケティングは、広告で「押し込む」のではなく、見込み客が**自ら検索・発見してたどり着く**コンテンツとオファーを用意する顧客獲得の設計思想。HubSpot 創業者ブライアン・ハリガンと共著者らが体系化したフレームワークが広く知られる。

中核には **Attract（惹きつける）→ Engage（関わる）→ Delight（喜ばせる）** のフライホイールがあり、既存顧客の満足が次の Attract の燃料になる循環を狙う。

## 4 つのフェーズ

| フェーズ | 主な施策 | KPI 例 |
|---|---|---|
| **Attract** | SEO・ブログ・SNS・動画 | 検索流入・記事読了・指名検索数 |
| **Convert** | LP・フォーム・CTA | リード獲得数・コンバージョン率 |
| **Close** | メールナーチャリング・CRM・営業シーケンス | 商談化率・受注率 |
| **Delight** | カスタマーサクセス・コミュニティ・NPS 改善 | LTV・継続率・推奨度 |

## アウトバウンドとの違い

- **アウトバウンド**: 広告・テレアポ・展示会など「企業 → 顧客」へのプッシュ
- **インバウンド**: 検索・SNS・口コミなど「顧客 → 企業」のプル
- 両者は二者択一ではなく、**コンテンツ資産がプル / 広告がプッシュ**という補完関係で設計される

## 実装に必要な技術コンポーネント

- **CMS**: 検索流入を支えるコンテンツ配信基盤（HubSpot CMS / WordPress / 自社）
- **CRM**: 流入したリードの履歴を一元管理する顧客データ基盤
- **MA（マーケティングオートメーション）**: シナリオ別のメールナーチャリング・スコアリング
- **アナリティクス**: 流入チャネル・コンテンツ別の貢献度測定

これらを統合パッケージで提供するのが [HubSpot](/blogs/wiki/tools/hubspot/) の事業領域。

## 押さえどころ

- **コンテンツ資産は減価しない**: 一度作った優良記事は長期間トラフィックを稼ぎ続けるため、ROI 計算は単発キャンペーンと別軸で評価する
- **検索行動の変化に追従**: AI 検索（Perplexity / ChatGPT 検索）への露出最適化（GEO / AEO）も視野に
- **オフラインとの統合**: Web 行動と営業活動・サポート履歴を CRM 上で同じタイムラインに乗せると効果が読める

## 関連ページ

- [HubSpot](/blogs/wiki/tools/hubspot/) — インバウンド思想を製品化した代表的プラットフォーム
- [STP分析](/blogs/wiki/concepts/stp-analysis/) — 「誰に・何を」を決める基本戦略。CRM/MA のデータで検証可能に回せる
- [コミュニティ型サブスク](/blogs/wiki/concepts/community-subscription/) — Delight のコミュニティ施策を商品の中心に置いたモデル

## ソース記事

- [HubSpot Pro プランの実用メリット](/blogs/posts/2026/04/hubspot-pro-merits/) — 2026-04-28
- [HubSpot CMS の hsCacheBuster](/blogs/posts/2026/04/hubspot-hscachebuster/) — 2026-04-23
- [インバウンドマーケティング徹底入門](/blogs/posts/2026/04/inbound-marketing-guide/) — 2026-04-15
