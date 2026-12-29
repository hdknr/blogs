---
title: "Microsoft 365 Copilot"
description: "Word・Excel・PowerPoint・Teams・Outlook に組み込まれ、社内データ(メール・会議・ドキュメント)を文脈に理解して回答・生成する Microsoft の AI アシスタント"
date: 2026-07-15
lastmod: 2026-12-29
aliases: ["M365 Copilot", "Microsoft 365 Copilot", "Copilot Chat", "Copilot Cowork", "Copilot Studio", "宣言型エージェント", "フェデレーテッド コネクタ"]
related_posts:
  - "/posts/2026/06/m365-copilot-getting-started/"
  - "/posts/2026/12/m365-copilot-chat-external-mcp/"
tags: ["Microsoft 365", "Copilot", "Teams", "Excel", "Outlook", "AIアシスタント", "mcp"]
---

## 概要

Microsoft 365 Copilot は Word・Excel・PowerPoint・Teams・Outlook などの M365 アプリに直接組み込まれた AI アシスタント。単なるチャット AI ではなく、社内データ（Exchange メール・Teams 会議録・SharePoint ドキュメント）を文脈として理解した上で回答・生成できる点が特徴。2026年1月には Anthropic の Claude モデルがほとんどの商用テナント（EU/英国を除く）でデフォルト有効化され、同年3月の「Wave 3」で自律タスク実行「Copilot Cowork」も登場した。

## 詳細

### 導入直後に試したい機能

| 機能 | できること |
|---|---|
| **Copilot Chat**（旧 M365 Chat） | 社内メール・会議録・ドキュメントを横断検索。情報収集の起点 |
| **Teams 会議要約** | 要点・アクションアイテムを自動生成（2026年3月から日本語音声要約に正式対応） |
| **Word 下書き** | 「Copilot で下書き」で提案書・報告書のたたき台を生成 |
| **Excel データ分析** | 自然言語で傾向分析・フィルタ・予測。テーブル化(Ctrl+T)しておくと精度が上がる |
| **Outlook 返信** | メール返信の下書き・長いスレッドの3行要約 |

### 使いこなしのコツ

- プロンプトは具体的に（相手・文体・目的を明示）
- 数値・日付・固有名詞は必ずソースを確認（出力を鵜呑みにしない）
- 全機能を一度に使わず「今週は Teams 要約だけ」と1機能ずつ習慣化する

### 料金（2026年時点・税抜年払い）

| プラン | 月額/ユーザー |
|---|---|
| Microsoft 365 Copilot（法人） | 約4,497円 |
| Copilot Business（中小企業向け） | 約2,698円 |

いずれも既存 M365 ライセンスへのアドオン。

## 自社の MCP サーバーをつなぐ

> 2026 年 12 月 23 日に Microsoft の公式文書を中心に調べた内容で、実際の環境では確かめていない。

利用者が Copilot チャットの画面から任意の MCP サーバーを自分で追加する機能は見つかっていない。管理者の設定か、エージェントやプラグインの作成が必要になる。

| | ① Copilot Studio | ② 宣言型エージェント | ③ フェデレーテッド コネクタ |
|---|---|---|---|
| エージェント | 画面で作る | 定義ファイルで作る（Git で管理できる） | 作らない（管理者が登録する） |
| 使える人 | 公開した範囲の社員 | 公開した範囲の社員 | **有料ライセンスを持つ人だけ** |
| Word・Excel などの中の Copilot | **呼び出せない**（Copilot チャットと Teams は可） | エージェント自体は対応 | 呼び出せる（対応アプリは文書により違う） |
| 認証 | なし・API キー・OAuth 2.0 | なし・OAuth・Entra SSO（API キーは不可） | なし・OAuth 2.0・Entra SSO |
| 書き込みツールの承認 | **承認なしが既定** | `readOnlyHint: true` でないツールは確認が出る | 承認が必要（既定） |

**選び方**

- 全員が有料ライセンスを持つなら、まず ③
- 持たない人にも使わせるなら ① か ②。画面で作るなら ①、Git で管理したい・Office アプリの中でも使いたいなら ②（MCP のアクションが目的のアプリで動くかを先に確かめる）
- スキルやエージェントも一緒に配りたいなら、配布用パッケージの「プラグイン」

**MCP サーバー側の準備**

- インターネットから HTTPS で届くエンドポイント。②③ は呼び出し元の固定 IP が案内されている
- Copilot Studio が対応するのは **Streamable HTTP だけ**（SSE は 2025 年 8 月以降サポート外）
- 利用者ごとに見せるデータを変えるなら、共有の API キーではなく OAuth 2.0 の認可コードフロー
- コールバック URL を IdP に登録する。① は画面に表示される URL、②③ は `https://teams.microsoft.com/api/platform/v1.0/oAuthRedirect`
- Entra ID は動的なクライアント登録に対応しないので、静的な登録にする

**検証で必ず見ること**: 作った人以外のアカウントで、**その人自身の ID でデータが返るか**。① はツールの資格情報を「End user」（既定）のままにする。作った人の資格情報にすると、全員が作った人として呼ぶことになる。

**費用（standard harness の ①）**: 有料ライセンスを持つ本人の ID で使うなら追加課金はない（公正な利用の上限の範囲）。持たない人は Copilot クレジットを消費し、回答 2 + アクション 5 = 7 クレジット、約 0.07 ドルが最小に近い試算（1 クレジット 0.01 ドル）。自社の MCP の呼び出しがアクションとして数えられるかは明記が見つかっていない。Microsoft Copilot harness は画面も課金も違う。

**確かめきれていないこと**: Amazon Cognito など特定の IdP で通るか、② の MCP のアクションが Office アプリごとにどこまで動くか、閉域網で接続できるか。

## 関連ページ

- [Claude Code](/blogs/wiki/tools/claude-code/) — 同じく Claude を基盤に使う開発者向けエージェント
- [AI エージェント](/blogs/wiki/concepts/ai-agent/) — Copilot Cowork の自律タスク実行に関わる概念
- [MCP](/blogs/wiki/concepts/mcp/) — 自社のツールやデータを Copilot につなぐ規格
- [AWS から Microsoft 365 API を呼ぶ認証](/blogs/wiki/guides/m365-graph-auth-from-aws/) — 逆向きに、外のプログラムから M365 のデータを扱う

## ソース記事

- [M365 Copilot の使い方入門：会社導入後に知っておきたい基本と活用術](/blogs/posts/2026/06/m365-copilot-getting-started/) — 2026-06-24
- [自社の MCP サーバーを Microsoft 365 の Copilot チャットから使うには — 3 つの方法と準備・費用](/blogs/posts/2026/12/m365-copilot-chat-external-mcp/) — 2026-12-23
