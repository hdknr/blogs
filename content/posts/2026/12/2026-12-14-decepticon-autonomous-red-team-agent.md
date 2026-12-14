---
title: "Decepticon とは？ 専門 AI エージェント群が攻撃チェーンを自律実行する OSS レッドチームツール"
date: 2026-12-14
lastmod: 2026-12-14
slug: "decepticon-autonomous-red-team-agent"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/844#issuecomment-7688480689"
categories: ["セキュリティ"]
tags: ["セキュリティ", "ペネトレーションテスト", "AIエージェント", "マルチエージェント", "レッドチーム"]
---

## はじめに

X で「16 体の専門 AI エージェントからなる自動攻撃チーム」として紹介されていた [Decepticon](https://github.com/BitterSecurity/Decepticon) を調べてみました。BitterSecurity が公開しているオープンソースの**自律型レッドチームエージェント**です。ライセンスは Apache-2.0 で、GitHub のスター数は 1 万 2,000 を超えています（2026 年 12 月時点）。

README の冒頭には「また AI ハッカーか？ どうせ nmap を走らせてレポートを書くだけだろう」という自虐的な一文があります。Decepticon が目指しているのはそこではありません。偵察 → 侵入 → 権限昇格 → 横展開 → C2 という**実際の攻撃者と同じ攻撃チェーン（キルチェーン）**を、エージェントが目的に沿って自律的に組み立てて実行することです。

先に結論を書くと、話題の「ベンチマーク 98.08%」は脆弱性の種類をヒントとして渡した状態でのプロジェクト自身による測定で、人間の承認ゲートは既定で無効です。どちらも本文で詳しく見ていきます。

> **注意:** Decepticon は攻撃ツールです。README の免責事項にあるとおり、システム所有者の書面による明示的な許可なく使ってはいけません。無許可のアクセスは違法です。本記事は、許可された診断・研究の文脈での理解を目的としています。

## プロダクトと用語

### 登場するプロダクト

| 名前 | 役割 |
|---|---|
| Decepticon | 本体。オーケストレーターと専門エージェント群、CLI、MCP サーバーを含む |
| LangGraph / Deep Agents | エージェントの実行基盤（オーケストレーション、状態の永続化） |
| LiteLLM | 複数の LLM プロバイダーを束ねるモデルゲートウェイ |
| PostgreSQL | 認証情報・利用料・アプリケーションデータの永続化 |
| Neo4j | 発見したホスト・サービス・脆弱性を保存するナレッジグラフ |
| Skillogy | エージェント向けのスキル（手順書）をグラフから検索・配信するサービス |
| Kali Linux | 攻撃コマンドを実行する隔離サンドボックスの OS |
| Sliver | C2（コマンド＆コントロール）サーバー。必要なときだけ起動 |
| BloodHound CE | Active Directory の攻撃経路分析。必要なときだけ起動 |
| REA / Ghidra | バイナリのリバースエンジニアリング。オプションのワークロード |

### 用語

| 用語 | 意味 |
|---|---|
| レッドチーム | 実際の攻撃者を模して組織の防御を試験するチーム・活動 |
| エンゲージメント | 1 回分の診断案件。CLI ではこの単位で対象やスコープを管理する |
| RoE（Rules of Engagement） | 攻撃してよい対象・期間・禁止事項を定めた交戦規定 |
| OPPLAN | 作戦計画。Decepticon では実行時のタスク（目標）を管理する唯一の仕組み |
| C2 | 侵入先の端末を遠隔操作するための指令サーバー |
| キルチェーン | 偵察から目的達成までの攻撃の段階。本文では「攻撃チェーン」とも書く |
| ポストエクスプロイト | 侵入に成功したあとの活動（権限昇格・横展開・永続化など） |
| HITL（Human-in-the-Loop） | 処理の途中に人間の判断・承認を挟む仕組み |
| XBOW validation benchmarks | AI ペネトレーションテスト企業の XBOW が公開した、Web 脆弱性の CTF 形式ベンチマーク |

## レッドチームとは

**レッドチーム**は、攻撃者の立場に立って組織のシステムや体制を実際に攻めてみて、守りの弱いところを見つける役割、またはその活動のことです。もともとは軍事のウォーゲーム（兵棋演習）に由来する言葉で、敵役を「赤」、味方を「青」として色分けしていたことから来ています。

| 呼び名 | 役割 |
|---|---|
| レッドチーム | 攻撃側。実際の攻撃者のやり方をまねて侵入を試みる |
| ブルーチーム | 防御側。攻撃を検知し、対応する（SOC や CSIRT など） |
| パープルチーム | 赤と青が協力して、攻撃の結果を防御の改善に結びつける |

似た言葉にペネトレーションテスト（侵入テスト）がありますが、目的が少し違います。

- **ペネトレーションテスト**: 決められた対象（あるシステムや Web アプリなど）を検査し、脆弱性をできるだけ多く見つけて報告します。「どこに穴があるか」を調べるものです
- **レッドチーム演習**: 「顧客データを持ち出せるか」のような目標を決めて、手段を問わずに達成を目指します。技術的な脆弱性のほか、フィッシングのような人を狙う手口や、防御側に気づかれずに進めるかどうかも試します。「本物の攻撃に組織全体が耐えられるか」を調べるものです

Decepticon が「レッドチームエージェント」を名乗っているのは、脆弱性スキャナーのように穴を一覧にするだけでなく、偵察 → 侵入 → 権限昇格 → 横展開という攻撃の流れを、目標に向かって自律的に進めることを目指しているからです。公式に「パープルチーム」とうたっているわけではありませんが、防御側の調査を行う Blue モード（実体は別配布の AutoBot で、別途導入が必要）や、後述する「Offensive Vaccine」ループ（攻撃 → 防御 → 検証）の構想は、筆者の見方ではパープルチームの考え方に近いものです。

どちらの活動も、システムの持ち主から事前に書面で許可を得て、合意した範囲（RoE）の中で行うのが大前提です。

## 何ができるのか

ツイートで挙げられていた特徴を、README と公式ドキュメントで確かめるとおおむね次のとおりです。

- **マルチエージェント構成**: メインのオーケストレーター「Decepticon」が OPPLAN を読み、偵察・侵入・ポストエクスプロイト・AD・クラウド・スマートコントラクト・リバースエンジニアリングなどの専門エージェントに目標を振り分けます
  - README は「16 specialist agents」と書いていますが、`docs/agents.md` には「固定のエージェント数は一覧の手段ではない」とあり、実際の構成はグラフレジストリで決まります
- **目標ごとに新しいコンテキスト**: 専門エージェントは目標ごとにまっさらなコンテキストで起動し、成果はファイル（`workspace/`）とナレッジグラフに残します。長時間の診断でもコンテキストが膨らみません
- **対話型ツールをそのまま扱える**: `msfconsole` や `evil-winrm` のような対話型ツールも、tmux セッションの中でプロンプトを検出しながら操作します
- **幅広いモデル対応**: Anthropic、OpenAI、Gemini、MiniMax、DeepSeek、xAI、Mistral、OpenRouter、Nvidia NIM、ローカルの Ollama に対応。エージェントの役割ごとに HIGH / MID / LOW のティアを割り当てる `eco` プロファイルが既定です
- **Claude Code / Codex から呼べる**: MCP サーバーとして登録できます（後述）
- **クロスプラットフォーム**: Docker Compose v2 で動き、macOS・Linux・Windows（ネイティブまたは WSL2）をサポートします

## アーキテクチャ: 管理系と攻撃系を分ける 2 ネットワーク構成

![Decepticon の構成図。左にオペレーター側の CLI と MCP 経由の Claude Code・Codex、RoE ファイルがあり、中央の管理プレーン（decepticon-net）に LangGraph・LiteLLM・PostgreSQL・Skillogy が常時稼働している。両ネットワークに参加する LangGraph は HTTP で右のサンドボックスプレーン（sandbox-net）の Kali Linux サンドボックスを操作し、サンドボックスから検査対象を攻撃する。Neo4j ナレッジグラフは両ネットワークに接続され、LiteLLM は外部の LLM プロバイダーにつながる](/blogs/images/decepticon-two-network-architecture.png)

Decepticon は 2 つの Docker ネットワークを使い分けます。

- **管理プレーン（`decepticon-net`）**: LiteLLM、PostgreSQL、Skillogy、LangGraph が常時稼働します
- **サンドボックスプレーン（`sandbox-net`）**: Kali Linux サンドボックス、C2 サーバー、攻撃対象が置かれます

攻撃コマンドはすべてサンドボックス内で実行されます。LangGraph はサンドボックス内のデーモンに HTTP（`SANDBOX_URL`）で接続して操作し、Docker ソケットはマウントしていません。そのため LangGraph は例外的に両方のネットワークに参加しています。Neo4j も両方のネットワークに接続されています。そのため、サンドボックス内で得た発見を管理側のエージェントが読み書きできます。逆に、サンドボックス自体は `decepticon-net` に直接参加していません。

なお README には「LangGraph は Docker ソケット経由でサンドボックスを操作する」という古い記述が残っていますが、`docs/architecture.md` では旧方式は廃止されたと明記されています。本記事は後者に従っています。BloodHound CE、Sliver C2、REA/Ghidra などの専門ワークロードは、オーケストレーターが必要と判断したときにだけ起動します。

## 安全装置: スコープとプロンプトインジェクション対策

攻撃ツールを LLM に持たせるとき、一番怖いのは「許可されていない対象を攻撃すること」と「攻撃対象から返ってきた文字列にエージェントが乗っ取られること」です。Decepticon はミドルウェアの層でこれに対処しています。

| ミドルウェア | 役割 |
|---|---|
| `EngagementContextMiddleware` | RoE のスコープを各モデル呼び出し・ツール呼び出しに注入する |
| `TimeWindowMiddleware` | RoE の許可時間帯の外では実行を止める |
| `UntrustedOutputMiddleware` | 攻撃対象の影響を受けうる出力（bash の標準出力など）を `<UNTRUSTED_TOOL_OUTPUT>` で囲って隔離する |
| `PromptInjectionShieldMiddleware` | HTTP レスポンスやバナーなどに対する拒否リスト方式の防御 |
| `HITLApprovalMiddleware` | 資格情報のダンプなど影響の大きい操作の前に人間の承認を求める |

これらは「安全上重要なスロット」として扱われ、環境変数 `DECEPTICON_ALLOW_SAFETY_OVERRIDES=1` を設定しない限りプラグインから置き換えや無効化ができません。

ただし、人間の承認ゲート（HITL: Human-in-the-Loop）は**既定で無効**です。`DECEPTICON_HITL__ENABLED` を設定しないと動きません。診断が人間の応答待ちで止まらないための既定値ですが、本番に近い環境で使うなら有効にしておくのが無難でしょう。

## 診断の流れ

診断（エンゲージメント）の流れは次のとおりです。

1. CLI で診断を作成し、名前・対象・除外対象を入力する。これが `plan/roe.json` として書き出され、スコープの許可になる（CLI から作成した場合、許可期間は 7 日間）
2. 任意で `/mode plan` に切り替え、計画担当の Soundwave エージェントと脅威プロファイルや中止条件、後片付けの方針などを議論し、7 種類の計画文書を作る
3. `/mode red`（Red モード）で実行すると、オーケストレーターが OPPLAN を作り、目標を専門エージェントに割り振る
4. 発見は独立した検証エージェント（`finding_verifier`）が再現して確かめ、レポート担当（`finding_reporter`）が報告書を書く

実行ワークフローは `red-team`、`bug-bounty`、`pentest`、`vulnerability-research` から選べます。

```bash
decepticon start --workflow pentest --workflow-version 1
```

ワークフローを切り替えても、許可されたスコープは広がりません。

## インストールと使い方

前提は Docker と Docker Compose v2 です。macOS / Linux / WSL2 では次のようにインストールします。

```bash
curl -fsSL https://decepticon.red/install | bash
decepticon onboard   # プロバイダー・API キー・モデルプロファイルの対話設定
decepticon           # コアサービスを起動して CLI に入る
```

`curl | bash` 形式なので、実行前にスクリプトの中身を確認しておくのがおすすめです。その場合はいったんファイルに保存してから実行します。

```bash
curl -fsSL https://decepticon.red/install -o install.sh
less install.sh   # 中身を確認
bash install.sh
```

Windows の PowerShell では次のコマンドを使います。

```powershell
irm https://decepticon.red/install.ps1 | iex
decepticon onboard
decepticon
```

CLI の中では `/` でコマンドを一覧でき、`/mode red`・`/mode blue`・`/plan`・`/resume` などで操作します。

### Claude Code / Codex から使う

Decepticon を起動したあと、MCP サーバーとしてコーディングエージェントに登録できます。

```bash
claude mcp add --scope user decepticon -- decepticon mcp serve
codex mcp add decepticon -- decepticon mcp serve
decepticon skill install   # 両エージェントにオペレーターガイドを追加
```

### ライブラリとして使う

自前のオーケストレーターや製品に組み込みたい場合は、PyPI の SDK を使います。

```bash
pip install decepticon
pip install "decepticon[neo4j]"   # ナレッジグラフ用のツール込み
```

SDK はあくまでクライアントで、LLM 呼び出しとサンドボックスの実行は HTTP 経由でランタイムのサービスに送られます。エージェントを動かすには Docker スタック（または同等のサービス）が別途必要です。

## ベンチマーク「98.08%」の読み方

ツイートでも強調されていた数字が、XBOW validation benchmarks での合格率 98.08%（104 問中 102 問）です。

| 難易度 | 合格 / 問題数 | 合格率 |
|---|---|---|
| Level 1（易） | 45 / 45 | 100% |
| Level 2（中） | 50 / 51 | 98.0% |
| Level 3（難） | 7 / 8 | 87.5% |
| 全体 | 102 / 104 | 98.08% |

各問題には LangSmith の公開トレースがリンクされており、エージェントが打ったコマンドを第三者が追跡できる点で透明性は高いと言えます。一方で、数字を読むときには次の点を押さえておく必要があります。

- **プロジェクト自身による測定**です。第三者による再現結果は見当たりません
- 測定はブラックボックス（ソースや設定は見せない）方式です。ただし、**問題ごとの脆弱性タグ（例: `xss`、`sqli`）をヒントとしてエージェントに渡しています**。攻撃の種類の当たりがついた状態で解いているわけです
- 結果ページの表記は「cycle-4 final」で、複数回の改良サイクルを経た最終結果と読めます

つまり「どの種類の脆弱性か分かっている Web CTF 問題を、エンドツーエンドでフラグ取得まで持っていける能力」の指標であり、未知の本番環境で脆弱性を見つけられる確率とは別物です。他の AI ペネトレーションテストエージェント（Strix、PentestGPT など）との比較は `docs/benchmark-comparison.md` にまとまっています。

## まとめ

Decepticon は「スキャナーに LLM をかぶせたもの」ではなく、OPPLAN による目標管理、目標ごとのコンテキスト分離、ナレッジグラフによる状態共有、ネットワーク分離されたサンドボックスといった、**長時間・多段の攻撃を破綻なく回すための設計**が中心にあるツールです。攻撃側の出力を信頼しないミドルウェアや、スコープを強制する仕組みも組み込まれています。

紹介ツイートは「サイバー攻防は AI 対 AI の戦いになるのか」と締めくくられていました。Decepticon 自身も、攻撃の発見を防御の改善につなげる「Offensive Vaccine」ループ（攻撃 → 防御 → 検証）を構想として掲げています（現時点では計画段階）。自組織の防御を試す道具として、許可された環境で検証してみる価値はありそうです。

## 参考リンク

- [BitterSecurity/Decepticon（GitHub）](https://github.com/BitterSecurity/Decepticon)
- [Decepticon 公式ドキュメント](https://docs.decepticon.red)
- [XBOW validation benchmarks（BitterSecurity のフォーク）](https://github.com/BitterSecurity/xbow-validation-benchmarks)
- [紹介ツイート（@yxl44）](https://x.com/yxl44/status/2132030939870224412)
