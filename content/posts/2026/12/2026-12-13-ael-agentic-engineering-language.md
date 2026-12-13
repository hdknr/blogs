---
title: "AEL（Agentic Engineering Language）とは？ 仕様とコードのズレを ael check で機械検査する"
date: 2026-12-13
lastmod: 2026-12-13
slug: "ael-agentic-engineering-language"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/897#issuecomment-7668080085"
categories: ["AI/LLM"]
tags: ["AEL", "仕様駆動開発", "SDD", "AIエージェント", "claude-code"]
---

## はじめに

仕様駆動開発（SDD）で AI エージェントにコードを書かせていると、いずれ「仕様とコードがズレている」状態にぶつかります。仕様は Markdown の文章で、コードはエージェントが書き換え続けます。そのため、両者が揃っているかを確かめる手段は、レビューする人の目しかありません。

2026 年 12 月に公開された **AEL（Agentic Engineering Language）** は、このズレを機械で検査するための言語とツールです。X では kaito（[@cu30rry_](https://x.com/cu30rry_/status/2131316055976911052)）さんが「SDD や 仕様書ベースの開発するなら、AEL（Agentic Engineering Language）は今すぐ入れてくれ！」と紹介し、SDD の完成形の一つと評しています。

この記事では、公式サイト [ael.sh](https://ael.sh/) のドキュメントをもとに、AEL の考え方・仕様の書き方・CLI・エージェントとの連携・限界を整理します。

## 用語とプロダクト

| 用語 | 意味 |
|---|---|
| AEL | Agentic Engineering Language。コードベースの意図・アーキテクチャ・振る舞い・判断の理由を、型付きの仕様として書く言語と、それを検査する CLI（`ael`） |
| KCL | 設定・ポリシー記述用の言語（[kcl-lang.io](https://kcl-lang.io)）。AEL の仕様は KCL のファイル（`.k`）として書く |
| `.ael/` | リポジトリ直下に置く仕様のディレクトリ。コードと一緒にバージョン管理する |
| エンティティ | 仕様の構成要素。Requirement・Component・Decision など 13 種類 |
| `impl.Bind` | エンティティとコード（ファイルの glob、AST のシンボルなど）を結びつける記述 |
| `ael check` | 仕様とコードの整合を検査するコマンド。LLM を呼ばずオフラインで動く |
| `ael contract` | 編集しようとしているファイルが守るべき制約（契約）を表示するコマンド |

## AEL とは

公式サイトは AEL を次のように説明しています。

> An open, machine-checked representation of a codebase's intent, architecture, behavior, and reasoning—versioned alongside the code under `.ael/` as a typed KCL overlay.

つまり、コードベースの **意図・アーキテクチャ・振る舞い・判断の理由** を、機械が検査できる形で書き、コードと一緒に `.ael/` に置く、というものです。リポジトリは [0xff-ai/ael](https://github.com/0xff-ai/ael)、ライセンスは Apache-2.0 です。

ポイントは、仕様を「読み物」ではなく「コードに紐づいた型付きのデータ」にしていることです。仕様のエンティティを、それを実装するファイルや関数に結びつけておけば、`ael check` が「仕様にはこう書いてあるのに、コードはそうなっていない」を **エラーとして** 報告できます。検査は LLM を呼ばずにオフラインで行われるので、結果は毎回同じです。

![AEL の仕組みを示す図。.ael ディレクトリに KCL で書いた仕様（Requirement、Component、Decision などのエンティティ）が impl.Bind でソースコードのファイルやシンボルに結びつけられ、ael check が両者を照合して食い違いをエラーとして報告する。AI エージェントは編集前に ael contract でそのファイルが守るべき制約を確認する](/blogs/images/ael-agentic-engineering-language-overview.png)

## 13 種類のエンティティ

AEL の仕様は、4 つの領域に分かれた 13 種類のエンティティで書きます。

| 領域 | エンティティ |
|---|---|
| Intent（意図） | Requirement, Constraint, Invariant, Measure |
| Architecture（構造） | Component, Interface, State |
| Behavior（振る舞い） | Operation, Flow, Config |
| Reasoning（判断の理由） | Decision, Tradeoff, Assumption |

Reasoning の領域があるのが特徴的です。

- `Decision`：その決定が何を縛るか（`governs`）と理由（`rationale`）が必須。退けた案（`rejected_alternatives`）も書ける
- `Tradeoff`：「良くなる側」と「悪くなる側」を含む、少なくとも 2 つの側面（`sides`）を持つ
- `Assumption`：前提が崩れたときに何が起きるか（`if_broken`）が必須

「なぜこの構造なのか」が仕様に残るので、後からコードを触るエージェントが、理由を知らないまま設計を崩すことを防ぎやすくなります。

また、`Invariant` と `Constraint` には適用範囲（`scope`）が必須です。安全性やセキュリティに関わる不変条件は、それを確かめるテストを `impl.Bind` の `verified_by` で結びつけておかないと、lint の警告（`lint/unverified-invariant`）が出ます。

## 仕様の書き方

公式ドキュメントの例を見てみます。「ストレージ層は HTTP 層より下に置き、HTTP 層に依存してはならない」という設計判断を書いたものです。`.ael/` 配下の `.k` ファイルに書く抜粋で、import 文などは省いています（KCL は Python に似た構文なので、ここでは Python のハイライトで表示しています）。

```python
ael.Decision("storage_below_http") {
    title = "Storage stays below HTTP"
    governs = [ref.component("storage")]
}

ael.Component("storage") {
    forbids = [ael.Forbid(ref.component("http")) {
        per = [ref.decision("storage_below_http")]
    }]
}
```

`Component("storage")` は `http` を禁止（`forbids`）し、その根拠として `Decision` を参照しています。次に、各コンポーネントを実際のコードに結びつけます。

```python
impl.Bind(ref.component("storage")) { owns = [impl.glob("src/storage/**")] }
impl.Bind(ref.component("http")) { owns = [impl.glob("src/http/**")] }
```

これで `src/storage/` 配下のコードが `src/http/` の何かを import すると、`ael check` が違反として報告します。

コードとの結びつけ方（アンカー）は 4 種類あります。

- **glob**：`impl.glob("src/storage/**")` のようなファイルパターン
- **symbol**：`impl.symbol(...)` で指定する AST 上のシンボル（Tree-sitter で解析）
- **label**：コード中のコメント `// @ael-label <tag>`（Python は `# @ael-label <tag>`）で囲んだ範囲
- **file**：ファイル単位

シンボル単位の解析は言語ごとに成熟度が異なります。Rust と TypeScript/JavaScript は実戦で使われている段階（"battle-tested"）、C は実用可能（"usable"）、Python と Go は実験的（"experimental"）です。glob・file・label によるアーキテクチャの検査は言語を問わず使えます。

## 主な CLI コマンド

インストールは npm か、シェルのインストーラーで行います（macOS・Linux 対応）。

```bash
npm install -g @0xff-ai/ael
# または
curl -fsSL https://ael.sh | sh
```

新しいリポジトリなら、`ael init` で `.ael/` を作り、仕様を書いて `ael check` を通すのが最小の流れです（`ael setup` はこれに加えて、エージェント向けスキルの導入までまとめて行います）。よく使うコマンドは次のとおりです。

| コマンド | 役割 |
|---|---|
| `ael setup` | リポジトリを走査して `.ael/kcl.mod` を作り、エージェント向けスキルを入れる |
| `ael init` | `.ael/` を作る（`--pack security` でセキュリティ用のパックを追加） |
| `ael check` | 境界・アンカー・検証・ロックを検査する。`--json` / `--sarif` などで出力形式を選べる |
| `ael contract <FILE>` | そのファイルの所有者・禁止された import・ロックされたコード・不変条件・検証を表示する |
| `ael inspect <ID>` | エンティティとその周辺を表示する（`--mermaid` で図にもできる） |
| `ael history <ID>` | エンティティに関わる決定・退けた案・変更・コミットをたどる |
| `ael diff` | 仕様のスナップショットを比較する。`--fail-on-breaking` で PR のゲートにできる |
| `ael lock` | シグネチャなどのハッシュを `.ael/ael.lock` に記録する |
| `ael serve` | ローカルで Workbench（Web UI）を起動する（既定は `127.0.0.1:5273`） |
| `ael hook install <target>` | Claude Code（`claude-code`）や Git の pre-commit（`git-pre-commit`）にフックを入れる |

既存のリポジトリに後から入れる（ブラウンフィールド）場合は、公式サイトで次の流れが示されています。

1. `ael scan` でリポジトリの事実を集める
2. `ael init` の後、仕様の下書きを書く
3. `ael reconcile` で、実際の import や Git の共変更（一緒に変更されがちなファイル）と照らし合わせる
4. `ael check --strict` を通す
5. `ael lock` で固める

公式の [ael-examples](https://github.com/0xff-ai/ael-examples) リポジトリには SQLite・Redis・Tokio・Preact の仕様例があり、[ael.sh/w/redis](https://ael.sh/w/redis) などで Workbench 上の可視化を見ることもできます。

## AI エージェントとの連携

AEL の名前に "Agentic" と付いているのは、エージェントが仕様を守りながらコードを書くことを前提に設計されているからです。

- **編集前の契約確認**：エージェントはファイルを編集する前に `ael contract <file>` を実行し、そのファイルが守るべき制約を把握します
- **Claude Code との統合**：`ael hook install claude-code` で `.claude/skills/ael/SKILL.md` にスキルが入り、Claude Code のフック（セッション開始時・ツール実行後・停止時）から `ael` が呼ばれます
- **Git の pre-commit**：`ael hook install git-pre-commit` で、ステージされた内容に対して `ael check` が走ります

もう一つ面白いのが、**仕様の書き換えを簡単には許さない** 仕組みです。コミット済みの `.ael/` は、検査にとって読み取り専用です。エージェントが仕様のほうを書き換えて検査を通そうとしても、`ael check` は終了コード 3 で失敗します。人が `--yes` や確認プロンプトで受け入れるまで通りません。「テストが落ちたらテストを直す」に相当するエージェントの抜け道を、仕様についても塞いでいるわけです。

## AEL が保証しないこと

README には限界もはっきり書かれています。

- テストは実行しない（`verified_by` で指定されたテストが存在するかを見るだけ）
- 文章で書いた部分（`statement` など）が正しいかは証明しない
- ロックするのはシグネチャで、関数の本体ではない
- 解析するのは静的な import だけ
- コードに結びつけていないものは検査されない

また、手元での「受け入れ」は自己申告にすぎないので、実際の強制力は CI（`ael check --yes --strict`）と、`.ael/` に CODEOWNERS を設定したレビューで持たせる、とされています。

kaito さんも次のように補足しています。人が書いた最初の仕様が検証可能かは、プロトタイプやコードで確かめる必要があります。テスト・E2E・形式検証・ランタイム検証は、AEL の上に重ねていくものです。AEL は「仕様とコードの構造が揃っていること」を守る層で、振る舞いの正しさは別の層で確かめる、という位置づけです。

## まとめ

- AEL は、意図・構造・振る舞い・判断の理由を KCL で型付きの仕様として書き、`.ael/` でコードと一緒に管理する
- `impl.Bind` で仕様をファイルやシンボルに結びつけ、`ael check` が LLM なしで食い違いを検出する
- エージェントは `ael contract` で編集前に制約を確認し、仕様の勝手な書き換えは検査で止まる
- テストの実行や本体の正しさの証明はしないので、テストや形式検証と組み合わせて使う

SDD の文脈では、仕様と実装のズレをどう見つけるかが課題でした（[仕様駆動開発（SDD）とは？](/blogs/posts/2026/11/spec-driven-development-overview/)）。AEL は、そのズレを「レビューで気づくもの」から「CI で落ちるもの」に変える試みと言えます。

## 参考

- [kaito（@cu30rry_）さんのポスト](https://x.com/cu30rry_/status/2131316055976911052)
- [AEL 公式サイト](https://ael.sh/) / [ドキュメント](https://ael.sh/docs/)
- [0xff-ai/ael（GitHub）](https://github.com/0xff-ai/ael)
- [0xff-ai/ael-examples（GitHub）](https://github.com/0xff-ai/ael-examples)
