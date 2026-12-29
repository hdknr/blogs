---
title: "AEL（Agentic Engineering Language）"
description: "コードベースの意図・構造・振る舞い・判断の理由を KCL の型付き仕様として .ael/ に置き、コードとのズレを LLM なしの ael check で検出する言語と CLI"
date: 2026-12-16
lastmod: 2026-12-16
aliases: ["AEL", "Agentic Engineering Language", "ael check", "ael contract", "0xff-ai/ael", "ael.sh"]
related_posts:
  - "/posts/2026/12/ael-agentic-engineering-language/"
tags: ["AEL", "仕様駆動開発", "SDD", "AIエージェント", "claude-code"]
---

## 概要

AEL（Agentic Engineering Language）は 2026 年 12 月に公開された、仕様とコードのズレを機械で検査するための言語と CLI（`ael`）。リポジトリは 0xff-ai/ael（Apache-2.0）。コードベースの **意図・アーキテクチャ・振る舞い・判断の理由** を KCL（`.k`）で型付きの仕様として書き、コードと一緒に `.ael/` でバージョン管理する。仕様を読み物ではなく「コードに結びついたデータ」にすることで、[仕様駆動開発](/blogs/wiki/concepts/spec-driven-development/)の「仕様と実装がズレていく」問題を、レビューで気づくものから CI で落ちるものに変えようとしている。

## 詳細

### 13 種類のエンティティ

| 領域 | エンティティ |
|---|---|
| Intent（意図） | Requirement, Constraint, Invariant, Measure |
| Architecture（構造） | Component, Interface, State |
| Behavior（振る舞い） | Operation, Flow, Config |
| Reasoning（判断の理由） | Decision, Tradeoff, Assumption |

特徴は Reasoning 領域。`Decision` は何を縛るか（`governs`）と理由（`rationale`）が必須で退けた案も書ける。`Tradeoff` は良くなる側と悪くなる側を含む 2 つ以上の側面、`Assumption` は崩れたときの影響（`if_broken`）が必須。「なぜこの構造か」が残るので、後から触るエージェントが理由を知らずに設計を崩すのを防ぎやすい。`Invariant`・`Constraint` は適用範囲（`scope`）が必須で、安全性に関わる不変条件に検証テスト（`verified_by`）を結びつけていないと lint 警告が出る。

### コードへの結びつけ（`impl.Bind`）

エンティティを実装に結びつけるアンカーは 4 種類: **glob**（ファイルパターン）、**symbol**（Tree-sitter で解析する AST のシンボル）、**label**（`@ael-label` コメントで囲んだ範囲）、**file**。たとえば「storage コンポーネントは http を禁止する（根拠は Decision）」と書き、両者を `src/storage/**`・`src/http/**` に結びつければ、storage から http への import を `ael check` が違反として報告する。シンボル解析の成熟度は Rust・TypeScript/JavaScript が battle-tested、C が usable、Python・Go が experimental。glob・file・label による構造の検査は言語を問わない。

### 主な CLI

| コマンド | 役割 |
|---|---|
| `ael setup` / `ael init` | `.ael/` の作成（setup はエージェント向けスキルの導入まで） |
| `ael check` | 境界・アンカー・検証・ロックの検査。LLM を呼ばずオフラインで動き結果は毎回同じ。`--json` / `--sarif` |
| `ael contract <FILE>` | そのファイルの所有者・禁止 import・ロック・不変条件を表示 |
| `ael inspect` / `ael history` | エンティティの周辺（`--mermaid` で図）／決定と変更の履歴 |
| `ael diff --fail-on-breaking` | 仕様スナップショットの比較。PR のゲートに使える |
| `ael lock` | シグネチャのハッシュを `.ael/ael.lock` に記録 |
| `ael serve` | ローカルで Workbench（Web UI）を起動 |
| `ael hook install` | `claude-code` や `git-pre-commit` にフックを入れる |

既存リポジトリへの導入は `ael scan`（事実の収集）→ `ael init` と下書き → `ael reconcile`（実際の import や Git の共変更と照合）→ `ael check --strict` → `ael lock` の順。

### エージェントとの連携

- 編集前に `ael contract <file>` で守るべき制約を確認させる
- `ael hook install claude-code` でスキルが入り、[Claude Code の Hooks](/blogs/wiki/concepts/claude-code-hooks/)（セッション開始・ツール実行後・停止時）から `ael` が呼ばれる
- **仕様の書き換えで検査を通す抜け道を塞ぐ**: コミット済みの `.ael/` は検査にとって読み取り専用で、エージェントが仕様側を書き換えると `ael check` は終了コード 3 で失敗し、人が受け入れるまで通らない。「テストが落ちたらテストを直す」に相当する逃げ道を仕様についても閉じている

### 保証しないこと

テストは実行しない（存在を見るだけ）、文章部分の正しさは証明しない、ロックはシグネチャだけで本体は対象外、解析は静的 import のみ、結びつけていないものは検査されない。手元の「受け入れ」は自己申告なので、強制力は CI（`ael check --yes --strict`）と `.ael/` の CODEOWNERS レビューで持たせる。AEL は「仕様とコードの構造が揃っていること」を守る層で、振る舞いの正しさはテスト・E2E・[形式手法](/blogs/wiki/concepts/formal-methods/)・ランタイム検証を上に重ねて確かめる。

## 関連ページ

- [仕様駆動開発（SDD）](/blogs/wiki/concepts/spec-driven-development/) — AEL が補う「仕様とコードのズレ」の問題
- [ハーネスエンジニアリング](/blogs/wiki/concepts/harness-engineering/) — `ael check` は決定論的な柵の一つ
- [Claude Code Hooks](/blogs/wiki/concepts/claude-code-hooks/) — AEL を呼び出す経路
- [形式手法](/blogs/wiki/concepts/formal-methods/) — 振る舞いの正しさを確かめる別の層
- [Kiro](/blogs/wiki/tools/kiro/) / [GitHub Spec Kit](/blogs/wiki/tools/github-spec-kit/) — 文書ベースの SDD ツール

## ソース記事

- [AEL（Agentic Engineering Language）とは？ 仕様とコードのズレを ael check で機械検査する](/blogs/posts/2026/12/ael-agentic-engineering-language/) — 2026-12-13
