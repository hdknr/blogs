---
title: "HubSpot"
description: "インバウンドマーケティングを軸とした CRM・MA・営業統合プラットフォーム"
date: 2026-04-28
lastmod: 2026-10-30
aliases: ["hubspot crm", "hubspot pro"]
related_posts:
  - "/posts/2026/04/hubspot-hscachebuster/"
  - "/posts/2026/04/hubspot-pro-merits/"
  - "/posts/2026/07/hubspot-eu-email-tracking-consent/"
  - "/posts/2026/08/hubspot-custom-signals/"
  - "/posts/2026/08/hubspot-meeting-notes-to-properties/"
  - "/posts/2026/08/airtable-vs-hubspot-ma-cost/"
  - "/posts/2026/10/hubspot-live-site-migration/"
tags: ["HubSpot", "crm", "ma", "インバウンドマーケティング", "営業"]
---

## 概要

HubSpot は CRM（顧客管理）、MA（マーケティングオートメーション）、営業支援、カスタマーサポート、CMS を 1 つのプラットフォームに統合した SaaS。インバウンドマーケティング思想（顧客に「見つけてもらう」発想）を製品化したのが特徴。

公式: <https://www.hubspot.com/>

## エディション

無料プランから始めて、Starter / Professional / Enterprise へとステップアップする構成。

- **Free**: CRM の基本機能・コンタクト管理・基本フォーム
- **Starter**: 小規模ビジネス向け・有料機能の入口
- **Professional**: ワークフロー自動化・カスタムレポート・SEO 推奨機能などが揃う中核プラン
- **Enterprise**: 大規模組織向け・カスタムオブジェクト・高度な権限管理

Pro プランは「機能の網羅性」と「価格」のバランス点で、本格運用の最初の選択肢になりやすい。

## 主要機能

- **CRM**: 顧客・商談・タスクの一元管理。無料から使える
- **マーケティング**: メールマーケティング、ランディングページ、SEO 推奨、ワークフロー
- **セールス**: シーケンス（メール自動送信）、ミーティング予約、商談パイプライン管理
- **サービス**: チケット管理、ナレッジベース、フィードバック収集
- **CMS**: コンテンツ配信用 CMS（テーマ・モジュール開発可能）
- **オペレーションズ**: データ同期・カスタムコード・ガバナンス

## 開発者向けの留意点

CMS Hub のテーマ開発では **`hsCacheBuster`** などの内部キャッシュ制御パラメータが付与される。テンプレート上書きやキャッシュ無効化の挙動把握が、フロント実装のトラブルシュート上重要になる。

## 稼働中サイトの CMS 移行

HubSpot はページ設定のドメイン選択肢に**接続済み**（DNS が HubSpot を向いている）のドメインしか出さない。`www` を接続した瞬間に旧サイトは見えなくなるので、`www.` 自体を確認期間の作業場所にはできない。

- **定石は移行専用サブドメイン**（`new.` など）で作り込み、切り替え日に `www.` へ移す。そのサブドメインには移行対象のページしか置かない。システムドメイン（`hs-sites`）や停止の許容も選択肢だが、付け替えや停止のコストがある
- **切り替えの順番は SSL 事前発行 → ページのドメイン変更 → 公開 → DNS**。DNS を最後にすれば停止時間はゼロにできる
- SSL の事前発行（事前プロビジョニング）は「ホスティングドメインを接続」で「**レコードを手動で更新**」を選び、バナーから行う。「自動的に接続」は DNS プロバイダーの権限で `www` まで書き換えてしまう。追加する TXT（`_acme-challenge`・`_cf-custom-hostname`）は旧サイトに影響しない。CAA レコードがあれば `pki.goog` を許可に入れる
- 稼働中の別サイトのドメインに相乗りして作り込むと、まとめて移せず、未接続の `www.` は管理画面で選べないため、CMS Pages API の `domain` で付け替える（開発者しかできない作業になる）
- 切り戻し先の DNS は手順書ではなく `dig` で現物を確かめる

## EU/UK 宛メールでの制約

EU/UK のコンタクトにマーケティングメールを送る場合、**HubSpot の機能名と法令が 1 対 1 で対応していない**ため設計を誤りやすい。「送れるか」（ePrivacy 13条）と「開封・クリックを測れるか」（ePrivacy 5条3項）は別問題であり、送信可・トラッキング不可という状態が普通に発生する。

製品仕様上の制約も大きい。メールトラッキング（開封ピクセル・計測リンク）は ePrivacy の同意対象になるが、HubSpot 側には**地域別・コンタクト別のトラッキング切替が上位プランにも存在しない**。アカウントレベルの 4 トグルとメール単位の ON/OFF しかなく、しかもメール単位の設定は**送信後に変更できない**。「処理の法的根拠」プロパティーは GDPR 6条・ePrivacy 13条に効くもので、**5条3項（計測の同意）には効かない**点も設計ミスの温床になる。

既存コンタクトの同意状態を「一旦リセットして全員に許諾メールを送る」のは最もリスクの高い操作にあたる。詳細は [EU/UK 宛メールのトラッキング同意設計](/blogs/wiki/guides/hubspot-eu-email-consent/) を参照。

## カスタムシグナル（Breeze Intelligence）

「買いのサイン」を自然言語で記述すると、AI が Web を監視して該当する動きを拾う機能。バイヤーインテントの検知条件をルールではなく文章で定義できる点が従来のリードスコアリングとの差。

## 議事録をリードプロパティーに落とす

商談議事録の AI 要約は「読める」が「効かない」。要約テキストのままではセグメントにも自動化にも使えないため、**構造化されたプロパティーへ落とす** 工程が要る。スマートプロパティー／データエージェントがその役割を担う。

## Airtable とのコスト比較

Marketing Hub Professional は年契約で初年度 $12,600（オンボーディング $3,000 が必須）。Airtable Team 20 席の $4,800 に対し約 2.6 倍。課金軸が違う（コンタクト数 vs 座席数）ため規模で損益分岐が動く。**カスタムオブジェクトは Enterprise 限定**。

詳細: [Airtable](/blogs/wiki/tools/airtable/)

## 関連ページ

- [インバウンドマーケティング](/blogs/wiki/concepts/inbound-marketing/) — HubSpot の根幹思想
- [EU/UK 宛メールのトラッキング同意設計](/blogs/wiki/guides/hubspot-eu-email-consent/) — 法令の3層整理と製品仕様
- [メール認証（SPF/DKIM/DMARC）](/blogs/wiki/concepts/email-authentication/) — 到達性の前提
- [LINE](/blogs/wiki/tools/line/) — LIFF で LINE の友だちとコンタクトを紐づける

## ソース記事

- [HubSpot Pro プランの実用メリット](/blogs/posts/2026/04/hubspot-pro-merits/) — 2026-04-28
- [HubSpot CMS の hsCacheBuster](/blogs/posts/2026/04/hubspot-hscachebuster/) — 2026-04-23
- [HubSpot で EU/UK 宛にメールを送るときの注意点 ── トラッキング同意と製品仕様の実務メモ](/blogs/posts/2026/07/hubspot-eu-email-tracking-consent/) — 2026-07-28
- [HubSpot のカスタムシグナル — 「買いのサイン」を自然言語で書くと AI が Web を見張ってくれる](/blogs/posts/2026/08/hubspot-custom-signals/) — 2026-08-05
- [HubSpot で商談議事録をリードプロパティーに落とす — AI 要約は「読める」が「効かない」](/blogs/posts/2026/08/hubspot-meeting-notes-to-properties/) — 2026-08-05
- [Airtable と HubSpot、MA 運営コストはどちらが安いか](/blogs/posts/2026/08/airtable-vs-hubspot-ma-cost/) — 2026-08-15
- [稼働中のサイトを HubSpot CMS へ止めずに移す — 定石と、やってしまった例](/blogs/posts/2026/10/hubspot-live-site-migration/) — 2026-10-29
