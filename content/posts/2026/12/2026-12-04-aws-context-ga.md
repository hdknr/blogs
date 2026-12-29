---
title: "AWS Context が一般提供開始 — 業務知識をコンテキストグラフにして MCP でエージェントに渡す"
date: 2026-12-04
lastmod: 2026-12-06
slug: "aws-context-ga"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7405275662"
categories: ["AI/LLM"]
tags: ["aws", "mcp", "AIエージェント", "セマンティックレイヤー", "オントロジー"]
---

## はじめに

2026 年 12 月 1 日、AWS は **AWS Context** の一般提供（GA）を発表しました。AWS Context は、社内のデータと文書から業務知識を **コンテキストグラフ** にまとめるサービスです。「この会社では売上をどう計算するか」「この用語は何を指すか」といった知識を、MCP 経由で任意の AI エージェントに渡せます。

エージェントにデータベースを直接触らせると、テーブルは読めても「どの列が正しい売上か」「どの条件で集計するのが社内ルールか」は分かりません。AWS Context は、この「データの意味」の層を AWS 側で持ちます。そのため Amazon Bedrock AgentCore だけでなく、Claude Code や Kiro からも同じ知識を引けます。

この記事では、発表内容と公式ドキュメントをもとに、仕組み・対応データソース・Claude Code からの接続方法・料金を整理します。先に要点を書くと、GA リージョンは米国 2 つと欧州（アイルランド）で東京は未対応、AWS のデータサービスから作るグラフの作成・保存は無料で、エージェントの操作に応じて課金されます。

### 登場するプロダクト

| プロダクト | 役割 |
|---|---|
| AWS Context | 業務知識をコンテキストグラフとして構築・管理し、エージェントに提供するサービス |
| Amazon Bedrock AgentCore | AWS のエージェント実行基盤。AgentCore で作ったエージェントから AWS Context を使える |
| AWS Quick / AWS Strands | AWS のエージェント製品。Quick はナレッジソースとして AWS Context を使い、Strands とも連携する |
| Claude Code / Kiro | MCP クライアントとして AWS Context の MCP サーバーに接続できるコーディングエージェント |
| mcp-proxy-for-aws | リモートの AWS MCP サーバーへのリクエストを AWS 認証情報で署名するローカルプロキシ |
| Claude Platform on AWS | Anthropic が運営し、AWS の IAM 認証と請求で Claude API を使える経路。MCP connector や Managed Agents も使える |
| AgentCore Gateway | Bedrock AgentCore の機能。API や MCP サーバーをまとめて 1 つの MCP サーバーとして公開し、受け口と送信先の認証を中継する |

### 用語

| 用語 | 意味 |
|---|---|
| Agent Context | エージェントが問い合わせる対象のリソース。ひとまとまりのデータ領域ごとに作り、ARN を持つ（1 アカウント最大 20 個） |
| コンテキストグラフ | 用語・計算方法・業務ルールと、それが実データのどこに対応するかをつないだグラフ |
| Connection | Agent Context とソースシステムをつなぐ再利用可能なリソース |
| オントロジー | 業務ドメインのエンティティ型・属性・関係の定義。OWL / RDF（Turtle）で持ち込むことも、自動生成させることもできる |
| changeset | グラフへの変更案。AWS Context はグラフへ直接書き込まず、変更をすべて changeset として提案する |
| キュレーションポリシー | changeset を自動適用するか、人のレビュー待ちにするか、破棄するかを決めるルール |

## AWS Context の全体像

![左にデータソース（AWS の構造化データ、SharePoint や Confluence などの非構造化データ、プレビュー中の Databricks や Snowflake）、中央に AWS Context があり、取り込みで生まれた変更案がキュレーションポリシーを経てコンテキストグラフに反映される。グラフは MCP ツールと Agentic Search API を通じて右側の Bedrock AgentCore、AWS Quick、Claude Code、Kiro などのエージェントから参照され、人のレビュー担当がキュレーションポリシーで変更を承認する構成図](/blogs/images/aws-context-ga-architecture.png)

流れは大きく 3 段階です。

1. **取り込む**: Connection でデータソースをつなぎ、取り込み（ingestion）・非構造化テキストからの抽出（extraction）・オントロジーと実データのリンク付け（linking）を行う
2. **整える**: 生まれた変更案（changeset）をキュレーションポリシーが振り分け、承認されたものだけがコンテキストグラフに入る
3. **使う**: エージェントが MCP ツールや Agentic Search API でグラフを検索・探索し、回答の根拠を得る

## AWS Context の主な特徴

### 業務知識を「グラフ」として持つ

AWS Context が作るのは単なるベクトルインデックスではなく、用語・計算方法・ルールとテーブルや文書の対応関係を持つグラフです。オントロジー（プレビュー）は、Enterprise / Business Process / Data の 3 種類のシステムオントロジーが用意されています。自社のオントロジーを OWL / RDF で持ち込むこともできます。

エージェント側から使う MCP ツールとして、機能ページでは次の 4 つが挙げられています。

- **Search and traverse**: グラフの検索と探索（Amazon Neptune ベース）
- **Agentic retrieval**: エージェント型の検索。ストリーミングで結果を受け取る形もある
- **Data query**: DuckDB ベースのクエリエンジンによるデータ問い合わせ
- **Feedback**（プレビュー）: エージェントの実行トレースを送信・保存する

### 使うほど育ち、変更は人が統制する

データ辞書・クエリ例・検索手順をチームが追加できます。さらに、エージェントのフィードバックからも学習します（フィードバックループはプレビュー）。

ただし AWS Context はグラフを直接書き換えず、変更はすべて changeset として提案されます。キュレーションポリシーで「完全自動」から「完全手動」まで決められるため、たとえば用語定義の変更だけは必ず人が見る、といった運用ができます。

品質は **評価シナリオ**（アサーション形式のテスト）で測れます。グラフを更新したら評価を回して回答の質が落ちていないか確かめる、というソフトウェアのテストに近い使い方ができそうです。

### 権限とトレーサビリティ

- アクセスは問い合わせたユーザーの権限に従う（IdP / SAML、IAM Identity Center、OIDC による ID 伝搬）
- 非構造化データ側でも ACL に対応
- 回答には出典が付き、操作は AWS CloudTrail に記録される
- クロスアカウントアクセス（リソースベースポリシー）、AWS PrivateLink に対応

「エージェントが見てはいけない数字を答えてしまう」問題を、知識の層で権限を引き継ぐことで防ぐ設計です。

## AWS Context の対応データソース

| 区分 | データソース |
|---|---|
| 構造化（GA） | AWS Glue Data Catalog、Amazon S3（汎用バケット / テーブルバケット）、Amazon Redshift、Amazon Athena、Amazon Aurora PostgreSQL 互換、Amazon RDS for Oracle、Amazon DynamoDB |
| 構造化（プレビュー） | Amazon RDS for PostgreSQL / MySQL / MariaDB / SQL Server、Amazon SageMaker AI、Amazon Kinesis、Amazon MSK、Amazon Data Firehose |
| 非構造化 | SharePoint、OneDrive、Google Drive、Amazon S3、Confluence、Web Crawler、ServiceNow、Zendesk、Box、Salesforce |
| 外部カタログ（プレビュー） | Databricks Unity Catalog、Snowflake Horizon Catalog |

## Claude Code から AWS Context の MCP サーバーに接続する

AWS Context の MCP サーバーはリモートで動いています。ローカルでは `mcp-proxy-for-aws` を `uvx` で起動し、AWS 認証情報でリクエストに署名します。前提は次のとおりです。

- Active 状態の Agent Context（ID は `ac-` で始まる。コンソールの Integration タブに MCP 設定も表示される）
- `uv`（`uvx` コマンド）
- AWS 認証情報

公式ドキュメントのチュートリアルにある Claude Code への登録コマンドは次の形です。プロファイル名（`my-profile`）とリージョンは自分の環境に置き換えます。

```bash
claude mcp add agent-context \
  --env AWS_PROFILE=my-profile --env AWS_REGION=us-east-1 \
  -- uvx mcp-proxy-for-aws https://context-mcp.us-east-1.api.aws/mcp \
  --service context-mcp --region us-east-1
```

登録したら `claude mcp get agent-context` で接続状態を確認します。ツールは新しいセッションから使えるので、Claude Code を起動し直してください。

Kiro などほかの MCP クライアントでは、同じ内容を JSON で設定します。こちらもプロファイル名とリージョンは環境に合わせて置き換えます。

```json
{
  "mcpServers": {
    "agent-context": {
      "command": "uvx",
      "args": [
        "mcp-proxy-for-aws",
        "https://context-mcp.us-east-1.api.aws/mcp",
        "--service", "context-mcp",
        "--region", "us-east-1"
      ],
      "env": {
        "AWS_PROFILE": "my-profile",
        "AWS_REGION": "us-east-1"
      }
    }
  }
}
```

### 問い合わせに必要な IAM 権限

検索・探索系のツールで Agent Context を引くための最小限の権限は次のとおりです。`ac-xxxxxxxx` は自分の Agent Context の ID に置き換えます。

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "context:SearchAgentContext",
        "context:TraverseAgentContext",
        "context:AgenticRetrieve",
        "context:AgenticRetrieveStream"
      ],
      "Resource": "arn:aws:context:us-east-1:111122223333:agent-context/ac-xxxxxxxx"
    }
  ]
}
```

`Resource` を個別の ID にしておけば、「経理エージェントは会計の Agent Context だけ」といった分離ができます（`ac-*` と書くとアカウント内のすべての Agent Context が対象になります）。Data query ツールで SQL を実行させるなら、`context:ExecuteSql` も別途必要です。

## Claude Platform on AWS から AWS Context を使う

Claude Code はローカルで `mcp-proxy-for-aws` を動かせるので、そのまま AWS Context につながります。では、アプリやエージェントから Claude Platform on AWS の Claude に AWS Context を直接渡せるでしょうか。

### 直接はつなげない理由

Claude Platform on AWS では、Claude API の **MCP connector**（beta）と **Managed Agents**（beta）が使えます。リモートの MCP サーバーに Claude からつなぐ仕組み自体はあります。

問題は認証方式の違いです。

- **AWS Context 側**: MCP エンドポイントは **AWS SigV4 署名**を求める。Claude Code の設定で `mcp-proxy-for-aws` を挟んでいるのは、この署名をローカルで付けるため
- **Claude 側**: MCP connector の認証はベアラートークン（`authorization_token`）だけで、Managed Agents の vault も `mcp_oauth` と `static_bearer` だけ。どちらも SigV4 の署名は作れない
- Claude Platform on AWS を呼ぶときの IAM 認証は Claude を呼ぶためのもので、MCP サーバーへの接続には引き継がれない

そのため、間に自分のコードかゲートウェイを置くことになります。

| 構成 | 内容 | 向いている場面 |
|---|---|---|
| アプリ側で呼ぶ | AWS 上のアプリが IAM ロールで AWS Context を呼び、結果をツールの実行結果として Claude に渡す | ユーザーごとの権限を効かせたいとき（いちばん確実） |
| AgentCore Gateway で中継 | Gateway がベアラートークンを受け、SigV4 で署名し直して AWS Context に送る | MCP connector や Managed Agents からそのまま使いたいとき |
| Managed Agents のセルフホスト環境 | ツールを自分の AWS 環境で実行し、そこから IAM で呼ぶ | エージェントの実行環境ごと自社に置きたいとき |

### AgentCore Gateway で中継する

![Anthropic のクラウドにある Claude Platform on AWS の MCP connector や Managed Agents が、ベアラートークンで自分の AWS アカウントの AgentCore Gateway に接続する。Gateway は IdP（Cognito など）が発行した JWT を検証し、service に context-mcp を指定した IAM（SigV4）署名で AWS Context の MCP エンドポイントへ中継する。AWS Context は Gateway のロールの権限で応答する構成図](/blogs/images/aws-context-ga-claude-platform-gateway.png)

AgentCore Gateway は MCP サーバーを「ターゲット」として登録でき、ターゲットへの送信を **IAM（SigV4）で署名**できます。署名に使うサービス名も指定できます（`service` は必須）。Claude からの受け口は **OAuth（JWT）** で認証できるので、ベアラートークンしか送れない MCP connector とも噛み合います。コードはほぼ書かず、設定だけで組める構成です。

ターゲットの認証設定は次の形です。

```json
{
  "credentialProviderType": "GATEWAY_IAM_ROLE",
  "credentialProvider": {
    "iamCredentialProvider": {
      "service": "context-mcp",
      "region": "us-east-1"
    }
  }
}
```

`context-mcp` は、AWS Context のドキュメントが `mcp-proxy-for-aws` に渡しているサービス名です。Gateway のドキュメントは「ターゲット側が SigV4 を検証できるサービスであること」を条件にしており、対応先の例に AWS Context は挙がっていません。この組み合わせは公式に案内された構成ではないので、まず動くかを確かめるところから始めます。既定の同期モードでは、Gateway はターゲットの登録時に `tools/list` を呼ぶため、つながるかどうかは登録の時点で分かります。

### 設計で悩むところ

設定よりも、次の点の判断が難しいところです。

1. **ユーザーごとの権限が効かなくなる**: Gateway は自分のサービスロールで AWS Context を呼ぶ。誰が質問しても AWS Context から見えるのは Gateway のロールの権限なので、「問い合わせたユーザーの権限で絞る」という AWS Context の強みが失われる。Agent Context を用途ごとに分け、Gateway も分けて、ロールで見える範囲を絞ることになる
2. **受け口のトークンの管理**: JWT を発行する IdP（Cognito など）が要る。Messages API の MCP connector はリクエストごとに `authorization_token` を渡すだけなので、期限切れ前の取り直しはアプリ側で持つ。Managed Agents の vault で自動更新されるのは、リフレッシュトークンを持つ `mcp_oauth` だけ
3. **公開エンドポイントになる**: Anthropic のクラウドからつなぐため、Gateway はインターネットから届く必要がある。Gateway は「認証なし」も選べるが、これは開発・テスト用で、本番では受け口の認証を必ず設定する
4. **タイムアウト**: AWS Context の Agentic retrieval は時間がかかることがあり、ドキュメントは MCP クライアント側のタイムアウトを延ばす設定を勧めている。Gateway と MCP connector の上限時間は事前に確かめておく

Lambda などで「トークンを検証して SigV4 で署名し直す」プロキシを自作することもできます。ただし MCP のストリーミング（Streamable HTTP）を正しく中継する必要があり、Gateway より作り込みが大きくなります。

動作確認までなら、Gateway の作成・IdP の設定・ターゲットの登録で半日から 1 日ほどが目安です。本番で使えるかは 1 の権限設計で決まります。ユーザーごとの権限が必要なら、アプリ側が利用者の権限で AWS Context を呼ぶ構成のほうが素直です。

なお、Claude Platform on AWS は Anthropic が運営しており、AWS が推論基盤を運営する Amazon Bedrock とは別物です。データ処理者は Anthropic で、Anthropic のデータ利用条件が適用されます。処理と保存には AWS のインフラが使われますが、2026 年 9 月 18 日より前に作成したワークスペースは AWS の外で処理・保存される可能性があります。AWS Context から取り出した社内の知識が Anthropic 側に渡ることを社内のルールが許すか、確認しておきましょう。AWS が運営するサービスの中で閉じる必要があるなら、Amazon Bedrock と AgentCore の組み合わせを選ぶことになります。

## AWS Context の対応リージョンと料金

GA リージョンは **米国東部（バージニア北部）・米国西部（オレゴン）・欧州（アイルランド）** の 3 つで、執筆時点では東京リージョンは含まれていません。

料金（執筆時点、USD）は次のとおりです。

| 項目 | 料金 |
|---|---|
| グラフ作成・保存（対応 AWS 構造化データ） | 無料 |
| エージェント操作 | $0.04 / エージェントユニット |
| 初回トライアル | 最初の 30 日間に 3,750 エージェントユニット（1 回限り） |
| ストレージ（上記以外のソース） | $5 / GB-月 |

無料の対象として料金ページに挙がっているのは Aurora、RDS、DynamoDB、Redshift、Athena、S3（汎用 / テーブルバケット）です。エージェントユニットの数え方は料金ページの例を確認してください。

グラフの作成・保存は AWS のデータサービスなら無料で、エージェントが使った分だけ課金される形です。SharePoint や Confluence などの文書を大量に取り込む場合はストレージ料金がかかる点に注意が必要です。

## AWS Context のユースケース

- **データ分析エージェント**: 「先月の粗利」を聞かれたとき、どのテーブルのどの列をどの条件で集計するかを、社内ルールとしてグラフから引ける
- **複数エージェントでの知識共有**: AgentCore 上の業務エージェントと、開発者の Claude Code が同じ用語定義を参照できる
- **監査が必要な業務**: 回答の出典と変更履歴（changeset とレビュー）が残るため、なぜその答えになったかを後から追える

RAG（検索拡張生成。文書を検索して回答の根拠にする手法）で文書を探させるだけでは、「どの数字が正しいか」まではエージェントに伝わりません。AWS Context は、文書検索と「正しい数字の出し方」の間を埋める意味の層（セマンティックレイヤー）を、マネージドで提供するサービスと言えます。

## まとめ

- AWS Context は、社内のデータと文書から業務知識のコンテキストグラフを作り、MCP でエージェントに渡すサービス
- 変更は changeset として提案され、キュレーションポリシーと評価シナリオで品質を統制する
- アクセスはユーザー権限に従い、回答には出典が付く
- Claude Code や Kiro からは `mcp-proxy-for-aws` 経由で接続できる
- Claude Platform on AWS の MCP connector からは SigV4 で署名できないため、AgentCore Gateway などの中継が要る。その場合はユーザーごとの権限が効かなくなる
- GA は米国 2 リージョンと欧州（アイルランド）。AWS データサービスのグラフ作成・保存は無料で、エージェント操作は従量課金

オントロジーやフィードバックループ、Databricks / Snowflake 連携はまだプレビューなので、本番導入では GA 機能の範囲を確認してから進めるのがよさそうです。

## 参考リンク

- [AWS Context 製品ページ](https://aws.amazon.com/data/context)
- [AWS Context 機能ページ](https://aws.amazon.com/data/context/features/)
- [AWS Context is now generally available（What's New）](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-context-is-now-generally-available/)
- [AWS Context ドキュメント](https://docs.aws.amazon.com/context/)
- [AWS Context 料金](https://aws.amazon.com/data/context/pricing/)
- [AgentCore Gateway: MCP サーバーターゲット](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-target-MCPservers.html)
- [AgentCore Gateway: ターゲットの認証設定](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-building-adding-targets-authorization.html)
- [AgentCore Gateway: 送信側の認証](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/gateway-outbound-auth.html)
- [Claude Platform on AWS](https://platform.claude.com/docs/en/build-with-claude/claude-platform-on-aws)
