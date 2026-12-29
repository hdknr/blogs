---
title: "HENNGE One のログアウトで止めない、AWS から Microsoft 365 API への認証設計"
description: "HENNGE One で Microsoft 365 のログインを管理している会社で、AWS の Lambda や ECS から Microsoft Graph などの API を呼ぶときの認証設計。アプリ専用の認証、AWS の短命トークンを使った鍵なしの連携、条件付きアクセス、権限の絞り込み、情シスへの確認事項を整理する。"
date: 2026-12-23
lastmod: 2026-12-23
slug: "hennge-one-aws-m365-api-auth"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/844#issuecomment-7983049175"
categories: ["セキュリティ"]
tags: ["Microsoft 365", "Microsoft Graph", "Entra ID", "HENNGE One", "aws"]
---

## はじめに

HENNGE One で Microsoft 365 のログインを管理している会社では、「週に 1 回ログアウトされ、ログインし直す」という運用を見かけます。この環境で、AWS の Lambda や ECS から Microsoft 365 の API を呼ぶと、連携も週 1 回止まるのでしょうか。

答えは**認証の方式しだい**です。人のログインを使わない「アプリ専用の認証」にすれば、HENNGE One のログアウトの影響を受けません。この記事では、止まらない方式の選び方と、作る前に確かめることをまとめます。

2026 年 12 月 23 日に、Microsoft と AWS の公式文書を中心に調べた結果です。**実際の環境で動かして確かめたものではありません**。HENNGE のサポートサイトの記事は読めなかったため、HENNGE One の設定の詳細は管理者への確認事項としています。

## プロダクトと用語

| プロダクト | 役割 |
|---|---|
| HENNGE One | クラウドサービス向けの国産セキュリティサービス。ログイン管理（Identity Edition）、情報漏えい対策（DLP Edition）、サイバー攻撃対策（Cybersecurity Edition）がある |
| Microsoft Entra ID | Microsoft 365 の認証基盤（旧 Azure AD）。API を呼ぶためのトークンを発行する |
| Microsoft Graph | メール、予定表、Teams、SharePoint などを操作する Microsoft 365 の API |

| 用語 | 意味 |
|---|---|
| SSO | 1 回のログインで複数のサービスを使えるようにする仕組み |
| アプリ専用の認証 | 人のログインなしに、プログラム自身の ID でトークンを取る方式。OAuth 2.0 の client credentials flow |
| 委任の認証 | ログインした人の代わりに API を呼ぶ方式。その人の権限の範囲で動く |
| サービスプリンシパル | Entra ID に登録したアプリの、テナント（会社の契約単位）内での ID |
| リフレッシュトークン | 期限の切れたアクセストークンを、再ログインなしで取り直すためのトークン |
| フェデレーション資格情報 | 別のサービスが発行したトークンを信頼して、アプリの認証に使う Entra ID の設定 |
| 条件付きアクセス | 場所や端末などの条件でアクセスを制限する、Entra ID の機能 |

## 結論

- **人が関わらない処理は、アプリ専用の認証にする**。人のログインを使わないので、HENNGE One のログアウトの影響を受けません
- **アプリの身元を示す手段は、AWS が発行する短命トークンを先に検討する**。鍵を保管せずに済みます。使えなければ証明書にします
- **HENNGE One のログイン時の制限（接続元の制限など）は、この経路には効かないと考える**。そのぶん、API の権限の絞り込みと監視を自分で用意します

## なぜ HENNGE One のログアウトの影響を受けないのか

![社員のブラウザは HENNGE One で本人確認をしてから Entra ID のトークンを受け取る。AWS の Lambda や ECS は HENNGE One を通らず、証明書か AWS の短命トークンで Entra ID から直接トークンを受け取る。どちらも Microsoft 365 の API に届く](/blogs/images/hennge-one-aws-m365-api-auth-flow.png)

HENNGE One が受け持つのは、人がログインするときの本人確認です。一方、API が受け取るトークンを発行するのは Entra ID です。

アプリ専用の認証では、プログラムが Entra ID に直接トークンを求めます。人のログインがないので、HENNGE One のログイン画面に転送されることもありません。[この方式ではリフレッシュトークンも発行されず](https://learn.microsoft.com/en-us/entra/identity-platform/v2-oauth2-client-creds-grant-flow)、アクセストークンが切れたら取り直すだけです。

避けたいのは、**運用担当者のアカウントでログインした状態を、バッチが使い回す作り**です。ログアウトや再認証のほか、その人の異動や退職でも止まります。

### 「週 1 回」の設定がどこにあるかは確認が必要

週 1 回のログアウトは、HENNGE One 側の設定とは限りません。Entra ID の条件付きアクセスにも、再ログインの間隔を決める「サインインの頻度」があります。Entra ID の[既定値は 90 日](https://learn.microsoft.com/en-us/entra/identity/conditional-access/concept-session-lifetime)なので、1 週間なら HENNGE One か Entra ID のどちらかで設定しているはずです。

## 認証の方式を選ぶ

### アプリ専用か、委任か

| | アプリ専用 | 委任 |
|---|---|---|
| 向く処理 | 夜間バッチ、通知、データの同期 | 利用者本人として操作する画面 |
| 人のログイン | 不要 | 最初に必要。失効したらやり直す |
| 権限の範囲 | 絞らないと全社のデータに届くことがある | ログインした人の範囲まで |
| 管理者の同意 | 必要 | 権限による |

使いたい API がアプリ専用に対応しているかは、[Microsoft Graph の権限の一覧](https://learn.microsoft.com/en-us/graph/permissions-reference)で確かめます。API ごとの説明ページにも、必要な権限が「Delegated」と「Application」に分けて載っています。

### 委任を使うしかない場合

委任では、リフレッシュトークンを保管して使い続けます。サーバー側のアプリなら、[有効期間は通常 90 日](https://learn.microsoft.com/en-us/entra/identity-platform/refresh-tokens)で、使うたびに新しいものが返ります。

ブラウザでログアウトしても、リフレッシュトークンが無効になるとは限りません。同じ文書の表では、シングルサインアウトの後もサーバー側のアプリのリフレッシュトークンは残ります。ただし、管理者がその人のトークンを取り消すと使えなくなります。いつかは失効する前提で、次の 2 つを用意します。

- 更新に失敗したら通知する仕組み
- 担当者が再ログインして復旧する手順

## AWS のプログラムの身元を Entra ID に示す手段

アプリ専用の認証では、プログラムが「登録したアプリである」ことを Entra ID に示します。手段は 3 つです。

| 手段 | 保管する秘密 | 評価 |
|---|---|---|
| AWS の短命トークン（フェデレーション資格情報） | なし | 第一候補 |
| 証明書 | 秘密鍵 | 第二候補。期限の管理が必要 |
| クライアントシークレット | 文字列 | [Microsoft は本番での利用を勧めていない](https://learn.microsoft.com/en-us/entra/identity-platform/how-to-add-credentials) |

順位は、保管する秘密の少なさで筆者が付けたものです。

### 第一候補：AWS の短命トークン（フェデレーション資格情報）

AWS には、IAM ロールの身元を証明する短命トークン（JWT）を発行する[アウトバウンド ID フェデレーション](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_outbound_getting_started.html)があります。Entra ID のアプリに「このロールのトークンを信頼する」と登録すると、秘密を持たずに認証できます。

まず、AWS アカウントで機能を有効にします。アカウントごとに 1 回だけです。

```bash
aws iam enable-outbound-web-identity-federation
```

返ってくる発行者の URL を控えます。次に、Lambda や ECS のロールにトークンの取得を許可します。

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "sts:GetWebIdentityToken",
      "Resource": "*"
    }
  ]
}
```

Entra ID 側では、アプリの「フェデレーション資格情報」に[次の値を登録します](https://learn.microsoft.com/en-us/entra/workload-id/workload-identity-federation-create-trust)。

| 項目 | 値 |
|---|---|
| Issuer | 控えた発行者の URL |
| Subject | IAM ロールの ARN |
| Audience | `api://AzureADTokenExchange` |

プログラムでは、AWS のトークンを Entra ID のトークンに交換します。

```python
import boto3
import requests

TENANT_ID = "<テナント ID>"
CLIENT_ID = "<アプリのクライアント ID>"
REGION = "ap-northeast-1"

# リージョンの STS を使う（グローバルエンドポイントは非対応）
sts = boto3.client(
    "sts",
    region_name=REGION,
    endpoint_url=f"https://sts.{REGION}.amazonaws.com",
)
aws_token = sts.get_web_identity_token(
    Audience=["api://AzureADTokenExchange"],
    SigningAlgorithm="RS256",
    DurationSeconds=300,
)["WebIdentityToken"]

response = requests.post(
    f"https://login.microsoftonline.com/{TENANT_ID}/oauth2/v2.0/token",
    data={
        "client_id": CLIENT_ID,
        "grant_type": "client_credentials",
        "scope": "https://graph.microsoft.com/.default",
        "client_assertion_type": "urn:ietf:params:oauth:client-assertion-type:jwt-bearer",
        "client_assertion": aws_token,
    },
    timeout=10,
)
response.raise_for_status()
access_token = response.json()["access_token"]
```

受け取った `access_token` を `Authorization: Bearer` ヘッダーに付けて、Graph の API を呼びます。

つまずきやすい点は、次の 3 つです。

- **署名方式**：`RS256` を選ぶ。AWS は `ES384` も選べるが、[Entra ID が正式に対応するのは RS256 だけ](https://learn.microsoft.com/en-us/entra/workload-id/workload-identity-federation-considerations)
- **反映待ち**：Entra ID に登録した直後は失敗することがある。少し待って再試行する
- **ライブラリ**：古い boto3 には `get_web_identity_token` がない。Lambda に最初から入っている版に頼らず、新しい boto3 と `requests` をパッケージに含めると確実

### 第二候補：証明書

社内の規則などで AWS の短命トークンを使えない場合は、証明書にします。

- 秘密鍵は AWS Secrets Manager などに置き、読めるロールを限定する
- 期限切れの前に通知する。**証明書が切れると、連携はある日突然止まる**
- 交換するときは、新旧の両方を Entra ID に登録してから切り替える

## 条件付きアクセスと送信元 IP

アプリ専用の認証には、利用者向けとは別の[ワークロード ID 向けの条件付きアクセス](https://learn.microsoft.com/en-us/entra/identity/conditional-access/workload-identity)があります。

- 条件に使えるのは、場所とリスク。できる制御はブロックだけ
- 対象は、自社のテナントに登録した単一テナントのアプリ
- 作成と変更には Workload Identities Premium のライセンスが必要

自社でこのポリシーを使っていれば、AWS からのアクセスが拒否されることがあります。使っていなければ、逆に「社外の IP からは使わせない」という制限がこの経路に掛かっていない可能性があります。

どちらの場合も、送信元 IP を固定しておくと話が進めやすくなります。Lambda や ECS をプライベートサブネットに置き、Elastic IP を付けた NAT Gateway から外に出します。

## API の権限を絞る

アプリ専用の権限は、そのままでは広すぎることがあります。たとえば `Mail.Read` をアプリに付けると、全社員のメールボックスが対象になります。

| 対象 | 絞り方 | 注意 |
|---|---|---|
| メール・予定表 | [Exchange Online の RBAC for Applications](https://learn.microsoft.com/en-us/exchange/permissions-exo/application-rbac) で、対象のメールボックスを限定する | Entra ID 側の全社向けの権限を外さないと、絞り込みが効かない |
| SharePoint | [`Sites.Selected`](https://learn.microsoft.com/en-us/graph/permissions-selected-overview) を使い、サイトごとに許可する | 権限を付けただけでは、どのサイトにも届かない |

## ログを追えるようにする

「どの処理が、いつ、どの API を呼んだか」を、両側から追えるようにします。

- **Entra ID**：[サービスプリンシパルのサインインログ](https://learn.microsoft.com/en-us/entra/identity/monitoring-health/concept-service-principal-sign-ins)で、トークンの取得を確かめる
- **Microsoft Graph**：[アクティビティログ](https://learn.microsoft.com/en-us/graph/microsoft-graph-activity-logs-overview)で、呼ばれた API を確かめる。Entra ID P1 か P2 と、ログの送り先が必要
- **AWS**：アプリのログに、処理の ID と API の応答コードを残す

Entra ID のアプリは、用途ごとに分けます。1 つを使い回すと、ログを見てもどの処理か区別しにくくなります。

## 進め方

1. **使う API と権限を決める**：アプリ専用で足りるかを確かめる
2. **情報システム部門（情シス）に確認する**：下の項目を聞く
3. **検証用のアプリで試す**：AWS からトークンを取り、API を 1 つ呼ぶ
4. **止まったときの通知を作る**：トークン取得の失敗と、証明書の期限を監視する

情シスに聞くことは、次のとおりです。

- 週 1 回のログアウトは、HENNGE One と Entra ID のどちらの設定か
- Entra ID にアプリを登録し、管理者の同意をもらう手順はあるか
- AWS のトークンを信頼する設定（フェデレーション資格情報）は許可されるか
- ワークロード ID 向けの条件付きアクセスを使っているか。使っていれば、許可する IP の申請方法
- 外部との連携に、セキュリティの審査や例外申請は必要か
- API からメールを送る場合、HENNGE One の誤送信対策などがそのメールにも掛かるか

HENNGE One は 2026 年 10 月にプランを改定しました。[HENNGE の発表](https://prtimes.jp/main/html/rd/p/000000349.000007098.html)によると、既存の契約は 2027 年 4 月 1 日以降の更新から新プランに移ります。契約中の機能は、プラン名だけで判断せず確認してください。

手順 3 の検証で失敗したら、Entra ID が返す `AADSTS` で始まるエラーコードを控えます。[エラーコードの一覧](https://learn.microsoft.com/en-us/entra/identity-platform/reference-error-codes)と照らすと、資格情報の誤りか、ポリシーによる拒否かを見分けやすくなります。一覧に無いコードは、`https://login.microsoftonline.com/error` で検索できます。

## まとめ

- HENNGE One のログアウトは人のログインの話。バッチはアプリ専用の認証にして切り離す
- アプリの身元を示す手段は、AWS の短命トークン、証明書の順に検討する
- HENNGE One のログイン時の制限に頼れない経路なので、権限の絞り込みとログを先に設計する
- 最初の一歩は、週 1 回のログアウトがどこの設定かを情シスに聞くこと
