---
title: "Bolt for JavaScript 入門 — Socket Mode で始めて HTTP で本番運用する Slack アプリ開発"
date: 2026-12-08
lastmod: 2026-12-08
slug: "bolt-for-javascript-intro"
description: "Slack 公式フレームワーク Bolt for JavaScript（@slack/bolt）の入門。Socket Mode での開発開始、ack() の 3 秒ルール、スラッシュコマンドとモーダル、HTTP モードと AWS Lambda での本番運用までをコード付きで解説。"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7502045346"
categories: ["Web開発"]
tags: ["Slack", "Bolt", "javascript", "typescript", "Node.js"]
---

## はじめに

Slack に「ボタンを押すと承認される」「スラッシュコマンドでモーダルが開く」といった機能を足したいとします。こうした用途に、決まった URL へ POST するだけで投稿できる Incoming Webhook では力不足です。Webhook はあらかじめ決めたチャンネルに投稿できるだけで、スレッドへの返信も、ユーザーの操作を受け取ることもできません。

そこで使うのが、Slack 公式のアプリ開発フレームワーク **Bolt** です。この記事では JavaScript / TypeScript 版の **Bolt for JavaScript**（npm パッケージ名 `@slack/bolt`）について、国内の解説記事と公式ドキュメントで繰り返し出てくるポイントをまとめます。

- 開発は **Socket Mode** で始める（公開 URL も ngrok も要らない）
- リスナーは **最初に `ack()`** を呼ぶ（Slack は 3 秒以内の応答を待っている）
- 本番は **HTTP モード** に切り替える。サーバーレス（FaaS）では応答のタイミングに注意する

### 用語とプロダクト

| 名前 | 何か |
|---|---|
| Bolt for JavaScript | Slack 公式の Slack アプリ開発フレームワーク（Node.js 向け）。Python 版・Java 版もある |
| Slack CLI | Slack アプリの作成・実行・デプロイを行う公式コマンドラインツール |
| Bot Token（`xoxb-…`） | アプリがボットとして Web API を呼ぶためのトークン |
| Signing Secret | Slack から届いたリクエストが本物か検証するための秘密鍵 |
| App-Level Token（`xapp-…`） | Socket Mode の接続に使うトークン。スコープ `connections:write` が必要 |
| Socket Mode | アプリから Slack へ WebSocket を張ってイベントを受け取る方式 |
| Block Kit | メッセージやモーダルの UI を JSON で組み立てる仕組み |

## Bolt が肩代わりしてくれること

Slack アプリを素の HTTP サーバーで書くと、次のような作業を自分で実装することになります。

- Signing Secret によるリクエストの署名検証
- イベント・スラッシュコマンド・ボタン操作・モーダル送信といった種類ごとのルーティング
- 種類ごとに形の違うペイロードの扱い
- Web API クライアントの初期化とトークンの受け渡し
- 複数ワークスペースへ配布するときの OAuth フロー

Bolt はこれらを引き受けて、開発者には「このイベントが来たらこうする」というリスナーだけを書かせてくれます。TypeScript の型定義も同梱されているので、モーダル送信のペイロード（`ViewSubmitAction` など）も型付きで扱えます。[Sansan Builders Box の記事](https://buildersbox.corp-sansan.com/entry/2024/12/13/000000)は、テスト用のデータを JSON 文字列ではなく型付きのオブジェクトとして書ける点を利点に挙げています。

## 2 つの受信方式：Socket Mode と HTTP

Bolt アプリが Slack からイベントを受け取る方法は 2 つあります。

![Bolt for JavaScript の 2 つの受信方式を比べた図。上段の Socket Mode では、自分の PC 上の Bolt アプリが appToken を使って Slack へ WebSocket 接続を張るので、公開 URL も ngrok も要らない。下段の HTTP モードでは、Slack が Cloud Run や AWS Lambda 上の Bolt アプリの公開 URL（/slack/events）へ HTTPS で POST し、アプリは signingSecret で署名を検証して 3 秒以内に ack を返す。リスナーのコードは共通で、環境変数で socketMode を切り替えれば同じコードが両方で動く](/blogs/images/bolt-js-socket-mode-vs-http.png)

| | Socket Mode | HTTP モード |
|---|---|---|
| 通信の向き | アプリ → Slack（WebSocket） | Slack → アプリ（HTTPS POST） |
| 公開 URL | 不要 | 必要（Request URL を登録する） |
| 必要な認証情報 | Bot Token + App-Level Token | Bot Token + Signing Secret |
| 向いている場面 | ローカル開発、社内向けの常駐ボット | Cloud Run・AWS Lambda などへのデプロイ |

Request URL は、Slack がイベントを POST する先のアプリの URL です。2020 年の [ヘルプデスクアプリのチュートリアル（Qiita）](https://qiita.com/seratch/items/9b5666479ad9f602e5ee) では、アプリを `localhost:3000` で起動し、ngrok で公開した URL を Request URL に登録していました。今は Socket Mode を有効にするだけで、ローカルの PC からそのまま動かせます。[Sansan Builders Box の記事](https://buildersbox.corp-sansan.com/entry/2024/12/13/000000)では、Socket Mode を使えば Slack とつながる開発環境が 10 分ほどで作れると紹介されています。

## 最小構成のアプリを動かす

### いちばん早い方法：Slack CLI

現在の公式クイックスタートは Slack CLI を使います。macOS / Linux では次の手順です（Windows は公式ドキュメントの手順を参照してください）。

```bash
# Slack CLI をインストールしてログイン
curl -fsSL https://downloads.slack-edge.com/slack-cli/install.sh | bash
slack login

# テンプレートからプロジェクトを作る（Starter App → Bolt for JavaScript を選ぶ）
slack create first-slack-app
cd first-slack-app

# ローカルで起動（初回は「Create a new app」を選ぶ）
slack run
```

アプリの作成、スコープの設定、ワークスペースへのインストールまで CLI がまとめて行ってくれます。

### 手で組み立てる場合

仕組みを理解するには、一度手で組むのがおすすめです。

1. [api.slack.com/apps](https://api.slack.com/apps) でアプリを作る（マニフェストから作ると設定を再現しやすい）
2. **Socket Mode** を有効にし、スコープ `connections:write` 付きの App-Level Token（`xapp-…`）を発行する
3. **OAuth & Permissions** で Bot Token Scopes（`chat:write` など）を追加し、ワークスペースにインストールして Bot Token（`xoxb-…`）を控える
4. **Event Subscriptions** で受け取りたいイベント（`message.channels` など）を購読する

マニフェストで書くと次のようになります（抜粋）。

```yaml
display_information:
  name: first-bolt-app
features:
  bot_user:
    display_name: first-bolt-app
oauth_config:
  scopes:
    bot:
      - chat:write
      - channels:history
      - groups:history
      - im:history
settings:
  event_subscriptions:
    bot_events:
      - message.channels
      - message.groups
      - message.im
  interactivity:
    is_enabled: true
  socket_mode_enabled: true
```

パッケージを入れて環境変数を設定します。執筆時点（2026 年 12 月）の `@slack/bolt` の最新版は 5.2.0 で、Node.js 20 以上が必要です。

```bash
mkdir first-bolt-app
cd first-bolt-app
npm init -y
npm install @slack/bolt

export SLACK_BOT_TOKEN=xoxb-...
export SLACK_SIGNING_SECRET=...
export SLACK_APP_TOKEN=xapp-...
```

Socket Mode では Signing Secret を使いませんが、あとで HTTP モードに切り替えるときのために設定しておきます。

`app.js` はこれだけです。

```javascript
const { App } = require('@slack/bolt');

const app = new App({
  token: process.env.SLACK_BOT_TOKEN,
  signingSecret: process.env.SLACK_SIGNING_SECRET,
  socketMode: true,
  appToken: process.env.SLACK_APP_TOKEN,
});

// 「hello」を含むメッセージに返信する
app.message('hello', async ({ message, say }) => {
  await say(`Hey there <@${message.user}>!`);
});

(async () => {
  await app.start();
  console.log('⚡️ Bolt app is running!');
})();
```

`node app.js` で起動し、ボットを招待したチャンネルに「hello」と投稿すれば返信が来ます。

## リスナーの種類と `ack()` / `say()` / `respond()`

Bolt では、受け取るものの種類ごとにリスナーを登録します。

| メソッド | 受け取るもの |
|---|---|
| `app.message(pattern, fn)` | メッセージ（文字列・正規表現で絞り込める） |
| `app.event(type, fn)` | Events API のイベント（`app_mention`、`app_home_opened` など） |
| `app.command(name, fn)` | スラッシュコマンド |
| `app.action(action_id, fn)` | ボタン・セレクトメニューなどの操作 |
| `app.shortcut(callback_id, fn)` | グローバル／メッセージショートカット |
| `app.view(callback_id, fn)` | モーダルの送信 |

リスナーの引数で特によく使うのは次の 4 つです。

- **`ack()`**：Slack に「受け取った」と返す。コマンド・アクション・ショートカット・モーダル送信では必須
- **`say()`**：イベントが起きたチャンネルにメッセージを投稿する
- **`respond()`**：`response_url` を使って返信する（スラッシュコマンドへの応答などに使う）
- **`client`**：Web API クライアント。トークン設定済みなので `client.chat.postMessage(...)` のようにそのまま呼べる

### スラッシュコマンドからモーダルを開く

よくある「コマンドでフォームを開き、送信内容を受け取る」流れは次のように書きます。

```javascript
app.command('/request', async ({ ack, body, client, logger }) => {
  // 3 秒以内に応答しないとユーザーにエラーが表示されるので、まず ack
  await ack();

  try {
    await client.views.open({
      trigger_id: body.trigger_id, // ユーザー操作ごとに発行される、モーダルを開くための ID
      view: {
        type: 'modal',
        callback_id: 'request_modal',
        title: { type: 'plain_text', text: '申請' },
        submit: { type: 'plain_text', text: '送信' },
        blocks: [
          {
            type: 'input',
            block_id: 'detail',
            label: { type: 'plain_text', text: '内容' },
            element: { type: 'plain_text_input', action_id: 'detail_input' },
          },
        ],
      },
    });
  } catch (error) {
    logger.error(error);
  }
});

app.view('request_modal', async ({ ack, view, body, client }) => {
  await ack();
  const detail = view.state.values.detail.detail_input.value;
  await client.chat.postMessage({
    channel: body.user.id,
    text: `申請を受け付けました: ${detail}`,
  });
});
```

モーダルの入力値は `view.state.values[block_id][action_id]` に入ります。`block_id` と `action_id` が値のキーになるので、意味のある名前を付けておくと後で読みやすくなります。モーダルの JSON は Block Kit Builder で見た目を確認しながら組み立てると楽です。

### 3 秒ルール

**Slack はスラッシュコマンドやボタン操作の応答を 3 秒しか待ちません。** 時間がかかる処理を `ack()` の前に置くと、ユーザーにはエラーが表示されます。外部 API の呼び出しや LLM の推論が典型です。どの記事のサンプルも、リスナーの先頭で `await ack()` を呼んでいるのはこのためです。重い処理は `ack()` のあとに回し、結果は `respond()` や `client.chat.postMessage()` で後から返します。

## 開発を快適にする小技

- **ログレベル**：`const { App, LogLevel } = require('@slack/bolt');` として `new App({ logLevel: LogLevel.DEBUG, ... })` を指定すると、デバッグログを出せる。リスナーには `logger` 引数も渡される
- **グローバルミドルウェア**：`app.use(async ({ payload, next, logger }) => { ...; await next(); })` で、すべてのリクエストの前後に処理を挟める。デバッグ時のリクエストダンプや、トレーシングの span 作成に使える
- **自動再起動**：`nodemon` などでファイル変更時に再起動させる
- **TypeScript**：型定義が同梱されているので、別途 `@types` を入れる必要はない

（発展）ミドルウェアの活用例として、[Sansan Builders Box の記事](https://buildersbox.corp-sansan.com/entry/2024/12/13/000000)では OpenTelemetry の計装を自前で行い、`app.use` でリクエストごとに root span を作っています。Socket Mode ではすべてのリクエストが 1 本の WebSocket 接続を通ります。そのため、明示的に root span を切らないと全部が 1 つの span にまとまってしまう点に注意が必要です。

## 本番運用：HTTP モードとサーバーレス

### Socket Mode を環境変数で切り替える

Cloud Run や AWS Lambda のように、リクエストが来たときだけ動く環境に Socket Mode は向きません。常時接続の WebSocket を維持しにくいからです。とはいえ、リスナーのコードはどちらの方式でも共通なので、`socketMode` を環境変数で切り替えるようにしておけば同じコードを使い回せます。

```javascript
const useSocketMode = process.env.SLACK_SOCKET_MODE === 'true';

const app = new App({
  token: process.env.SLACK_BOT_TOKEN,
  signingSecret: process.env.SLACK_SIGNING_SECRET,
  socketMode: useSocketMode,
  appToken: useSocketMode ? process.env.SLACK_APP_TOKEN : undefined,
});

(async () => {
  await app.start(process.env.PORT || 3000);
})();
```

HTTP モードの Bolt は、標準では `POST /slack/events` でリクエストを待ち受けます。Slack アプリの設定画面では、Event Subscriptions と Interactivity の Request URL に `https://<公開ホスト>/slack/events` を登録します。

`ExpressReceiver` を使えば、Express アプリにヘルスチェックなど独自のルートを足すこともできます。なお、2021 年の [RAKUS Developers Blog の記事](https://tech-blog.rakus.co.jp/entry/20210514/api) には、`endpoints: '/events'` と指定したのに実際は `/slack/events` で待ち受けていた、という報告があります。現行の v5 の `ExpressReceiver` は指定したパスをそのまま登録するので、これは古いバージョンでの話です。とはいえ、パスは実際にリクエストを送って確かめておくと安心です。

### FaaS では応答のタイミングに注意する

FaaS（Function as a Service。AWS Lambda や Google Cloud Functions のように、リクエストごとに関数を起動するサーバーレス環境）では、HTTP レスポンスを返した時点で実行環境が凍結されることがあります。通常の Bolt は `ack()` の時点ですぐ HTTP レスポンスを返します。そのため、その後の処理が途中で止まってしまいかねません。

対策は使う receiver で変わります。

- **`ExpressReceiver` や標準の HTTP 受信を FaaS で動かす場合**：`new App({ processBeforeResponse: true, ... })` を指定し、リスナーの処理が終わってからレスポンスを返すようにする
- **Lambda 専用の `AwsLambdaReceiver` を使う場合**：もともと処理の完了後にレスポンスを返す作りなので、`processBeforeResponse` は省略できる（公式の Lambda ガイドにもそう書かれている）

```javascript
const { App, AwsLambdaReceiver } = require('@slack/bolt');

const receiver = new AwsLambdaReceiver({
  signingSecret: process.env.SLACK_SIGNING_SECRET,
});

const app = new App({
  token: process.env.SLACK_BOT_TOKEN,
  receiver,
});

app.command('/hello', async ({ ack, respond }) => {
  await ack();
  await respond('Hello from Lambda!');
});

module.exports.handler = async (event, context, callback) => {
  const handler = await receiver.start();
  return handler(event, context, callback);
};
```

どちらの場合も、`ack()` を返すまでの 3 秒以内にリスナー全体を終わらせる必要があります。LLM の呼び出しのような長い処理は、キューに積んで別の関数で処理するなどの工夫が必要です。

## Bolt と `@slack/web-api` の使い分け

- **Slack からのイベントや操作を受け取る** → Bolt
- **こちらから投稿するだけ**（バッチの結果通知など）→ `@slack/web-api`（Node Slack SDK）で十分

Bolt は内部で `@slack/web-api` を使っています。双方向のやり取りが必要になった時点で Bolt に乗り換えれば、Web API の呼び出し方はほぼそのまま使えます。

Slack のメンションを受けて Claude Code を動かすボットを Bolt で書く例は、[Slack から Claude Code に仕事を頼む — 非エンジニアのための Hermes Agent 業務自動化入門](/blogs/posts/2026/12/slack-claude-code-hermes-agent/) で紹介しています。

## まとめ

- Bolt for JavaScript は、署名検証・ルーティング・Web API クライアントをまとめて引き受ける Slack 公式フレームワーク
- 開発は **Socket Mode** で始めれば、公開 URL なしで手元から動かせる。いちばん早いのは Slack CLI の `slack create` → `slack run`
- リスナーは **先頭で `ack()`**。重い処理は後回しにして `respond()` や `client` で結果を返す
- 本番では `socketMode` を環境変数で切り替えて HTTP モードにする。FaaS では `processBeforeResponse: true` を付けるか、Lambda なら `AwsLambdaReceiver` を使う
- v2 / v3 時代の記事は、パッケージのバージョンやドキュメントの URL が古いことがある。最新の公式ドキュメントで確認する

## 参考

- [Bolt for JavaScript（公式ドキュメント）](https://docs.slack.dev/tools/bolt-js/)
- [Bolt for JavaScript を使った Slack アプリ開発で知っておくと捗る 7 つのこと（Qiita / @seratch）](https://qiita.com/seratch/items/dcedc7476eac5f681d30)
- [Bolt を使って Slack でヘルプデスクチームとのやりとりを効率化するアプリをつくってみよう（Qiita / @seratch）](https://qiita.com/seratch/items/9b5666479ad9f602e5ee)
- [[Slack API] Bolt for JavaScript を使用した Getting Started を試してみた（DevelopersIO）](https://dev.classmethod.jp/articles/slack-api-bolt-js-getting-start/)
- [Bolt を使って Slack app を実装する（Zenn スクラップ / 1000ch）](https://zenn.dev/1000ch/scraps/2fba879819c2a7)
- [Slack の Bolt を使った開発体験が良かった話（Sansan Builders Box）](https://buildersbox.corp-sansan.com/entry/2024/12/13/000000)
- [Slack API 入門 - Bolt を使って Slack アプリを開発する -（RAKUS Developers Blog）](https://tech-blog.rakus.co.jp/entry/20210514/api)
