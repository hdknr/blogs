---
title: "AgentCore Runtime の構成を図解 — WebSocket で直結する音声エージェント"
date: 2026-12-22
lastmod: 2026-12-22
slug: "agentcore-runtime-voice-agent-architecture"
draft: false
description: "Amazon Bedrock AgentCore Runtime の構成を、音声エージェントを例に図解。ブラウザーから WebSocket で直結する仕組み、Cognito の JWT 認証、セッションごとの microVM、接続時間やフレームサイズの上限を整理する。"
categories: ["クラウド/インフラ", "AI/LLM"]
tags: ["aws", "Amazon Bedrock", "AIエージェント", "WebSocket", "音声認識", "音声合成"]
---

## はじめに

Amazon Bedrock AgentCore Runtime は、AI エージェントを動かすための AWS のサーバーレス実行環境です。ただ、説明を読むだけでは「Lambda や ECS と何が違うのか」「ほかの AWS サービスとどうつなぐのか」がつかみにくいところがあります。

そこでこの記事では、**話しかけると声で答える音声アシスタント**を例に、AgentCore Runtime を中心にした構成を説明します。題材に音声を選んだのは、音声を送りながら返事も受け取るという双方向の通信が必要で、Runtime の特徴がよく表れるからです。AWS の基本的なサービスは知っていて、AgentCore は初めてという方に向けた内容です。

先に要点をまとめると、次の 3 つです。

- **会話の通信は、ブラウザーから Runtime へ WebSocket で直接つなぐ**。間に API Gateway や Lambda を置かなくてよい
- **Runtime はセッションごとに専用の microVM を割り当てる**。その中で動くのは自分で作ったコンテナ
- **音声認識とモデルの処理は、Runtime の外の AWS サービスに任せる**。コンテナは会話の進行役になる（音声合成は、外のサービスに任せる方法とコンテナに入れる方法がある）

> この記事は 2026 年 12 月時点の公式ドキュメントに基づきます。構成は説明用に一般化した例です。上限値や対応リージョンは変わることがあるため、導入前に最新のドキュメントを確認してください。

## 登場するプロダクトと用語

### プロダクト

| 名前 | この構成での役割 |
|---|---|
| Amazon Bedrock AgentCore Runtime | エージェントのコンテナを動かす実行環境。この構成の中心 |
| Amazon Bedrock | Claude などのモデルを呼び出し、返事を考える |
| Amazon Transcribe | 音声をリアルタイムでテキストにする |
| AgentCore Web Search | エージェントから Web を検索する |
| Amazon Polly | テキストを音声にする（音声合成をサービスに任せる場合） |
| Amazon Cognito | 利用者のログインを受け付け、JWT を発行する |
| Amazon CloudFront / S3 | 画面（HTML・JavaScript・画像）を保存し、配信する |
| Lambda@Edge | CloudFront で動く関数。ログインしていない人に画面を見せないために使う |
| Amazon ECR | コンテナイメージの置き場所 |
| Amazon CloudWatch | ログとメトリクスを集める |
| AWS CDK | 構成全体をコードで定義し、デプロイする |
| AgentCore Memory / Gateway | 会話の記憶を保存するサービスと、ツールを MCP でまとめて公開するサービス。どちらも任意 |

### 用語

| 用語 | 意味 |
|---|---|
| WebSocket | 1 本の接続を張ったまま、両方向にデータを送り合える通信方式 |
| JWT | ログイン済みであることを示す署名付きのトークン。受け取った側は署名を検証して本人を確かめる |
| microVM | 軽量な仮想マシン。コンテナだけの場合より強く隔離できる |
| セッション | 1 人の利用者との 1 つの会話。Runtime はセッション ID で見分ける |
| 実行ロール | コンテナが AWS のサービスを呼ぶときに使う IAM ロール |
| MCP | エージェントにツールをつなぐための共通規格（Model Context Protocol） |
| SSE | サーバーからブラウザーへ、少しずつデータを送る方式。WebSocket と違い一方向 |
| 推論プロファイル | Bedrock のモデルを呼ぶときに指定する ID。どのリージョンで処理するかが決まる |
| プラットフォームバージョン | Runtime の実行基盤の世代。V1 と V2 があり、新しく作る Runtime の既定は V2 |

## 音声エージェントの全体像

![AgentCore Runtime を中心にした音声エージェントの構成図。ブラウザーは、CloudFront と S3 から画面を受け取り、Cognito でログインして JWT を取得し、その JWT を添えて AgentCore Runtime に WebSocket で直接つなぐ。Runtime の中ではセッション専用の microVM で自作のコンテナが動き、WebSocket の出入口、エージェント本体、ツール、音声合成を受け持つ。コンテナは実行ロールで Transcribe、Bedrock、Web Search を呼び出し、ログは CloudWatch に送る。CDK と ECR はデプロイ時だけ使う](/blogs/images/agentcore-runtime-voice-agent-architecture.png)

図は、音声合成のエンジンをコンテナに入れた場合の例です。部品は多く見えますが、ブラウザーから見ると経路は 3 本だけです。

| 経路 | つなぐ先 | 流れるもの |
|---|---|---|
| ① 画面を開く | CloudFront → S3 | HTML や JavaScript などの静的なファイル |
| ② ログインする | Cognito | ID・パスワードなどと、引き換えに受け取る JWT |
| ③ 会話する | AgentCore Runtime | 音声・テキスト・画面の更新内容 |

①と②は、一般的な Web アプリと同じです。AgentCore ならではの部分は③なので、ここから詳しく見ていきます。

## AgentCore Runtime は何をしてくれるのか

### セッションごとに専用の microVM を用意する

普通の Web サーバーでは、1 つのプロセスが多くの利用者のリクエストをさばきます。一方、AgentCore Runtime は**セッションごとに専用の microVM を割り当てます**。CPU もメモリもファイルシステムも、ほかのセッションとは分かれています。

エージェントにはこの作りが合っています。モデルの判断で動くエージェントは、どのツールをどう使うかを事前に決めきれません。隔離してあれば、あるセッションの会話やファイルが別のセッションに混ざる事故を、実行環境のレベルで防げます。

会話の途中経過をメモリに置いておけるのも利点です。同じセッション ID でつなげば同じ microVM に届くので、直前までの会話をそのまま使えます。

ただし、microVM は使い捨てです。既定では次の条件で終了し、メモリの内容は消えます。

- 15 分間使われなかったとき（`idleRuntimeSessionTimeout`）
- 起動から 8 時間たったとき（`maxLifetime`。microVM ではこれが上限）

終了後に同じセッション ID でつなぐと、新しい microVM が用意されます。残したい会話の履歴は、AgentCore Memory やデータベースなど、外に保存しておきます。

### Lambda や ECS との違い

同じことを Lambda や ECS でも作れますが、自分で用意する範囲が変わります。

| 観点 | AgentCore Runtime | Lambda | ECS Fargate |
|---|---|---|---|
| 隔離の単位 | セッション | 実行環境（続けて別の利用者の処理に使われることがある） | タスク |
| 会話の状態 | セッションの間、メモリに置ける | 外部に保存するのが基本 | 同じタスクに届ける工夫をすれば置ける |
| WebSocket の受け口 | 組み込み | API Gateway などを組み合わせる | ALB などを組み合わせる |
| 利用者の認証 | JWT の検証が組み込み | API Gateway などで行う | ALB やアプリで行う |

### コンテナに求められる約束は少ない

Runtime に載せるコンテナは、決められたポートとパスで待ち受ければ、フレームワークは問いません。HTTP プロトコルの場合の約束は次のとおりです。

| 項目 | 内容 |
|---|---|
| 待ち受け | `0.0.0.0` の 8080 番ポート（既定） |
| `POST /invocations` | 通常のリクエスト。JSON か SSE で返す |
| `/ws` | WebSocket の接続口（任意） |
| `GET /ping` | ヘルスチェック |
| CPU | 既定は ARM64。プラットフォームバージョン V2 なら x86_64 も選べる |

Python なら、AWS の SDK を使うと `/ws` の処理は次のように書けます。受け取ったものを確かめて返すだけの骨組みです。

```python
from bedrock_agentcore.runtime import BedrockAgentCoreApp

app = BedrockAgentCoreApp()


@app.websocket
async def talk(websocket, context):
    await websocket.accept()
    while True:
        message = await websocket.receive()
        if message["type"] == "websocket.disconnect":
            break
        if message.get("bytes") is not None:
            # マイクの音声（バイナリ）。実際はここで音声認識に渡す
            await websocket.send_json({"type": "audio", "size": len(message["bytes"])})
        elif message.get("text") is not None:
            # 操作の指示など（テキスト）
            await websocket.send_json({"type": "text", "text": message["text"]})


if __name__ == "__main__":
    app.run()
```

開発者が書くのはコンテナの中身だけです。接続の受け付け、JWT の検証、microVM の起動と終了、スケールは Runtime が受け持ちます。

### 長い処理はどこで動くのか

調査や集計のように時間のかかる処理を頼まれても、Runtime が別の microVM を自動で起動することはありません。標準的なやり方は、**コンテナに入れた自分のコードが、同じ microVM の中でバックグラウンド処理を始める**ことです。非同期になるのは microVM の起動ではなく、コンテナの中の処理です。

1. 自分のコードがバックグラウンド処理を始め、利用者にはすぐ「始めました」と返す
2. 処理の間、コンテナが `/ping` で `HealthyBusy`（作業中）を返す。Runtime はこれを見て、無操作による終了を見送る
3. 終わったら、自分のコードが結果を保存し、WebSocket で送る。コンテナは `/ping` を `Healthy` に戻す

`asyncio.create_task` で処理を始めるだけでは足りません。Runtime からはコンテナの中のタスクが見えず、結果を代わりに返してくれることもないからです。次の 2 つは自分のコードで行います。

| 自分のコードで行うこと | しないとどうなるか |
|---|---|
| 作業中であることを Runtime に伝える | やり取りのない時間が続くと（既定は 15 分）、処理の途中でも microVM が終了することがある |
| 結果を WebSocket で送る | 処理が終わっても、画面には何も届かない |

Python の SDK では、開始と完了を伝えれば `/ping` の状態を切り替えてくれます。

```python
import asyncio

background_tasks = set()  # 実行中のタスクが途中で破棄されないように参照を持つ


def start_report(app, build_report, save_result, send):
    task_id = app.add_async_task("report")  # ここから HealthyBusy になる

    async def work():
        try:
            result = await asyncio.to_thread(build_report)  # 時間のかかる処理
            await asyncio.to_thread(save_result, result)  # 先に S3 などへ保存する
            await send(result)  # 結果は自分で送る
        finally:
            app.complete_async_task(task_id)

    task = asyncio.create_task(work())
    background_tasks.add(task)
    task.add_done_callback(background_tasks.discard)
```

`build_report` と `save_result` は通常の（`async` でない）関数、`send` は `websocket.send_json` のような非同期の関数です。WebSocket のハンドラーから呼び出します。重い処理で `/ping` の応答をふさぐと、作業中でも終了させられることがあります。`asyncio.to_thread` で別スレッドに分けるのはそのためです。

microVM での時間の上限は、処理の形によって違います。

| 処理の形 | 上限 |
|---|---|
| 同期リクエスト（`/invocations`） | 15 分 |
| WebSocket の接続 | 60 分 |
| 非同期のバックグラウンド処理 | 8 時間 |

8 時間は、処理を始めた時点ではなく **microVM が起動した時点**から数えます。起動から 2 時間後に始めた処理に残っているのは、最長でも 6 時間です。`HealthyBusy` を返していても、この上限は延びません。

処理より先に WebSocket が切れることもあります。切れた接続に送ろうとすると例外になるので、上の例では送る前に保存しています（実際のコードでは、この例外も処理します）。同じセッション ID でつなぎ直してきたら、保存しておいた結果を自分のコードから渡します。

処理が長いと、その間ブラウザーには何も届きません。Runtime も SDK の `add_async_task` も、進捗を代わりに送ってはくれないので、これも自分のコードで送ります。次の関数は、処理の終わりを待ちながら 30 秒ごとに進捗を送ります。

```python
async def run_with_progress(build_report, send, interval=30):
    job = asyncio.create_task(asyncio.to_thread(build_report))
    while True:
        done, _ = await asyncio.wait({job}, timeout=interval)
        if done:
            return job.result()  # 処理が失敗していれば、ここで例外になる
        try:
            await send({"type": "progress", "message": "処理中です"})
        except Exception:
            pass  # 接続が切れていても、処理は続ける
```

`start_report` の `await asyncio.to_thread(build_report)` を `await run_with_progress(build_report, send)` に置き換えて使います。ブラウザー側では、`type` が `progress` のメッセージを受け取ったら「処理中」と表示します。前段に CloudFront や ALB を置く場合は、この送信が無通信による切断の予防にもなります。

会話用の microVM とは分けたほうがよい場合もあります。

| 状況 | 向いている方法 |
|---|---|
| 会話の文脈を使う、数分程度の処理 | 同じ microVM のバックグラウンド処理 |
| CPU やメモリを多く使い、会話の応答が遅れそう | 処理専用の Runtime を別に作り、そちらを呼ぶ |
| 会話が終わっても確実に完了させたい、失敗したら再実行したい | SQS や Step Functions を挟み、処理専用の Runtime や ECS で動かす |
| 8 時間を超える | ECS や AWS Batch。Runtime の Instances（microVM ではなくインスタンスで動かす方式）なら最長 14 日 |

処理専用の Runtime を分けるのは、認証のためでもあります。1 つの Runtime で使える認証は JWT か IAM のどちらかなので、利用者向けに JWT を設定した Runtime は、コンテナの実行ロール（IAM）では呼べません。処理専用の Runtime を IAM 認証で作り、処理ごとに別のセッション ID で呼べば、処理ごとに専用の microVM が割り当てられます。メモリは共有されないので、結果は S3 やデータベースを経由して受け渡します。

どの方法でも、途中経過は外に保存しておきます。microVM が止まると、メモリにあった途中経過は消えるからです。

## なぜ WebSocket で直接つなぐのか

テキストのチャットなら、質問を 1 回送り、返事を SSE で少しずつ受け取れば足ります。音声の会話では、そうはいきません。

- 利用者が**話している最中も**、音声を送り続ける
- その間に、認識の途中結果を字幕として返したい
- 返事の再生中に利用者が話し始めたら、再生を止めたい

送信と受信が同時に起きるので、1 本の接続で双方向に流せる WebSocket が向いています。AWS のドキュメントも、WebSocket の用途としてリアルタイムの音声エージェントを挙げています。

Runtime は WebSocket の受け口と認証を自分で持っています。そのため、間に中継用のサーバーを置く必要がありません。部品が減り、自前の中継サーバーを経由するぶんの遅延も避けられます。

### ブラウザーから JWT で認証する

Runtime の入口の認証は、IAM の署名（SigV4）か JWT のどちらかを選びます。1 つの Runtime で両方を同時には使えません。Cognito でログインした利用者がブラウザーからつなぐなら、JWT を選びます。

ここで 1 つ、つまずきやすい点があります。**ブラウザーの WebSocket API では、`Authorization` ヘッダーを付けられません**。そこで Runtime は、`Sec-WebSocket-Protocol` ヘッダーに入れたトークンを受け付けます。JavaScript では、`WebSocket` の第 2 引数がこのヘッダーになります。次のコードは抜粋で、`region`・`runtimeArn`・`sessionId` は別に用意してあるものとします。

```javascript
// accessToken: Cognito から受け取ったアクセストークン
const encoded = btoa(accessToken)
  .replace(/\+/g, "-")
  .replace(/\//g, "_")
  .replace(/=/g, "");

const url = new URL(
  `wss://bedrock-agentcore.${region}.amazonaws.com/runtimes/${encodeURIComponent(runtimeArn)}/ws`
);
// 会話ごとに 1 つ作り、つなぎ直すときも同じ値を使う（33 文字以上。UUID は 36 文字）
url.searchParams.set("X-Amzn-Bedrock-AgentCore-Runtime-Session-Id", sessionId);

const ws = new WebSocket(url, [
  `base64UrlBearerAuthorization.${encoded}`,
  "base64UrlBearerAuthorization",
]);
```

Runtime には、Cognito のディスカバリー URL と、許可するアプリクライアントの ID を設定しておきます。Runtime はこれをもとに、トークンの発行元・署名・有効期限・クライアント ID を確かめます。

### 画面の保護と Runtime の保護は別もの

構成図には、ログインを確かめる場所が 2 か所あります。守っているものが違います。

| 場所 | 守るもの |
|---|---|
| CloudFront + Lambda@Edge | 画面のファイル。ログインしていない人に HTML や画像を見せない |
| AgentCore Runtime の JWT 認証 | エージェント本体。トークンのない接続を受け付けない |

Runtime の URL には、CloudFront を通らずに直接アクセスできます。**画面をログイン必須にしても、エージェントを守ったことにはなりません**。必ず Runtime 側の認証を設定します。逆に、画面のファイルに見られて困る情報がないなら、Lambda@Edge は省けます。

### CloudFront や WAF を Runtime の前に置けるか

この記事の構成では、ブラウザーが Runtime に直接つなぎます。独自ドメインを使いたい場合や、IP アドレスごとの回数制限をかけたい場合は、前段に CloudFront や ALB を置けます。AWS WAF は Runtime には直接付けられないので、その CloudFront か ALB に付けます（WAF を直接付けられるのは、別の機能の AgentCore Gateway です）。

| 経路 | できること | 注意点 |
|---|---|---|
| ブラウザー → CloudFront + WAF → Runtime | 独自ドメイン、画面とのドメインの統一、WAF の検査 | Runtime の URL を直接呼べば、CloudFront と WAF を迂回できる |
| ブラウザー → ALB + WAF → VPC エンドポイント → Runtime | WAF の検査、直接アクセスの遮断 | ALB や VPC エンドポイントの費用と運用が増える |

どちらの経路でも、Runtime の JWT 認証は外しません。設定では次の点に気をつけます。

- **迂回を防ぐ**：Runtime のリソースポリシーで、指定した VPC エンドポイント以外からの呼び出しを拒否する。AWS のブログの例は `InvokeAgentRuntime` だけを対象にしているので、WebSocket 用の `InvokeAgentRuntimeWithWebSocketStream` も加える
- **CloudFront から必要な情報を渡す**：キャッシュを無効にし、`Sec-WebSocket-Protocol` などの `Sec-WebSocket-*` ヘッダーと、セッション ID を入れたクエリ文字列を Runtime に転送する
- **WAF に頼りすぎない**：WebSocket でつないだ後のメッセージまで WAF が検査するという記述は、AWS のドキュメントでは確認できなかった。受け取ったメッセージの形式や大きさは、コンテナの側でも確かめる

AWS のブログの手順は、通常の HTTPS での呼び出しを中心に説明しています。`/ws` をこれらの経路に通す構成は、この記事では動作を確認していません。採用する前に検証してください。

#### 前段に置くとタイムアウトが増える

CloudFront を挟むと、Runtime の上限とは別に、CloudFront のタイムアウトもかかります。

| 方式 | CloudFront の制限 | Runtime の上限 |
|---|---|---|
| HTTP で、結果をまとめて返す | 応答が始まるまで既定 30 秒（最大 120 秒） | 15 分 |
| HTTP で、SSE で少しずつ返す | データの間隔が既定 30 秒（最大 120 秒） | 60 分 |
| WebSocket | Runtime 側からのデータが 10 分間ないと切断 | 60 分 |

最大 120 秒の上限は、AWS に引き上げを申請できます。どれも処理全体の長さではなく、**次のデータが届くまでの待ち時間**です。長く黙る処理では、途中経過などの短いメッセージをコンテナから定期的に送れば、CloudFront に切断されるのを防げます。ただし、定期的に送っても、WebSocket の接続時間の上限（60 分）は延びません。それより長い処理では、つなぎ直した後に結果を渡します。

ALB を挟む場合は、通信のない状態が既定で 60 秒続くと切断されます。会話の間が空く用途では、この値（最大 4,000 秒）も延ばしておきます。

## 1 回の会話で起きること

利用者が話しかけてから返事が聞こえるまでの流れを、順に追います。

![1 回の会話の流れを示すシーケンス図。ブラウザーが JWT とセッション ID を添えて WebSocket でつなぐと、Runtime が JWT を検証して microVM を割り当てる。ブラウザーが送り続ける音声を、コンテナが Transcribe に中継してテキストにし、字幕を返す。確定した発話を Bedrock に渡し、必要ならツールを実行して結果を戻す。Bedrock の返事は 1 文ごとに音声合成へ渡し、文字・音声・画面の更新をブラウザーに順に返す](/blogs/images/agentcore-runtime-voice-agent-sequence.png)

### 1. 聞く：Transcribe のストリーミング

ブラウザーはマイクの音声を短く区切って送り、コンテナはそれを Transcribe に中継します。Transcribe のドキュメントは、次の形を勧めています。

- 形式は PCM（16 ビット、リトルエンディアン）などのロスレス
- サンプリングレートは、できれば 16,000 Hz
- 1 回に送る長さは 50〜200 ミリ秒で、そろえる

16,000 Hz・モノラルで 100 ミリ秒なら、1 回あたり 3,200 バイトです。Transcribe は話している途中から認識結果を返すので、字幕にはすぐ表示し、確定したテキストをモデルに渡します。

### 2. 考える：Bedrock

確定した発話と会話の履歴を、Bedrock のモデルに渡します。音声の会話では沈黙が長いと不自然に感じられるため、賢さだけでなく**最初の 1 文が返るまでの速さ**も重視して選びます。Claude なら、軽量な Haiku が候補になります。

東京リージョンから使うときは、モデル ID に注意が必要です。たとえば Claude Haiku 5.5 は、東京リージョンでは素のモデル ID（`anthropic.claude-haiku-5-5`）で呼び出せません。次の推論プロファイルを指定します。

| 推論プロファイル | 処理される場所 |
|---|---|
| `jp.anthropic.claude-haiku-5-5` | 東京か大阪 |
| `global.anthropic.claude-haiku-5-5` | 世界の対応リージョンのどこか |

データを国内で処理したいなら `jp.` を選びます。

### 3. 動く：ツール

モデルが「調べる必要がある」と判断したら、コンテナがツールを実行し、結果をモデルに戻します。ツールは大きく 3 種類に分けて考えると整理しやすくなります。

| 種類 | 例 | つなぎ方 |
|---|---|---|
| 社内のデータ | 予定、在庫、FAQ | MCP サーバーや社内 API |
| Web の情報 | ニュース、製品の最新情報 | AgentCore Web Search |
| 画面の操作 | 表や資料を見せる | コンテナから WebSocket で指示を送り、ブラウザーが描画する |

AgentCore Web Search には、コードから API（`InvokeWebSearch`）を直接呼ぶ方法と、AgentCore Gateway 経由で MCP のツールとして使う方法があります。どちらも東京リージョンで使えます。検索結果を使った返事を利用者に見せるときは、**出典とリンクの表示が利用条件**になっています。声だけで答えると出典が伝わらないので、画面にリンクを出します。

社内のデータが VPC の中にあるなら、Runtime を VPC に接続します。そのサブネットからインターネットにも出たい場合は、プライベートサブネットに置いて NAT Gateway を通します。パブリックサブネットに置くだけでは、インターネットに出られません。

### 4. 話す：音声合成

返事のテキストを音声にします。選択肢は 2 つです。

| 方法 | 利点 | 注意点 |
|---|---|---|
| Amazon Polly などのサービスを呼ぶ | 運用の手間がない。コンテナが小さく済む | 声は用意されたものから選ぶ |
| 音声合成エンジンをコンテナに入れる | 声を自由に選べる。外部への通信がない | イメージとメモリが大きくなる。CPU で間に合うかの確認と、ライセンスの確認が必要 |

どちらの場合も、返事が全部そろうのを待たず、**1 文できるごとに音声にして送る**と、話し始めが早くなります。

返事の途中で利用者が話し始めたときの扱いも決めておきます。よくある作りは、発話を検知したらブラウザーが再生をすぐ止め、コンテナに中断を伝え、コンテナが残りの生成と送信を打ち切るというものです。WebSocket なら、返事を受け取っている最中でも同じ接続で中断を伝えられます。

コンテナにエンジンを入れるなら、プラットフォームバージョン V2（新しく作る Runtime の既定）が向いています。V2 は起動済みのコンテナのスナップショットから各セッションを始めるため、イメージが大きくても起動時間が安定します。イメージの上限も、V1 の 2 GB に対して V2 は 10 GB（いずれも圧縮後）です。

## CDK でのデプロイの流れ

構成図の破線は、デプロイのときだけ使う経路です。CDK を使うと、次の 3 つをまとめて実行できます。

1. コンテナイメージをビルドし、ECR に登録する
2. Runtime・Cognito・CloudFront・S3 などを作る
3. Runtime が ECR からイメージを取得し、起動の準備をする

Runtime の部分を CDK（TypeScript）の L1 コンストラクトで書くと、次のようになります。これも抜粋で、実行ロール・イメージ・Cognito の定義は省いています。CPU の既定は ARM64 なので、イメージも ARM64 向けにビルドします。

```typescript
import * as agentcore from "aws-cdk-lib/aws-bedrockagentcore";

new agentcore.CfnRuntime(this, "VoiceAgent", {
  agentRuntimeName: "voice_agent", // 使えるのは英数字とアンダースコア
  roleArn: executionRole.roleArn,
  agentRuntimeArtifact: {
    containerConfiguration: { containerUri: image.imageUri },
  },
  networkConfiguration: { networkMode: "PUBLIC" },
  protocolConfiguration: "HTTP", // /ws も HTTP プロトコルに含まれる
  authorizerConfiguration: {
    customJwtAuthorizer: {
      discoveryUrl: `https://cognito-idp.${this.region}.amazonaws.com/${userPool.userPoolId}/.well-known/openid-configuration`,
      allowedClients: [client.userPoolClientId],
    },
  },
});
```

`networkMode: "PUBLIC"` は、認証なしで公開するという意味ではありません。VPC につながない設定のことで、この設定なら、接続には JWT が必要です。

デプロイ後に `This runtime is not MMDSv2-enabled` というエラーで呼び出せないときは、`UpdateAgentRuntime` の `metadataConfiguration` で `requireMMDSV2` を `true` にします。このとき、コンテナの指定（`agentRuntimeArtifact`）と実行ロール（`roleArn`）も必須です。**省略した設定は引き継がれないことがある**ので、`GetAgentRuntime` で今の設定を読み出し、認証（`authorizerConfiguration`）・ネットワーク・環境変数も含めて指定し直します。2026 年 6 月 30 日以降、MMDSv2（microVM のメタデータサービスの新しい版）が有効でない Runtime は呼び出せません。執筆時点の CloudFormation のリファレンスにはこの設定項目が見当たらず、CDK だけで有効になるかは確認できていません。

Runtime を更新するたびに、変更できない「バージョン」が作られます。こちらは設定の履歴のことで、V1・V2 のプラットフォームバージョンとは別のものです。`DEFAULT` エンドポイントは自動で最新版に切り替わります。本番用に別のエンドポイントを作ってバージョンを固定しておけば、確認してから切り替えられ、問題があれば戻せます。

なお、**Lambda@Edge の関数は us-east-1（バージニア北部）に作る決まり**です。ほかを東京に置く場合は、CDK のスタックを分けるなど、リージョンをまたぐ構成になります。

## 設計で押さえておきたいこと

### WebSocket とセッションの上限値

音声の会話で効いてくる上限は次のとおりです。

| 項目 | 値 | 設計への影響 |
|---|---|---|
| WebSocket の接続時間 | 最長 60 分 | 切れる前提で、つなぎ直す処理を入れる |
| WebSocket のフレーム | 最大 64 KB（32 KB 以下を推奨。後述） | 合成した音声は分割して送る |
| フレームの頻度 | 1 接続あたり毎秒 250 フレーム | 100 ミリ秒ごとの送信なら毎秒 10 フレームなので余裕がある |
| 無操作での終了 | 既定 15 分 | 会話の間が空く用途では延ばす |
| microVM の寿命 | 最長 8 時間 | 残したい履歴は外に保存する |

接続の終了とセッションの終了は別です。**接続が切れても microVM は残り、microVM が終了するとメモリの内容が消えます**。60 分で接続が切れても、同じセッション ID でつなぎ直せば、microVM が残っている限り会話を続けられます。そのために、会話の状態は接続ごとの変数ではなく、接続の外に持たせておきます。JWT の期限が切れていれば、更新してからつなぎ直します。

フレームの上限は、マイクの音声では問題になりませんが、返す音声では簡単に届きます。24,000 Hz・16 ビット・モノラルの PCM なら、64 KB は 1.4 秒弱です。また、公式ドキュメントの上限値の一覧では 64 KB ですが、WebSocket の入門ガイドには 32 KB 未満に抑えるという記述もあります。**32 KB より小さく分割しておくのが安全**です。

### セキュリティ

- **実行ロールは必要最小限にする**：microVM の中で動くコードは、実行ロールの認証情報を取得できる。モデルがツールを誤って使った場合に備え、呼べるモデルやサービスを絞る
- **権限の判断をモデルに任せない**：誰がどのデータを見てよいかは、ツール側のコードで確かめる
- **セッション ID を推測されにくくする**：UUID などを使う。V2 では、JWT でつないだセッションは作った利用者にひも付き、別の利用者からの接続は拒否される。V1 にはこの仕組みがない
- **Web の検索結果を信用しすぎない**：検索結果に、モデルへの指示を装った文章が混ざることがある（[プロンプトインジェクション](/blogs/wiki/concepts/prompt-injection/)）。検索結果を読んだあとに、確認なしで重要な操作をさせない

### ログ

コンテナの標準出力とエラーは CloudWatch Logs に残ります。音声の会話では、返事の遅れがそのまま使いにくさになります。次の 3 つの時刻を記録しておくと、どこで時間がかかったかを切り分けられます。

- 発話の認識が確定した時刻
- モデルの最初の応答が届いた時刻
- 最初の音声を送った時刻

会話の内容には個人情報が含まれることがあります。何を記録し、何日残すかは先に決めておきます。

## AgentCore Runtime が向く場面・向かない場面

| 場面 | 向き・不向き |
|---|---|
| 音声や画面を使った対話で、会話の状態を持ち続けたい | 向く。WebSocket とセッションごとの microVM が活きる |
| 利用者ごとに環境を隔離したい | 向く |
| 質問に 1 回答えるだけのチャット | Runtime は使えるが、WebSocket は不要。`/invocations` と SSE で足りる |
| 決まった処理を順に実行するだけ | Lambda や Step Functions のほうが単純 |

AgentCore Runtime をほかの実行環境と比べたい場合は、「[Claude Code をヘッドレスで動かす 3 つの置き場所](/blogs/posts/2026/12/claude-code-headless-cloud-vs-aws/)」で ECS Fargate や Lambda との違いを紹介しています。

### LLM を使わないアプリを載せる利点はあるか

LLM を使わないコンテナも、Runtime で動かせます。ただし、**通常の Web アプリや API なら ECS か Lambda のほうが向いています**。選ぶ基準は LLM を使うかどうかではなく、**セッションごとに状態と隔離が必要か、利用が散発的か**です。

| Runtime の特徴 | LLM なしで活きる例 |
|---|---|
| セッションごとに専用の microVM が割り当てられる | 利用者が書いたコードを動かすサンドボックス、オンライン学習の演習環境 |
| セッションの間、状態をメモリに保てる | 1 人ずつ独立して使う対話型のツール |
| 使った CPU とメモリの分だけ課金され、I/O 待ちの間は CPU の課金がほぼない | 利用が散発的で、待ち時間の長い処理 |
| 認証と WebSocket の受け口が付いている | ロードバランサーなどを用意せずに始めたい小規模なツール |

一方、通常のアプリでは次の点が制約になります。

- **受け口が限られる**：HTTP プロトコルの Runtime が受けるのは、`/invocations` への POST と `/ws` が基本。`/users/123` のような URL の振り分けや画面の配信には、そのままでは使えない
- **認証が必須**：誰でも見られる公開サイトには向かない
- **利用者の間でメモリを共有できない**：キャッシュや DB の接続プールがセッションごとに分かれるので、利用者が増えると DB の接続数も増える
- **常駐できない**：microVM は最長 8 時間で終わるので、キューを監視し続けるワーカーには向かない

料金の考え方も違います。次は、東京リージョンの ARM での単価です（2026 年 12 月時点。Runtime は microVM の V2・従量課金）。

| | AgentCore Runtime | ECS Fargate | Lambda |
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
| Lambda | 1 セッションは 0.2 秒の処理が 20 回。メモリは 0.5 GB | 約 0.03 ドル |

実行環境だけの金額で、API Gateway、ログ、通信などの費用と無料枠は含めていません。前提が変われば金額も大きく変わります。Runtime は操作の合間もメモリが課金対象になるので、リクエストごとに処理が終わるアプリでは Lambda のほうが安くなります。

| アプリの性質 | 第一候補 |
|---|---|
| リクエストごとに処理が終わり、利用が少ない | Lambda |
| リクエストごとに処理が終わり、利用が多い | ECS |
| セッションごとの状態と隔離が必要で、利用が散発的 | AgentCore Runtime |
| セッションの状態が必要で、常に利用が多い | ECS（状態は Redis などに置く） |

Lambda の 1 回の実行は、標準では最長 30 分です。それを超える処理を、状態を持ったまま続けたい場合も Runtime の候補になります。LLM のエージェントは、状態を持ち、待ち時間が長く、利用も散発的になりやすいので、Runtime と相性がよいのです。

すでに ECS で問題なく動いているアプリを移す理由は、ほとんどありません。アプリは ECS に残し、エージェントの部分だけを Runtime に置いて、アプリの API をツールとして呼ぶ構成が現実的です。

#### HTTP サーバーを入れなくて済むわけではない

Runtime は受け取ったリクエストを、コンテナの `/invocations`・`/ws`・`/ping` に渡します。そのため、**コンテナの中に HTTP サーバーが必要なのは ECS と同じ**です。自分で書かずに済むのは、Python の SDK が HTTP サーバー（uvicorn）を内蔵しているからです。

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

#### 入口の手間を省くためだけに選ぶなら

ロードバランサーも証明書も用意せずに、認証付きのバックエンドを公開できるのは、通常のアプリでも利点になります。ログインが前提の社内ツールで、バックエンドの操作が少なく、ECS や ALB の環境がまだない場合などです。

ただし、同じ手間は API Gateway（HTTP API）と Lambda の組み合わせでも省けます。

| 比べる点 | AgentCore Runtime | API Gateway + Lambda |
|---|---|---|
| ロードバランサーと証明書 | 不要 | 不要 |
| JWT の検証 | 設定で行える | 設定で行える |
| HTTP サーバー | 必要（Python の SDK に内蔵） | 不要 |
| `/users/123` のような URL の振り分け | できない | できる |
| 1 回の同期リクエスト | 最長 15 分 | 最長 30 秒（API Gateway の上限） |
| セッションごとの状態と隔離 | できる | 状態は DynamoDB などに置く |

省ける手間は主に最初の構築のときだけですが、URL を振り分けられない、DB の接続数が増えやすい、といった制約は開発の間ずっと続きます。選び方の目安は次のとおりです。

| 状況 | 向いている方法 |
|---|---|
| 入口の手間を省きたいだけ | API Gateway + Lambda |
| セッションごとの状態や隔離、長い処理も必要 | AgentCore Runtime |
| ECS と ALB の環境がすでにある | そこに追加する |

入口の手間が省けることは、Runtime を選ぶ決め手というより、状態や隔離が必要で選んだときに付いてくる利点と考えるとよいでしょう。

#### 大きなデータベースを使うなら、試算の構成では足りないことがある

試算の 0.25 vCPU・0.5 GB は、Fargate で選べる最小の構成です。推奨値ではありません。足りるかどうかは、データベースの大きさよりも、**データをどこで処理するか**で決まります。SQL の実行はデータベースサーバーの仕事で、結果を待つ間、アプリは CPU をほとんど使わないからです。

| 処理の内容 | 0.25 vCPU・0.5 GB で足りるか |
|---|---|
| データベース側で絞り込みと集計を済ませ、数百行までを受け取る | 足りることが多い |
| 数万行以上を受け取り、変換や加工をする | 遅くなりやすい |
| 複数のデータベースから取り出し、アプリ側で結合や集計をする | 不足しやすい。CPU より先にメモリが足りなくなることも多い |
| Excel や PDF などの帳票を作る | 不足しやすい |

タスクを大きくする前に、次の順で見直します。

1. データベース側で絞り込みと集計を済ませてから受け取る
2. 大量の行は、一度にメモリに載せず、少しずつ読みながら処理する
3. データベースをまたぐ集計が多いなら、Redshift や Athena などの分析用の環境を使う
4. 重い処理は SQS などを挟んで別のワーカーに分ける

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

- ブラウザーから見た経路は「画面を開く」「ログインする」「会話する」の 3 本。会話だけが AgentCore Runtime に直接つながる
- Runtime は、WebSocket の受け口、JWT の検証、セッションごとの microVM を受け持つ。開発者はコンテナの中身に集中できる
- 長い処理は、同じ microVM のバックグラウンド処理が基本。作業中の通知と結果の送信は自分のコードで行う。重い処理や確実に終えたい処理は、専用の Runtime などに分ける
- コンテナは進行役。聞くのは Transcribe、考えるのは Bedrock、調べるのは Web Search に任せる。話す部分は、サービスとコンテナ内のエンジンから選ぶ
- ブラウザーからは `Sec-WebSocket-Protocol` でトークンを渡す。画面の保護とは別に、Runtime 側の認証が必要
- CloudFront や ALB を前段に置けば WAF を使える。直接アクセスによる迂回と、増えるタイムアウトに気をつける
- LLM を使わない通常の Web アプリは、ECS か Lambda のほうが向いている。Runtime が活きるのは、セッションごとの状態と隔離が必要で、利用が散発的なとき
- 接続は最長 60 分で、フレームの大きさにも上限がある。つなぎ直しと音声の分割を最初から組み込んでおく

## 参考

- [Host agent or tools with Amazon Bedrock AgentCore Runtime](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/agents-tools-runtime.html)
- [AgentCore Runtime の仕組み（microVMs）](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-how-it-works.html)
- [Get started with bidirectional streaming using WebSocket](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-get-started-websocket.html)
- [HTTP protocol contract](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-http-protocol-contract.html)
- [Use isolated sessions for agents](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-sessions.html)
- [Authenticate and authorize with Inbound Auth and Outbound Auth](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-oauth.html)
- [Handle asynchronous and long running agents](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-long-run.html)
- [Quotas for Amazon Bedrock AgentCore](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/bedrock-agentcore-limits.html)
- [Security best practices for AgentCore Runtime](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-security-best-practices.html)
- [Search the web using Amazon Bedrock AgentCore Web Search](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/web-search-api.html)
- [AgentCore を VPC に接続する](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/agentcore-vpc.html)
- [Amazon Transcribe のストリーミング](https://docs.aws.amazon.com/transcribe/latest/dg/streaming.html)
- [Claude Haiku 5.5（Amazon Bedrock のモデルカード）](https://docs.aws.amazon.com/bedrock/latest/userguide/model-card-anthropic-claude-haiku-5-5.html)
- [Troubleshoot AgentCore Runtime](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-troubleshooting.html)
- [Lambda@Edge の制限](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/lambda-at-edge-function-restrictions.html)
- [Securing Amazon Bedrock AgentCore Runtime with AWS WAF](https://aws.amazon.com/blogs/machine-learning/securing-amazon-bedrock-agentcore-runtime-with-aws-waf/)
- [Set up custom domain names for Amazon Bedrock AgentCore Runtime agents](https://aws.amazon.com/blogs/machine-learning/set-up-custom-domain-names-for-amazon-bedrock-agentcore-runtime-agents/)
- [Resource-based policies for Amazon Bedrock AgentCore](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/resource-based-policies.html)
- [AWS WAF で保護できるリソース](https://docs.aws.amazon.com/waf/latest/developerguide/how-aws-waf-works-resources.html)
- [CloudFront で WebSocket を使う](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/distribution-working-with.websockets.html)
- [CloudFront のクォータ](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/cloudfront-limits.html)
- [Application Load Balancer の属性](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/edit-load-balancer-attributes.html)
- [Amazon Bedrock AgentCore の料金](https://aws.amazon.com/bedrock/agentcore/pricing/)
- [AWS Fargate の料金](https://aws.amazon.com/fargate/pricing/)
- [AWS Lambda の料金](https://aws.amazon.com/lambda/pricing/)
- [Lambda のクォータ](https://docs.aws.amazon.com/lambda/latest/dg/gettingstarted-limits.html)
- [API Gateway の JWT オーソライザー（HTTP API）](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-jwt-authorizer.html)
- [API Gateway のクォータ（HTTP API）](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-quotas.html)
- [AWS::BedrockAgentCore::Runtime（CloudFormation）](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/aws-resource-bedrockagentcore-runtime.html)
