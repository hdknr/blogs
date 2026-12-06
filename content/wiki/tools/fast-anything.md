---
title: "fast-anything"
description: "プロファイルで見つけた重い関数だけをコーディングエージェントに Rust へ移植させ、記録した実呼び出しの再生で元の関数と同じ結果を返すことを確かめてから差し替える CLI。元の実装をオラクルにして AI が書いたコードを検証する"
date: 2026-12-06
lastmod: 2026-12-06
aliases: ["fast-anything", "@el4cteo/fast-anything", "Rewrite the 5% that's slow", "ホットパス移植"]
related_posts:
  - "/posts/2026/12/fast-anything-rust-hot-path/"
tags: ["rust", "パフォーマンス", "claude-code", "python", "Codex"]
---

## 概要

**fast-anything** は「Don't rewrite it in Rust. Rewrite the 5% that's slow.」を掲げる OSS の CLI。アプリを実行して重い関数を順位付けし、**その関数 1 つだけ**を Claude Code や Codex などのエージェントに Rust へ移植させる。移植版は、アプリを実際に動かして記録した呼び出しを再生し、元の関数と全件一致したときだけ有効になる。

役割分担がはっきりしていて、CLI は計測・記録・ビルド・検証・差し替えだけを受け持ち、Rust を書くのはエージェント。エージェントの出力を信用するのではなく、**元の実装そのものを正解の出どころ（オラクル）にして**合否を決める。

## 詳細

### 流れ

```sh
npm i -g @el4cteo/fast-anything   # または cargo install fast-anything
fast-anything doctor              # ランタイムと rustup の確認
fast-anything go --agent claude -- python app.py
```

`go` は次の段をまとめて回す。段ごとに実行することもできる。

| コマンド | 内容 |
|---|---|
| `scan [--] <cmd>` | プロファイルし、実行時間と移植しやすさで関数を順位付け（サーバーは `--duration 30`） |
| `port [id]` | 実呼び出しを最大 500 件記録し、Rust crate の雛形（`.fast/ports/<id>/`）と指示書 `TASK.md` を作る |
| `verify` | ビルドして記録と境界値を再生する |
| `enable` / `disable` | Rust 版に切り替える / 戻す |
| `bench` | アプリ全体を A/A ノイズの対照つきで計測 |
| `report` | PR に貼る Markdown と SVG カード |

`--agent` には `claude`・`codex`、または標準入力でプロンプトを受け取る任意のコマンドを渡せる。

### 何を移植するか

- 同梱のスキルは「実行時間の **2% 未満**の関数は移植しない」「テストスイートではなく代表的な実ワークロードで計測する」と指示する
- 選ばれるのは**移植できる範囲でいちばん外側のループ**。Rust を何百万回も呼ぶより、1 回入って中で回すほうが言語境界のコストが小さい
- 対象は**トップレベルの決定的な関数**で、数値・文字列・リスト・マップ・配列といった素朴なデータを受け取るもの。I/O・乱数・グローバル変数を使う関数やエントリスクリプト直書きの関数は除外され、`scan` が理由を出す。純粋なロジックを別モジュールに切り出すと対象になることがある

### 同じ結果の証明（Proof, not vibes）

- 最大 500 件の実呼び出しに加え、NaN・±無限大・-0.0・空入力・非 ASCII・大きめの入力の境界値を再生する。境界値の正解も元の関数が返した値
- **記録の 5 件に 1 件はエージェントに見せない**。見せた入力だけ特別扱いする丸暗記を防ぐ保留データ
- 全件一致まで有効にならず、1 呼び出しあたり遅くなった移植も無効のまま
- エージェントへの注意点として、Unicode をコードポイント単位で扱う（JavaScript は UTF-16）、整数の範囲、浮動小数点の演算順序、エラー時の振る舞いを元に合わせる。失敗したら呼び出しを読んで直し、**記録は書き換えない**
- `TASK.md` に実際の引数と戻り値が入ることがあるので、機密を含むワークロードは合成・匿名化データで記録する

### 差し替えと戻し方

「元のプロジェクトに手を入れない」わけではない。元の関数本体は残したまま、**モジュール末尾に差し替えブロックを追記**する（Python で `if __name__ == "__main__":` があればその手前）。

- ソースに差分が出る（追記ブロックと `.fast/ports/` の crate がレビュー対象）
- `FAST_ANYTHING_DISABLE=1` で元の実装で動き、`fast-anything disable <id>` でブロックごと消える

### 対応言語

Python 3.10+（PyO3）と JavaScript / TypeScript（napi-rs。node 22+・bun・deno）はネイティブバインディング、Ruby・Java / Kotlin（JDK 22+）・Go・PHP（FFI）・C / C++・C#（.NET 8+）・R・PowerShell は C の入口 1 つを経由する。Android は `scan --android <パッケージ名>` で順位付けだけ（simpleperf を adb 経由で使う）。

### ベンチマークの読み方

README の「Python fuzzy dedupe 4.91s → 42ms（116 倍）」は条件のそろったベストケース。

- 生成される移植は**マルチスレッド**なので、倍率はマシンのスレッド数で変わる（16 スレッドでは 337 倍の報告）。倍率の一部は言語ではなく並列化の差
- 題材は CPU を使い切る純粋計算。C / C++ のようにもともと速い言語では 2〜3 倍程度、I/O 待ちが支配的なアプリでは移植対象が見つからないはず
- Java は関数単体で 11 倍でも全体は 3 倍。残りは JVM の起動時間
- 自分のアプリでは `bench` の A/A ノイズつき計測で確かめる

### エージェントからの使い方

Claude Code では `/plugin marketplace add EL4CTEO/fast-anything` → `/plugin install fast-anything@fast-anything`、MCP サーバーとしては `claude mcp add fast-anything -- fast-anything mcp`（`fast_scan`・`fast_port`・`fast_verify` など 10 ツール）。Codex にもプラグインがある。「この Python を速くして」と頼むと、スキルのループ（scan → port → Rust を書く → verify → enable → bench → report）に沿って進み、最後に速度向上率と戻し方を報告する。

### 位置づけ

AI が書いたコードの信頼を「テストを書かせる」ではなく「既存実装との差分テスト」で担保する方式で、[陽性対照](/blogs/wiki/concepts/positive-control/) や [作る役と確かめる役の分離](/blogs/wiki/concepts/maker-checker/) と同じく、検証の主体をエージェントの外に置いている。保留データで丸暗記を防ぐ考え方は機械学習の検証データと同じ。

## 関連ページ

- [Claude Code](/blogs/wiki/tools/claude-code/) — プラグインとして組み込むエージェント
- [作る役と確かめる役の分離（maker-checker）](/blogs/wiki/concepts/maker-checker/) — 書く役と判定する役を分ける
- [陽性対照（ポジティブコントロール）](/blogs/wiki/concepts/positive-control/) — 検査が本当に効いているかを確かめる
- [ミューテーションテスト（mutation harness）](/blogs/wiki/concepts/mutation-testing/) — テストの判別力を測る別の手段
- [AI エージェントにリファクタさせる時の完了の定義](/blogs/wiki/concepts/ai-refactor-completion-boundary/) — 振る舞いを変えないことの検証境界

## ソース記事

- [fast-anything：遅い 5% だけを Rust に移植し、記録した実呼び出しで同じ結果を証明する](/blogs/posts/2026/12/fast-anything-rust-hot-path/) — 2026-12-04
