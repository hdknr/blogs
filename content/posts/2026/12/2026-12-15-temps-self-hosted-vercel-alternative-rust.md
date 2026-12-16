---
title: "Rust 製の「自前 Vercel」Temps — デプロイから監視・エラー追跡までを単一バイナリでセルフホストする"
date: 2026-12-15
lastmod: 2026-12-15
slug: "temps-self-hosted-vercel-alternative-rust"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7724013378"
categories: ["クラウド/インフラ"]
tags: ["Temps", "セルフホスト", "Vercel", "オブザーバビリティ", "claude-code"]
---

## はじめに

「Rust で自分専用の Vercel を作った人がいる」——スペイン語圏の開発者 Fazt（[@FaztTech](https://x.com/FaztTech/status/2132236001175027906)）がそう紹介していたのが **Temps** です。VPS にインストールすると、`git push` でデプロイできます。さらにアナリティクス・エラートラッキング・セッションリプレイ・監視までがひとつのバイナリで動く、というふれこみです。

リポジトリ [gotempsh/temps](https://github.com/gotempsh/temps) の説明文はもっと直接的で、「Vercel + Sentry + PostHog + Pingdom + Resend + E2B のオープンソース代替」を名乗っています。この記事では README とドキュメントの記述をもとに、Temps が何をまとめたものなのか、どうインストールするのか、そして使う前に気をつけたい点を整理します。

## Temps と関連用語

| 名前 | 何か |
|---|---|
| Temps | デプロイ基盤と周辺の運用機能をまとめた、セルフホスト型の単一バイナリ（Rust 製） |
| Vercel | `git push` でフロントエンド／Web アプリをデプロイできる PaaS |
| Sentry | アプリのエラーを収集・集約する SaaS |
| PostHog | プロダクトアナリティクスとセッションリプレイの SaaS |
| Pingdom | 外形監視（稼働監視）の SaaS |
| Resend | トランザクションメール送信の SaaS |
| E2B | AI エージェント向けのコード実行サンドボックス |
| Datadog | ログ・メトリクス・トレースを扱う監視 SaaS（README の冒頭画像で置き換え対象に挙がる） |
| Firecracker | AWS が開発した軽量な仮想マシン（microVM）の実行基盤 |
| sslip.io | ホスト名に埋め込んだ IP アドレスをそのまま返すワイルドカード DNS サービス |
| Coolify / Dokploy | 同じく VPS に入れて使うセルフホスト型 PaaS |

## Temps がひとつにまとめるもの

README の機能一覧を、置き換え対象として名前が挙がっているサービスと対応させると次のようになります。

| 機能 | Temps でできること | 置き換えの対象として名前が挙がるもの |
|---|---|---|
| デプロイ | `git push` でデプロイ。プレビュー URL、ゼロダウンタイムのロールアウト。言語は自動検出か Dockerfile / Docker Compose | Vercel |
| エラートラッキング | Sentry 互換。既存の Sentry SDK の送信先を Temps に向けるだけ | Sentry |
| アナリティクス | 訪問者・ページ・流入元・ファネル・Web パフォーマンスを自分のサーバーで収集 | PostHog |
| セッションリプレイ | 訪問をそのまま再生。フォーム入力はデフォルトでマスク | PostHog |
| 稼働監視 | ヘルスチェック、ステータスページ、アラートルール | Pingdom |
| メール | SMTP / SES 経由で DKIM 付き送信。配信・開封・クリックを確認 | Resend |
| AI サンドボックス | Docker または Firecracker の隔離環境。ターミナルとプレビュー URL 付き | E2B |
| トレース・ログ | OpenTelemetry の取り込み、全サービスのログを横断検索 | Datadog |

ほかにも次の機能があります。

- **マネージドデータベース**: PostgreSQL・Redis・MongoDB・MariaDB・S3 互換ストレージをバックアップ付きで立てる
- **ドメインと TLS**: 独自ドメイン／ワイルドカードドメインに Let's Encrypt の証明書を自動発行
- **AI ゲートウェイ**: OpenAI 互換のエンドポイントで、モデルごとの使用量とコストを見られる
- **AI チャット**: プロジェクト自身のエラー・ログ・トレースを根拠に答える（許可しない限り読み取り専用）

既存環境からの移行も意識されていて、Kubernetes・Coolify・Dokploy・CapRover・Portainer・Kamal・素の Docker コンテナからアプリやデータベース、ドメイン、環境変数を取り込めます。Vercel からは `temps migrate` コマンドで移行します。

ライセンスは MIT と Apache 2.0 のデュアルライセンスです。

## インストール

### VPS にコマンドで入れる

README の手順は 1 行です。

```bash
curl -fsSL https://temps.sh/deploy.sh | bash
```

対象は新規の Ubuntu 24.04 / 22.04 サーバーです。スクリプトは次の順に処理します。

1. Docker がなければインストールする
2. PostgreSQL を起動する
3. 自動 HTTPS 付きのサービスとして Temps を立ち上げる
4. コンソールの URL と管理者パスワードを表示する

ドメインをまだ持っていない場合は `quick` モードを選ぶと、サーバーの IP をハイフン区切りにした `https://console.203-0-113-7.sslip.io` のような URL でそのまま使えます。

サーバーを運用したくない人向けには、マネージド版の Temps Cloud も用意されています。

### コーディングエージェントに入れさせる

Temps の特徴的なところは、**インストールも運用もコーディングエージェントにやらせる前提**で作られている点です。リポジトリの説明文には「440 以上の CLI 操作と、Claude Code・Codex・OpenCode 向けのスキル」とあり、紹介ポストでも「Claude Code が直接使えるコマンドが 440 以上ある」点が推されていました。

#### スキルを追加する

スキルは次のコマンドでエージェントに追加します（`bunx` を使うので Bun が必要です）。

```bash
bunx skills add gotempsh/temps --skill temps temps-platform-setup
```

#### 新規サーバーにインストールさせる

SSH で入れる新しい Ubuntu サーバーがあれば、エージェントに次のように頼むと、インストールから CLI の接続、リポジトリのデプロイまでを進めてくれる、というのが README の想定する流れです。

```text
Use the Temps skills to install Temps on root@203.0.113.10 in quick mode,
connect the CLI to it, then deploy this repository and tell me its URL when it is live.
```

（訳: Temps のスキルで root@203.0.113.10 に quick モードの Temps を入れ、CLI を接続し、このリポジトリをデプロイして、公開されたら URL を教えて）

このとき、生成された管理者パスワードと API キーはサーバー上に残ります。CLI のログインも、ブラウザで承認するリンク経由です。つまり、**認証情報がチャットを通らない**設計です。

#### 既存の Temps に接続する

すでに Temps が動いているなら、CLI を接続してから操作を頼みます。URL はインストール時に表示されたコンソールの URL に置き換えてください。

```bash
bunx @temps-sdk/cli@beta login https://console.your-server.example
```

README の例には「接続を確認してサービス一覧を出して。変更はしないで」という読み取り専用の依頼も載っています。いきなりデプロイを任せる前に、まずこの形で挙動を確かめるのがよさそうです。

無人で動かすエージェントには、コンソールの **Connect your coding agent**（`/setup/ai`）から専用の API キーを発行します。

## 使う前に気をつけたいこと

### v0.1.0 はまだ beta / nightly の段階

2026 年 12 月時点の最新リリースは `v0.1.0-nightly.20261213...` というナイトリー版です。v0.1.0 系は beta とナイトリーのプレリリースが続いており、プレリリースでない正式版は 2026 年 3 月の v0.0.8 が最後です。CLI のインストール例も `@beta` タグです。

リポジトリの作成は 2025 年 10 月です。機能の幅に比べてプロジェクトの歴史が浅いことは、頭に置いておきたいところです。

### 1 台にすべてを載せることの重さ

デプロイ先、監視、エラートラッキング、ログ、メール送信がすべて同じサーバーに乗るということは、**そのサーバーが落ちたときに「落ちたこと」を知らせる仕組みも一緒に落ちる**ということでもあります。外形監視だけは別の場所から当てる、バックアップの退避先は別に用意する、といった切り分けは自分で考える必要があります。

### `curl | bash` とエージェント向けの「ガイドを読んで従え」

README には、エージェントに貼り付けるための次の 1 行も載っています。

```text
Fetch https://temps.sh/agent/guide with curl, read it in full and follow it to install Temps for me.
```

（訳: https://temps.sh/agent/guide を curl で取ってきて全部読み、その手順に従って Temps をインストールして）

便利な反面、`curl | bash` と同じく「リモートにある手順をその場で取ってきて、そのまま実行する」形です。しかも実行主体は、サーバーへの SSH 権限を持ったエージェントです。本番に近い環境で試すなら、慎重さがほしいところです。たとえばスクリプトやガイドの中身を先に読む、使い捨ての VPS で試す、といった方法があります。

### テレメトリはデフォルトで有効

Temps は匿名の利用イベント（ランダムなインスタンス ID、`deploy_succeeded` のようなイベント名、件数）をメンテナーに送ります。メールアドレス、IP、リポジトリ名、ドメイン、入力内容は送らないと明記されていますが、止めたい場合は **Settings › Telemetry** で無効にするか、ホスト単位で `TEMPS_TELEMETRY=0` を設定します。

## まとめ

Temps は、Vercel 的なデプロイ体験に、Sentry・PostHog・Pingdom・Resend・E2B が担ってきた周辺機能を足し合わせ、Rust 製の単一バイナリとして自分の VPS に置けるようにしたプロジェクトです。サービスごとの月額課金を積み上げるより、1 台のサーバー代で済ませたい個人開発や小さなチームには魅力的な選択肢です。

一方で、v0.1.0 がまだ beta / nightly の段階であること、すべてを 1 台に集める設計上の弱点があることも事実です。Coolify や Dokploy といった既存のセルフホスト PaaS と比べたときの最大の違いは、「コーディングエージェントに運用させる」ことを前提にした作りです。そこに魅力を感じるなら、まずは使い捨ての VPS で `quick` モードから試してみるのがよさそうです。

## 参考リンク

- [gotempsh/temps（GitHub）](https://github.com/gotempsh/temps)
- [Temps ドキュメント](https://temps.sh/docs)
- [Fazt（@FaztTech）による紹介ポスト](https://x.com/FaztTech/status/2132236001175027906)
