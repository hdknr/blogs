---
title: "AI エージェントにブラウザを操作させる方法：Playwright MCP・CLI・Claude in Chrome の選び方と安全設定"
date: 2026-12-29
lastmod: 2026-12-29
slug: "ai-agent-browser-automation"
draft: false
description: "Claude Code などの AI エージェントにブラウザを操作させる 3 つの方法（Playwright MCP、Playwright CLI、Claude in Chrome）を比較し、選び方、セットアップ手順、権限設定とプロンプトインジェクション対策を解説します。"
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-8174029248"
categories: ["AI/LLM"]
tags: ["claude-code", "playwright", "mcp", "ブラウザ自動化", "security"]
---

## はじめに

Claude Code のような AI エージェントには、画面の動作確認やフォーム入力といったブラウザ操作も任せられます。手段はいくつかあり、選ぶときに見る点は次の 2 つです。

- **どのブラウザ、どのログイン状態を触らせるか**
- **トークンの消費をどう抑え、安全性をどう確保するか**

先に結論を書くと、普段の Chrome のログイン状態を使うなら Claude in Chrome、コードを書きながらの反復操作なら Playwright CLI、画面の探索なら Playwright MCP が向いています。

この記事では、この 3 つを比較し、セットアップと権限設定までを説明します。内容は 2026 年 12 月 29 日時点の公式ドキュメントに基づきます。

## 登場するプロダクトと用語

### プロダクト

| 名前 | 提供元 | 何をするものか |
| --- | --- | --- |
| [Playwright](https://playwright.dev/) | Microsoft | ブラウザを自動操作するライブラリ。E2E テストで広く使われる |
| [Playwright MCP](https://github.com/microsoft/playwright-mcp) | Microsoft | Playwright の操作を MCP のツールとして AI に渡すサーバー |
| [Playwright CLI](https://github.com/microsoft/playwright-cli) | Microsoft | Playwright の操作をシェルのコマンドとして AI に渡すツール |
| [Claude in Chrome](https://code.claude.com/docs/en/chrome) | Anthropic | 手元の Chrome を Claude に操作させる拡張機能（Edge などの扱いは後述） |

### 用語

| 用語 | 意味 |
| --- | --- |
| MCP | Model Context Protocol。AI と外部ツールをつなぐ共通の規格 |
| コンテキスト | AI が一度に読み込める情報の範囲。使うほどトークンを消費する |
| アクセシビリティツリー | ボタンや見出しなど、ページの構造を表すテキスト情報。画像を使わずに画面を把握できる |
| プロファイル | Cookie やログイン状態を保存する、ブラウザの利用者データ |
| 間接プロンプトインジェクション | Web ページなどに埋め込まれた文章を、AI が指示として実行してしまう攻撃 |

## Playwright MCP・CLI・Claude in Chrome の比較

| 方式 | 向いている用途 | ログイン状態 | 注意点 |
| --- | --- | --- | --- |
| **Playwright MCP** | 画面の探索、`localhost` の確認、複数ブラウザでの検証 | 専用プロファイルに保存 | ページ構造がコンテキストに入るため、遷移が増えるとトークンを消費しやすい |
| **Playwright CLI** | コードを書きながらの反復操作 | 標準ではメモリ上だけに保持 | シェルを実行できるエージェントが必要 |
| **Claude in Chrome** | ログイン済みのサイトでの作業 | 普段のブラウザと共有 | Anthropic の有料プランが必要。影響範囲が最も広い |

選ぶ順番は、次の図のとおりです。AI に毎回操作させない選択肢として、Playwright スクリプトも入れています（後述）。

![方式を選ぶ流れ図。普段の Chrome のログイン状態が必要なら Claude in Chrome、手順が固まっていて毎回同じなら Playwright スクリプト、シェルを使えるエージェントで反復するなら Playwright CLI、どれにも当てはまらなければ Playwright MCP を選ぶ](/blogs/images/ai-agent-browser-automation-decision.png)

なお、Playwright MCP と CLI も、専用の拡張機能を入れれば普段の Chrome に接続できます（MCP は `--extension`、CLI は `attach --extension=chrome`）。すでに Playwright を使っているなら、これも選択肢です。ログイン状態を渡すことになるので、注意点は Claude in Chrome と変わりません。

### Playwright MCP と CLI の違いと使い分け

Playwright の公式 README は、コーディングエージェントには CLI のほうが合うと説明しています。大きなツール定義や冗長なアクセシビリティツリーをコンテキストに読み込まずに済むためです。MCP は、状態を保ったままページ構造を見て試行錯誤する用途に向くとされています。

Claude Code では、この差の一部は縮まっています。[ツール検索](https://code.claude.com/docs/en/mcp)が標準で有効で、MCP のツール定義は必要になるまで読み込まれません。それでも、操作のたびに返るページ構造の分は残ります。

図のとおり、Claude Code での反復作業には CLI が合います。ただし、試すだけなら 1 行で登録できる MCP が手軽です。

## 事前準備

1. **実行環境を用意する。** Playwright MCP と CLI には Node.js 20 以上が必要です。
2. **アカウントを分ける。** 銀行、決済、医療などにログインしたプロファイルは、エージェントに触らせないでください。Anthropic も、機密性の高いアカウントを含まない[別プロファイルの利用](https://support.claude.com/en/articles/12902428-use-claude-in-chrome-safely)を勧めています。
3. **操作範囲を決める。** 閲覧とスクリーンショットまでか、フォーム送信まで許すのかを先に決めます。

## セットアップ手順

### パターン A：Playwright MCP

ターミナルで MCP サーバーを登録します。

```bash
claude mcp add playwright -- npx @playwright/mcp@latest
```

`--` より後ろは、サーバーを起動するコマンドとしてそのまま渡されます。Firefox を画面表示なしで使う場合は、上のコマンドの代わりに次を実行します。同じ名前で登録済みなら、先に `claude mcp remove playwright` で外してください。

```bash
claude mcp add playwright -- npx @playwright/mcp@latest --headless --browser firefox
```

`--browser` に指定できるのは `chrome`、`firefox`、`webkit`、`msedge` です。

登録先は、標準では自分だけが使う local スコープです。チームで共有するなら `--scope project` を付けると、リポジトリ直下の `.mcp.json` に書き込まれます。次の例の `--isolated` は、プロファイルを保存せず、終了時に破棄する指定です。

```bash
claude mcp add --scope project playwright -- npx @playwright/mcp@latest --isolated
```

接続状態は `claude mcp list` か、セッション内の `/mcp` で確認します。つながったら、対象と範囲を明示して頼みます。

```text
playwright で http://localhost:3000 を開き、ログイン画面の表示崩れを確認して。
フォームの送信はしないこと。
```

### パターン B：Playwright CLI

CLI 本体と、Claude Code 用のスキル（使い方をエージェントに教える説明ファイル）を入れます。

```bash
npm install -g @playwright/cli@latest
playwright-cli install --skills=claude
```

2 行目は `.claude/skills` にスキルを配置します。`=claude` を省くと配置先が `.agents/skills` になる点に注意してください。

エージェントが実行するコマンドは、人が手で打って試すこともできます。

```bash
playwright-cli open https://demo.playwright.dev/todomvc/ --headed
playwright-cli type "Buy groceries"
playwright-cli press Enter
playwright-cli find "Buy groceries"
playwright-cli screenshot --filename=todo.png
playwright-cli close
```

標準では画面を表示しないので、動きを見たいときは `--headed` を付けます。`find` は、ページ構造のうち一致した部分だけを返します。

### パターン C：Claude in Chrome

次の条件を満たす必要があります。

- 対応ブラウザ（下の表を参照）
- Claude in Chrome 拡張機能 1.0.36 以降
- Anthropic の有料プラン（Pro、Max、Ultra、Team、Enterprise）と、`/login` でのサインイン

対応ブラウザは、2 つの公式ページで説明が食い違っています。

| ブラウザ | [Claude Code のドキュメント](https://code.claude.com/docs/en/chrome) | [拡張機能のヘルプ](https://support.claude.com/en/articles/12012173-get-started-with-claude-in-chrome) |
| --- | --- | --- |
| Google Chrome | 対応 | 対応 |
| Microsoft Edge | 対応 | 対象外 |
| Brave、Arc、Vivaldi、Opera | 対応 | 対象外 |
| Firefox、Safari | 記載なし | 記載なし |

確実なのは Google Chrome です。Claude Code から使うなら Edge や Brave なども候補になりますが、先に動作を確かめてください。

Firefox と Safari には別の手段があります。この後の「Firefox・Safari を使う場合」で説明します。

API キーでの認証、Amazon Bedrock などの外部プロバイダー、WSL には対応していません。

準備ができたら、連携を有効にして起動します。

```bash
claude --chrome
```

接続の確認や再接続には、セッション内で `/chrome` を使います。`/chrome` から常時有効にもできます。ただし、ブラウザ用のツールと説明が読み込まれたままになり、コンテキストの使用量が増えます。必要なときだけ `--chrome` を付けるほうが無駄がありません。

ログイン画面や CAPTCHA に当たると、Claude は止まって人に対応を求めます。

### Firefox・Safari を使う場合

Firefox と Safari には、それぞれの開発元が公式の MCP サーバーを用意しています。実物のブラウザを操作させたいなら、これが第一候補です。

| やりたいこと | Firefox | Safari |
| --- | --- | --- |
| 実物のブラウザで確認・操作 | Firefox MCP（Mozilla） | Safari MCP サーバー（Apple） |
| 普段のログイン状態を使う | `--connect-existing` で可能 | 公式ドキュメントに手段の記載なし |
| 複数ブラウザの自動テスト | Playwright Test の `firefox` プロジェクト | Playwright Test の `webkit` プロジェクト |

**Firefox** では、[Firefox MCP](https://github.com/mozilla/firefox-mcp) を登録します。Firefox 153 以降と Node.js 20.19 以降が必要です。

```bash
claude mcp add firefox -- npx @mozilla/firefox-mcp@latest
```

`--marionette --remote-debugging-port` を付けて起動した Firefox には、`--connect-existing` で接続することもできます。ただし、Mozilla は普段のプロファイルで使わないよう警告しています。専用のプロファイルを作り、必要なサイトだけにログインしてください。

**Safari** では、Safari 27 以降に内蔵された [Safari MCP サーバー](https://developer.apple.com/documentation/safari-developer-tools/connecting-an-ai-agent-to-safari)を使います。登録の前に、Safari の設定で次の 2 つを有効にします。

1. 「詳細」タブの「Show features for web developers」（Web デベロッパ向けの機能を表示）
2. 1 で現れるデベロッパ向けタブの「Allow remote automation and external agents」

```bash
claude mcp add safari-mcp -- "/usr/bin/safaridriver" --mcp
```

[WebKit の公式ブログ](https://webkit.org/?p=18136)によると、このサーバーは自動入力や他の閲覧情報といった Safari 内の個人情報にアクセスできません。一方、普段のログイン状態を引き継げるという記載はありません。用途は、自分のサイトの動作確認やデバッグと考えるのがよいでしょう。

**Playwright** が動かすのは、独自の変更を加えた Firefox と WebKit です。[市販版の Firefox や Safari は操作できません](https://playwright.dev/docs/browsers)。Safari に近い結果が必要なら、macOS 上で WebKit を動かします。

## 手順が固まったら Playwright スクリプトにする

毎回同じ操作を、そのつど AI に判断させる必要はありません。探索は対話で行い、固まった手順は Playwright のスクリプトに書き出させます。

```text
いま確認したログインから一覧表示までの流れを、
Playwright Test のテストとして tests/login.spec.ts に書いて。
```

Playwright Test を導入済みのプロジェクトなら、以降は `npx playwright test` で実行できます。実行時に LLM を呼ばないので、トークンを使わず、CI にも組み込めます。

## ブラウザ操作を安全に運用するための設定

### Playwright MCP は安全の境界ではない

公式の[セキュリティモデル](https://github.com/microsoft/playwright-mcp/blob/main/SECURITY_MODEL.md)は、Playwright MCP はセキュリティ境界ではないと明言しています。Web ページは信頼できない入力であり、それが引き起こすツール呼び出しを止めるのは、MCP クライアント側の役割です。

接続先を許可・拒否する `--allowed-origins` と `--blocked-origins` も、モデルの誤操作を防ぐためのもので、攻撃を防ぐものではありません。リダイレクトには効かないと明記されています。

### browser_run_code_unsafe を拒否する

特に注意したいのが `browser_run_code_unsafe` です。Playwright のサーバープロセスで任意の JavaScript を実行でき、公式の説明にも「RCE（リモートコード実行）相当」とあります。

このツールは追加オプションで有効にするものではなく、**標準のツール群に含まれています**。何も設定しなければ使える状態なので、明示的に拒否する必要があります。Claude Code なら `.claude/settings.json` に書きます。

```json
{
  "permissions": {
    "deny": [
      "mcp__playwright__browser_run_code_unsafe",
      "Bash(playwright-cli run-code *)",
      "Bash(playwright-cli * run-code *)",
      "Bash(npx *playwright* run-code *)"
    ],
    "ask": [
      "mcp__playwright__browser_evaluate",
      "mcp__playwright__browser_click",
      "mcp__playwright__browser_type",
      "mcp__playwright__browser_press_key",
      "mcp__playwright__browser_fill_form",
      "mcp__playwright__browser_file_upload",
      "Bash(playwright-cli eval *)",
      "Bash(playwright-cli * eval *)",
      "Bash(npx *playwright* eval *)"
    ]
  }
}
```

`mcp__playwright__` の `playwright` は、`claude mcp add` で付けた名前です。別名で登録したなら合わせて変えてください。ルールは deny、ask、allow の順に評価され、先に一致したものが使われます。

`Bash(...)` の行は CLI 用です。`run-code` は任意のコードを、`eval` はページ内の JavaScript を実行します。`*` を挟んだ行は、`-s=名前` などのオプションが間に入る場合に備えたものです。

CLI のスキルを入れた場合、この設定は特に重要です。スキルの定義は `playwright-cli` と `npx playwright` のコマンドを事前に許可しています。そのため、拒否しておかないと、スキルが呼び出されたターンでは `run-code` も確認なしで実行されることがあります。

この設定には限界もあります。

- `Bash(...)` のルールはコマンドの文字列を見るだけです。フルパスでの呼び出しなど、別の書き方には一致しません。
- CLI のクリックや入力は、上の例では確認の対象外です。外部サイトを触るなら、`Bash(playwright-cli click *)` なども `ask` に加えてください。
- MCP の `ask` は、クリックや入力のたびに確認を出します。`localhost` だけを触るなら、外して構いません。

### 取り消せない操作は人が承認する

送金、削除、外部への送信は、自動で許可しないでください。閲覧先のページに「この内容を送信せよ」といった文章が紛れ込んでいる可能性があります。

Claude in Chrome には、攻撃を検知する分類器や、株式・投資の取引の禁止といった対策があります。それでも Anthropic は「リスクはゼロではない」と説明しており、実行された操作の責任は利用者にあります。ログイン済みのブラウザを渡す以上、対策があっても対象のサイトは絞るべきです。

### 並列実行ではプロファイルを分ける

Playwright MCP の永続プロファイルは、同時に 1 つのブラウザからしか使えません。同じワークスペースで複数のセッションを動かすと衝突します。

- **`--isolated`**：プロファイルをメモリ上に置き、終了時に破棄する
- **`--user-data-dir`**：セッションごとに別の保存先を指定する

CLI では `playwright-cli -s=名前` でセッションを分けられます。

### 使わないサーバーは外す

使い終わった MCP サーバーは登録を外します。コンテキストの節約になるうえ、エージェントが触れる範囲も狭まります。

```bash
claude mcp remove playwright
```

## まとめ

- ログイン済みの Chrome が必要なら **Claude in Chrome**、反復操作なら **Playwright CLI**、ページ構造を見ながらの探索なら **Playwright MCP** を選びます。
- 実物の Firefox や Safari を操作させるなら、Mozilla と Apple の公式 MCP サーバーを使います。
- 手順が固まったら、Playwright のスクリプトにして AI の判断を外します。
- `browser_run_code_unsafe` は標準で使える状態なので、明示的に拒否します。
- 機密性の高いアカウントは別プロファイルに分け、取り消せない操作は人が承認します。

最初は `localhost` の画面確認から始め、必要になった分だけ範囲を広げるのが安全です。

## 参考リンク

- [Playwright MCP（GitHub）](https://github.com/microsoft/playwright-mcp)
- [Playwright MCP のセキュリティモデル](https://github.com/microsoft/playwright-mcp/blob/main/SECURITY_MODEL.md)
- [Playwright CLI（GitHub）](https://github.com/microsoft/playwright-cli)
- [Firefox MCP（GitHub）](https://github.com/mozilla/firefox-mcp)
- [Connecting an AI agent to Safari](https://developer.apple.com/documentation/safari-developer-tools/connecting-an-ai-agent-to-safari)
- [Use Claude Code with Chrome](https://code.claude.com/docs/en/chrome)
- [Claude Code の MCP 設定](https://code.claude.com/docs/en/mcp)
- [Claude Code の権限設定](https://code.claude.com/docs/en/permissions)
- [Use Claude in Chrome safely](https://support.claude.com/en/articles/12902428-use-claude-in-chrome-safely)
