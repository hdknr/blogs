---
title: "ソーシャルコマース（SNS 系 EC 連動）"
description: "Instagram・TikTok Shop・YouTube ショッピング・LINE Lineup など SNS 系 EC 連動を『送客型／完結型』で整理。購入がどこで完結するかで受注・在庫連携の設計が変わる"
date: 2026-07-15
lastmod: 2026-07-15
aliases: ["ソーシャルコマース", "SNS EC", "TikTok Shop", "Instagram ショッピング", "Lineup", "ライブコマース"]
related_posts:
  - "/posts/2026/07/sns-ec-integration/"
tags: ["ソーシャルコマース", "EC", "TikTok Shop", "Instagram", "line"]
---

## 概要

「SNS で商品を売る」はチャネルによって中身がまるで違う。最初に押さえるべきは **購入がどこで完結するか**で、これを取り違えると既存 EC・受注/在庫管理システムとの連携設計を丸ごと間違える。SNS はショーケースで決済・出荷は自社 EC 側の **送客型** と、アプリ内で購入まで完結する **完結型** に大別できる。

## 詳細

### チャネル比較

| チャネル | 型 | 購入完結場所 | 日本での状況 | 主な役割 |
|---|---|---|---|---|
| Instagram ショッピング | 送客型 | 自社 EC | 提供中・利用料無料 | 発見 → 自社 EC 送客 |
| YouTube ショッピング アフィリエイト | 送客型 | 楽天市場 | 2026/2 導入・楽天が初パートナー | クリエイター経由の送客 |
| TikTok Shop | 完結型 | アプリ内 | 2025/6/30 開始・急成長 | 発見 → 即購入（ライブ/動画） |
| Lineup（LINE） | 完結型 | LINE 内 | 提供中・月額3,000円〜 | 既存顧客のリピート |

- **Instagram ショッピング**: Meta のカタログに商品を登録し投稿・ストーリー・リールに商品タグを付けて自社 EC へ送客。機能利用料は無料
- **YouTube ショッピング アフィリエイト**: クリエイターが動画に他社商品をタグ付けし成果報酬。日本では楽天市場が初パートナー
- **TikTok Shop**: 動画・ライブから離脱せず購入完結する発見型 EC。日本はローンチ3ヶ月で GMV 約30億円
- **Lineup**: LINE 公式アカウントを EC 化。新規発見でなく友だちのリピート（リテンション）に効く

### 送客型 vs 完結型のバックエンド設計

- **送客型（Instagram / YouTube）**: 購入は自社 EC / 楽天側で完結し既存フローをそのまま使える。連携の主眼は「商品カタログ（データフィード）を各チャネルへ正しく同期すること」
- **完結型（TikTok Shop / Lineup）**: チャネル側に注文が溜まるため、**自社の一元管理システム（OMS）へ取り込み在庫を各チャネルへ配分する**仕組みが要る。複数チャネル並行運用ほど在庫のダブルブッキングを防ぐ一元管理の重要性が増す

チャネルを増やすほど、受注・在庫を束ねる一元管理の設計が成否を分ける。

### 本記事のスコープ外の主要チャネル

Facebook Shops / Pinterest（同じ送客型）、メルカリ/ラクマ（C2C フリマ）、楽天ライブ・Amazon Live・SHOPROOM 等のライブコマース専業（2026年は「ライブコマース元年」、市場規模約2,800億円予測）も主要プレイヤー。

## 関連ページ

- [EC 一元管理（OMS/WMS）](/blogs/wiki/concepts/ec-order-management/) — 完結型の注文・在庫を束ねる基盤
- [LOGILESS](/blogs/wiki/tools/logiless/) — 受注・在庫・出荷を一体で自動化する OMS/WMS
- [キュレーション型EC・リテールDX](/blogs/wiki/concepts/curated-ec/) — EC の差別化アプローチ
- [LINE](/blogs/wiki/tools/line/) — Lineup の土台になる公式アカウントとミニアプリ

## ソース記事

- [SNS 系の EC 連動を整理する: Instagram・TikTok Shop・YouTube ショッピング・LINE(Lineup)](/blogs/posts/2026/07/sns-ec-integration/) — 2026-07-02
