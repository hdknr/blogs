---
title: "Slack から Claude Code に仕事を頼む — 非エンジニアのための Hermes Agent 業務自動化入門"
date: 2026-12-06
lastmod: 2026-12-06
slug: "slack-claude-code-hermes-agent"
draft: false
description: "非エンジニア向けに、Slack でメンションするだけで Claude Code に仕事を頼める環境を Hermes Agent で作る方法を解説。仕組み（Socket Mode と claude -p）、導入の流れ、頼み方の例、許可メンバー・権限・料金と規約の注意点まで。"
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7452947900"
categories: ["AI/LLM"]
tags: ["claude-code", "Slack", "Hermes", "hermes-agent", "自動化"]
---

## はじめに

Slack で `@Hermes` とメンションして仕事を頼むと、AI が社内の資料を使って作業し、結果をスレッドに返してくれる。そんな環境を、プログラムを書かずに作る方法を紹介します。

使うのは次の 2 つです。

- **Claude Code**: Anthropic の AI エージェント。ファイルを読み書きし、コマンドを実行して作業をこなす
- **Hermes Agent**: Nous Research が公開しているオープンソースの AI エージェント。Slack とつながる仕組みと、Claude Code に作業を任せるスキルを最初から備えている

Hermes Agent が Slack の窓口と司令塔になり、実際の作業を Claude Code に任せる、という分担です。この記事は、非エンジニア向けセミナー「Slack と Claude Code を使った業務の自動化」の解説資料を兼ねています。

本記事でわかること:

- Slack から AI に仕事を頼むと、裏で何が起きているか（仕組み）
- Hermes Agent を使った導入の流れ（エンジニアと分担する前提）
- Slack での頼み方と、業務自動化に使うときのコツ
- 安全に使うための注意点（使える人の制限・権限・料金と規約）

### 登場するプロダクトと用語

**AI 側の用語**

| 名前 | ひとことで言うと |
|---|---|
| AI エージェント | 指示を受けて、自分で手順を考えながら作業まで実行する AI。チャットで答えるだけの AI との違いは「実際に手を動かす」こと |
| Claude Code | Anthropic の AI エージェント。`claude -p` という形で、対話なしで 1 回分の作業をさせられる |
| Hermes Agent | Slack などのチャットとつながる、オープンソース（MIT ライセンス）の AI エージェント。記憶やスキルを蓄えながら働く |
| スキル | AI に特定の仕事のやり方を教える手順書。Hermes には Claude Code に作業を任せる `claude-code` スキルが同梱されている |
| AI モデル | AI エージェントの「頭脳」。Hermes 自身も、Claude Code とは別に頭脳となるモデルを必要とする |
| API キー / Nous Portal | AI モデルを使うための契約。API キーはモデルの提供会社（OpenAI や Anthropic など）に使った分だけ支払う方式、Nous Portal は Nous Research のサブスクリプション（定額契約）でまとめて使う方式。Hermes Agent 本体は無料 |
| リポジトリ | プログラムや文書を、変更の履歴ごと保管する場所（GitHub など） |

**Slack 側の用語**

| 名前 | ひとことで言うと |
|---|---|
| Slack App | Slack 上のボットの実体。Slack の管理画面で作り、「トークン」と呼ばれる合言葉を発行する |
| ゲートウェイ | Hermes Agent のうち、Slack とつながって依頼を受け付ける部分 |
| Socket Mode | Slack とつながる方式の 1 つ。社内の PC からつなぎに行くので、外部に公開する URL が要らない |
| メンバー ID | Slack の利用者ごとに振られた `U` で始まる ID。表示名とは別物 |

## Slack から Claude Code に頼めること

Slack のチャンネルで Hermes にメンションするだけで、たとえば次のような仕事を頼めます。

- 「`@Hermes` 先週の議事録フォルダを読んで、決まったことと宿題を一覧にして」
- 「`@Hermes` この製品マニュアルを、営業向けにわかりやすく書き直した案を出して」
- 「`@Hermes` リポジトリの直近 1 週間の変更を要約して」

チャンネルでは、メンションした投稿のスレッドに返事が届きます。一度スレッドで会話が始まれば、続きはメンションなしで話しかけられます。ボットとの DM なら、毎回メンションする必要もありません。

さらに Hermes Agent には定期実行の機能があり、普通の言葉で頼めます。「毎朝 9 時に昨日の変更をまとめて #dev に投稿して」と頼んでおけば、決まった時刻に結果が Slack に届きます。

ボットの表示名は Slack App の設定で決まります。本記事では `@Hermes` と書きますが、実際の名前は環境によって変わります。

## Slack × Hermes Agent × Claude Code の仕組み

![Slack でユーザーが Hermes にメンションすると、社内 PC やサーバーで動く Hermes ゲートウェイが依頼を受け取り、司令塔の Hermes Agent が AI モデルと相談しながら段取りを決め、claude-code スキルで Claude Code に作業を任せる。Claude Code は社内の資料やリポジトリを読み書きして結果を返し、ゲートウェイが Slack のスレッドに返信する構成図](/blogs/images/slack-claude-code-hermes-agent-architecture.png)

登場人物は 3 つです。

1. **Hermes ゲートウェイ（受付）**: 社内の PC やサーバーで動き、Slack と常につながっています。メンションを受け取り、あらかじめ許可したメンバーからの依頼だけを通します
2. **Hermes Agent（司令塔）**: 依頼を読んで段取りを決めます。Hermes 自身も考えるための AI モデル（頭脳）を別に必要とし、API キーや Nous Portal で用意します。そのため、料金は 2 か所でかかります（後述）
3. **Claude Code（実務担当）**: 司令塔から `claude-code` スキル経由で作業を任され、資料やリポジトリを読み書きして結果を返します

### Socket Mode で Slack とつながる仕組み

Slack のボットには、Slack から呼び出してもらうための公開 URL が必要な方式と、**Socket Mode** と呼ばれる方式があります。Socket Mode では、社内の PC の側から Slack へつなぎに行きます。メンションなどの出来事（イベント）は、その回線で受け取ります。外部に窓口を開けないので、社内ネットワークの中や自分の PC でも安全に動かせます。Hermes Agent もこの Socket Mode を使っています。

### Claude Code はどう呼ばれているのか

Claude Code には、対話せずに 1 回分の作業をして結果を返す `claude -p` という使い方があります。Hermes の `claude-code` スキルは、基本的にこの形で Claude Code を呼び出します。

```bash
claude -p "先週の議事録を読んで、決定事項と宿題を一覧にして" --allowedTools "Read" --max-turns 10
```

- `--allowedTools`: 確認なしで使ってよい操作を指定する（この例では「読む」だけ）。`claude -p` では確認を求められないので、指定外の操作は実行されない
- `--max-turns`: 作業の往復回数に上限を付け、AI が延々と動き続けるのを防ぐ

Hermes を使えば、こうした中継の仕組みを自分で作る必要はありません。自前で作る場合の構成は、末尾の付録にまとめました。

## Hermes Agent の導入手順（Slack App 作成から起動まで）

導入作業にはターミナル（文字でコマンドを打ち込む黒い画面）での操作が含まれます。**初回の導入は社内のエンジニアと一緒に進める**のがおすすめです。一度動けば、日々の利用は Slack だけで完結します。

### 用意するもの

- Hermes Agent を動かす PC かサーバー（常に使うなら、スリープしない PC や VPS＝月額で借りられるクラウド上のサーバー）
- Slack で Slack App を追加できる権限（ワークスペースの管理者に確認）
- Hermes Agent が使う AI モデル（各社の API キー、または Nous Portal の契約）
- Claude Code と、そのログイン用のアカウント（料金と規約の注意は後述）

以下のコマンドに出てくる `~` は、自分のホームフォルダ（macOS なら `/Users/あなたの名前`）を表します。

### 手順 1: Hermes Agent をインストールする

macOS / Linux では、ターミナルで次を実行します。インストール用のプログラムをダウンロードして実行するコマンドです。

```bash
curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash
```

Windows では PowerShell で次を実行します。

```powershell
iex (irm https://hermes-agent.nousresearch.com/install.ps1)
```

インストールが終わったら、設定ウィザードを起動します。

```bash
hermes setup
```

ウィザードでは、使う AI モデルなどを順に設定します。API キーをいくつも集めたくない場合は、Nous Portal にまとめる `hermes setup --portal` も選べます。すでに Claude Code を使っているなら、ウィザードが `~/.claude` を見つけて、設定やスキルを取り込むか尋ねてきます。

### 手順 2: Claude Code をインストールしてログインする

Hermes の `claude-code` スキルは、同じ PC にインストールされた Claude Code を呼び出します。[Claude Code の公式セットアップ手順](https://code.claude.com/docs/en/setup)に従ってインストールし、一度 `claude` を起動してログインしておきます。

ログイン状態は次のコマンドで確かめられます。

```bash
claude auth status
```

### 手順 3: Slack App を作る

Hermes は、Slack App の設定一式（マニフェスト）を自動で作ってくれます。

```bash
hermes slack manifest --agent-view --write
```

`~/.hermes/slack-manifest.json` ができるので、次の手順で Slack App を作ります。

1. [Slack API の管理ページ](https://api.slack.com/apps)で **Create New App** → **From an app manifest** を選ぶ
2. ワークスペースを選び、マニフェストの中身を貼り付けて作成する（必要な権限やイベントの設定はこれで済む）
3. **Settings → Install App** からワークスペースにインストールし、`xoxb-` で始まる **Bot User OAuth Token** を控える
4. **Basic Information → App-Level Tokens** でトークンを作り、`xapp-` で始まる **App-Level Token** を控える。作るときにスコープ（権限）として `connections:write`（Socket Mode でつなぐための権限）を追加する

### 手順 4: 使えるメンバーを決める

Hermes は、許可したメンバーからの依頼しか実行しません。許可リストには表示名ではなく **メンバー ID**（`U01ABC2DEF3` のような文字列）を使います。メンバー ID は、Slack で相手のプロフィールを開き、**⋮**（その他）→ **メンバー ID をコピー**で調べられます。

### 手順 5: ゲートウェイを設定して起動する

対話式の設定を起動し、Slack を選んで、控えた 2 つのトークンとメンバー ID を入力します。

```bash
hermes gateway setup
```

設定は `~/.hermes/.env` に保存されます。直接書く場合は次のとおりです。

```text
SLACK_BOT_TOKEN=xoxb-...
SLACK_APP_TOKEN=xapp-...
SLACK_ALLOWED_USERS=U01ABC2DEF3,U04XYZ5GHI6   # 使えるメンバーの ID（カンマ区切り）
SLACK_HOME_CHANNEL=C01234567890               # 定期実行の結果を投稿するチャンネル（任意）
```

`SLACK_HOME_CHANNEL` に入れるチャンネル ID（`C` で始まる文字列）は、チャンネル名をクリックして開く詳細画面のいちばん下に表示されます。

設定できたらゲートウェイを起動します。常に使うなら、サービスとして登録します。サービスとは、PC の起動時に裏で自動的に立ち上がる常駐プログラムのことです。

```bash
hermes gateway           # 画面に表示しながら起動（動作確認向け）
hermes gateway install   # サービスとして登録（常時運用向け）
```

### 手順 6: チャンネルに招待して話しかける

Hermes は自動ではチャンネルに参加しません。使いたいチャンネルごとに、メッセージ欄で招待します。

```text
/invite @Hermes Agent
```

あとはメンションして頼むだけです。

## Slack での使い方と頼み方のコツ

### 基本の操作

Hermes 用のコマンドは、Slack のメッセージ欄に入力します。ただし Slack の仕様で、`/` で始まるコマンドはスレッドの中では使えません。スレッドの中では `/` の代わりに `!` を付けます（`!stop` など）。

| やりたいこと | 操作 |
|---|---|
| 仕事を頼む | チャンネルで `@Hermes` とメンションして依頼を書く |
| 続きを頼む | 同じスレッドに返信する（メンション不要） |
| 新しい話題を始める | `/new`（スレッドの中では `!new`） |
| 作業を止める | `/stop`（スレッドの中では `!stop`） |
| 使えるコマンドを見る | `/help`（`/` を入力すると候補が出る。返事は自分にだけ見える） |

### 頼み方のコツ

- **対象をはっきり書く**: 「議事録を要約して」より「`meetings/2026-12` フォルダの議事録を要約して」
- **成果物の形を指定する**: 「箇条書き 5 行で」「表にして」「営業向けの言葉で」
- **Claude Code に任せたいときは、そう書く**: 「Claude Code を使って、リポジトリの変更点を調べて」と書くと、司令塔が `claude-code` スキルを選びやすくなる
- **大きな仕事は分ける**: 一度に全部を頼むより、「調べる → 案を出す → 直す」と段階に分けたほうが、結果を確かめながら進められる

### チャンネルごとに役割を決める

エンジニアに設定してもらえば、チャンネルごとに AI の役割を変えられます。たとえば「#議事録 チャンネルでは、必ず決定事項・宿題・期限の 3 つに分けて答える」といった指示を、`~/.hermes/config.yaml` の `channel_prompts` にチャンネル ID ごとに書いておけます。業務ごとにチャンネルを分け、それぞれに役割を持たせましょう。毎回細かく指示しなくても、期待どおりの形で返ってきます。

## 安全に使うための注意点

### 使える人を必ず絞る

`SLACK_ALLOWED_USERS` を設定しないと、Hermes はすべての依頼を断ります。許可リストにないメンバーが DM を送ると、既定では依頼は実行されず、ペアリング（利用登録）の案内が返ります。安全側に倒れる作りですが、だからといって全員を登録するのは避けましょう。AI は依頼された内容を、社内の資料やリポジトリに対して実行します。最初は少人数で始めてください。

### AI に許す操作を絞る

Slack に書かれた文章は、そのまま AI への指示になります。悪意のある指示や、貼り付けた文章に紛れ込んだ指示（プロンプトインジェクション）によって、意図しないファイルの削除や書き換えが起きるおそれがあります。

- 調べもの・要約が中心なら、Claude Code には「読む」操作だけを許す（`--allowedTools "Read"`）。確実に禁止したい操作は `--disallowedTools` で明示する
- 作業の往復回数に上限を付ける（`--max-turns`）
- 本番の資料フォルダではなく、複製したフォルダやリポジトリを AI に渡す
- Slack のトークンは**パスワードと同じ**。人に見せない、チャットに貼らない

### 料金と規約

Hermes Agent 本体はオープンソースなので無料です。料金がかかるのは、次の 2 か所です。

- **Hermes が使う AI モデル**: API キーなら、モデルの提供会社（OpenAI や Anthropic など）に使った分だけ支払う。Nous Portal なら、Nous Research にサブスクリプション（定額契約）の料金を支払う
- **Claude Code**: ログインに使うアカウントの料金

Claude Code の Pro / Max プランは、個人による通常の利用を前提にした定額プランです。Pro / Max でログインしたまま常時稼働のボットにして、複数のメンバーからの依頼を受けさせる。これは規約の想定から外れるおそれがあります。チームで使うなら、Claude Code には API キーでログインする（`claude auth login --console`）か、Team / Enterprise の契約内容を確認したうえで使いましょう。運用を始める前に、最新の利用規約と Claude Code のドキュメントの「[Legal and compliance](https://code.claude.com/docs/en/legal-and-compliance)」を確認してください。

## Claude Tag・Claude Code Channels・自前ボットとの比較

| 選択肢 | 導入の手間 | 向いているケース |
|---|---|---|
| Hermes Agent（本記事） | 中（ターミナル操作あり、コードは不要） | 非エンジニア中心のチームで、Slack から Claude Code に仕事を頼みたい |
| 自前ボット（`@slack/bolt` + `claude -p`） | 大（コードを書いて保守する） | エンジニアがいて、挙動を細かく作り込みたい |
| [Claude Tag](/blogs/posts/2026/06/claude-tag-slack-team-member/) | 小（Anthropic が提供） | Team / Enterprise 契約がある組織。Pro / Max の個人契約では使えない |
| Claude Code Channels | 大（Slack では連携部品の自作が必要。2026 年 12 月時点） | Telegram・Discord・iMessage から、手元で動かしている Claude Code に話しかけたい |

Hermes Agent そのものについては、[Hermes Agent を Telegram で 24 時間運用する記事](/blogs/posts/2026/04/hermes-agent-telegram-personal-ai/)でも紹介しています。

### Claude Code Channels との違い（Slack は公式非対応）

Slack で使うなら、現時点では Claude Code Channels より本記事の Hermes 構成のほうが手軽です。

Claude Code Channels は、PC で動かしている Claude Code に、スマホなどのチャットアプリから話しかけられる公式機能です。2026 年 12 月時点ではリサーチプレビュー（試験提供中の機能）です。詳しくは [Claude Code Channels の概要とセットアップ](/blogs/posts/2026/03/claude-code-channels/)で紹介しています。

公式の連携部品（プラグイン）が用意されているのは Telegram・Discord・iMessage で、Slack には対応していません。また、プレビュー中は承認済みのプラグインしか使えません。Slack で使うには、エンジニアがプラグインを自作したうえで、テスト用の特別な起動方法で読み込むか、Team / Enterprise の管理者に承認してもらう必要があります。

本記事の構成は Channels を使いません。Slack とのやりとりは Hermes のゲートウェイが受け持つので、Claude Code 側が Slack に対応している必要がないのです。Claude Code は、前述の `claude -p` の形で依頼のたびに呼び出されます。

## まとめ

- Hermes Agent を使えば、プログラムを書かずに「Slack でメンション → Claude Code が作業 → スレッドに返信」という環境を作れる
- 仕組みは「Socket Mode で Slack とつながる受付」「段取りを決める司令塔」「`claude -p` で作業する Claude Code」の 3 段構え
- 導入はエンジニアと一緒に。一度動けば、日々の利用は Slack だけで完結する
- 使える人の制限、AI に許す操作の制限、料金と規約の確認は、始める前に必ず押さえる

**まず試すなら**: 1 つのチャンネル・少人数・「読むだけ」の設定から始め、頼み方と結果に慣れてから対象を広げましょう。

## 付録: エンジニア向け — 自前で作る場合

ここからはエンジニア向けの補足です。非エンジニアの方は読み飛ばして構いません。

Hermes がやっていることの核は「Slack のイベントを受けて `claude -p` を実行し、結果をスレッドに返す」という中継です。Slack 公式の `@slack/bolt` を使えば、Node.js で数十行で書けます。

![Slack App の app_mention イベントが WebSocket 経由で自分の PC 上の中継スクリプト（Node.js と @slack/bolt）に届き、中継スクリプトが claude -p を実行して対象リポジトリを読み書きし、結果を chat.postMessage でスレッドに返信する、自前ボットの構成図](/blogs/images/claude-code-slack-bot-socket-mode-architecture.png)

```javascript
const { App } = require('@slack/bolt');
const { execFile } = require('child_process');

const app = new App({
  token: process.env.SLACK_BOT_TOKEN,   // xoxb- で始まるボットのトークン
  appToken: process.env.SLACK_APP_TOKEN, // xapp- で始まる Socket Mode 用のトークン
  socketMode: true,
});

app.event('app_mention', async ({ event, say }) => {
  const threadTs = event.thread_ts || event.ts;
  const instruction = event.text.replace(/<@[A-Z0-9]+>/g, '').trim();
  // シェルを経由しない execFile で、Slack の文字列がコマンドとして解釈されるのを防ぐ
  execFile('claude', ['-p', instruction, '--allowedTools', 'Read'],
    { cwd: '/path/to/your/project', timeout: 10 * 60 * 1000 },
    async (error, stdout, stderr) => {
      await say({ text: (error ? stderr || error.message : stdout).slice(0, 3500), thread_ts: threadTs });
    });
});

app.start();
```

Slack App は、Socket Mode を有効にして App-Level Token（`connections:write`）を発行し、Bot Token Scopes に `app_mentions:read` と `chat:write`、イベントに `app_mention` を設定すれば動きます。

自前で作れば細かく制御できる一方、使える人の制限、会話の続き、定期実行、長い出力の扱い、エラー時の再試行などをすべて自分で作り込む必要があります。非エンジニアのチームが始めるなら、それらを最初から備えた Hermes Agent を使うほうが近道です。
