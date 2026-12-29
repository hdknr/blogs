---
title: "自社の MCP サーバーを Microsoft 365 の Copilot チャットから使うには — 3 つの方法と準備・費用"
description: "自社の MCP サーバーを Microsoft 365 の Copilot チャットから使う方法を、Copilot Studio・宣言型エージェント・フェデレーテッド コネクタの 3 つで比較。ライセンスごとの費用、OAuth などの準備、手順、選び方を、Microsoft の公式文書の調査をもとに整理する。"
date: 2026-12-23
lastmod: 2026-12-23
slug: "m365-copilot-chat-external-mcp"
draft: false
categories: ["AI/LLM"]
tags: ["mcp", "Microsoft 365", "Copilot", "OAuth", "AIエージェント"]
---

## はじめに

自社で立てた MCP サーバーを、Microsoft 365 の Copilot チャットや、Outlook・Excel などの中の Copilot から使いたいとします。この記事では、何を準備して、どう進めればよいかをまとめます。

2026 年 12 月 23 日に、Microsoft の公式文書を中心に調べた結果です。**実際の環境で動かして確かめたものではありません**。画面の名前は英語の文書をもとにしているので、日本語の画面とは違うことがあります。

## 用語

| 用語 | 意味 |
|---|---|
| MCP サーバー | AI にツールやデータを提供するサーバー。MCP は Model Context Protocol の略 |
| Copilot チャット | Microsoft 365 の中で Copilot と対話する画面 |
| Microsoft 365 Copilot のライセンス | 利用者ごとに割り当てる有料ライセンス。この記事では「有料ライセンス」と書く |
| Copilot Studio | ブラウザの画面でエージェントを作る Microsoft のサービス |
| 宣言型エージェント | 指示・知識・アクションを定義して作る、Microsoft 365 Copilot のエージェント。この記事では定義ファイルで作る方法を扱う |
| フェデレーテッド コネクタ | 外部のデータを Microsoft 365 に取り込まず、その場で読みに行く接続 |
| IdP | ログインを受け持つサービス。Microsoft の Entra ID（旧 Azure AD）や Amazon Cognito など |
| OAuth 2.0 | 利用者の許可を得て、アプリにアクセス権を渡す仕組み |

## 結論

- **Copilot チャットに、利用者が任意の MCP サーバーを画面から自分で追加する機能は見つかりませんでした**。管理者の設定か、エージェントやプラグインの作成が必要です
- 主な方法は 3 つあります（以降は ①②③ と書きます）
  - ① **Copilot Studio** でエージェントを作り、MCP サーバーをツールとして追加する
  - ② **宣言型エージェント**を作り、MCP サーバーをアクションとして追加する
  - ③ **フェデレーテッド コネクタ**として、管理者が MCP サーバーを登録する。エージェントは作らない
- 最初に確かめるのは、次の 2 つです
  - **社員のライセンスの種類**：③ は有料ライセンスを持つ人しか使えません。費用の数え方も変わります
  - **どこから使いたいか**：① で作ったエージェントは、Word や Excel などの Office アプリの中の Copilot からは呼び出せません。Copilot チャットか Teams で使います

## 3 つの方法の比較

| | ① Copilot Studio | ② 宣言型エージェント | ③ フェデレーテッド コネクタ |
|---|---|---|---|
| エージェントを作るか | 作る（ブラウザの画面で） | 作る（定義ファイルなので Git で管理できる） | 作らない（管理者が登録する） |
| 使える人 | 公開した範囲の社員 | 公開した範囲の社員 | 有料ライセンスを持つ人だけ |
| Word や Excel などの中の Copilot から呼び出せるか | **呼び出せない**（Copilot チャットと Teams からは使える） | 宣言型エージェント自体は対応 | 呼び出せる（Word・Excel・PowerPoint・Outlook） |
| 対応する認証 | なし・API キー・OAuth 2.0 | なし・OAuth（静的・動的な登録）・Entra SSO。API キーは不可 | なし・OAuth 2.0・Entra SSO |
| 提供状態 | 一般提供 | 一般提供（2025 年 12 月発表） | 公式の手順があり、プレビューの表記はない |

① の制限は、Microsoft の[公開手順の文書](https://learn.microsoft.com/en-us/microsoft-copilot-studio/publication-add-bot-to-microsoft-teams)に「Office host applications の中では動かない」と書かれているものです。対象のアプリ名は挙げられていません。Outlook も含まれると読めますが、Outlook で使いたい場合は先に試してください。

「静的な登録」は、IdP へのクライアント登録を事前に手で済ませる方式です。「動的な登録」は、接続時に自動で登録します。

③ の対応アプリは、文書によって少し違います。[概要のページ](https://learn.microsoft.com/en-us/microsoft-365/copilot/connectors/federated-connectors-overview)は表の 4 つを挙げていますが、[申請のページ](https://learn.microsoft.com/en-us/microsoft-365/copilot/connectors/submit-federated-connector)は PowerPoint を「近日対応」とし、Outlook には触れていません。

### 「プラグイン」は 4 つ目の方法か

Microsoft 365 Copilot には、[プラグイン](https://learn.microsoft.com/en-us/plugins/overview)という配布用のパッケージもあります。エージェント・コネクタ・スキル（作業の手順書）などを、1 つにまとめて配る入れ物です。MCP のツールの使われ方は中身で決まり、② か ③ に近いものになります。

| プラグインの中身 | MCP のツールの使われ方 | 近い方法 |
|---|---|---|
| 宣言型エージェント | そのエージェントを通して使う | ② |
| MCP サーバーへの接続設定（`agentConnectors`） | エージェントなしで、Copilot が直接使う | ③ |

[公式の申請の文書](https://learn.microsoft.com/en-us/microsoft-365/copilot/connectors/submit-federated-connector)によると、公開したコネクタは、Copilot チャット、Excel や Word の中の Copilot、Cowork（複数の手順の作業を任せる機能）などで使えます。「プラグインは Cowork でしか動かない」は、よくある誤解として挙げられています。社内だけに配る場合は、管理センターからパッケージをアップロードします。

ただし、次の点に注意してください。

- **③ とは、設定の方法と使える認証が違う**：たとえば `agentConnectors` には、Entra SSO の指定がありません
- **設定の仕様にあっても、使えるとは限らない**：たとえば API キー認証は仕様にありますが、Cowork は未対応です。OAuth 2.0 で用意するのが無難です
- **Copilot チャットでも使うなら、認証の設定を省略しない**：省略して自動で登録させる方法は、Cowork だけの機能です
- **Cowork は別に費用がかかる**：有料ライセンスに加えて、従量課金の設定が必要です
- **有料ライセンスのない人が使えるかは確認できていない**：③ は有料ライセンスが必要です。接続設定を入れたプラグインも同じかは、文書で確かめられませんでした

使う人が有料ライセンスを持っていて、自社の MCP サーバーをつなぐだけなら、管理センターの画面で登録できる ③ が簡単です。プラグインが向くのは、**スキルやエージェントも一緒に配りたいとき**です。

### Copilot Studio の「harness」

Copilot Studio には、エージェントを動かす土台（[harness](https://learn.microsoft.com/en-us/microsoft-copilot-studio/harnesses-overview)）が複数あります。社内向けで関係するのは、従来からの standard harness と、新しい Microsoft Copilot harness です。**この記事の ① は、standard harness で作る場合の説明です**。新しいほうは、画面も課金も違います。

## 費用の数え方

### 有料ライセンスを持つ人

① で作った社員向けのエージェントを、有料ライセンスを持つ本人の ID で使うなら、エージェントが呼ぶツールも含めて追加の課金はありません（公正な利用の上限の範囲）。

ただし、standard harness の場合に限ります。Microsoft Copilot harness で作ったエージェントは、有料ライセンスがあっても「追加課金なし」の対象になりません。

### 有料ライセンスを持たない人

| 使い方 | 費用 |
|---|---|
| 指示と公開のウェブサイトだけを使う宣言型エージェント | 無料 |
| 社内のデータを使うエージェント | 従量課金。既定はオフで、管理者が設定して有効にする |
| ② のカスタム アクション | 従量課金を設定していなくても使える（利用量の上限あり）。MCP を名指しした料金の説明は見つからない |
| ① のエージェント | Copilot クレジットを消費する |

Copilot Studio の料金表では、生成された回答 1 回が 2 クレジット、エージェントのアクション（Agent action）1 回が 5 クレジットです。従量課金の単価は、[ライセンスガイド](https://www.microsoft.com/licensing/guidance/CopilotCreditsGuide)で 1 クレジット 0.01 ドルとされています。

回答とアクションが 1 回ずつなら 7 クレジット、約 0.07 ドルです。これは**最小に近い試算**です。推論モデルを使うとトークン量に応じた課金が加わり、大きく増えることがあります。

MCP のツールの呼び出しをアクションとして数えたのは、[Dynamics 365 の MCP サーバーの文書](https://learn.microsoft.com/en-us/dynamics365/fin-ops-core/dev-itpro/copilot/copilot-mcp)にそう書かれているためです。自社の MCP サーバーも同じかは、記載が見つかりませんでした。

## 準備するもの

### MCP サーバーの側

- **インターネットから HTTPS で届くエンドポイント**：Copilot は Microsoft のクラウドから呼ぶので、公開のエンドポイントを用意するのが基本です。②③ では、呼び出し元の[固定の IP アドレス](https://learn.microsoft.com/en-us/microsoft-365/copilot/connectors/federated-connectors-network-requirements)が案内されているので、接続元を絞れます（一覧は変わることがあります）
- **Streamable HTTP での通信**：Copilot Studio が対応するのは Streamable HTTP だけです。以前の方式の SSE は、2025 年 8 月以降サポートされていません
- **利用者ごとのログイン**：誰が呼んだかで見せるデータを変えるなら、共有の API キーではなく、OAuth 2.0 の認可コードフローにします
- **ツールの説明文**：Copilot は、ツールの名前と説明から、いつ呼ぶかを決めます。何を返すツールかを、業務の言葉で短く書きます

OAuth 2.0 では、IdP にクライアントを登録し、クライアント ID・シークレット・スコープを用意します。注意点は 3 つです。

- **コールバック（リダイレクト）URL を IdP に登録する**：① は画面に表示される URL、②③ は `https://teams.microsoft.com/api/platform/v1.0/oAuthRedirect` です
- **Entra ID は動的なクライアント登録に対応しない**：Entra ID で守るなら、静的な登録にします。②③ なら Entra SSO も使えます。動的な登録の仕組みは「[Claude Code はなぜ事前登録なしで MCP に繋がるのか](/blogs/posts/2026/05/rfc7591-dynamic-client-registration-mcp/)」で紹介しています
- **Entra ID 以外の IdP も使える**：公式文書は外部の IdP を前提にした説明をしています。ただし、Amazon Cognito などの名指しは見つからなかったので、先に技術検証で確かめてください

### 書き込みのツールは、承認の設定を確かめる

書き込みや削除のツールは、呼ぶ前に利用者の承認を求める設定にできます。既定は方法によって違います。

- ③ は「承認が必要」が既定です
- ① は**承認なしが既定**です。必要なら、ツールの「Ask the end user before running」を有効にします
- ② は、読み取り専用（`readOnlyHint: true`）と示していないツールで確認が出ます

### Microsoft 365 の側（管理者に頼むこと）

- **ライセンスの種類を確かめる**：有料ライセンスを、誰に割り当てているかを確認します
- **従量課金を設定する**（有料ライセンスのない人に ① や社内データを使わせる場合）：Power Platform 管理センターか Microsoft 365 管理センターで課金のポリシーを作り、Azure のサブスクリプションをつなぎます。クレジットの容量パックを買う方法もあります
- **① を作る人に Copilot Studio を使えるようにする**：Microsoft 365 Copilot のライセンス、従量課金の利用者の設定、Copilot Studio のユーザーライセンス（無料。ただし組織でクレジットの容量パックの契約が必要）などのどれかが必要です。試用版では、テストはできますが公開はできません
- **③ を登録する人の権限を用意する**：グローバル管理者か AI 管理者のロールと、Teams Developer Portal へのアクセスが必要です
- **検証用のアカウントを 2 つ用意する**：1 つは作る人、もう 1 つは一般の社員の役です。作った人以外にも、**その人自身の ID でデータが返る**ことを確かめるために使います

## 手順

### ① Copilot Studio で作る

1. Copilot Studio のホームで「Explore what else is possible with agents」を選び、standard harness のエージェントを作ります
2. 「Tools」→「Add a tool」→「New tool」→「Model Context Protocol」で、サーバーの名前・説明・URL を入れます
3. 認証は「OAuth 2.0」を選びます。IdP に手で登録したクライアントを使うなら「Manual」にし、クライアント ID・シークレット・認可 URL・トークン URL・リフレッシュ URL・スコープを入れます
4. 画面に表示されるコールバック URL を、IdP のクライアントに登録します
5. ツールの資格情報が「End user」（既定）になっていることを確かめます。作った人の資格情報にすると、**全員が作った人として呼ぶ**ことになります
6. テストの画面で呼び、接続のカードからログインして、本人の ID でデータが返ることを確かめます
7. エージェントを公開（Publish）します
8. 「Channels」で Teams と Microsoft Copilot のチャネルを選び、「Make agent available in Microsoft Copilot」を有効にして追加します
9. 「Availability options」→「Show to everyone in my org」→「Submit to org catalog」で、組織への公開を申請します
10. 管理者が、Microsoft 365 管理センターの「Agents」で申請を承認します
11. 一般の社員のアカウントで、Copilot チャットか Teams からエージェントを呼び、その人自身のデータが返ることを確かめます

9 の申請をしないと、管理者の承認に回りません。

### ② 宣言型エージェントで作る（Agents Toolkit）

Microsoft は、新しい Work IQ Dev Tools から始めることを勧めています。ここでは、画面での手順が文書にある Microsoft 365 Agents Toolkit で説明します。

1. VS Code に Microsoft 365 Agents Toolkit を入れます
2. 新しい宣言型エージェントを作り、「Add an Action」→「Start with an MCP Server」を選んで、MCP サーバーの URL を入れます
3. 認証の方式を選びます。静的な登録なら、クライアント ID・シークレット・スコープを入れます。IdP には、前の章のコールバック URL を登録しておきます
4. 必要なら、使うツールを絞ります。既定では、実行時に MCP サーバーからツールの一覧を読み込みます
5. 「Provision」で開発用のテナントに読み込み、Copilot チャットから呼んで確かめます。アカウントには、独自のアプリのアップロードと Copilot の利用が許可されている必要があります
6. 組織に公開します。[Toolkit の「Publish」](https://learn.microsoft.com/en-us/microsoftteams/platform/toolkit/publish)で申請し、管理者が Microsoft 365 管理センターの「Agents」→「All agents」→「Requests」で承認します（リンク先の旧版の手順では、Teams 管理センターで承認すると説明されています）

6 の画面は変わりつつあるので、作業するときに[最新の公開手順](https://learn.microsoft.com/en-us/microsoft-365-copilot/extensibility/publish-plugin-organization)も確かめてください。

### ③ フェデレーテッド コネクタとして登録する

Microsoft や提携企業のコネクタだけでなく、自社の MCP サーバーも[カスタムのコネクタ](https://learn.microsoft.com/en-us/microsoft-365/copilot/connectors/set-up-custom-federated-connectors)として登録できます。

**管理者の作業**

1. 認証を準備します。OAuth 2.0 なら、IdP にクライアントを登録し、その情報を Teams Developer Portal に登録します
2. Microsoft 365 管理センターの「Copilot」→「Connectors」→「Gallery」を開き、「Created by your org」の「Create a new connector」で「Add」を選びます
3. 「Connect to MCP server」の「Add」を選び、表示名・説明・MCP サーバーの URL・認証の情報を入れて保存します。開発者名と、サイト・プライバシーポリシー・利用規約の URL も用意しておきます
4. 「Your connections」でコネクタを開き、使える人の範囲（staged rollout）を決めます
5. 「Agents」→「Settings」の「Agent and plugin access」で、自社製のものが許可されていることを確かめます

**利用者の作業**

1. Copilot チャットの「…」→「Settings」→「Sources」から接続し、自分の資格情報でログインします
2. あとは Copilot チャットに直接問いかけます

## どの方法を選ぶか

- **使う人が全員、有料ライセンスを持っている**なら、まず ③ を検討します。エージェントを作らずに済み、Outlook や Excel の中の Copilot でも使えます
- **有料ライセンスのない人にも使わせたい**なら、① か ② です
  - 画面で作りたい、手順の文書がそろっているものがよいなら ①。ただし Office アプリの中の Copilot からは呼び出せず、クレジットの費用がかかります
  - 定義を Git で管理したい、Office アプリの中でも使いたいなら ②。MCP のアクションが目的のアプリで動くかを、先に確かめます

どれを選んでも、最初の技術検証では「利用者ごとのログインが通るか」と「作った人以外に、その人自身のデータが返るか」を確かめてください。

## 確かめきれていないこと

- Amazon Cognito など、特定の IdP で利用者ごとのログインが通るか
- 自社の MCP サーバーのツール呼び出しが、Copilot Studio の料金表のどの行で数えられるか
- ② で MCP を使ったときの、有料ライセンスのない人の利用量の上限と費用
- ② の MCP のアクションが、Office アプリごとにどこまで動くか（有料ライセンスのない人の場合を含む）
- インターネットに公開しない MCP サーバーに、閉域網で接続できるか

## 関連記事

- [M365 Copilot の使い方入門](/blogs/posts/2026/06/m365-copilot-getting-started/)
- [Claude Code から Microsoft Teams を操作する 3 つの方法](/blogs/posts/2026/04/claude-code-teams-integration/)

## 参考

- [Set up custom federated connectors](https://learn.microsoft.com/en-us/microsoft-365/copilot/connectors/set-up-custom-federated-connectors)
- [Federated connectors overview](https://learn.microsoft.com/en-us/microsoft-365/copilot/connectors/federated-connectors-overview)
- [Manage federated connector availability](https://learn.microsoft.com/en-us/microsoft-365/copilot/connectors/manage-federated-connectors)
- [Connect your agent to an existing MCP server（Copilot Studio）](https://learn.microsoft.com/en-us/microsoft-copilot-studio/mcp-add-existing-server-to-agent)
- [Teams と Microsoft Copilot への公開（Copilot Studio）](https://learn.microsoft.com/en-us/microsoft-copilot-studio/publication-add-bot-to-microsoft-teams)
- [Standard harness licensing](https://learn.microsoft.com/en-us/microsoft-copilot-studio/billing-licensing)
- [Billing rates and management](https://learn.microsoft.com/en-us/microsoft-copilot-studio/requirements-messages-management)
- [Microsoft Copilot Credits Guide](https://www.microsoft.com/licensing/guidance/CopilotCreditsGuide)
- [Purchase and manage agents in Copilot Chat](https://learn.microsoft.com/en-us/copilot/agents)
- [Build a plugin for a declarative agent from an MCP server](https://learn.microsoft.com/en-us/microsoft-365-copilot/extensibility/build-mcp-plugins)
- [Configure authentication for MCP and API plugins in agents](https://learn.microsoft.com/en-us/microsoft-365-copilot/extensibility/plugin-authentication)
- [拡張機能ごとのライセンスの要件（Prerequisites）](https://learn.microsoft.com/en-us/microsoft-365-copilot/extensibility/prerequisites)
- [Build declarative agents for Microsoft 365 Copilot with MCP（Microsoft 365 Developer Blog）](https://devblogs.microsoft.com/microsoft365dev/build-declarative-agents-for-microsoft-365-copilot-with-mcp/)
- [What is a Microsoft 365 Copilot plugin?](https://learn.microsoft.com/en-us/plugins/overview)
- [Configure remote MCP servers for Microsoft 365 Copilot plugins](https://learn.microsoft.com/en-us/plugins/configure-plugin-mcp-servers)
- [Build plugins for Copilot Cowork](https://learn.microsoft.com/en-us/microsoft-365-copilot/cowork/cowork-plugin-development)
- [Plan licensing and cost for Microsoft 365 Copilot extensibility](https://learn.microsoft.com/en-us/plugins/cost-considerations)
- [Submit a federated Microsoft 365 Copilot connector](https://learn.microsoft.com/en-us/microsoft-365/copilot/connectors/submit-federated-connector)
- [Copilot Studio MCP: connect an MCP server, and what it costs（第三者の記事）](https://spanora.au/blog/copilot-studio-mcp/)
- [How to Connect an MCP Server in Copilot Studio（第三者の記事）](https://www.spguides.com/connect-mcp-server-copilot-studio/)
