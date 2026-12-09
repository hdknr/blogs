---
title: "Apple の非表示 App（Unlisted App）で配信する"
description: "App Store の検索に載らずダイレクトリンクでだけ入手できる非表示 App の配信手順。ビルド・署名・アップロードは通常公開と同じで、違いは審査後の Unlisted App Distribution 申請と承認だけ"
date: 2026-12-09
lastmod: 2026-12-09
aliases: ["Unlisted App", "非表示 App", "Unlisted App Distribution", "ダイレクトリンク配信", "限定公開アプリ"]
related_posts:
  - "/posts/2026/12/apple-unlisted-app-build/"
tags: ["ios", "App Store Connect", "Unlisted App", "Xcode", "アプリ配信"]
---

## 概要

**非表示 App（Unlisted App）** は App Store 上に存在するが、検索・カテゴリ・おすすめ・ランキングに載らず、**ダイレクトリンクを知っている人だけ**が入手できる配信形態。社内イベント用、特定取引先向け、会員限定のアプリなど、一般公開はしたくないが TestFlight（期限付きのベータ配信）や MDM 配布でもない、というときに使う。

## 詳細

### ビルドは通常公開とまったく同じ

非表示 App 専用のビルド設定や署名の要件はない。

- 証明書は **Apple Distribution**、プロファイルは **App Store** 用
- アップロードは Xcode Organizer（Archive → Distribute App）や Transporter から通常どおり
- CI の `ExportOptions.plist` も `method` は `app-store-connect`（Xcode 15.3 より前の旧値は `app-store`）のまま。手動署名の `provisioningProfiles` 指定もそのまま使える

### 違いは「申請と承認」だけ

| 手順 | 内容 | 通常公開との差 |
|---|---|---|
| 1 | Archive・署名・アップロード | 同じ |
| 2 | App Store Connect でアプリ登録とビルドの紐付け。配信方法は **Public のまま** | 同じ（設定値に注意） |
| 3 | 審査メモ（Review Notes）に非表示配信の意図を書き、**最終版として**審査に提出 | 同じ（メモの内容だけ） |
| 4 | [Unlisted App Distribution](https://developer.apple.com/support/unlisted-app-distribution/) のフォームから申請（Account Holder・Admin・App Manager） | 非表示 App 固有 |
| 5 | Apple が承認すると「価格および配信状況」の配信方法が Unlisted に変わる | 非表示 App 固有 |

- ベータ版やリリース前版のアプリは申請が却下される。審査提出済みか公開済みであることが前提
- 承認後のバージョンアップは、通常どおりビルドを上げて審査に出すだけで、非表示のまま配信される

### 既存アプリを切り替える場合

- 一般公開中のアプリも同じ申請で非表示に切り替えられ、配信リンクは変わらない。Apple の案内では新しいビルドの提出は要件に挙がっていない（「再アップロード不要」と明記されているわけではない）
- Apple Business Manager / Apple School Manager 向けの**カスタム App（私的配信）は直接変換できない**。新しいアプリレコードを作り Public で配信してから申請する

## 関連ページ

- [Capacitor](/blogs/wiki/tools/capacitor/) — Web 技術で iOS アプリを作り、同じ App Store 配信の流れに乗せる

## ソース記事

- [Apple の非表示 App（Unlisted App）はビルド方式が変わる？ — 証明書・プロファイルは通常公開と同じ](/blogs/posts/2026/12/apple-unlisted-app-build/) — 2026-12-09
