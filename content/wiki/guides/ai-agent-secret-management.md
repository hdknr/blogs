---
title: "AI エージェント時代のシークレット管理"
description: "AI エージェントが平文の .env にアクセスする問題への対策ガイド。資格情報をエージェントに渡さず、外側のプロキシで差し込む設計"
aliases: ["代理トークン", "surrogate token", "proxy-injected", "ネットワークシークレット"]
date: 2026-04-06
lastmod: 2026-12-16
related_posts:
  - "/posts/2026/03/1password-unified-access-ai-agent/"
  - "/posts/2026/12/muse-ai-agent-security-design/"
  - "/posts/2026/12/claude-code-headless-cloud-vs-aws/"
tags: ["セキュリティ", "シークレット管理", "AI エージェント", "1Password"]
---

## 概要

AI エージェント（Claude Code、Cursor）はローカルの .env から平文で API キーを読み込む。1Password Unified Access は just-in-time シークレット供給でメモリ上でのみ提供。スコープ付きクレデンシャルと MCP 連携で実現。

## 資格情報をエージェントの外で差し込む

一歩進んだ設計は、**エージェントの実行環境に本物の資格情報を一切置かない**こと。エージェントにはダミーの値だけを渡し、外向き通信がエージェントの外にあるプロキシを通るときに本物へ差し替える。プロンプトインジェクションで「トークンを送れ」と誘導されても、送れるのは偽物になる。

| 実装例 | やり方 |
|---|---|
| Meta Muse | 資格情報は隔離セルの外の authd が保管し、エージェントには代理トークン（surrogate）を発行。許可判断役の Sentinel が通したあと、ネットワーク境界で本物に差し替える |
| Claude Code on the web | GitHub の認証情報は Anthropic 側で暗号化保管され VM に入らない。VM 内の `GH_TOKEN` は `proxy-injected` という代わりの値で、VM 外の GitHub プロキシが本物を付ける。その他の秘密は「ネットワークシークレット」として、指定ホストへの通信にだけプロキシが付与する |
| AWS 上の自前構成 | 長期のアクセスキーを持たせず、ECS タスクロールや実行ロールで認証。外部サービスの秘密は環境変数ではなく外側のプロキシや AgentCore Identity で付与する |

注意点:

- 環境変数は「その環境を使う人なら誰でも読める」扱いのことがある（Claude Code on the web の環境変数など）。秘密は専用の仕組みに置く
- 手元で小さく始めるなら、コンテナや devcontainer にホストの資格情報をマウントせず、資格情報を要る操作はラッパースクリプトや MCP サーバー側に持たせる
- 承認と許可の判断も、エージェントが書き換えられない場所（権限設定・hook・外部の UI）に置く

## 関連ページ

- [隠れた文脈の露出](/blogs/wiki/concepts/hidden-context-exposure/) — システムプロンプトに API キーを置かない理由
- [Claude Code](/blogs/wiki/tools/claude-code/) — シークレット管理が必要な環境
- [プロンプトインジェクション](/blogs/wiki/concepts/prompt-injection/) — シークレット漏洩につながる攻撃
- [Meta Muse](/blogs/wiki/tools/meta-muse/) — 代理トークンと出口での差し替え
- [Claude Code をクラウドで動かす](/blogs/wiki/guides/claude-code-cloud-execution/) — GitHub トークンを VM に入れない作り
- [AWS から Microsoft 365 API を呼ぶ認証](/blogs/wiki/guides/m365-graph-auth-from-aws/) — 短命トークンで鍵を持たない連携の実例

## ソース記事

- [1Password Unified Access](/blogs/posts/2026/03/1password-unified-access-ai-agent/) — 2026-03
- [Meta の AI エージェント Muse のセキュリティ設計を読む — 「侵害される前提」の隔離と 100 万ドル超のバグバウンティ](/blogs/posts/2026/12/muse-ai-agent-security-design/) — 2026-12-15
- [Claude Code をヘッドレスで動かす 3 つの置き場所 — on the web の仕組みと AWS 上の構成](/blogs/posts/2026/12/claude-code-headless-cloud-vs-aws/) — 2026-12-14
