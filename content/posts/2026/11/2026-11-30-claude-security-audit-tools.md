---
title: "Claude Code でセキュリティ監査 — gitleaks・Trivy・Checkov の使い方と AI に任せる tips"
date: 2026-11-30
lastmod: 2026-11-30
slug: "claude-security-audit-tools"
draft: false
categories: ["セキュリティ"]
tags: ["claude-code", "Trivy", "gitleaks", "Checkov", "Prowler"]
---

## はじめに

Claude Code に「このシステムのセキュリティ監査をして」と頼んでみました。すると Claude はまずリポジトリの構成を確かめ、`gitleaks`・`trivy`・`checkov` を次々に起動して監査を始めました。

これは理にかなった動きです。LLM がソースコードを「読んで」脆弱性を探すだけだと、見落としが出ますし、毎回結果が変わります。一方、専用のスキャナは決まったルールで網羅的に検出してくれます。ただし誤検知が多く、「この指摘は本当に危ないのか」までは判断してくれません。**網羅的な検出はツールに任せ、AI はその結果のトリアージに専念する**という分担がいちばん効率的です。

この記事の前半では、Claude が使ったツールと、あわせて知っておきたい関連ツール（クラウド環境を診断する Prowler など）の役割と使い方を整理します。後半では、Claude にセキュリティ監査をさせるときの 7 つの tips と、プライバシー監査の進め方をまとめます。tips だけ読みたい方は「[Claude にセキュリティ監査をさせるときの tips](#claude-にセキュリティ監査をさせるときの-tips)」へどうぞ。

### 登場するツール

Claude が実際に使ったものに加え、本文で触れる関連ツールも含めています。

| ツール | 種類 | 何を見つけるか | 提供元 |
|---|---|---|---|
| gitleaks | シークレットスキャナ | コードや git 履歴に入り込んだ API キー・パスワード・秘密鍵 | OSS |
| Betterleaks | シークレットスキャナ | gitleaks と同じ（後継） | gitleaks の作者による新プロジェクト |
| Trivy | 総合スキャナ | 依存パッケージ・コンテナイメージの脆弱性、IaC の設定ミス、シークレット、ライセンス | Aqua Security |
| Checkov | IaC スキャナ | Terraform・CloudFormation・Kubernetes などの設定ミス | Palo Alto Networks（旧 Bridgecrew） |
| Prowler | クラウド診断（CSPM） | 稼働中の AWS・Azure・GCP などのアカウントの設定ミス、コンプライアンス違反 | Prowler |
| ZAP | DAST | 動いている Web アプリの SQL インジェクション・XSS・ヘッダの不備など | OSS（Checkmarx が支援） |
| Semgrep | SAST | ソースコードのパターンから見つかる脆弱性（SQL インジェクション等） | Semgrep |
| OSV-Scanner | SCA | 依存パッケージの既知脆弱性（OSV データベース） | Google |

### 用語

| 用語 | 意味 |
|---|---|
| 決定的（なツール） | 同じ入力なら毎回同じ結果を返すこと。LLM の出力が実行ごとに変わりうるのと対照的 |
| SAST | Static Application Security Testing。ソースコードを実行せずに解析して脆弱性を探す手法 |
| DAST | Dynamic Application Security Testing。動いているアプリに外から HTTP リクエストを送って脆弱性を探す手法 |
| SCA | Software Composition Analysis。利用しているサードパーティのパッケージの既知脆弱性やライセンスを調べる手法 |
| IaC | Infrastructure as Code。Terraform などでインフラ構成をコードとして管理すること |
| CSPM | Cloud Security Posture Management。稼働中のクラウド環境の設定を API で調べ、設定ミスを見つけること |
| CVE | 公開された脆弱性につけられる識別番号 |
| 到達可能性 | 脆弱なコードが、実際にアプリから呼ばれる経路があるかどうか |
| サプライチェーン攻撃 | 利用しているツールやライブラリを改ざんし、それを使う側を攻撃する手口 |
| SARIF | 静的解析結果を交換するための JSON ベースの標準形式。GitHub の Code Scanning が読み込める |
| SBOM | Software Bill of Materials。ソフトウェアに含まれる部品（依存パッケージ）の一覧。CycloneDX や SPDX という形式がある |
| トリアージ | 検出結果を「本当に危険か」「どれから直すか」で振り分ける作業 |

## Claude Code によるセキュリティ監査の全体像

Claude が実際にたどった流れを図にすると次のようになります。

![Claude Code によるセキュリティ＆プライバシー監査の流れ。Claude が対象リポジトリを偵察してスキャナを選び、gitleaks・Trivy・Checkov・Semgrep・Prowler などの決定的なスキャナを並列実行する。結果は JSON や SARIF でファイルに保存し、Claude が重複の統合・到達可能性・誤検知を判定してレポートにまとめ、最後に人間が鍵の失効や修正 PR のレビューを判断する](/blogs/images/claude-security-audit-flow.png)

オレンジ色が AI の判断する工程、青色が決定的なツールの検出する工程、緑色が成果物と人間の判断です。プライバシー監査だけは専用ツールが乏しいため、Claude がコードを読む比重が大きくなります。

以降のコマンド例では、スキャナの出力を `.claude/temp/audit/` に保存しています。保存先は一例で、git 管理外のディレクトリなら何でもかまいません（`.gitignore` に追加しておきます）。先に作っておきましょう。

```bash
mkdir -p .claude/temp/audit
```

## gitleaks — シークレット漏洩の検出

### gitleaks は何をするツールか

gitleaks は、リポジトリに紛れ込んだ API キー・トークン・パスワード・秘密鍵を、正規表現とエントロピー（文字列のランダムさ）で検出するツールです。**現在のファイルだけでなく git の全履歴をさかのぼって調べられる**のが最大の特徴です。「あとのコミットで消したから大丈夫」は通用しません。履歴に一度でも入ったシークレットは、clone した人なら誰でも取り出せます。

### gitleaks の基本的な使い方

```bash
# macOS
brew install gitleaks

# git の全履歴をスキャン（v8.19 以降の書き方）
gitleaks git -v

# git 管理外も含め、ディレクトリをそのままスキャン
gitleaks dir .

# 結果を JSON で保存。--redact でシークレット本体を伏せ字にする
gitleaks git --redact --report-format json --report-path .claude/temp/audit/gitleaks.json
```

古い記事でよく見る `gitleaks detect` / `gitleaks protect` は、v8.19 以降は非推奨になり、`git` / `dir` / `stdin` サブコマンドに置き換わりました。

### 誤検知への対処

テスト用のダミーキーなど、検出されても問題ないものは次の方法で除外します。

- `.gitleaksignore` に、検出結果の `Fingerprint` を 1 行ずつ書く
- `.gitleaks.toml` でルールの追加や allowlist（除外するパス・正規表現）を定義する
- 該当行に `gitleaks:allow` というコメントを付ける

### コミット前に止める

いちばん効果が大きいのは、シークレットを**コミットさせない**ことです。[pre-commit](https://pre-commit.com/) を使っているなら次の設定で済みます。

```yaml
# .pre-commit-config.yaml
repos:
  - repo: https://github.com/gitleaks/gitleaks
    rev: v8.30.1
    hooks:
      - id: gitleaks
```

### 後継の Betterleaks

gitleaks の作者は 2026 年に後継の **Betterleaks** を公開しました。gitleaks の README でも Betterleaks への移行が案内されており、gitleaks 本体は今後セキュリティ修正のみになる方針です。新規導入なら Betterleaks も候補に入れておくとよいでしょう。

## Trivy — 脆弱性・設定ミスの総合スキャナ

### Trivy は何をするツールか

Trivy は Aqua Security が開発する OSS のスキャナで、1 つのバイナリで多くの対象を扱えます。

| スキャン対象 | コマンド | 主に見つかるもの |
|---|---|---|
| ローカルのディレクトリ | `trivy fs .` | lock ファイルから見た依存パッケージの脆弱性、シークレット |
| コンテナイメージ | `trivy image <image>` | OS パッケージと言語パッケージの脆弱性 |
| IaC ファイル | `trivy config .` | Terraform・Dockerfile・Kubernetes マニフェストなどの設定ミス |
| Kubernetes クラスタ | `trivy k8s` | 稼働中のクラスタの脆弱性・設定ミス |
| SBOM | `trivy sbom <file>` | SBOM に載っている部品の脆弱性 |

### Trivy の基本的な使い方

```bash
brew install trivy

# 依存の脆弱性・シークレット・設定ミスをまとめて調べる
trivy fs --scanners vuln,secret,misconfig .

# 重大度を絞り、修正版がまだ出ていないものは除外する
trivy fs --severity HIGH,CRITICAL --ignore-unfixed .

# JSON で保存（Claude に読ませる用）
trivy fs --format json --output .claude/temp/audit/trivy.json .

# SBOM を CycloneDX 形式で出力
trivy fs --format cyclonedx --output .claude/temp/audit/sbom.cdx.json .
```

対応しない CVE は `.trivyignore` に ID を書いて除外できます。除外するときは、理由をコメントで残しておくのがおすすめです。

### 注意: Trivy 自身がサプライチェーン攻撃を受けた

2026 年 3 月、Trivy はサプライチェーン攻撃の標的になりました。

- **3 月 19 日**: 攻撃者が GitHub Actions の `aquasecurity/trivy-action` のバージョンタグ 77 個のうち 76 個を force-push で書き換え、悪意あるコードを指すようにした（CVE-2026-33634）
- **影響**: タグで参照していたワークフローは、CI のシークレットを抜き取られる恐れがあった（同時期の一連の攻撃は [PyPI の telnyx パッケージ汚染の記事](/blogs/posts/2026/03/telnyx-pypi-supply-chain-attack/) でもまとめています）
- **3 月 22 日**: Docker Hub にも改ざんされた Trivy のイメージが公開された

コミット SHA で固定していた利用者は、ほぼ影響を受けませんでした（ただしアドバイザリによると、2025 年 4 月より前の古いコミットに固定していた場合は、内部で呼ぶ `setup-trivy` 経由で影響を受けた可能性があります）。

また、その直前の 2 月末〜3 月初めには、Trivy の VS Code 拡張が改ざんされ、ローカルの AI エージェントを悪用して認証情報を盗む事件も起きています（[Trivy VS Code 拡張が改ざんされ、ローカル AI エージェントが認証情報を窃取](/blogs/posts/2026/03/2fb1416daa8c7baf370c69d0b1649625/)）。

**セキュリティスキャナは強い権限で動くので、攻撃者にとって格好の標的です。** 次の対策は必ず取りましょう。

- GitHub Actions はタグではなく**コミット SHA で固定**する
- CI で使うスキャナには、必要最小限の権限とシークレットしか渡さない
- Claude にツールをインストールさせるときは、取得元とバージョンを確認する（後述）

## Checkov — IaC の設定ミス検出

### Checkov は何をするツールか

Checkov は IaC に特化した静的解析ツールです。「S3 バケットが公開されている」「セキュリティグループが 0.0.0.0/0 から SSH を許可している」「RDS が暗号化されていない」といった**クラウドの設定ミス**を、デプロイ前に見つけてくれます。対応形式は幅広く、主なものは次のとおりです。

- **クラウドの IaC**: Terraform（plan を含む）、CloudFormation、ARM テンプレート、Bicep、Serverless Framework
- **コンテナ・Kubernetes**: Kubernetes マニフェスト、Helm、Dockerfile
- **CI の設定**: GitHub Actions のワークフローなど

### Checkov の基本的な使い方

```bash
pip install checkov   # または brew install checkov

# カレントディレクトリをまとめてスキャン
checkov -d .

# Terraform だけ、失敗したチェックだけを簡潔に表示
checkov -d . --framework terraform --compact --quiet

# JSON で保存
checkov -d . -o json --output-file-path .claude/temp/audit/
```

### Terraform plan をスキャンする

変数やモジュールが展開された後の状態を見たい場合は、plan を JSON にしてから渡します。plan にはパスワードなどの機密値が平文で含まれることがあるので、git 管理外に保存し、使い終わったら削除します。Claude にそのまま読ませるのも避けましょう（tip 2 を参照）。

```bash
terraform plan -out .claude/temp/audit/tfplan
terraform show -json .claude/temp/audit/tfplan > .claude/temp/audit/tfplan.json
checkov -f .claude/temp/audit/tfplan.json
```

### 意図的な例外

チェック ID（例: `CKV_AWS_20`）を使って除外します。リソース単位でインラインに書くと、理由がコードと一緒に残るのでレビューしやすくなります。

```hcl
resource "aws_s3_bucket" "public_assets" {
  # checkov:skip=CKV_AWS_20:静的サイト配信用に意図的に公開している
  bucket = "example-public-assets"
}
```

一括で外したい場合は `--skip-check CKV_AWS_20,CKV_AWS_18` も使えます。

### Trivy config との違い

Trivy の `trivy config` も IaC を調べられます。両者のルールは重なる部分もありますが一致はしないので、Claude はよく両方を走らせて結果を突き合わせます。片方しか使わないなら、IaC が中心のリポジトリでは Checkov、コンテナが中心なら Trivy に寄せるとよいでしょう。

## Prowler — 稼働中のクラウド環境の診断

### Prowler は何をするツールか

ここまでのツールは、すべて**リポジトリの中のファイル**を調べるものでした。Prowler は違います。AWS・Azure・Google Cloud・Kubernetes・Microsoft 365・GitHub などの**稼働中の環境に API で問い合わせ**、実際の設定を診断する OSS の CSPM ツールです（ライセンスは Apache-2.0）。

この違いは重要です。Checkov は「Terraform のコードに書かれた設定」しか見られません。しかし実際のクラウドには、コンソールから手作業で変えた設定や、IaC の管理外で作られたリソースが必ずあります。Prowler は、こうした**コードと実環境のずれ**も含めて診断できます。

| | Checkov / Trivy config | Prowler |
|---|---|---|
| 調べる対象 | リポジトリの IaC ファイル | 稼働中のクラウドアカウント |
| タイミング | デプロイ前 | デプロイ後（定期実行） |
| 必要なもの | ソースコードだけ | クラウドの認証情報（読み取り専用） |
| 見つけられるもの | コードに書かれた設定ミス | 手作業の変更や IaC 管理外のリソースも含めた設定ミス |

また、CIS Benchmark・PCI-DSS・ISO 27001・SOC 2 などの**コンプライアンスの枠組みに沿ったレポート**を出せるのも特徴です。監査対応の資料作りにも使えます。

### Prowler の基本的な使い方

```bash
pip install prowler   # または brew install prowler

# AWS のプロファイルを指定して全チェックを実行
prowler aws --profile audit

# サービスと重大度を絞る
prowler aws --profile audit --services s3 iam --severity critical high

# 使えるコンプライアンスの枠組みを確認し、その枠組みで実行する
prowler aws --list-compliance
prowler aws --profile audit --compliance <一覧に出た名前>

# 失敗したチェックだけを JSON（OCSF 形式）と HTML で保存
prowler aws --profile audit --status FAIL --output-formats json-ocsf html --output-directory .claude/temp/audit/prowler
```

Azure なら `prowler azure`、Google Cloud なら `prowler gcp` のように、第 1 引数を変えるだけで同じ使い方ができます。結果をブラウザで眺めたいときは `prowler dashboard` でローカルのダッシュボードを起動できます。

### 認証情報は読み取り専用に限る

Prowler を使うと、Claude に**本物のクラウドアカウントへの入口**を渡すことになります。AWS なら、AWS 管理ポリシーの `SecurityAudit` と `ViewOnlyAccess` を付けた読み取り専用のロールを用意し（一部のチェックには、Prowler が配布している追加の読み取り専用ポリシーも必要です）、短時間で失効する一時的な認証情報（AWS SSO など）で実行します。管理者権限のプロファイルが使える端末で、Claude に「Prowler で診断して」と頼むのは避けましょう。診断のついでに Claude が「修正」まで始めると、本番環境が変わってしまいます。

## ZAP — 動いている Web アプリへの動的スキャン

### ZAP は何をするツールか

ZAP（Zed Attack Proxy）は、OSS の Web アプリ脆弱性スキャナです。2024 年からは Checkmarx が開発を支援しています。ここまでのツールがコードや設定を「読む」静的な検査だったのに対し、ZAP は**動いているアプリに実際に HTTP リクエストを送って**調べる DAST です。コードを読むだけでは分かりにくい、フレームワークの設定やリバースプロキシを含めた「実際の振る舞い」を確かめられます。

ZAP のスキャンには、性質のまったく違う 2 種類があります。

| | パッシブスキャン | アクティブスキャン |
|---|---|---|
| やること | 通過する通信を**眺めるだけ** | 対象に**攻撃リクエストを実際に送る** |
| 見つかるもの | セキュリティヘッダの欠落、Cookie の属性の不備、情報が漏れやすいレスポンスなど | SQL インジェクション、XSS、パストラバーサル、コマンドインジェクションなど |
| 対象への影響 | ほぼなし | **データの書き換え・削除、高負荷、アカウントのロックが起こりうる** |
| 所要時間 | 短い | 長い（数十分〜数時間） |

アクティブスキャンでは、まず Spider（リンクをたどるクローラ）で URL とパラメータを集めます。次に、そのひとつひとつに `' OR 1=1--` や `<script>` のような攻撃用の値を入れてリクエストを送ります。返ってきたレスポンス（エラーメッセージ、入力がそのまま返ってくるか、応答時間の差など）から、脆弱性の有無を判定します。

### ZAP の基本的な使い方

公式の Docker イメージに、用途別のスクリプトが入っています。

```bash
# パッシブのみ（ベースラインスキャン）。短時間で終わり、CI に組み込みやすい
docker run --rm -v "$(pwd)":/zap/wrk ghcr.io/zaproxy/zaproxy:stable \
  zap-baseline.py -t https://staging.example.com -r baseline.html

# アクティブスキャンを含むフルスキャン
docker run --rm -v "$(pwd)":/zap/wrk ghcr.io/zaproxy/zaproxy:stable \
  zap-full-scan.py -t https://staging.example.com -r full.html

# OpenAPI の定義をもとに API をスキャン（アクティブスキャンを含む）
docker run --rm -v "$(pwd)":/zap/wrk ghcr.io/zaproxy/zaproxy:stable \
  zap-api-scan.py -t https://staging.example.com/openapi.json -f openapi -r api.html
```

パッシブスキャンだけで済むのは `zap-baseline.py` です。`zap-full-scan.py` と `zap-api-scan.py` は攻撃リクエストを送るので、次に述べる注意がそのまま当てはまります。

ログインが必要な画面を調べるには、認証の設定が必要です。設定がないと、ログイン画面の手前しか調べられません。

### アクティブスキャンは「攻撃」である

アクティブスキャンは、名前こそスキャンですが、やっていることは攻撃そのものです。

- **許可を得た対象にだけ実行する。** 管理者の許可なく他人のサイトに実行すると、不正アクセス禁止法などに触れるおそれがあります
- **本番環境には向けない。** フォームが大量に送信され、テストデータが作られたり、削除ボタンが押されたりします。使い捨てできるステージング環境で実行します
- **Claude に任せるときは対象を明示する。** 依頼文で「対象はステージングの URL だけ」「アクティブスキャンは明示的に許可したときだけ」と決めておきます（tip 1 を参照）

## その他のスキャナ — Semgrep・OSV-Scanner・言語別の監査コマンド

- **Semgrep** — `semgrep scan --config auto` で、言語を自動判定してルールを当てる SAST です。SQL インジェクション・XSS・危険な関数の呼び出しなど、**コードのパターン**として現れる脆弱性を見つけます。
  - 注意: `--config auto` は、ルールを取得するために Semgrep のサーバーと通信します。避けたい場合は `--config p/owasp-top-ten --metrics=off` のようにルールセットを明示します（`auto` と `--metrics=off` は併用できません）。
- **OSV-Scanner** — Google の OSV データベースを使う依存スキャナです。`osv-scanner scan source -r .` で再帰的に lock ファイルを探します。Trivy と照らし合わせると取りこぼしが減ります。
- **言語ごとの監査コマンド** — `npm audit`、`pip-audit`、`govulncheck`、`cargo audit` など。とくに `govulncheck` は、脆弱な関数を**実際に呼んでいるか**まで解析してくれるので、トリアージで重宝します。

## Claude にセキュリティ監査をさせるときの tips

ここからが本題です。ツールを起動するだけなら CI でもできます。Claude を使う価値は、**スキャン前の範囲設定と、スキャン後のトリアージ**にあります。

### 1. 依頼文で「範囲」と「やらないこと」を決める

「監査して」だけだと、Claude は善意で修正まで始めたり、外部のサービスにアクセスしようとしたりします。最初の依頼で範囲を決めましょう。

```text
このリポジトリのセキュリティとプライバシーの監査をしてください。

- 対象: このリポジトリのみ。本番環境や外部の URL にはアクセスしない
  （クラウドを診断する場合は、読み取り専用のプロファイル audit だけを使う）
  （ZAP はパッシブスキャンのみ。アクティブスキャンは staging.example.com に対して、許可したときだけ）
- 監査中はコードもクラウドの設定も変更しない。結果のレポートまで
- スキャナの生の出力は .claude/temp/audit/ に保存し、会話には件数と要点だけ出す
- シークレットの値そのものは会話に出さない（gitleaks は --redact を付ける）
- 各指摘には「根拠（ファイル:行、コマンドの出力）」「悪用の条件」「重大度」「推奨対応」を付ける
- 誤検知と判断したものも、理由を添えて別の表に残す
```

### 2. シークレットを AI の文脈に流し込まない

見落としがちですが重要なポイントです。スキャナの出力にシークレットの値がそのまま含まれていると、**それが Claude の会話ログに入り、モデルの提供元に送信されます**。監査のつもりで、かえって漏洩経路を増やしてしまいます。実際に、Claude Code が `.env` を読んでログに出したことが被害の原因になった事例もあります（[Claude Code が .env を読んでログに出した](/blogs/posts/2026/03/101618cbfc2f38b7321f85297a65da72/)）。CI のログにシークレットが出てしまう事故にも注意が必要です（[SOPS 復号後の secrets を GitHub Actions ログに平文露出した話](/blogs/posts/2026/05/sops-github-actions-secrets-leak-postmortem/)）。

- gitleaks には `--redact` を付ける（Trivy のシークレットスキャンは、既定で値をマスクして表示します）
- `.claude/settings.json` の `permissions.deny` で、`.env` や鍵ファイルの Read を禁止しておく
- 本当に平文を見せたくないなら、SOPS などで暗号化して管理する（[SOPS で AI エージェントのシークレット管理](/blogs/posts/2026/05/sops-ai-agent-secrets-management/)）

```json
{
  "permissions": {
    "deny": [
      "Read(./.env)",
      "Read(./.env.*)",
      "Read(./**/*.pem)",
      "Read(./**/id_rsa*)"
    ]
  }
}
```

### 3. 生の出力はファイルへ、会話には集計だけ

Trivy の JSON は、依存の多いプロジェクトだと数万行になります。それを全部会話に出すと、コンテキストを食いつぶし、肝心の判断の精度が落ちます。まず `--format json --output` でファイルに保存させます。次に `jq` で重大度ごとの件数を数えさせ、HIGH 以上だけを読ませると効率的です。

```bash
jq '[.Results[]?.Vulnerabilities[]?] | group_by(.Severity) | map({severity: .[0].Severity, count: length})' .claude/temp/audit/trivy.json
```

会話に出るのは、次のような数行だけになります。

```json
[{"severity":"CRITICAL","count":2},{"severity":"HIGH","count":15},{"severity":"MEDIUM","count":48}]
```

### 4. 誤検知のトリアージこそ Claude に任せる

スキャナの指摘をそのまま並べたレポートは、誰も読みません。Claude に次の観点で振り分けさせると、レポートの質が大きく上がります。

| 観点 | Claude に確認させること |
|---|---|
| 到達可能性 | 脆弱な関数を実際に呼んでいるか。開発用の依存（devDependencies）だけではないか |
| 悪用の条件 | 外部から入力が届く経路があるか。認証の後ろにあるか |
| 誤検知 | テスト用のダミーキーではないか。サンプルの設定ファイルではないか |
| 重複 | Trivy と OSV-Scanner、Trivy config と Checkov で同じ問題を二重に数えていないか |
| コードと実環境 | Checkov の指摘が Prowler でも出ているか（すでに本番に出ている問題か） |
| 修正の手段 | パッチ版があるか。メジャーアップデートが必要か |

ただし、**「誤検知」という判断には根拠が必須**です。「テスト用に見える」だけで握りつぶすと、本物のキーを見逃します。判断の根拠（ファイルの場所、使われ方）を必ず書かせましょう。

### 5. シークレットが見つかったら、まず失効

git 履歴にシークレットが見つかった場合、Claude はよく `git filter-repo` で履歴を書き換える手順を提案します。しかし、**先にやるべきはキーの失効（ローテーション）**です。push 済みなら、すでに誰かが取得している前提で動くべきで、履歴の書き換えは後始末にすぎません。履歴の書き換えは force-push を伴う破壊的な操作でもあるので、Claude に勝手に実行させず、人間が判断します。

### 6. Claude が入れるツールの取得元を確認する

Claude は、ツールが入っていなければ自分でインストールしようとします。前述の Trivy の事件のように、スキャナ自体が攻撃経路になりうるため、次の点を確認します。

- `curl ... | sh` 形式のインストールより、Homebrew などのパッケージマネージャを優先させる
- インストールするバージョンを報告させる
- Docker で動かすならイメージのダイジェスト（`@sha256:...`）で固定する

### 7. AI の監査結果も、別の目で検証する

Claude が出した「重大な脆弱性」が実は誤読だった、ということは普通に起こります。重要な指摘ほど、**別のセッションや別のモデルのサブエージェント**に「この指摘は本当に成立するか、反証を探して」と検証させると、思い込みを減らせます。書いた本人に見直させるより、文脈を共有していない別の検証役のほうが誤りを見つけやすいからです。

## プライバシー監査の tips

セキュリティ監査に比べて、プライバシー監査には gitleaks や Trivy のような定番ツールがほとんどありません。個人情報（PII）がどこから入り、どこへ流れ、どこに残るかは、アプリの意味を理解しないと追えないからです。ここは Claude の読解力が活きる領域です。AI に丸投げした開発が医療データの流出を招いた事例もあります（[バイブコーディングの怖い話](/blogs/posts/2026/04/vibe-coding-security-risk/)、[バイブコーディングの落とし穴](/blogs/posts/2026/05/vibecoding-security-checklist/)）。

### Claude に確認させるとよい観点

| 観点 | 具体的に探すもの |
|---|---|
| ログ | リクエストボディ・メールアドレス・電話番号・トークンをそのままログに出していないか |
| 外部送信 | 分析 SDK・エラー監視（Sentry など）・LLM API に、個人情報をそのまま送っていないか |
| 保存 | 個人情報を平文で保存していないか。保存期間と削除の仕組みはあるか |
| 収集の範囲 | 使っていない項目まで集めていないか（データ最小化） |
| 第三者への提供 | 外部の API に渡すデータが、プライバシーポリシーの記載と一致しているか |
| 削除・開示請求 | ユーザーのデータを特定して削除・出力する手段があるか |

### 依頼文の例

```text
このアプリのプライバシー監査をしてください。

1. 個人情報にあたるフィールド（氏名・メール・電話・住所・IP アドレス・位置情報など）を
   モデル定義やスキーマから洗い出し、一覧にする
2. それぞれについて、入力 → 保存 → ログ → 外部送信の経路をコードから追う
3. 外部への HTTP 通信と SDK の初期化箇所をすべて列挙し、送っているデータを示す
4. 問題のある箇所は「ファイル:行」と、どの原則（データ最小化・目的外利用など）に関わるかを付けて報告する
```

最初に機械的な検索で候補を絞らせると、読む範囲が減って精度が上がります。たとえば、ログ出力は `logger.*(request|body|email|password)` のようなパターンで探します。外部送信は `fetch(`・`axios`・`requests.post` などで列挙します。

なお、個人情報保護法や GDPR に照らした最終的な判断は、Claude ではなく法務の担当者が行うべきです。Claude の役割は、判断の材料となる「データの流れ」を漏れなく可視化するところまでと考えましょう。

## 監査を CI・pre-commit に組み込んで継続する

一度の監査で見つけた問題を直しても、次のコミットで新しい問題が入ってきます。Claude との監査で見えたことは、仕組みに落とし込みましょう。

- **pre-commit** に gitleaks を入れ、シークレットのコミットを止める
- **CI** で Trivy・Checkov を走らせ、SARIF を GitHub の Code Scanning にアップロードする（Actions は SHA で固定）
- **Prowler** を定期実行し、IaC の外で起きた設定の変化を拾う
- **ZAP** のベースラインスキャンをステージングへのデプロイ後に走らせ、アクティブスキャンはリリース前などに計画して実行する
- **差分のレビュー**には Claude Code 組み込みの `/security-review` コマンドや、GitHub Action の [anthropics/claude-code-security-review](https://github.com/anthropics/claude-code-security-review) を使い、PR ごとに AI の目を通す（人間の必須レビューを AI と自動チェックで置き換える考え方は [必須コードレビューをやめるなら、品質は何で担保するのか](/blogs/posts/2026/10/replacing-mandatory-code-review/) を参照）
- 監査の手順（依頼文・保存先・レポートの形式）を **スキル**として保存し、次回は同じ品質で再実行できるようにする

## まとめ

- Claude に監査を頼むと、gitleaks（シークレット）、Trivy（依存・コンテナ・IaC）、Checkov（IaC）、Semgrep（コード）などの決定的なスキャナを組み合わせて使う
- 網羅的な検出はツール、トリアージは AI という分担が効率的
- ZAP は動いている Web アプリを外から調べる。アクティブスキャンは攻撃そのものなので、許可を得たステージング環境だけに向ける
- Prowler は稼働中のクラウドを診断し、コードと実環境のずれまで拾える。ただし認証情報は読み取り専用に限る
- スキャナ自身もサプライチェーン攻撃の標的になる。2026 年 3 月の Trivy の事件を教訓に、Actions は SHA で固定し、インストール元を確認する
- シークレットの値を AI の文脈に流さない（`--redact`、`permissions.deny`）
- 生の出力はファイルに保存し、Claude には根拠つきのトリアージをさせる
- プライバシー監査は専用ツールが乏しく、Claude がデータの流れを追う力が活きる。ただし最終判断は人間が行う
- 見つかった問題は、pre-commit・CI・`/security-review` に落とし込んで再発を防ぐ

## 参考リンク

- [gitleaks (GitHub)](https://github.com/gitleaks/gitleaks)
- [Betterleaks (GitHub)](https://github.com/betterleaks/betterleaks)
- [Trivy (GitHub)](https://github.com/aquasecurity/trivy)
- [Trivy サプライチェーン攻撃のアドバイザリ GHSA-69fq-xp46-6x23](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23)
- [Checkov (GitHub)](https://github.com/bridgecrewio/checkov)
- [Prowler (GitHub)](https://github.com/prowler-cloud/prowler)
- [ZAP (GitHub)](https://github.com/zaproxy/zaproxy)
- [Semgrep (GitHub)](https://github.com/semgrep/semgrep)
- [OSV-Scanner (GitHub)](https://github.com/google/osv-scanner)
- [anthropics/claude-code-security-review (GitHub)](https://github.com/anthropics/claude-code-security-review)
