---
title: "Amazon Bedrock AgentCore"
description: "セッションごとに専用の microVM でコンテナを動かす AWS のエージェント向け実行環境 AgentCore Runtime。ECS・Lambda との選び方、料金、上限値、認証、長い処理の扱いを整理"
date: 2026-12-29
lastmod: 2026-12-29
aliases: ["AgentCore", "AgentCore Runtime", "Bedrock AgentCore", "InvokeAgentRuntime", "AgentCore Web Search", "Lambda MicroVMs"]
related_posts:
  - "/posts/2026/12/agentcore-runtime-voice-agent-architecture/"
  - "/posts/2026/12/agentcore-runtime-vs-ecs-lambda/"
tags: ["aws", "Amazon Bedrock", "AIエージェント", "ECS", "Lambda", "WebSocket"]
---

## 概要

Amazon Bedrock AgentCore は、AI エージェントを動かすための AWS のサービス群。中心の **AgentCore Runtime** は、**セッションごとに専用の microVM** を割り当てて自作のコンテナを動かすサーバーレス実行環境で、WebSocket の受け口と JWT の検証を備える。周辺に Memory（会話の記憶）、Gateway（ツールを MCP でまとめて公開）、Web Search がある。

選ぶ基準は LLM を使うかどうかではなく、**セッションごとに状態と隔離が必要か、利用が散発的か**。通常の Web アプリや API は ECS か Lambda のほうが向いている。

> 数値・仕様・料金は 2026 年 12 月時点の公式ドキュメントと価格表に基づく。導入前に最新の情報を確認する。

## ECS・Lambda との選び方

| アプリの性質 | 第一候補 |
|---|---|
| リクエストごとに処理が終わり、利用が少ない | Lambda |
| リクエストごとに処理が終わり、利用が多い | ECS |
| セッションごとの状態と隔離が必要で、利用が散発的 | AgentCore Runtime（エージェント以外なら Lambda MicroVMs も候補） |
| セッションの状態が必要で、常に利用が多い | ECS（状態は Redis などに置く） |

- 動いている ECS のアプリは残し、**エージェントの部分だけを Runtime に置いて**、アプリの API をツールとして呼ぶ構成が現実的
- 入口の手間（証明書・ロードバランサー・JWT の検証）を省きたいだけなら、API Gateway（HTTP API）+ Lambda で足りる。ただし同期リクエストは最長 30 秒
- 質問に 1 回答えるだけのチャットなら WebSocket は不要で、`/invocations` と SSE で足りる。決まった処理を順に実行するだけなら Lambda や Step Functions のほうが単純

### 通常のアプリで制約になる点

- 通常の呼び出しが届くパスは `/invocations` など決まった 1 つ。session endpoint なら任意のパスに届くが、URL はセッションごとに発行される
- 認証が必須で、誰でも見られる公開サイトには向かない
- キャッシュや接続プールを利用者の間で共有できず、データベースの接続数が増えやすい（RDS なら RDS Proxy でまとめる）
- microVM は最長 8 時間で終わるので、常駐のワーカーには向かない

### 省けるもの・省けないもの

コンテナの中の HTTP サーバーは ECS と同じく必要（Python の SDK は uvicorn を内蔵）。省けるのは、証明書とロードバランサー、JWT の検証、セッションごとの振り分けといった外側の仕組み。

## 料金

東京リージョン・ARM の単価（2026 年 12 月時点。Runtime は microVM の従量課金、V2）。

| 項目 | AgentCore Runtime | ECS Fargate | Lambda |
|---|---|---|---|
| 1 vCPU 時間 | 0.1276 ドル | 0.04045 ドル | メモリの単価に含む |
| 1 GB 時間 | 0.0169 ドル | 0.00442 ドル | 約 0.048 ドル（ほかに 100 万リクエスト 0.20 ドル） |
| 課金の対象 | セッションの間に**実際に使った量** | タスクに**割り当てた量** | 処理中に割り当てた量 |

単価は Runtime が Fargate の 3 倍以上なので、CPU を使い続けるアプリでは割高。I/O 待ちの間は CPU の課金がほぼないので、散発的で待ち時間の長い処理では逆転する。

月 1,000 セッションの試算（実行環境だけ。API Gateway・ログ・通信・無料枠は含まない）。

| 構成 | 前提 | 月額の目安 |
|---|---|---|
| ECS Fargate | 0.25 vCPU・0.5 GB を 2 タスク常時稼働 | 約 18 ドル（専用の ALB を置くとさらに約 18 ドル＋通信量） |
| Runtime | 操作 10 分＋無操作 15 分、CPU 計 1 分、メモリ 0.5 GB | 約 6 ドル |
| Lambda | 20 回の呼び出し、CPU 計 1 分相当、メモリ 0.5 GB | 約 1.4 ドル |

前提が変われば金額も大きく変わる。Runtime は操作の合間もメモリが課金対象になる。

## コンテナの約束

| 項目 | 内容 |
|---|---|
| 待ち受け | `0.0.0.0` の 8080 番ポート（既定） |
| `POST /invocations` | 通常のリクエスト。JSON か SSE で返す |
| `/ws` | WebSocket の接続口（任意） |
| `GET /ping` | ヘルスチェック |
| CPU | 既定は ARM64。プラットフォームバージョン V2 なら x86_64 も可 |
| イメージの上限（圧縮後） | V1 は 2 GB、V2 は 10 GB |

## 上限値とセッションの寿命

| 項目 | 値 |
|---|---|
| 無操作での終了（`idleRuntimeSessionTimeout`） | 既定 15 分 |
| microVM の寿命（`maxLifetime`） | 最長 8 時間 |
| 同期リクエスト（`/invocations`） | 15 分 |
| SSE でのストリーミング / WebSocket の接続 | 60 分 |
| 非同期のバックグラウンド処理 | 8 時間（**microVM の起動から**数える） |
| WebSocket のフレーム | 最大 64 KB。入門ガイドには 32 KB 未満の記述もあり、32 KB より小さく分割するのが安全 |
| フレームの頻度 | 1 接続あたり毎秒 250 フレーム |

接続の終了とセッションの終了は別。接続が切れても microVM は残り、同じセッション ID でつなぎ直せば続けられる。microVM が終わるとメモリは消えるので、残したい履歴は AgentCore Memory やデータベースに置く。

## 長い処理

Runtime が別の microVM を自動で起動することはなく、**同じ microVM の中でコンテナのコードがバックグラウンド処理を始める**のが標準。次は自分のコードで行う。

- `/ping` で `HealthyBusy` を返して作業中と伝える（Python の SDK は `add_async_task` / `complete_async_task`）。しないと無操作とみなされ途中で終了することがある
- 重い処理で `/ping` をふさがない（`asyncio.to_thread` などで分ける）
- 結果は**先に S3 などへ保存し、それから WebSocket で送る**。進捗の送信も自前

| 状況 | 向いている方法 |
|---|---|
| 会話の文脈を使う数分程度の処理 | 同じ microVM のバックグラウンド処理 |
| CPU やメモリを多く使う | 処理専用の Runtime を別に作る（IAM 認証） |
| 確実に完了・再実行したい | SQS や Step Functions を挟む |
| 8 時間を超える | ECS、AWS Batch、Runtime の Instances（最長 14 日） |

## 認証と前段の構成

- 入口の認証は **IAM（SigV4）か JWT のどちらか**。1 つの Runtime で両方は使えない
- ブラウザーの WebSocket API は `Authorization` ヘッダーを付けられないので、`Sec-WebSocket-Protocol` に `base64UrlBearerAuthorization.<base64url のトークン>` を入れて渡す
- 画面を CloudFront + Lambda@Edge で守っても、Runtime の URL には直接アクセスできる。**必ず Runtime 側の認証を設定する**
- AWS WAF は Runtime に直接付けられず、前段の CloudFront か ALB に付ける。CloudFront の経路は Runtime の URL を直接呼べば迂回できる。ALB + VPC エンドポイントなら、リソースポリシーで直接アクセスを拒否できる（`/ws` を通す構成は記事では動作未確認）
- 前段を置くとタイムアウトが増える。CloudFront は HTTP の応答・データ間隔が既定 30 秒（最大 120 秒、引き上げ申請可）、WebSocket は Runtime 側からのデータが 10 分ないと切断。ALB は無通信が既定 60 秒（最大 4,000 秒）。定期的に短いメッセージを送って防ぐ

### セキュリティ

- microVM の中のコードは実行ロールの認証情報を取得できるので、ロールは必要最小限にする
- 誰がどのデータを見てよいかはモデルに任せず、ツール側のコードで確かめる
- セッション ID は UUID などにする。V2 では JWT でつないだセッションが作成者にひも付き、別の利用者は拒否される（V1 にはない）
- Web の検索結果には指示を装った文章が混ざりうる（[プロンプトインジェクション](/blogs/wiki/concepts/prompt-injection/)）

## 音声エージェントの構成例

![AgentCore Runtime を中心にした音声エージェントの構成図。ブラウザーは CloudFront と S3 から画面を受け取り、Cognito でログインして JWT を取得し、Runtime に WebSocket で直接つなぐ。コンテナは Transcribe、Bedrock、Web Search を呼び出す](/blogs/images/agentcore-runtime-voice-agent-architecture.png)

ブラウザーから Runtime へ WebSocket で直結し、間に API Gateway や Lambda を置かない。コンテナは進行役で、認識は Transcribe、思考は Bedrock、検索は Web Search に任せる。

- Transcribe へは PCM 16 ビット・できれば 16,000 Hz を、50〜200 ミリ秒ごとにそろえて送る
- 返事は全部そろうのを待たず、**1 文ごとに音声合成して送る**。音声合成は Polly か、コンテナに入れたエンジン（イメージが大きくなるので V2 が向く）
- 東京リージョンの Claude Haiku 5.5 は素のモデル ID で呼べず、推論プロファイルを使う。国内で処理したいなら `jp.anthropic.claude-haiku-5-5`（東京か大阪）
- Web Search の結果を使った返事は、出典とリンクの表示が利用条件

## デプロイの注意

- CDK の `networkMode: "PUBLIC"` は VPC につながない設定のことで、認証なしの公開ではない
- `This runtime is not MMDSv2-enabled` が出たら、`UpdateAgentRuntime` の `metadataConfiguration` で `requireMMDSV2` を `true` にする。省略した設定は引き継がれないことがあるので、認証・ネットワーク・環境変数も指定し直す（2026 年 6 月 30 日以降、MMDSv2 が無効な Runtime は呼び出せない）
- `DEFAULT` エンドポイントは自動で最新版に切り替わる。本番用は別のエンドポイントでバージョンを固定する
- VPC に接続してインターネットにも出るなら、プライベートサブネット + [NAT Gateway](/blogs/wiki/tools/nat-gateway/)

## 関連ページ

- [Claude Code をクラウドで動かす](/blogs/wiki/guides/claude-code-cloud-execution/) — AgentCore Runtime を置き場所の 1 つとして比べる
- [MCP](/blogs/wiki/concepts/mcp/) — AgentCore Gateway でツールをまとめるときの規格
- [AWS Context](/blogs/wiki/tools/aws-context/) — AgentCore から引く業務知識のグラフ
- [マルチテナント SaaS の AWS 構成](/blogs/wiki/guides/multitenant-saas-aws/) — ECS を中心にした通常の Web アプリの構成
- [AI エージェント](/blogs/wiki/concepts/ai-agent/) — 実行環境に載せるシステム
- [AWS から Microsoft 365 API を呼ぶ認証](/blogs/wiki/guides/m365-graph-auth-from-aws/) — IAM ロールの短命トークンを外部サービスの認証に使う

## ソース記事

- [AgentCore Runtime の構成を図解 — WebSocket で直結する音声エージェント](/blogs/posts/2026/12/agentcore-runtime-voice-agent-architecture/) — 2026-12-22
- [AgentCore Runtime と ECS・Lambda の選び方 — 状態・隔離・料金で比べる](/blogs/posts/2026/12/agentcore-runtime-vs-ecs-lambda/) — 2026-12-22
