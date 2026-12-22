---
title: "AgentCore Runtime と ECS・Lambda の選び方 — 状態・隔離・料金で比べる"
date: 2026-12-22
lastmod: 2026-12-22
slug: "agentcore-runtime-vs-ecs-lambda"
draft: false
description: "Amazon Bedrock AgentCore Runtime を、LLM を使わない通常のアプリにも使うべきか。ECS Fargate・Lambda と、セッションの状態と隔離、入口の仕組み、東京リージョンの料金で比べ、選び方を整理する。"
categories: ["クラウド/インフラ"]
tags: ["aws", "Amazon Bedrock", "AIエージェント", "ECS", "Lambda"]
---

## はじめに

Amazon Bedrock AgentCore Runtime は AI エージェント向けの実行環境ですが、動かすのは普通のコンテナです。ロードバランサーも証明書も要らず、使った分だけの課金なので、「LLM を使わない通常のアプリも、ECS ではなく Runtime に載せればよいのでは」と考えたくなります。

この記事では、AgentCore Runtime・ECS Fargate・Lambda を比べて、どんなアプリにどれが向くかを整理します。結論は次のとおりです。

- **通常の Web アプリや API は、ECS か Lambda のほうが向いている**
- 選ぶ基準は、LLM を使うかどうかではなく、**セッションごとに状態と隔離が必要か、利用が散発的か**
- 利用が少なければ、Runtime は常時稼働の ECS より安くなる。ただし、リクエストごとに処理が終わるアプリなら Lambda がさらに安い

Runtime そのものの仕組みは、「[AgentCore Runtime の構成を図解 — WebSocket で直結する音声エージェント](/blogs/posts/2026/12/agentcore-runtime-voice-agent-architecture/)」で説明しています。

> この記事は 2026 年 12 月時点の公式ドキュメントと価格表に基づきます。料金や上限値は変わることがあるため、導入前に最新の情報を確認してください。

## 登場するプロダクトと用語

### プロダクト

| 名前 | この記事での位置づけ |
|---|---|
| Amazon Bedrock AgentCore Runtime | セッションごとに専用の環境でコンテナを動かす、エージェント向けの実行環境。この記事では microVM の方式を扱う |
| Amazon ECS / AWS Fargate | コンテナを動かし続けるサービスと、そのサーバーを管理せずに使う方式 |
| AWS Lambda | リクエストやイベントが来たときだけ関数を動かすサービス |
| Application Load Balancer（ALB） | ECS の前に置き、リクエストをタスクに振り分ける |
| Amazon API Gateway | Lambda などの前に置く API の入口 |

### 用語

| 用語 | 意味 |
|---|---|
| セッション | 1 人の利用者との一続きのやり取り。Runtime はセッション ID で見分ける |
| microVM | 軽量な仮想マシン。コンテナだけの場合より強く隔離できる |
| タスク | ECS で動かすコンテナのまとまり。CPU とメモリはタスクの単位で割り当てる |
| JWT | ログイン済みであることを示す署名付きのトークン |
| 接続プール | データベースへの接続を使い回す仕組み |

## AgentCore Runtime・ECS・Lambda の選び方の目安

| アプリの性質 | 第一候補 |
|---|---|
| リクエストごとに処理が終わり、利用が少ない | Lambda |
| リクエストごとに処理が終わり、利用が多い | ECS |
| セッションごとの状態と隔離が必要で、利用が散発的 | AgentCore Runtime（エージェント以外なら Lambda MicroVMs も候補） |
| セッションの状態が必要で、常に利用が多い | ECS（状態は Redis などに置く） |

Lambda の 1 回の実行は、標準では最長 30 分です。それを超える処理を、状態を持ったまま続けたい場合も Runtime の候補になります。Runtime も 1 回の同期リクエストは最長 15 分ですが、バックグラウンドの処理なら最長 8 時間続けられます。LLM のエージェントは、状態を持ち、待ち時間が長く、利用も散発的になりやすいので、Runtime と相性がよいのです。

セッションごとの状態と隔離が必要で、LLM のエージェントではないなら、**Lambda MicroVMs** も比べてみてください。通常の Lambda 関数とは別の機能で、利用者やジョブごとに専用の microVM を起動し、それぞれの HTTPS エンドポイントにつなぎます。操作がない間はメモリとディスクの状態を保ったまま一時停止でき、AWS は対話型の開発環境や、利用者のコードを動かすサンドボックスなどを用途に挙げています。この記事の以降の比較では、通常の Lambda 関数を扱います。

すでに ECS で問題なく動いているアプリを移す理由は、ほとんどありません。アプリは ECS に残し、エージェントの部分だけを Runtime に置いて、アプリの API をツールとして呼ぶ構成が現実的です。

## AgentCore Runtime が活きる場面と、制約になる点

| Runtime の特徴 | LLM なしで活きる例 |
|---|---|
| セッションごとに専用の microVM が割り当てられる | 利用者が書いたコードを動かすサンドボックス、オンライン学習の演習環境 |
| セッションの間、状態をメモリに保てる | 1 人ずつ独立して使う対話型のツール |
| 使った CPU とメモリの分だけ課金され、I/O 待ちの間は CPU の課金がほぼない | 利用が散発的で、待ち時間の長い処理 |
| 認証と WebSocket の受け口が付いている | ロードバランサーなどを用意せずに始めたい小規模なツール |

一方、通常のアプリでは次の点が制約になります。

- **固定の URL で普通の API を公開しにくい**：通常の呼び出し（`InvokeAgentRuntime`）が届くのは、`/invocations` などの決まった 1 つのパス。session endpoint を使えば `/users/123` のような任意のパスとメソッドにも届くが、その URL はセッションごとに発行され、アクセスには認証が必要
- **認証が必須**：誰でも見られる公開サイトには向かない
- **利用者の間でメモリを共有できない**：キャッシュや接続プールがセッションごとに分かれ、データベースの接続数も増えやすい（後述）
- **常駐できない**：microVM は最長 8 時間で終わるので、キューを監視し続けるワーカーには向かない

## AgentCore Runtime で省ける仕組み、省けない仕組み

Runtime を使えば、コンテナに HTTP サーバーを入れなくて済むと思うかもしれませんが、そうではありません。Runtime は受け取ったリクエストを、コンテナの `/invocations`・`/ws`・`/ping` に渡します。そのため、**コンテナの中に HTTP サーバーが必要なのは ECS と同じ**です。自分で書かずに済むのは、Python の SDK が HTTP サーバー（uvicorn）を内蔵しているからです。

```python
from bedrock_agentcore.runtime import BedrockAgentCoreApp

app = BedrockAgentCoreApp()


@app.entrypoint
def invoke(payload):
    return {"result": f"受け取りました: {payload['prompt']}"}


if __name__ == "__main__":
    app.run()  # ここで HTTP サーバーが起動する
```

省けるのは HTTP サーバーではなく、その外側の仕組みです。

| 仕組み | ECS | AgentCore Runtime |
|---|---|---|
| HTTP サーバー | FastAPI などを入れる | 必要（Python の SDK に内蔵） |
| ヘルスチェックの受け口 | 自分で実装する | SDK が `/ping` を用意する |
| HTTPS の証明書とロードバランサー | ACM や ALB などを用意する | 不要（独自ドメインを使う場合などを除く） |
| JWT の検証 | ALB の機能かアプリで行う | Runtime が行う |
| セッションごとの振り分け | 自分で作る | Runtime が行う |

### 入口の手間を省くだけなら API Gateway + Lambda でも足りる

ロードバランサーも証明書も用意せずに、認証付きのバックエンドを公開できるのは、通常のアプリでも利点になります。ログインが前提の社内ツールで、バックエンドの操作が少なく、ECS や ALB の環境がまだない場合などです。

ただし、同じ手間は API Gateway（HTTP API）と Lambda の組み合わせでも省けます。

| 比べる点 | AgentCore Runtime | API Gateway + Lambda |
|---|---|---|
| ロードバランサーと証明書 | 不要 | 不要 |
| JWT の検証 | 設定で行える | 設定で行える |
| HTTP サーバー | 必要（Python の SDK に内蔵） | 不要 |
| `/users/123` のような URL の振り分け | 通常の呼び出しではできない。session endpoint ならセッションごとの URL でできる | 固定の URL でできる |
| 1 回の同期リクエスト | 最長 15 分 | 最長 30 秒（API Gateway の上限） |
| セッションごとの状態 | 専用の microVM のメモリに保てる | DynamoDB などに置く |

省ける手間は主に最初の構築のときだけですが、固定の URL で普通の API を公開しにくいといった制約は、開発の間ずっと続きます。入口の手間を省きたいだけなら API Gateway と Lambda を選び、ECS と ALB の環境がすでにあるなら、そこに追加するのが簡単です。

入口の手間が省けることは、Runtime を選ぶ決め手というより、状態や隔離が必要で選んだときに付いてくる利点と考えるとよいでしょう。

## AgentCore Runtime・Fargate・Lambda の料金を比べる

料金は、単価だけでなく課金の対象も違います。次は、東京リージョンの ARM での単価です（2026 年 12 月時点。Runtime は microVM の従量課金で、新しく作るときの既定である V2 の単価）。

| 項目 | AgentCore Runtime | ECS Fargate | Lambda |
|---|---|---|---|
| CPU | 1 vCPU 時間 0.1276 ドル | 1 vCPU 時間 0.04045 ドル | メモリの単価に含む |
| メモリ | 1 GB 時間 0.0169 ドル | 1 GB 時間 0.00442 ドル | 1 GB 秒 0.0000133334 ドル（1 GB 時間で約 0.048 ドル） |
| リクエスト | なし | なし | 100 万回 0.20 ドル |
| 課金の対象 | セッションの間に実際に使った量 | タスクに割り当てた量 | 処理している間に割り当てた量 |

単価は Runtime が Fargate の 3 倍以上なので、CPU を使い続けるアプリでは割高です。一方、利用が少なければ、常時稼働の ECS より安くなります。月 1,000 セッションで試算すると、次のようになります。

| 構成 | 前提 | 月額の目安 |
|---|---|---|
| ECS Fargate | 0.25 vCPU・0.5 GB のタスクを 2 つ常時稼働 | 約 18 ドル（専用の ALB を置くと、さらに約 18 ドルと通信量に応じた料金） |
| AgentCore Runtime | 1 セッションは操作 10 分と終了までの無操作 15 分。CPU の使用は計 1 分、メモリは 0.5 GB | 約 6 ドル |
| Lambda | 1 セッションは 20 回の呼び出し。CPU の使用は Runtime と同じ計 1 分相当、メモリは 0.5 GB | 約 1.4 ドル |

実行環境だけの金額で、API Gateway、ログ、通信などの費用と無料枠は含めていません。ECS は Fargate で選べる最小の構成で計算しており、推奨値ではありません。Lambda は 1,769 MB で 1 vCPU 相当なので、0.5 GB で同じ計算をすると計 207 秒ほどかかるものとしました。Runtime の無操作 15 分は、操作がなくなってからセッションが終わるまでの既定の時間です。前提が変われば金額も大きく変わります。Runtime は操作の合間もメモリが課金対象になるので、リクエストごとに処理が終わるアプリでは Lambda のほうが安くなります。

## データベースを使うアプリでの注意

試算の 0.25 vCPU・0.5 GB で足りるかどうかは、データベースの大きさよりも、**データをどこで処理するか**で決まります。SQL の実行はデータベースサーバーの仕事で、結果を待つ間、アプリは CPU をほとんど使わないからです。データベース側で絞り込みと集計を済ませ、数百行を受け取るだけなら、足りることが多いでしょう。

不足しやすいのは、数万行以上を加工する、複数のデータベースから取り出してアプリ側で結合する、帳票を作る、といった処理です。先にデータベース側で絞り込めないか、重い処理を別のワーカーに分けられないかを見直し、それでも足りなければタスクを大きくします。

タスクの大きさを変えると、ECS の月額は次のようになります（試算と同じく東京リージョンの ARM で 2 タスク常時稼働、ALB は別）。

| 1 タスクの大きさ | 月額の目安 | 用途の目安 |
|---|---|---|
| 0.25 vCPU・0.5 GB | 約 18 ドル | 軽い API |
| 0.5 vCPU・1 GB | 約 36 ドル | 小規模な業務アプリ |
| 1 vCPU・2 GB | 約 72 ドル | データベースを使う業務アプリの出発点 |
| 2 vCPU・8 GB | 約 170 ドル | アプリ側での結合や帳票の作成 |

用途は大まかな目安です。実際のデータ量で負荷をかけ、CPU とメモリの使用率を見て決めます。必要な CPU やメモリが増えれば、Runtime や Lambda の費用も増えます。

接続数にも注意が必要です。Runtime や Lambda は実行環境ごとにデータベースへつなぐので、利用者が増えると接続数の上限に達しやすくなります。RDS なら、RDS Proxy で接続をまとめる方法があります。多くの利用者が同時にデータベースを使うアプリでは、接続プールを共有できる ECS が有利です。

## まとめ

- 通常の Web アプリや API は、ECS か Lambda が第一候補
- Runtime が活きるのは、セッションごとの状態と隔離が必要で、利用が散発的なとき
- Runtime でもコンテナの中に HTTP サーバーは必要。省けるのは、証明書・ロードバランサー・JWT の検証・セッションの振り分け
- エージェントではないサンドボックスや開発環境なら、Lambda MicroVMs も比べる
- 動いている ECS のアプリは残し、エージェントの部分だけを Runtime に置く構成が現実的
- 入口の手間を省きたいだけなら、API Gateway と Lambda の組み合わせでも足りる
- 料金は利用量と処理の内容で逆転する。自分のアプリの CPU・メモリ・セッション数で試算する

## 参考

- [HTTP protocol contract](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-http-protocol-contract.html)
- [Use isolated sessions for agents](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-sessions.html)
- [Connecting to runtime sessions through a session endpoint](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-session-endpoints.html)
- [Quotas for Amazon Bedrock AgentCore](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/bedrock-agentcore-limits.html)
- [Amazon Bedrock AgentCore の料金](https://aws.amazon.com/bedrock/agentcore/pricing/)
- [AWS Fargate の料金](https://aws.amazon.com/fargate/pricing/)
- [AWS Lambda の料金](https://aws.amazon.com/lambda/pricing/)
- [Lambda のクォータ](https://docs.aws.amazon.com/lambda/latest/dg/gettingstarted-limits.html)
- [AWS Lambda MicroVMs](https://docs.aws.amazon.com/lambda/latest/dg/lambda-microvms-guide.html)
- [Lambda 関数のメモリと vCPU](https://docs.aws.amazon.com/lambda/latest/dg/configuration-memory.html)
- [API Gateway の JWT オーソライザー（HTTP API）](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-jwt-authorizer.html)
- [API Gateway のクォータ（HTTP API）](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-quotas.html)
- [Fargate のタスクで選べる CPU とメモリ](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/fargate-tasks-services.html)
- [Amazon RDS Proxy](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.html)
