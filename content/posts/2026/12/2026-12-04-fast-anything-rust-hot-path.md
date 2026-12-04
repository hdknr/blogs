---
title: "fast-anything：遅い 5% だけを Rust に移植し、記録した実呼び出しで同じ結果を証明する"
date: 2026-12-04
lastmod: 2026-12-04
slug: "fast-anything-rust-hot-path"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7405182765"
categories: ["AI/LLM"]
tags: ["rust", "パフォーマンス", "claude-code", "python", "Codex"]
---

## はじめに

「遅いなら Rust で書き直せ」はよく聞く冗談ですが、アプリ全体を書き直すのは現実的ではありません。実行時間の大半はたいてい少数の関数に集中しているので、そこだけ速くすれば十分なことがほとんどです。

[fast-anything](https://github.com/EL4CTEO/fast-anything) は、この考え方をそのままツールにしたものです。キャッチコピーは **"Don't rewrite it in Rust. Rewrite the 5% that's slow."**（Rust で書き直すな。遅い 5% だけ書き直せ）。プロファイルで重い関数を見つけ、**その関数だけ**を Claude Code や Codex などのコーディングエージェントに Rust へ移植させます。そのうえで、実際に記録した呼び出しを再生し、元の関数と同じ結果を返すことを確かめてから差し替えます。

X の紹介投稿で「コマンド 1 つで 116 倍速」とされて話題になっていたので、README と実装を読んで仕組みを整理します（2026 年 12 月 4 日時点、最新リリースは v1.5.1）。

## 用語の整理

| 用語 | 意味 |
|---|---|
| ホットパス（hot path） | 実行時間の大部分を占めるコード経路。fast-anything では「重い関数」 |
| 移植（port） | 関数 1 つを Rust で書き直したもの。`.fast/ports/<id>/` に Rust crate として置かれる |
| crate | Rust のパッケージの単位。ライブラリとしてビルドされ、元の言語から呼び出される |
| 記録（recording） | アプリを実際に動かしたときの関数の引数と戻り値。検証の正解データになる |
| 再生（replay） | 記録した引数を Rust 版に渡し、戻り値が元の関数と一致するかを比べること |
| A/A ノイズ | 同じプログラムを 2 回計測したときのばらつき。速度差がノイズ以上かを判断する基準 |
| PyO3 / napi-rs | Rust から Python / Node.js の拡張モジュールを作るためのライブラリ |
| FFI | Foreign Function Interface。ある言語から別の言語で書かれた関数を呼ぶ仕組み |

## 全体の流れ

![fast-anything の処理の流れ。scan でアプリを実行して関数を時間と移植しやすさで順位付けし、port で実際の呼び出しを最大 500 件記録して Rust の雛形と TASK.md を生成する。コーディングエージェントがその 1 関数だけを Rust で書き、verify が記録した呼び出しと境界値を再生して元の関数と突き合わせる。全件一致すれば enable で Rust 版に切り替えて bench で計測し、不一致ならエージェントが失敗した呼び出しを読んで直す。記録の 5 件に 1 件はエージェントに見せず、戻すときは fast-anything disable を使う](/blogs/images/fast-anything-workflow.png)

ポイントは役割分担です。fast-anything の CLI は「計測・記録・ビルド・検証・差し替え」だけを受け持ち、Rust のコードを書くのはエージェントです。同梱のスキル定義にも "The `fast-anything` CLI measures, records, builds, checks and swaps. You write the Rust." と書かれています。エージェントの出力を信用するのではなく、記録した実データとの突き合わせで合否を決める構造になっています。

## インストール

npm か cargo で入れます。

```sh
npm i -g @el4cteo/fast-anything
# または
cargo install fast-anything
```

スキャンにはアプリ自体のランタイムだけがあればよく、移植（ビルド）には Rust（[rustup](https://rustup.rs)）が必要です。揃っているかは `doctor` で確認できます。

```sh
fast-anything doctor
```

## 使い方

### 一気に回す

普段アプリを起動するコマンドを `--` の後ろに付けて `go` を実行します。

```sh
fast-anything go --agent claude -- python app.py
```

`--agent` には `claude`、`codex`、または標準入力でプロンプトを受け取る任意のコマンドを指定できます。起動コマンドは `node app.ts`、`go run .`、`gradle run`、`dotnet run` など言語に合わせて置き換えます。

### 1 段ずつ回す

各段階を個別に実行することもできます。

| コマンド | 内容 |
|---|---|
| `scan [--] <cmd>` | アプリをプロファイルし、関数を実行時間と移植しやすさで順位付けする |
| `port [id]` | 実際の呼び出しを記録し、関数 1 つ分の Rust crate とエージェント向けの指示書 `TASK.md` を作る |
| `verify` | 移植をビルドし、記録したすべての呼び出しを再生する |
| `enable` / `disable` | Rust 版に切り替える／元に戻す |
| `bench` | アプリ全体を元の版と Rust 版で計測する（A/A ノイズの対照つき） |
| `report` | PR に貼れる Markdown と SVG カードを出力する |
| `status` / `doctor` | 進捗の確認／インストール状況の確認 |
| `languages` | 対応言語と、この環境に入っているもの、今後の予定を表示する |

サーバーや GUI アプリは `scan --duration 30` のように計測時間を指定します。`--calibrate` でプロファイラ自体のオーバーヘッドを測り、`--explain` で実行せずに設定だけ確認できます。主要なコマンドは `--json` で機械可読な出力も返せます。

スキル定義では、`scan` の結果から「port it」と表示された最上位の関数を選び、**実行時間の 2% 未満の関数は移植しない**（移植しても体感差が出ない）よう指示しています。また、テストスイートではなく代表的な実ワークロードで計測するように、とも書かれています。

移植対象には、**移植できる範囲でいちばん外側のループ**が選ばれます。Rust の呼び出しを何百万回も繰り返すのではなく、1 回だけ Rust に入って中で回すことで、言語の境界をまたぐコストを減らすためです。

### 移植できる関数の条件

移植できるのは、**トップレベルに定義された決定的な関数（同じ入力に必ず同じ出力を返す関数）で、数値・文字列・リスト・マップ・配列といった素朴なデータを受け取るもの**に限られます。I/O、乱数、グローバル変数を使う関数や、エントリスクリプトに直接書かれた関数は対象外で、`scan` がその理由を表示します。純粋なロジックを別モジュールに切り出せば対象になる場合がある、というのがスキル定義の助言です。

## 「同じ結果」をどう証明するか

README の見出しは "Proof, not vibes"（雰囲気ではなく証明）です。検証の仕組みは次のとおりです。

- 移植した関数は、**最大 500 件の実際の呼び出し**に加え、NaN・±無限大・-0.0・空入力・非 ASCII 文字列・大きめの入力といった境界値で再生される。境界値の正解は元の関数が返した値
- **記録の 5 件に 1 件はエージェントに見せない**。見せた入力だけを特別扱いする「答えの丸暗記」を防ぐため
- すべてのケースが一致するまで有効化されない。**1 呼び出しあたり遅くなった移植も無効のまま**
- `FAST_ANYTHING_DISABLE=1` を付ければいつでも元の実装で動く

エージェント向けのスキル定義にも、「同じ意味」を保つために元の関数と合わせるべき点として次の注意が並んでいます。

- Unicode をコードポイント単位で扱う（JavaScript は UTF-16 単位で比較する）
- 整数の範囲
- 浮動小数点の演算順序
- エラー時の振る舞い

検証が失敗したら失敗した呼び出しを読んで直し、**記録そのものは決して書き換えない**ことも明記されています。

なお、`port` は記録した実際の引数と戻り値を `TASK.md` に含めることがあります。スキル定義は、ワークロードに機密データが含まれる場合は合成データや匿名化したデータで記録するよう注意しています。エージェントに渡る情報なので、業務データで試すときは気を付けたいところです。

## 差し替えの仕組みと戻し方

X の紹介投稿では「元のプロジェクトには手を入れない」とされていましたが、正確には**元の関数の本体は残したまま、そのモジュールの末尾に差し替え用のブロックを追記**します（Python で `if __name__ == "__main__":` を持つモジュールでは、その手前に挿入されます）。Python の場合、追記されるブロックは次のコメントで始まります。

```python
# Uses the verified Rust port. FAST_ANYTHING_DISABLE=1 runs the Python above instead.
# Undo with:  fast-anything disable <id>
```

つまり、次の 3 点が成り立ちます。

- ソースファイルには差分が出る
- 元の実装は消えずに残る
- `FAST_ANYTHING_DISABLE=1` で元の版を動かせ、`fast-anything disable <id>` で追記ブロックごと取り除ける

スキル定義も「元の関数は編集するな。モジュールに追記したブロックが差し替えを行う」と指示しています。PR でレビューする際は、この追記ブロックと `.fast/ports/` 以下の Rust crate が差分になる、と考えておくとよいでしょう。

## 対応言語

| 言語 | 実行方法 |
|---|---|
| Python 3.10+ | `python app.py`（PyO3） |
| JavaScript / TypeScript | `node` 22+、`bun`、`deno run -A`（napi-rs） |
| Ruby 3.3+ | `ruby app.rb` |
| Java 22+ | `java App.java`、Maven、Gradle |
| Kotlin/JVM | Gradle、JDK 22+ |
| Go 1.22+ | `go run .` |
| PHP 8.1+ | `php app.php`（FFI 拡張） |
| C / C++ | gcc、clang、icx/icpx |
| C# / .NET 8+ | `dotnet run -c Release` |
| R 4.0+ | `Rscript app.R` |
| PowerShell 7+ / Windows PowerShell 5.1 | `pwsh app.ps1` など |

Python と JavaScript / TypeScript はネイティブバインディング、それ以外は C の入口 1 つを経由して Rust 版を呼びます。

Android アプリは `scan --android <パッケージ名>` で端末上のプロファイルによる順位付けだけができ、移植はしません（Android のプロファイラ simpleperf を、端末をつなぐデバッグ用ツール adb 経由で使います）。

## ベンチマーク結果と読み方

README には、i5-10500（12 スレッド）/ Windows 11 での実測値が載っています（C と C++ は GitHub Actions の Linux ランナー）。題材の多くは「あいまい一致による重複除去（fuzzy dedupe）」です。

| アプリ | 移植前 | 移植後 | 倍率 |
|---|---|---|---|
| Python fuzzy dedupe | 4.91s | 42ms | 116 倍 |
| PHP fuzzy dedupe | 2.94s | 53ms | 55 倍 |
| Go fuzzy dedupe | 3.02s | 144ms | 21 倍 |
| TypeScript fuzzy dedupe | 3.11s | 155ms | 20 倍 |
| Ruby fuzzy dedupe | 3.13s | 228ms | 14 倍 |
| C mandelbrot | 431ms | 127ms | 3.4 倍 |
| Java fuzzy dedupe | 3.50s | 1.18s | 3 倍 |
| C++ fuzzy dedupe | 3.02s | 1.09s | 2.7 倍 |

表は抜粋で、PowerShell と C# の結果は README を参照してください。Java は関数単体では 11 倍速くなっており、全体の倍率が小さいのは残りの時間が JVM の起動にかかっているためです。

数字を読むときの注意点が 2 つあります。

1. **生成される移植はマルチスレッド**（`available_parallelism` を使う）なので、アプリ全体の速度向上率はマシンのスレッド数に比例して変わります。
   README 自身が、16 スレッドの i7-11700 で Python の例を再現したところ 5.23s → 16ms（337 倍）になったという報告を併記しています。つまり倍率の一部は「言語の差」ではなく「並列化の有無」によるものです。
2. 題材は CPU を使い切る純粋計算です。C や C++ のようにもともと速い言語では倍率が小さくなります。I/O 待ちが支配的なアプリでは、そもそも移植対象の関数が見つからないはずです。

「116 倍」は条件のそろったベストケースとして受け取り、自分のアプリでは `bench` の A/A ノイズつき計測で確かめる、というのが妥当な使い方でしょう。

## エージェントからの使い方

Claude Code のプラグイン、Codex のプラグイン、MCP サーバー、エージェント向けスキルとして提供されています。

Claude Code のプラグインとして入れる場合は、Claude Code のチャット欄で次のスラッシュコマンドを実行します。

```text
/plugin marketplace add EL4CTEO/fast-anything
/plugin install fast-anything@fast-anything
```

Codex のプラグインと、Claude Code に MCP サーバーとして登録する場合はシェルで実行します。

```sh
# Codex
codex plugin marketplace add EL4CTEO/fast-anything

# Claude Code に MCP サーバーとして登録
claude mcp add fast-anything -- fast-anything mcp
```

ほかの MCP クライアントでは、サーバーの起動コマンドとして `fast-anything mcp` を登録します。MCP サーバーは `fast_scan`、`fast_port`、`fast_verify`、`fast_enable`、`fast_disable`、`fast_bench`、`fast_report`、`fast_status`、`fast_languages`、`fast_doctor` の 10 個のツールを公開します。

エージェントに「この Python を速くして」と頼むと、スキルに書かれたループ（scan → port → Rust を書く → verify → enable → bench → report）に沿って進みます。最後に、アプリ全体と 1 呼び出しあたりの速度向上率、そして戻し方を報告します。

## まとめ

- fast-anything は、重い関数だけをエージェントに Rust へ移植させ、実際に記録した呼び出しの再生で「同じ結果」を確かめてから差し替えるツール
- 検証は最大 500 件の実呼び出しと境界値、エージェントに見せない保留データ（5 件に 1 件）、遅くなった移植の自動無効化で構成される
- 差し替えは元の関数を残したままモジュール末尾にブロックを追記する方式で、`disable` や環境変数ですぐ戻せる
- 対象は決定的で素朴なデータを扱うトップレベル関数に限られ、I/O やグローバル状態に依存するコードは移植できない
- ベンチマークの倍率は並列化とマシンのスレッド数に強く依存するので、自分の環境で `bench` を使って測るのが前提

「エージェントに書かせたコードをどう信用するか」に対して、テストを書かせるのではなく**元の実装そのものをオラクル（正解の出どころ）にする**という答えを出している点が、このツールのいちばん面白いところだと思います。
