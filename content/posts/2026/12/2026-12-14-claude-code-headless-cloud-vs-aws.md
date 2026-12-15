---
title: "Claude Code をヘッドレスで動かす 3 つの置き場所 — on the web の仕組みと AWS 上の構成"
date: 2026-12-14
lastmod: 2026-12-14
slug: "claude-code-headless-cloud-vs-aws"
draft: false
description: "Claude Code をヘッドレスで動かす置き場所を、Claude Code on the web・self-hosted environment・AWS 上の自前構成の 3 つで比較。隔離 VM と GitHub プロキシの仕組み、Bedrock と claude -p --bare・AgentCore での構成、IAM とセキュリティ、従量課金の管理、選び方までを公式ドキュメントをもとに整理する。"
categories: ["AI/LLM", "クラウド/インフラ"]
tags: ["claude-code", "aws", "Amazon Bedrock", "コーディングエージェント", "AIエージェント"]
---

## はじめに

コーディングエージェントを手元の PC で何体も並列に走らせる使い方は、見張りの手間とセキュリティの面で限界が見えてきました（背景は「[「コーディングエージェントブームは数ヶ月前に去っている」牛尾剛さんの指摘から考える、ローカル並列の次](/blogs/posts/2026/12/coding-agent-boom-is-over/)」で紹介しています）。次の段階として語られるのが、**クラウド上で、人が張り付かずに（ヘッドレスで）エージェントを動かす**形です。

では Claude Code で「ヘッドレス」をやるとき、どこで動かせばよいのでしょうか。Anthropic が用意している **Claude Code on the web** に任せるのか。それとも、AWS を使っている会社なら **AWS 上に Claude Code の実行環境を組む**べきなのか。

結論から言うと、二者択一ではありません。置き場所は大きく 3 つあり、**エージェントが何に触るか**で選び分けます。この記事では、公式ドキュメントをもとに Claude Code on the web の仕組みと AWS 上の構成を整理し、選び方をまとめます。

> 本記事の内容は 2026 年 12 月時点の公式ドキュメントに基づきます。ベータ版の機能を含むため、導入前に最新のドキュメントを確認してください。

## 登場するプロダクトと用語

| 名前 | 何か |
|---|---|
| Claude Code on the web | Anthropic が管理するクラウドの VM で Claude Code を動かす機能。claude.ai/code・モバイルアプリ・CLI から起動する |
| Routines | クラウドセッションを、スケジュール・API 呼び出し・GitHub のイベントで自動起動する仕組み（リサーチプレビュー）。公式ドキュメントでは現在「cloud scheduled tasks（旧 routines）」と呼ばれている |
| self-hosted environment | クラウドセッションを、自社ネットワーク内のランナーで動かす仕組み（パブリックベータ） |
| ランナー | self-hosted environment で、自社側に置いてセッションを実際に実行するプロセス |
| Amazon Bedrock | AWS 上で Claude などのモデルを呼び出すサービス |
| 推論プロファイル | Bedrock でモデルを呼び出すときに指定する ID または ARN。リージョンをまたいだ振り分けやコストの集計の単位になる |
| Amazon Bedrock AgentCore | AWS のエージェント実行基盤。Runtime（実行環境）、Identity（認証）、Gateway（ツール連携）などからなる |
| Claude Agent SDK | Claude Code のエージェントループ・ツール・権限管理を、Python / TypeScript のライブラリとして使えるようにしたもの |
| ヘッドレス実行 | `claude -p` のように、対話画面なしで Claude Code を動かすこと |

## 全体像：3 つの置き場所

![Claude Code を人の PC から離す 3 つの置き場所を比べた図。A は Anthropic が管理する隔離 VM でクラウドセッションを動かし、GitHub の操作はトークンを VM の外に置いたプロキシ経由で行う。B は self-hosted environment で、自社ネットワーク内のランナーが社内サービスや Amazon Bedrock にアクセスする。C は AWS 上に自前で組む構成で、CloudWatch アラームや EventBridge をきっかけに Lambda と SQS が AgentCore Runtime や ECS Fargate 上の Claude Code を起動し、Bedrock と CloudWatch Logs などを使って結果を GitHub や Slack に返す](/blogs/images/claude-code-headless-cloud-vs-aws.png)

| | A. Anthropic ホストのクラウドセッション | B. self-hosted environment | C. AWS 上に自前で組む |
|---|---|---|---|
| 実行場所 | Anthropic 管理の隔離 VM | 自社ネットワーク内のランナー | 自社 AWS アカウント |
| モデル | Anthropic API | Anthropic API または Bedrock | Bedrock |
| 社内リソースへのアクセス | 前提にしていない | できる | できる |
| 起動のしかた | Web・モバイル・`claude --cloud`・Routines | Web・`claude --cloud`・Routines など | EventBridge などで自前で組む |
| 構築・運用の手間 | ほぼなし | ランナーの運用が必要 | すべて自前 |
| 利用条件・費用 | Pro / Max / Team / Enterprise など。プランの使用量に含まれる | Team / Enterprise。組織の使用量に含まれる | Bedrock のトークン料金と実行環境の利用料 |

以下、順に見ていきます。

## A. Claude Code on the web の仕組み

### セッションの流れ

Claude Code on the web では、タスクごとに Anthropic が管理する隔離された VM が用意されます。1 回のセッションは次の順で進みます。

1. 選んだブランチからリポジトリを VM に clone する
2. 環境ごとに設定したセットアップスクリプトを実行する
3. ネットワークのアクセス設定を適用する
4. Claude Code が作業し、ブランチを push する

PR は、画面の **Create PR** ボタンから作ります。タブを閉じてもセッションは止まりません。しばらく操作しなくても、環境の有効期限が来るまでは、戻ってきて続きを指示できます。

### 環境（environment）の設定

ネットワークの範囲、環境変数、ネットワークシークレット、セットアップスクリプトは「環境」という単位でまとめて管理します。

- **セットアップスクリプト**：Claude Code の起動前に走る Bash スクリプト。実行後のファイルシステムはスナップショットとしてキャッシュされ、次のセッションから再利用される。このキャッシュを作れるよう、スクリプトは 5 分程度で終わるように保つ
- **環境変数**：`.env` 形式で設定する。その環境を使う人なら誰でも読めるため、API キーなどの秘密はここに置かない
- **ネットワークシークレット**：秘密はこちらに置く。値は VM の外に保管され、指定したホストへの通信にだけ、VM の外にあるプロキシが付与する

### ネットワーク

外向きの通信は、すべてセキュリティプロキシを通ります。アクセスの範囲は環境ごとに 3 段階から選びます。

| レベル | 内容 |
|---|---|
| None | 外部への通信なし（Anthropic API には届く） |
| Limited（既定） | パッケージレジストリや GitHub などの既定の許可リストに、自分で足したドメインを加えたもの |
| Full | すべてのドメイン |

独自のドメインを許可したいときは、Limited を選んで **Allowed domains** に 1 行に 1 つずつ書きます。`*.example.com` の形でサブドメインもまとめて許可できます。

### GitHub の認証はトークンを VM に入れない

ここがセキュリティ上いちばん大事な点です。GitHub の認証情報は Anthropic のサーバーで暗号化して保管され、**VM の中には入りません**。VM からの GitHub 操作はすべて GitHub プロキシを通ります。本物のトークンを付けるのは、VM の外にあるこのプロキシです。VM の中で `GH_TOKEN` を読んでも、見えるのは `proxy-injected` という代わりの値だけです。

プロキシには次の制限もあります。

- ブランチの削除や、タグなどブランチ以外への push は拒否される
- GraphQL が使えないため、`gh pr` や `gh issue` は失敗する。REST の `gh api` を使う
- どのブランチを更新できるかまでは制限しない。保護したいブランチには GitHub 側でブランチ保護を設定する

リポジトリへのアクセスは、Claude GitHub App を入れるか、CLI で `/web-setup` を実行して手元の `gh` のトークンを登録するかのどちらかで設定します。

### 起動のしかた

ブラウザの claude.ai/code やモバイルアプリのほか、CLI からも起動できます。

```bash
# カレントディレクトリの GitHub リポジトリを、今のブランチでクラウドに渡す（先に push しておく）
claude --cloud "依存パッケージを更新してテストを通して"

# クラウドセッションを手元に引き取る
claude --teleport
```

`--teleport` で手元に引き取るには、作業ツリーがクリーンで、同じリポジトリをチェックアウトしている必要があります。引き取りは一方通行で、手元のセッションをクラウドに送ることはできません。

人が指示しなくても起動させたいときは **Routines**（公式ドキュメントでの現在の名前は cloud scheduled tasks）を使います。きっかけはスケジュール、API 呼び出し（タスクごとの `/fire` エンドポイント）、GitHub のイベントの 3 種類です。Routines が作業したブランチは `claude/` で始まる名前で push されます。Routines の考え方は「[Claude Code Routines リリース — 常駐しないエージェントという新しい設計思想](/blogs/posts/2026/04/claude-code-routines/)」でも紹介しています。

### 制約

AWS を使っている組織で効いてくる制約が 3 つあります。

- **Bedrock 経由では使えない**：Claude Code を Amazon Bedrock や Google Cloud のモデルで使う設定にしていると、`--cloud` は使えない。クラウドセッションには Anthropic のアカウントが必要
- **社内ネットワークに入る手段は別**：社内サービスに届く手段としてドキュメントが案内しているのは、次の self-hosted environment
- **使えない組織がある**：Zero Data Retention や HIPAA、顧客管理の暗号鍵（CMEK）を使っている組織では、クラウドセッションを使えない

利用量はプランの使用量の上限に数えられ、VM に別料金はかかりません。

## B. self-hosted environment：A と C の中間

self-hosted environment は、クラウドセッションの操作感はそのままに、**実行だけを自社ネットワーク内のランナーに移す**仕組みです。Team / Enterprise 向けのパブリックベータで、既定ではオフになっています。使うには、組織の Owner が設定で有効にします。

- ランナーは自社ネットワークの中で動き、Anthropic へは外向きの通信だけを行う
- そのため、ランナーから社内の DB や内部 API に届く
- モデルの推論先として、Bedrock を選ぶこともできる
- チェックアウトしたコードや成果物は自社側に残る。ただし、**会話の記録は Anthropic に送られる**
- 起動は claude.ai/code や `claude --cloud`、Routines など、A と同じ入り口から行える

AWS の VPC 内にランナーを置けば、起動や画面は Anthropic 側に任せたまま、AWS の中の資源を触らせられます。

## C. AWS 上に自前で組む

データ、課金、権限をすべて AWS の中で完結させたい場合は、自前で組みます。インシデントの一次調査のように、イベントをきっかけに AWS の資源を読みに行く用途が典型です。

### 1. Claude Code を Bedrock で動かす

Claude Code は、環境変数で Bedrock を使うように切り替えられます。

```bash
export CLAUDE_CODE_USE_BEDROCK=1
export AWS_REGION=us-east-1   # 省略時は AWS_DEFAULT_REGION やプロファイルの設定が使われる

# 使うモデルを推論プロファイルの ID か ARN で固定する（例: 'us.anthropic.claude-sonnet-4-6' の形）
export ANTHROPIC_MODEL='<推論プロファイルの ID または ARN>'
```

モデルは固定しておくのが安全です。固定しないと既定のモデルが使われ、想定より高い単価で課金されることがあります。

認証には AWS SDK の標準の認証チェーンが使われます。ECS のタスクロールや EC2 のインスタンスプロファイルがそのまま使えるので、**長期のアクセスキーを持たせる必要はありません**。

IAM ポリシーの骨子は次のとおりです。

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "bedrock:InvokeModel",
        "bedrock:InvokeModelWithResponseStream",
        "bedrock:ListInferenceProfiles",
        "bedrock:GetInferenceProfile"
      ],
      "Resource": [
        "arn:aws:bedrock:*:*:inference-profile/*",
        "arn:aws:bedrock:*:*:application-inference-profile/*",
        "arn:aws:bedrock:*:*:foundation-model/*"
      ]
    },
    {
      "Effect": "Allow",
      "Action": ["aws-marketplace:ViewSubscriptions", "aws-marketplace:Subscribe"],
      "Resource": "*",
      "Condition": {
        "StringEquals": { "aws:CalledViaLast": "bedrock.amazonaws.com" }
      }
    }
  ]
}
```

本番では、`Resource` を実際に使う推論プロファイルの ARN に絞ります。公式ドキュメントは、Claude Code 専用の AWS アカウントを分けることも勧めています。

### 2. ヘッドレスで実行する

対話画面なしで動かすには `-p`（`--print`）を使います。

```bash
claude -p "CloudWatch Logs の直近 1 時間のエラーを調べ、原因の候補をまとめて" \
  --bare \
  --output-format json \
  --allowedTools "Read,Grep,Bash(aws logs *)" \
  --permission-mode dontAsk \
  --max-budget-usd 5
```

| オプション | 役割 |
|---|---|
| `--bare` | hooks・skills・MCP サーバー・CLAUDE.md などの自動読み込みを止める。CI や SDK からの呼び出しで推奨される |
| `--output-format json` | 結果を JSON で返す。`result`・`session_id`・`total_cost_usd` などが入る |
| `--allowedTools` | 使ってよいツールを、権限ルールの書式で限定する |
| `--permission-mode dontAsk` | 確認が必要な操作を、聞かずに拒否する。無人実行向け |
| `--max-budget-usd` | 1 回の実行にかける費用の上限 |

`--bare` を付けないと、`-p` はリポジトリの `.claude/settings.json` の hooks や `.mcp.json` の MCP サーバーを読み込みます。このとき、信頼してよいかの確認はありません。外部から渡されたリポジトリを扱うなら、`--bare` を付けておくのが安全です。`--bare` で入力トークンがどれだけ減るかは「[claude -p の入力トークンを実測 — Claude Code の既定 1 万前後を --bare で約 700 に減らす](/blogs/posts/2026/10/claude-p-input-tokens-bare/)」で実測しています。

なお、`--bare` ではサブスクリプションのログインが使われません。Bedrock 経由なら AWS の認証情報がそのまま読まれますが、Anthropic API を直接使う場合は `ANTHROPIC_API_KEY` が必要です。

決まった手順をコードで組み立てたいなら、**Claude Agent SDK** を使います。SDK は内部で `claude` を子プロセスとして起動するため、Bedrock の設定は CLI と同じ環境変数がそのまま効きます。

### 3. どこで動かすか

| 実行環境 | 向いている用途 | 注意点 |
|---|---|---|
| Amazon Bedrock AgentCore Runtime | タスクごとに使い捨てのエージェント | セッションごとに専用の microVM。既定ではアイドル 15 分か合計 8 時間で終了する |
| ECS Fargate | 長めの調査、コンテナで素直に動かしたい場合 | タスクロールで権限を絞れる |
| CodeBuild | リポジトリを触るバッチ処理 | タイムアウトは最大 36 時間 |
| Lambda | 受け付けと振り分け | 最大 30 分（1,800 秒）なので、エージェント本体より起動役に向く |

AgentCore には VPC モードがあり、自社のサブネットとセキュリティグループの中でエージェントを動かせます。

### 4. 起動のきっかけ

起動の基本形は、きっかけになるイベントから Lambda や SQS を経て、ECS タスクや AgentCore のセッションを起動する流れです。インシデント対応なら、CloudWatch アラームや EventBridge のルールを起点にします。結果は Slack に報告するか、修正案を GitHub の PR として出し、**最終判断は人がする**ようにしておきます。

AWS の公式ブログ「[Extend Claude Code to remote sessions on Amazon Bedrock AgentCore with security controls](https://aws.amazon.com/blogs/machine-learning/extend-claude-code-to-remote-sessions-on-amazon-bedrock-agentcore-with-security-controls/)」も、この形の構成例です。API Gateway で受けたタスクを Lambda と SQS で振り分け、タスクごとに AgentCore Runtime のセッションを起動して、結果を人がレビューする GitHub の PR として返します。

### 5. セキュリティの勘所

| 項目 | やること |
|---|---|
| 認証情報 | 長期のアクセスキーを使わず、タスクロールや実行ロールを使う |
| 最小権限 | エージェントの用途ごとに IAM ロールを分ける。調査用なら読み取り専用にする |
| 通信 | プライベートサブネットに置き、外向きの通信はドメインの許可リスト付きのプロキシに絞る |
| 秘密情報 | エージェントの環境変数に入れず、エージェントの外のプロキシや AgentCore Identity で付与する |
| 実行環境 | タスクごとに使い捨てのコンテナや microVM で動かす |
| 記録 | Bedrock のモデル呼び出しログ（既定はオフ）を有効にし、CloudWatch Logs や S3 に残す |

GitHub のトークンを VM の外に置く A の作りを、AWS の部品で組み直すイメージです。

### 6. 料金：サブスクリプションではなく Bedrock の従量課金が前提になる

C の構成では、Claude のモデル呼び出しは **API の従量課金（トークン量に応じた課金）** を前提に組みます。公式ドキュメントがサーバーでの実行向けに案内している認証は、クラウド事業者の認証情報か API キーです。呼び出し先は 2 通りあります。

| 呼び出し先 | 設定 | 課金 |
|---|---|---|
| Amazon Bedrock | `CLAUDE_CODE_USE_BEDROCK=1`。認証は実行ロール（IAM） | AWS の請求にトークン料金として載る |
| Anthropic API（直接） | `ANTHROPIC_API_KEY` を渡す | Anthropic の API 料金を別途支払う |

AWS 上で動かすなら、Bedrock を使うのが自然です。長期の API キーを持たせずに IAM ロールで認証でき、費用も呼び出しログも AWS の中で管理できるからです。

なお、AWS の認証と請求で Anthropic の API を使う経路として、Bedrock とは別に Claude Platform on AWS もあります。両者の違いは「[Claude Platform on AWS が GA — Amazon Bedrock との違いと day-one でフル機能を使える理由](/blogs/posts/2026/05/claude-platform-on-aws-ga/)」で、課金の上限の掛け方は「[Claude Platform on AWS には Spend Limit がない — AWS Budgets と Rate Limit で課金暴走を防ぐ](/blogs/posts/2026/06/claude-platform-on-aws-no-spend-limit/)」で扱っています。

サブスクリプションの認証とは、次のような関係になります。

- **`--bare` では使えない**：2 節で触れたとおり、`--bare` はサブスクリプションのログインも、後述の `CLAUDE_CODE_OAUTH_TOKEN` も使わない
- **長期トークンという手段はある**：`claude setup-token` で発行する長期トークンを `CLAUDE_CODE_OAUTH_TOKEN` で渡せば、`--bare` なしの `claude -p` はサブスクリプションの認証で動く。公式ドキュメントでは CI やスクリプト向けの手段として紹介されている。この場合は 5 時間枠や週次の使用量上限で止まることがある。止まった無人ループの再開方法は「[Claude Code の使用量制限で止まった無人ループを自動再開する — 5 時間枠と週次上限の判別](/blogs/posts/2026/12/claude-code-usage-limit-auto-resume/)」を参照
- **Agent SDK で作ったものを他の人に提供するなら使えない**：Anthropic は、事前の承認がない限り、Agent SDK で作ったエージェントを含め、第三者が自社の製品で claude.ai のログインや利用枠を提供することを認めていない。API キーによる認証を使うよう案内している

AgentCore のような実行基盤に載せるなら、Bedrock の従量課金で組むのが素直です。サブスクリプションの枠の中で無人実行を回したいなら、A（Claude Code on the web）か B を使う手があります。B のセッションも、A と同じく組織の Claude Code 使用量に数えられます。ただし前述のとおり、Bedrock を使う設定にした Claude Code からは、`--cloud` で A を起動できません。

費用は大きく 2 つに分かれます。

1. **Bedrock のトークン料金**：入力・出力・キャッシュの読み書きのトークン量に応じてかかる
2. **実行環境の料金**：AgentCore Runtime（microVM 型）なら、CPU とメモリの使用量に応じた秒単位の課金。ECS などでも、エージェントを動かす基盤の利用料がかかる

従量課金なので、次の 3 つで費用を管理します。

- **モデルを固定する**：`ANTHROPIC_MODEL` を指定する。固定しないと Opus の単価で課金される（公式ドキュメントの注意書き）
- **1 回の上限を決める**：CLI なら `--max-budget-usd`、Agent SDK なら `maxBudgetUsd` や `maxTurns` を設定する。上限の判定は手元での費用の見積もりに基づくため、少し超えることがある。余裕を持たせて設定する
- **プロンプトキャッシュを活かす**：Claude Code は Bedrock でもプロンプトキャッシュを自動で使う。ただし、リージョンによっては使えない場合がある

具体的な単価は変わることがあるため、導入前に Amazon Bedrock と AgentCore の料金ページで確認してください。

## どれを選ぶか

| やりたいこと | おすすめ |
|---|---|
| GitHub 上のコードだけで済む作業（Issue 対応、リファクタ、テスト追加） | A。構築の手間がなく、すぐ始められる |
| 社内の DB や内部 API も触らせたいが、起動や画面は Anthropic 側に任せたい | B。Team / Enterprise で、ベータを許容できる場合 |
| データ・課金・権限を AWS の中で完結させたい。インシデント調査などイベント起点で動かしたい | C。Bedrock と AgentCore（または ECS）で組む |

段階を踏むなら、次の順がよいと思います。

1. **A で始める**。無人のエージェントに任せられる作業の範囲と、PR をレビューする流れを固める
2. **社内の資源が必要になったら B か C で、読み取り専用の作業を試す**。Team / Enterprise で起動の仕組みを Anthropic 側に任せたいなら B、AWS の中で完結させたいなら C。インシデントの一次調査のように、書き込みのない用途から始める
3. **書き込み権限は最後に渡す**。ブランチ保護と人のレビューを必ず通す

## まとめ

- Claude Code を人の PC から離す置き場所は、A（Anthropic ホスト）、B（self-hosted environment）、C（AWS 上に自前）の 3 つ
- Claude Code on the web は、隔離 VM・通信のプロキシ・VM の外に置いた GitHub トークンで安全性を確保している。ただし Bedrock 経由では使えない
- 社内ネットワークの資源に触らせるなら、B か C を使う
- AWS 上では、Bedrock・IAM ロール・`claude -p --bare`（または Agent SDK）・AgentCore や ECS を組み合わせる
- AWS 上の構成は Bedrock の従量課金を前提に組み、モデルの固定と 1 回あたりの上限で費用を管理する
- どの置き場所でも、権限を用途ごとに絞り、最終判断を人に残す設計が肝になる

## 参考

- [Claude Code on the web（Claude Code Docs）](https://code.claude.com/docs/en/claude-code-on-the-web)
- [Cloud environments（Claude Code Docs）](https://code.claude.com/docs/en/cloud-environments)
- [Routines（Claude Code Docs）](https://code.claude.com/docs/en/routines)
- [Self-hosted environments（Claude Code Docs）](https://code.claude.com/docs/en/self-hosted-environments)
- [Amazon Bedrock（Claude Code Docs）](https://code.claude.com/docs/en/amazon-bedrock)
- [Headless mode（Claude Code Docs）](https://code.claude.com/docs/en/headless)
- [Authentication（Claude Code Docs）](https://code.claude.com/docs/en/authentication)
- [Agent SDK overview（Claude Code Docs）](https://code.claude.com/docs/en/agent-sdk/overview)
- [Amazon Bedrock AgentCore の料金（AWS）](https://aws.amazon.com/bedrock/agentcore/pricing/)
- [Hosting the Agent SDK（Claude Code Docs）](https://code.claude.com/docs/en/agent-sdk/hosting)
- [Secure deployment（Claude Code Docs）](https://code.claude.com/docs/en/agent-sdk/secure-deployment)
- [What is Amazon Bedrock AgentCore?（AWS ドキュメント）](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/what-is-bedrock-agentcore.html)
- [Extend Claude Code to remote sessions on Amazon Bedrock AgentCore with security controls（AWS Machine Learning Blog）](https://aws.amazon.com/blogs/machine-learning/extend-claude-code-to-remote-sessions-on-amazon-bedrock-agentcore-with-security-controls/)
