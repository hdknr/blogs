---
title: "Arize 入門：Phoenix と AX で LLM アプリの「中身」を見えるようにする"
description: "LLM アプリや AI エージェントのトレースと評価を行う Arize Phoenix を、uvx や Docker での起動、OpenAI アプリの計装、評価・データセット・実験の機能から解説します。マネージド版 Arize AX との違い、料金プラン、ELv2 ライセンスの注意点も整理します。"
date: 2026-11-29
lastmod: 2026-11-29
slug: "arize-phoenix-intro"
draft: false
categories: ["AI/LLM"]
tags: ["Arize", "LLMOps", "オブザーバビリティ", "OpenTelemetry", "Eval"]
---

## はじめに

LLM を使ったアプリや AI エージェントを作っていると、「なぜこの回答になったのか」が分からなくなる場面があります。プロンプトに何が入ったのか、どのツールが呼ばれたのか、どこで時間がかかったのか。普通のログだけでは追いきれません。

**Arize（アライズ）** は、こうした LLM アプリの中身を見えるようにし、品質を評価するためのツールを提供している会社です。自分で動かせる無料の **Phoenix（フェニックス）** と、マネージド SaaS の **Arize AX** という 2 つのプロダクトがあります。

本記事のポイントは次の 3 つです。

- Phoenix は手元で動かせる無料のツールで、トレース・評価・実験・プロンプト管理がそろっている
- Phoenix と AX は計装が共通で、計装コードを書き直さずにデータの送り先を切り替えられる
- Phoenix は無料だが、ライセンスは OSI 承認のオープンソースではない Elastic License 2.0（ELv2）

手を動かすパートでは、Python 3 と OpenAI の API キーを使います。

## プロダクトと用語の整理

### 用語

| 用語 | 意味 |
|------|------|
| オブザーバビリティ | システムの内部で何が起きているかを、外に出したデータから把握できる性質 |
| トレース | 1 回のリクエストの処理の流れ全体を記録したもの |
| スパン | トレースを構成する 1 つの処理単位（LLM 呼び出し 1 回、ツール実行 1 回など） |
| 計装（インストルメンテーション） | プログラムにトレースを記録する仕組みを組み込むこと |
| OpenTelemetry / OTLP | トレースなどを集めて送るための業界標準と、その送信プロトコル |
| 評価（Eval） | LLM の出力の品質を、データセットや採点基準で測ること |
| LLM-as-judge | 別の LLM に出力を採点させる評価の手法 |
| RAG | 検索で集めた文書をプロンプトに入れて回答させる手法 |
| セルフホスト | ソフトウェアを自分の PC やサーバーで動かすこと |
| マネージド SaaS | 提供元が運用するサービスを、ネット経由で使う形態 |

### プロダクト

| プロダクト | ひとことで | 提供形態 | 料金 |
|-----------|-----------|----------|------|
| Arize Phoenix | LLM アプリのトレース・評価・実験のためのツール | セルフホスト（ローカル・Docker・自社サーバー） | 無料 |
| Arize AX | Phoenix の機能に本番運用向けの機能を加えたプラットフォーム | マネージド SaaS（Enterprise はセルフホストも可） | Free / Pro / Enterprise |
| OpenInference | LLM の呼び出しを自動で記録するライブラリ | ライブラリ（Apache-2.0） | 無料 |

## なぜ LLM アプリにオブザーバビリティが必要なのか

従来のプログラムなら、同じ入力には同じ出力が返り、失敗すればエラーとスタックトレースが残ります。ところが LLM アプリでは、エラーは出ないのに回答だけがおかしい、という失敗がよく起きます。

- RAG の検索で、関係のない文書を拾ってきた
- エージェントが間違ったツールを選んだ
- プロンプトに必要な情報が入っていなかった
- 特定の呼び出しだけ極端に遅い

こうした問題を調べるには、1 回のリクエストの中で「どの順番で、何を入力して、何が返ってきたか」を丸ごと記録しておく必要があります。これがトレースです。さらに、直したことで品質が上がったのか下がったのかを確かめるには、評価の仕組みも要ります。Arize が提供しているのは、この「記録して、見て、測る」ための道具です。

## 全体像：計装は共通、送り先を選ぶ

![Arize の全体像を示す図。左側の AI アプリの中で、アプリのコードが LLM やツールを呼び出し、その呼び出しを OpenInference の自動計装がトレースとして記録し、OpenTelemetry（OTLP）で送信する。送り先は、開発・検証向けのセルフホストで無料の Phoenix と、本番運用向けのマネージド SaaS である Arize AX の 2 つから選べる。Phoenix はトレースの表示、評価、データセットと実験、プロンプト管理を備え、AX はそれに加えて本番の監視とダッシュボード、繰り返す失敗を見つける Signal、サポートや SLA を備える。送り先を変えても、OpenInference の計装コードはそのまま使える。](/blogs/images/arize-phoenix-overview.png)

アプリ側では、**OpenInference** が LLM の呼び出しを記録します。OpenInference は、LLM の呼び出し・ツールの使用・検索・推論のステップといった AI アプリ特有の処理を、業界標準の **OpenTelemetry** の上でトレースにするライブラリです。

ポイントは、**この計装が Phoenix と AX で共通**だということです。手元では Phoenix で試し、本番では AX に送る、という組み合わせでも、計装はそのまま使えます。別の Phoenix に送るなら環境変数を変えるだけ、AX に送るなら最初に呼ぶ `register()` を AX 用のものに差し替えるだけで済みます。

## Arize Phoenix のインストールとトレースの始め方

公式のクイックスタートに沿って、Phoenix を手元で動かします。流れは 3 ステップです。

1. Phoenix を起動する
2. アプリに数行足してトレースを送る
3. Phoenix の画面で確認する

### 1. Phoenix を起動する

次のどれか 1 つで起動します。[uv](https://docs.astral.sh/uv/) が入っていれば、1 行で済みます。

```bash
uvx arize-phoenix serve
```

uv がない場合は pip でも同じことができます。

```bash
pip install arize-phoenix
phoenix serve
```

Docker を使うなら次のとおりです。

```bash
docker run -p 6006:6006 -p 4317:4317 arizephoenix/phoenix:latest
```

起動したらブラウザで `http://localhost:6006` を開くと、Phoenix の画面が表示されます。ポート 6006 で画面と OTLP（HTTP）を、4317 で OTLP（gRPC）を受け付けます。

**Phoenix は起動したままになり、ターミナルは戻ってきません。** このターミナルは開いたままにして、以降の作業は別のターミナルで行ってください。

### 2. OpenAI アプリにトレースを仕込む（自動計装）

OpenAI の SDK を使うアプリを例にします。別のターミナルで、必要なパッケージを入れます。

```bash
pip install -U arize-phoenix-otel openai openinference-instrumentation-openai
```

次の内容で `app.py` を作ります。最初の `register()` を呼ぶだけで、インストール済みの OpenInference の計装が自動で有効になります。あとは普段どおり LLM を呼び出すだけです。

```python
from openai import OpenAI
from phoenix.otel import register

register(
    project_name="tracing-quickstart",  # Phoenix の画面に表示されるプロジェクト名
    protocol="http/protobuf",           # HTTP で送る（ポート 6006）
    auto_instrument=True,               # インストール済みの計装を自動で有効にする
)

client = OpenAI()
response = client.chat.completions.create(
    model="gpt-5-mini",
    messages=[{"role": "user", "content": "請求額が変わったのはなぜ？"}],
)
print(response.choices[0].message.content)
```

OpenAI の API キーを環境変数に入れてから実行します。

```bash
export OPENAI_API_KEY="sk-..."
python app.py
```

### 3. Phoenix の画面で確認する

ブラウザの Phoenix の画面を開くと、`tracing-quickstart` プロジェクトにトレースが届いています。送ったプロンプト、返ってきた回答、トークン数、かかった時間をスパンごとに確認できます。

OpenAI 以外にも、Anthropic や Amazon Bedrock、LangChain・LlamaIndex・DSPy などのフレームワーク向けの計装が用意されています。Python のほか TypeScript や Java にも対応しています。

### 別のサーバーの Phoenix や AX に送る

チームで共有する Phoenix に送る場合は、接続先を環境変数で指定します。コードは変えません。

```bash
export PHOENIX_COLLECTOR_ENDPOINT="https://your-phoenix.example.com/v1/traces"
export PHOENIX_API_KEY="<Phoenix の設定画面で発行した API キー>"
```

エンドポイントの書き方（`/v1/traces` まで含めるかどうか）は、送信のプロトコルや設定方法によって変わります。うまく届かないときは公式ドキュメントで確認してください。ローカルで起動した Phoenix に送るだけなら、どちらの設定も要りません。

Arize AX に送る場合は、`phoenix.otel` の `register()` を Arize のパッケージ（`arize[otel]`）の `register()` に差し替えます。OpenInference の計装はそのまま使えます。詳しい手順は、公式の移行ガイド「[Migrate from Phoenix](https://arize.com/docs/ax/cookbooks/migrate/migrate-from-phoenix)」にまとまっています。Phoenix と AX の両方に送って結果を見比べてから切り替える方法も紹介されています。

## Phoenix でできること

トレースを見る以外に、Phoenix には品質を改善するための機能がそろっています。

| 機能 | できること |
|------|-----------|
| トレーシング | リクエストごとの処理の流れをスパン単位で表示する |
| 評価 | LLM-as-judge やコードで出力を採点する |
| データセットと実験 | トレースなどから評価用のデータセットを作り、プロンプトやモデルを変えた実験を比較する |
| プロンプト管理 | プロンプトをバージョン管理し、Playground（試し打ちの画面）で試したり、過去のスパンを再実行したりする |

評価では、Ragas などの外部の評価ツールと組み合わせたり、人が結果に注釈を付けたりすることもできます。

典型的な使い方は、次のような改善のループです。

1. トレースを見て、おかしな回答を見つける
2. そのケースを評価用のデータセットに加える
3. プロンプトを直して実験する
4. 評価のスコアが上がったことを確かめる
5. 本番に反映する

「なんとなく良くなった気がする」ではなく、数字で改善を確かめられるのが評価の仕組みを持つ意味です。評価を AI エージェント設計のどこに置くかは、「[AIエージェント設計の5レイヤー](/blogs/posts/2026/07/ai-agent-design-engineering-layers/)」でも整理しました。

## Phoenix と Arize AX の違い・使い分け

AX は、Phoenix と同じ計装を使いながら、本番運用に必要な機能とサポートを加えたマネージド SaaS です。Arize 自身は 2 つを「有料版と無料版」ではなく、**運用の形の違い**として説明しています。

| 観点 | Phoenix | Arize AX |
|------|---------|----------|
| 運用 | 自分たちでデプロイ・アップグレード・スケールを担う | Arize が運用する（Enterprise はセルフホストも可） |
| 向いている場面 | 開発・検証、データを外に出せない環境 | 本番のチーム共有の監視・ガバナンス |

AX だけにある主な機能は次のとおりです。

- 本番の監視とダッシュボード
- Signal：本番のトレースを定期的に調べ、繰り返し起きている失敗を見つける機能
- チームや組織ごとのワークスペース管理
- サポートと SLA（サービス品質の保証）
- SOC 2 Type II などのセキュリティ認証への対応（対象となる認証やプランの範囲は、導入前に Arize に確認してください）

Arize のガイドでは、ローカルや CI（自動テスト）では Phoenix、本番では AX という併用も勧めています。迷ったら、個人の検証やデータを外に出せない環境なら Phoenix、チームで本番を監視したいなら AX の Free プランから始める、と考えるとよいでしょう。

### AX の料金プラン

公式の料金ページ（2026 年 11 月時点）では、次の 3 つのプランが示されています。

| プラン | 料金 | トレースのスパン数 | 取り込み量 | 保持期間 |
|--------|------|------------------|-----------|---------|
| Free | 無料（クレジットカード不要） | 月 25,000 | 月 1 GB | 15 日 |
| Pro | 月 50 ドル | 月 50,000 | 月 10 GB | 30 日 |
| Enterprise | 個別見積もり | 個別 | 個別 | 個別 |

どのプランもユーザー数と評価の実行回数は無制限です。Enterprise ではセルフホストも選べます。料金は変わることがあるので、使う前に[公式の料金ページ](https://arize.com/pricing/)を確認してください。

## ライセンスの注意点

Phoenix は無料で使え、Arize も「オープンソース」と呼んでいます。ただし、ライセンスは **Elastic License 2.0（ELv2）** です。ELv2 は OSI（Open Source Initiative）が承認したオープンソースライセンスではなく、ソースコードが公開された「ソースアベイラブル」のライセンスに分類されます。

線引きは次のとおりです。

- 自社アプリの開発・運用に使う、または自社サーバーでセルフホストする → 無料で使える
- **Phoenix 自体を、その機能を提供するホスティングサービスやマネージドサービスとして第三者に提供する** → ライセンスで禁止されている

一方、計装ライブラリの OpenInference は Apache-2.0 で、こちらは OSI 承認のオープンソースです。社内の法務確認が必要な組織では、この違いを押さえておくと話が早く進みます。

## Langfuse・LangSmith・MLflow など類似ツールとの比較

LLM アプリのトレースと評価を扱うツールは、ほかにも Langfuse、LangSmith、Braintrust、MLflow、W&B Weave などがあります。このブログでも、[Opik を使って AI エージェントの動作を可視化する記事](/blogs/posts/2026/03/opik-openclaw-observability/)や、MLflow のトレーシングと LLM-as-judge に触れた「[MLOps 入門](/blogs/posts/2026/11/mlops-intro/)」を書きました。

その中での Arize の特徴は、次の 2 点にまとめられます。

- **OpenTelemetry ベースで、特定のフレームワークやベンダーに縛られない**：計装をそのまま別の送り先にも使える
- **セルフホストの Phoenix とマネージド SaaS の AX を同じ計装で行き来できる**：小さく始めて、本番で AX に移る道が用意されている

どれを選ぶかは、セルフホストが必要か、使っているフレームワークとの相性、ライセンスの条件などで決まります。

## Claude Code Enterprise の監査機能との違い

「AI の動きを記録する」という点では、Claude Code の組織向けプラン（Team / Enterprise）にある監視・監査の機能も似て見えます。どちらも OpenTelemetry を使うのでなおさらです。しかし、見ている対象と答えようとしている問いが違います。

- **Claude Code Enterprise の監査機能**：社員が Claude Code という**既製の道具をどう使ったか**を統制・監査する。誰が、いつ、何をして、いくら使い、ルールを守っていたか
- **Phoenix**：自分たちが作った **LLM アプリがどう動き、出力の品質はどうか**を観測・評価する

| 観点 | Claude Code Enterprise | Phoenix |
|------|------------------------|---------|
| 観測する対象 | 社員が使う Claude Code | 自社で作った LLM アプリ・エージェント |
| 主な問い | 誰が何をしたか、コスト、ポリシーを守っているか | なぜこの回答になったか、品質は上がったか |
| 監査ログ | あり（ログイン、メンバーの招待・削除、SSO 設定の変更などをエクスポートできる。Enterprise のみ） | セルフホスト版のドキュメントには見当たらない |
| 組織全体の活動記録 | Compliance API で管理操作や設定変更などの活動を取得できる（Enterprise と Claude Console 向け） | なし |
| アクセス管理 | SSO などは Claude の組織設定で管理する | ユーザー認証と、admin / member / viewer の 3 段階のロール（RBAC）がある |
| ツール利用のポリシーの強制 | managed settings で、使えるツールや MCP サーバー、権限ルールを管理者が強制できる | なし（アプリの動きを強制する仕組みではない） |
| 利用状況の分析 | ダッシュボード（利用者数、提案の採用率、PR 数など。Team と Enterprise） | 組織向けのダッシュボードはない（トークン数や処理時間はトレースで分かる） |
| トレース | メトリクスとイベントが中心。トレースはベータ | 中心となる機能 |
| 評価 | なし | LLM-as-judge、データセット、実験 |
| プロンプト管理 | なし | バージョン管理、Playground |
| プロンプトの中身の記録 | 既定では記録しない。環境変数で明示的に有効にする | 記録してスパンごとに表示する |

重なるのは「OpenTelemetry で LLM の呼び出しを記録する」部分だけです。Claude Code は、環境変数 `CLAUDE_CODE_ENABLE_TELEMETRY=1` と OpenTelemetry の送信設定を入れると、トークン数・コスト・ツールの実行結果などを OTLP で好きな送り先に送れます（[Claude Code のモニタリング](https://code.claude.com/docs/en/monitoring-usage)）。ただし、Anthropic のドキュメントには Phoenix に送る手順は載っていません。Phoenix は OpenInference の形式を前提に画面を作っているので、Claude Code のトレースがどこまで読みやすく表示されるかは、筆者は検証できていません。

使い分けは次のとおりです。

- **社員の Claude Code の利用を統制・監査したい**（情報システム部門やコンプライアンスの視点）→ Claude Code Enterprise の監査ログ、Compliance API、managed settings。SIEM（セキュリティログの集約・分析基盤）への連携も想定されている
- **自社の AI アプリの品質を上げたい**（開発者の視点）→ Phoenix

両方を同時に入れるのが普通で、どちらかがもう一方の代わりになるものではありません。なお、プランによって使える機能が違います。利用状況のダッシュボードは Team と Enterprise で使えますが、監査ログは Enterprise のみと明記されています。Compliance API は Enterprise と Claude Console の顧客向けで、Team プランについての記載はありません。導入前に確認してください。

## まとめ

- Arize は、LLM アプリや AI エージェントの中身を見えるようにし、品質を評価するためのツールを提供する会社
- **Phoenix** はセルフホストで使う無料のツールで、トレース・評価・データセットと実験・プロンプト管理がそろっている
- **Arize AX** は同じ計装の上に、本番の監視・Signal・サポートを加えたマネージド SaaS。無料プランもある
- どちらも OpenTelemetry と OpenInference の上に作られているので、計装は共通。計装コードを書き直さずに送り先を切り替えられる
- Phoenix のライセンスは ELv2。自社利用やセルフホストは無料だが、Phoenix 自体をサービスとして他社に提供することはできない
- Claude Code Enterprise の監査機能は「社員の道具の使い方」の統制・監査、Phoenix は「自社の AI アプリの品質」の観測・評価で、カバーする範囲が違う

まずは `uvx arize-phoenix serve` で Phoenix を立ち上げ、手元のアプリの LLM 呼び出しを 1 回トレースしてみるのがおすすめです。何が LLM に渡り、何が返ってきているのかが見えるだけで、デバッグのやり方が大きく変わります。

## 参考

- [Arize Phoenix ドキュメント](https://arize.com/docs/phoenix)
- [Arize AX or Arize Phoenix: When to use each or both](https://arize.com/resources/arize-ax-or-phoenix/)
- [What is the difference between Phoenix and Arize?（Phoenix FAQ）](https://arize.com/docs/phoenix/resources/frequently-asked-questions/what-is-the-difference-between-phoenix-and-arize)
- [Migrate from Phoenix（Arize AX ドキュメント）](https://arize.com/docs/ax/cookbooks/migrate/migrate-from-phoenix)
- [Arize の料金ページ](https://arize.com/pricing/)
- [Arize-ai/phoenix（GitHub）](https://github.com/Arize-ai/phoenix)
- [Arize-ai/openinference（GitHub）](https://github.com/Arize-ai/openinference)
- [Claude Code: Monitoring](https://code.claude.com/docs/en/monitoring-usage)
- [Claude Code: Analytics](https://code.claude.com/docs/en/analytics)
- [Claude Code: Managed settings](https://code.claude.com/docs/en/managed-settings)
- [Access audit logs（Claude ヘルプセンター）](https://support.claude.com/en/articles/9970975-access-audit-logs)
- [Compliance API（Claude Platform ドキュメント）](https://platform.claude.com/docs/en/manage-claude/compliance-api)
