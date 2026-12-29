---
title: "AWS から Microsoft 365 API を呼ぶ認証"
description: "AWS の Lambda や ECS から Microsoft Graph を呼ぶときの認証設計。アプリ専用の認証、AWS の短命トークンを使う鍵なしの連携、条件付きアクセス、権限の絞り込み、情シスへの確認事項"
date: 2026-12-29
lastmod: 2026-12-29
aliases: ["Microsoft Graph 認証", "HENNGE One", "フェデレーション資格情報", "アウトバウンド ID フェデレーション", "GetWebIdentityToken", "client credentials flow", "アプリ専用の認証"]
related_posts:
  - "/posts/2026/12/hennge-one-aws-m365-api-auth/"
tags: ["Microsoft 365", "Microsoft Graph", "Entra ID", "HENNGE One", "aws"]
---

## 概要

AWS のバッチやサービスから Microsoft 365 の API（Microsoft Graph）を呼ぶときは、**人のログインを使わない「アプリ専用の認証」**にする。HENNGE One などの SSO が週 1 回ログアウトさせる環境でも、プログラムは Entra ID から直接トークンを受け取るので影響を受けない。アプリの身元は、鍵を保管しない **AWS の短命トークン**で示すのが第一候補。

> 2026 年 12 月 23 日に Microsoft と AWS の公式文書を中心に調べた内容で、実際の環境で動かして確かめたものではない。HENNGE One の設定の詳細は管理者への確認が必要。

## アプリ専用か、委任か

| | アプリ専用 | 委任 |
|---|---|---|
| 向く処理 | 夜間バッチ、通知、データの同期 | 利用者本人として操作する画面 |
| 人のログイン | 不要 | 最初に必要。失効したらやり直す |
| 権限の範囲 | 絞らないと全社のデータに届くことがある | ログインした人の範囲まで |
| 管理者の同意 | 必要 | 権限による |

- 避けたいのは、**担当者のアカウントでログインした状態をバッチが使い回す作り**。ログアウトのほか、異動や退職でも止まる
- API がアプリ専用に対応しているかは、Graph の権限の一覧で「Application」の欄を確かめる
- 委任しか使えないなら、リフレッシュトークン（サーバー側のアプリで通常 90 日）はいつか失効する前提で、更新失敗の通知と再ログインの手順を用意する

## アプリの身元を示す手段

| 手段 | 保管する秘密 | 評価（記事の筆者による順位） |
|---|---|---|
| AWS の短命トークン（フェデレーション資格情報） | なし | 第一候補 |
| 証明書 | 秘密鍵 | 第二候補。期限の管理が必要 |
| クライアントシークレット | 文字列 | Microsoft は本番での利用を勧めていない |

### AWS の短命トークンを使う手順

1. AWS アカウントでアウトバウンド ID フェデレーションを有効にし（アカウントごとに 1 回）、返ってくる発行者の URL を控える

   ```bash
   aws iam enable-outbound-web-identity-federation
   ```

2. Lambda や ECS のロールに `sts:GetWebIdentityToken` を許可する
3. Entra ID のアプリの「フェデレーション資格情報」に登録する

   | 項目 | 値 |
   |---|---|
   | Issuer | 控えた発行者の URL |
   | Subject | IAM ロールの ARN |
   | Audience | `api://AzureADTokenExchange` |

4. リージョンの STS で `get_web_identity_token` を呼び、返った JWT を `client_assertion` として Entra ID のトークンに交換する

   ```text
   POST https://login.microsoftonline.com/<テナント ID>/oauth2/v2.0/token
   grant_type=client_credentials
   client_id=<アプリのクライアント ID>
   scope=https://graph.microsoft.com/.default
   client_assertion_type=urn:ietf:params:oauth:client-assertion-type:jwt-bearer
   client_assertion=<AWS の JWT>
   ```

つまずきやすい点:

- **STS のエンドポイント** — グローバルエンドポイントは非対応。`https://sts.<リージョン>.amazonaws.com` を指定する
- **署名方式** — `RS256` を選ぶ。AWS は `ES384` も選べるが、Entra ID が正式に対応するのは RS256 だけ
- **反映待ち** — 登録の直後は失敗することがあるので、少し待って再試行する
- **古い boto3** — `get_web_identity_token` がない。Lambda に最初から入っている版に頼らず、パッケージに含める

### 証明書を使う場合

秘密鍵は AWS Secrets Manager などに置いて読めるロールを限定し、期限切れの前に通知する。交換は新旧の両方を Entra ID に登録してから切り替える。

## 条件付きアクセスと送信元 IP

アプリ専用の認証には、利用者向けとは別の**ワークロード ID 向けの条件付きアクセス**がある。条件は場所とリスク、制御はブロックだけ。対象は自社テナントに登録した単一テナントのアプリで、作成と変更には Workload Identities Premium が必要。

- 使っていれば、AWS からのアクセスが拒否されることがある
- 使っていなければ、「社外の IP からは使わせない」制限がこの経路に掛かっていない可能性がある
- HENNGE One のログイン時の制限も、**この経路には効かないと考える**

どちらの場合も、プライベートサブネットと Elastic IP を付けた [NAT Gateway](/blogs/wiki/tools/nat-gateway/) で送信元 IP を固定しておくと話が進めやすい。

## 権限を絞る

`Mail.Read` をアプリに付けると、全社員のメールボックスが対象になる。

| 対象 | 絞り方 | 注意 |
|---|---|---|
| メール・予定表 | Exchange Online の RBAC for Applications | Entra ID 側の全社向けの権限を外さないと効かない |
| SharePoint | `Sites.Selected` でサイトごとに許可する | 権限を付けただけではどのサイトにも届かない |

## ログ

- **Entra ID** — サービスプリンシパルのサインインログでトークンの取得を確かめる
- **Microsoft Graph** — アクティビティログで呼ばれた API を確かめる（Entra ID P1 か P2 と、ログの送り先が必要）
- **AWS** — 処理の ID と API の応答コードを残す
- Entra ID のアプリは**用途ごとに分ける**。使い回すとどの処理か区別しにくい

失敗したら `AADSTS` で始まるエラーコードを控え、資格情報の誤りかポリシーによる拒否かを見分ける。

## 情シスへの確認事項

- 週 1 回のログアウトは HENNGE One と Entra ID のどちらの設定か（Entra ID の「サインインの頻度」の既定値は 90 日）
- アプリの登録と管理者の同意の手順、フェデレーション資格情報を許可できるか
- ワークロード ID 向けの条件付きアクセスの有無と、許可する IP の申請方法
- 外部連携のセキュリティ審査や例外申請の要否
- API から送るメールに、HENNGE One の誤送信対策などが掛かるか

HENNGE One は 2026 年 10 月にプランを改定し、既存の契約は 2027 年 4 月 1 日以降の更新から新プランに移る。契約中の機能はプラン名だけで判断しない。

## 関連ページ

- [RFC 7523 / JWT Bearer Grant](/blogs/wiki/concepts/jwt-bearer-grant/) — 署名付き JWT を提示してトークンをもらう考え方
- [Microsoft 365 Copilot](/blogs/wiki/tools/m365-copilot/) — 同じ Entra ID を使う、M365 側の AI
- [AI エージェントのシークレット管理](/blogs/wiki/guides/ai-agent-secret-management/) — 長期の鍵を持たせない設計
- [セキュリティガバナンス](/blogs/wiki/concepts/security-governance/) — ID 管理基盤と SSO の位置づけ
- [Amazon Bedrock AgentCore](/blogs/wiki/tools/amazon-bedrock-agentcore/) — IAM ロールで動く AWS の実行環境

## ソース記事

- [HENNGE One のログアウトで止めない、AWS から Microsoft 365 API への認証設計](/blogs/posts/2026/12/hennge-one-aws-m365-api-auth/) — 2026-12-23
