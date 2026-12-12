---
title: "独自ドメイン対応のマルチテナント SaaS を AWS で作る —— CloudFront SaaS Manager と ECS の構成"
date: 2026-12-12
lastmod: 2026-12-12
slug: "cloudfront-saas-manager-ecs-multitenant"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7639863079"
categories: ["クラウド/インフラ"]
tags: ["aws", "CloudFront", "ECS", "SaaS", "マルチテナント"]
---

顧客ごとに `app.customer-a.com` や `www.customer-b.jp` といった独自ドメイン（カスタムドメイン）でアクセスさせるマルチテナント Web サービスがあります。これを AWS で作る場合、いまの定番は次の組み合わせです。

- **エッジ**: CloudFront のマルチテナント機能（CloudFront SaaS Manager）で、ドメイン・TLS 証明書・ルーティングをテナント単位に管理する
- **オリジン**: CloudFront の VPC オリジンから、プライベートサブネットの Internal ALB を経由して Amazon ECS（Fargate）へ流す
- **アプリ**: `Host` ヘッダーからテナントを解決し、データアクセスのすべての層でテナント境界を強制する

この記事では、この構成の全体像、ECS 側の構成パターン、アプリ側のテナント解決とデータ分離、運用に入る前に決めておくべきチェックポイントを整理します。

## 全体アーキテクチャ

リクエストは図の左から右へ、エッジ（CloudFront）→ VPC オリジン → Internal ALB → ECS の順に流れます。

![顧客のユーザーが独自ドメインでアクセスし、CloudFront のディストリビューションテナントがドメインと証明書を受け持ち、共通設定を持つマルチテナントディストリビューションと AWS WAF を通って VPC オリジンから Internal ALB へ届き、ALB が既定ではプール型の共有 ECS サービスへ、Host ヘッダー条件に一致する大口テナントだけを専用 ECS サービスへ振り分ける構成図](/blogs/images/cloudfront-saas-manager-ecs-multitenant-architecture.png)

### エッジ層：マルチテナントディストリビューションとディストリビューションテナント

CloudFront SaaS Manager では、設定が 2 階層に分かれます。

| リソース | 持つもの |
|---|---|
| マルチテナントディストリビューション | キャッシュポリシー・オリジン設定・WAF など、全テナント共通のテンプレート |
| ディストリビューションテナント | 顧客ごとのドメイン、TLS 証明書、パラメータ、WAF や地域制限の上書き |

従来は 1 つのディストリビューションに代替ドメイン名（CNAME）を顧客の数だけ追加していくか、顧客ごとにディストリビューションを複製していました。前者は顧客が増えるほど代替ドメイン名と証明書の管理が膨らみ、後者は設定の同期が煩雑になります。マルチテナントディストリビューションなら、共通設定は 1 か所に集約できます。そのうえで、証明書・WAF の上書き・キャッシュの無効化（Invalidation）をテナント単位で行えます。

テナントの作成は API / CLI から行えるので、オンボーディングに組み込めます。次の内容を `tenant-a.json` として保存します。

```json
{
  "DistributionId": "E1EXAMPLE",
  "Name": "customer-a",
  "Domains": [{ "Domain": "app.customer-a.com" }],
  "ConnectionGroupId": "cg_EXAMPLE",
  "Parameters": [{ "Name": "tenantId", "Value": "customer-a" }],
  "ManagedCertificateRequest": {
    "ValidationTokenHost": "cloudfront",
    "PrimaryDomainName": "app.customer-a.com"
  },
  "Enabled": true
}
```

```bash
aws cloudfront create-distribution-tenant --cli-input-json file://tenant-a.json
```

`Parameters` は、マルチテナントディストリビューション側で定義したパラメータに、テナントごとの値を渡す仕組みです。この例の `tenantId` も、親のディストリビューションで同名のパラメータを定義してある前提です。

TLS 証明書は、ACM（バージニア北部 `us-east-1`）で発行したものを `Customizations.Certificate` で指定するか、上の例のように `ManagedCertificateRequest` で CloudFront に発行・検証を任せます。

接続グループ（connection group）は、テナントのドメインを受け付ける CloudFront 側のエンドポイント（CNAME 先）をまとめる単位です。顧客には、自社の DNS で独自ドメインを接続グループのエンドポイントへ CNAME してもらいます。なお、サブドメインではなく apex ドメイン（`customer-a.com` そのもの）は CNAME を張れないため、Route 53 のエイリアスレコードなどを使ってもらいます。

### オリジン層：VPC オリジン + Internal ALB + ECS

- ALB はプライベートサブネットに置き、CloudFront の **VPC オリジン**で接続します。ALB がインターネットに露出しないので、WAF やエッジの制御を通った通信だけがオリジンに届きます。
- オリジンリクエストポリシーで、ビューワーの `Host` ヘッダー（顧客のドメイン名）を保持したまま ALB → ECS へ転送します。アプリはこの `Host` を見てテナントを識別します。ELB オリジン向けのプリセット（推奨のオリジン設定）では、オリジンリクエストポリシーはすべてのビューワーヘッダーを転送する `AllViewer` で、`Host` も転送されます。`AllViewerExceptHostHeader` を選ぶと `Host` が落ちるので注意します。
- 同じプリセットではオリジンへのプロトコルが HTTPS のみなので、Internal ALB 側にも HTTPS リスナーと証明書を用意します。

## ECS 側の構成パターン

ECS 側は、セキュリティ上の分離度・コスト・運用負荷のバランスで選びます。

| 構成パターン | ECS / タスク構成 | メリット | デメリット・注意点 |
|---|---|---|---|
| プール型（一般的） | 1 つのクラスター・サービスで全テナントを処理し、タスク数をオートスケール | コスト効率が高い。デプロイと運用が単純。テナント追加でインフラが変わらない | `Host` に基づくテナント分離（DB・クエリ・認可）をアプリ側で厳格に実装する必要がある |
| サイロ／ティア型（大口・高要件向け） | 基本は共有とし、大口顧客や規制要件のある顧客だけ専用サービス／専用環境に分ける | ノイジーネイバー（特定テナントの高負荷が他テナントの性能を落とす問題）対策やコンプライアンス要件に対応しやすい | タスク数の増加によるコスト増。デプロイと運用管理が複雑になる |

本記事では、一部のテナントだけを専用環境に切り出す形をティア型と呼びます。ティア型にする場合、振り分けは ALB のリスナールールで `Host` ヘッダーを条件にするのが簡単です。既定のアクションをプール型のターゲットグループにし、専用環境を持つテナントのドメインだけをルールで別のターゲットグループへ送ります。次の内容を `rule-customer-b.json` として保存します。

```json
{
  "ListenerArn": "arn:aws:elasticloadbalancing:ap-northeast-1:123456789012:listener/app/internal-alb/EXAMPLE/EXAMPLE",
  "Priority": 10,
  "Conditions": [
    { "Field": "host-header", "HostHeaderConfig": { "Values": ["www.customer-b.jp"] } }
  ],
  "Actions": [
    { "Type": "forward", "TargetGroupArn": "arn:aws:elasticloadbalancing:ap-northeast-1:123456789012:targetgroup/customer-b/EXAMPLE" }
  ]
}
```

```bash
aws elbv2 create-rule --cli-input-json file://rule-customer-b.json
```

## アプリ設計のポイント

### テナント解決（Tenant Resolution）

リクエストの `Host` ヘッダーをキーに、テナント ID・DB の接続先・機能フラグなどを引きます。テナント設定は DB や KVS（キーバリューストア）に置き、リクエストのたびに問い合わせずに済むようキャッシュします。未知のドメインは既定のテナントに落とさず、明示的に拒否するのが安全です。

```python
from dataclasses import dataclass


@dataclass(frozen=True)
class Tenant:
    tenant_id: str
    db_schema: str


# 実際は DB / KVS から読み、TTL 付きでキャッシュする
TENANTS = {
    "app.customer-a.com": Tenant("customer-a", "tenant_a"),
    "www.customer-b.jp": Tenant("customer-b", "tenant_b"),
}


class UnknownTenant(Exception):
    pass


def resolve_tenant(host_header: str) -> Tenant:
    # ポート番号を落とし、大文字小文字を正規化する
    host = host_header.split(":")[0].strip().lower()
    tenant = TENANTS.get(host)
    if tenant is None:
        # 既定テナントへフォールバックしない
        raise UnknownTenant(host)
    return tenant


print(resolve_tenant("App.Customer-A.com:443"))
try:
    resolve_tenant("evil.example.com")
except UnknownTenant as e:
    print("rejected:", e)
```

実行結果:

```text
Tenant(tenant_id='customer-a', db_schema='tenant_a')
rejected: evil.example.com
```

### データ分離の徹底

共有 DB（スキーマ分離やテナント ID カラムでの分離）でも、テナントごとの専用 DB でも、**すべてのデータアクセス層でテナント境界を強制**します。リポジトリ層でテナント ID の条件を必ず付ける、PostgreSQL の行レベルセキュリティ（RLS）を使う、といった仕組みで「書き忘れ」を構造的に防ぎます。これにより、他テナントの ID を指定したアクセス（IDOR: Insecure Direct Object Reference）を確実に弾けます。

### ヘルスチェックとログ

- ALB のヘルスチェックは、テナントに依存しないパス（例: `/health`）で返します。ヘルスチェックのリクエストの `Host` は顧客ドメインではなくターゲットの IP アドレスなので、テナント解決を通すと失敗します。
- アプリのログには `tenant_id` とリクエスト ID を必ず含め、テナント単位で追跡できるようにします。

## 導入・運用時のチェックポイント

- **ドメイン所有権の確認と証明書の発行**: 顧客ドメインの証明書検証と DNS 設定は、オンボーディング手順として自動化するか、少なくとも顧客向けの手順書にしておきます。顧客側の DNS 作業待ちは、立ち上げ時に詰まりやすいポイントです。
- **キャッシュキーの設計**: 同じ URL パスでも顧客ごとに画面やレスポンスが異なる場合があります。テナント間でキャッシュが分離されることを暗黙の前提にせず、`Host` ヘッダー（または解決したテナント識別子）をキャッシュポリシーに明示的に含めます。認証後の動的なレスポンスは、そもそもキャッシュしない設定にしておくのが無難です。
- **WAF とレート制御**: 特定テナントへの攻撃や過剰アクセスが他テナントへ波及しないよう、CloudFront 上の WAF ルール（テナント単位の上書きを含む）と、アプリ側のテナント単位のレート制限を組み合わせます。

## まとめ

想定するテナント数（数十社なのか数千社なのか）と、セキュリティ・コンプライアンス上の分離要件によって、プール型の共有 ECS だけで足りるのか、一部をサイロ化するのかが変わります。まずは次の順で決めていくと迷いにくいはずです。

1. エッジは CloudFront SaaS Manager（マルチテナントディストリビューション + ディストリビューションテナント）で、ドメインと証明書をテナント単位に持つ
2. オリジンは VPC オリジン + Internal ALB で非公開にし、`Host` を保持して ECS へ届ける
3. ECS はプール型から始め、要件のある大口テナントだけ ALB の `Host` 条件で専用サービスへ切り出す
4. アプリはテナント解決とデータ分離を、書き忘れが起きない仕組みとして実装する
5. 運用前に、ドメイン検証の自動化・キャッシュキー・テナント単位のレート制御を確認する
