---
title: "Rocq（旧 Coq）"
description: "Inria 発の定理証明支援系 Rocq（2025 年の 9.0 で Coq から改名）。証明はプログラム、検査は小さなカーネルの型検査という設計で、タクティクや AI が書いた証明も機械的に信頼できる。CompCert・四色定理の実績、Lean との違い、始め方"
date: 2026-12-11
lastmod: 2026-12-11
aliases: ["Rocq", "Coq", "The Rocq Prover", "Rocq Prover", "証明支援系", "proof assistant", "CIC", "帰納的構成の計算体系", "カリー＝ハワード対応", "ド・ブラウン基準", "de Bruijn criterion", "CompCert", "タクティク", "Extraction"]
related_posts:
  - "/posts/2026/12/rocq-prover-intro/"
  - "/posts/2026/12/formal-verification-all-cases-rocq/"
tags: ["Rocq", "Coq", "Lean", "形式手法", "定理証明"]
---

## 概要

**Rocq**（[rocq-prover.org](https://rocq-prover.org/)）は、数学の定理やプログラムの性質の証明を書き、その正しさを機械に検査させる定理証明支援系。1984 年に Inria で始まり、長く **Coq** の名で知られてきたが、2025 年 3 月の 9.0 で「The Rocq Prover」に改名された。

[形式手法](/blogs/wiki/concepts/formal-methods/)の道具の中では「無限の範囲での定理」を担当する。有限の状態を総当たりする [TLA+](/blogs/wiki/tools/tla-plus/) のモデル検査と違い、帰納法などで「すべての自然数」「任意の長さの入力」について成り立つことを示せる。代わりに、証明は人（または AI）が書く必要がある。

## 詳細

### 仕組み: タクティクが組み立て、カーネルだけが判定する

- **カリー＝ハワード対応**：命題は型、証明はその型を持つプログラム（証明項）。「証明が正しいか」は「型が合うか」になり、機械的に判定できる。土台の型理論は帰納的構成の計算体系（CIC）
- **タクティク**：`intros`・`induction`・`lia` などの命令で証明項を半自動で組み立てる。複雑でもよく、バグがあってもよい
- **カーネル**：最後に証明項を型検査する小さな中核。ここを通らなければ定理として登録されない

信頼が要るのはカーネルだけで、タクティク・自動化・AI は信頼しなくてよい。この設計を**ド・ブラウン基準（de Bruijn criterion）**と呼ぶ。Anthropic の研究で、Claude が書いた約 1.8 億行の証明を人が読まずに採用できたのはこのためである。

### 書き方の例

```coq
Theorem add_0_r : forall n : nat, n + 0 = n.
Proof.
  induction n as [| n' IH].
  - reflexivity.
  - simpl. rewrite IH. reflexivity.
Qed.
```

Rocq の `+` は左の引数で場合分けして定義されているため、`0 + n = n` は計算（`simpl`）だけで済むが、`n + 0 = n` には帰納法が要る。**定義の書き方が証明の難しさを決める**のが定理証明の特徴である。線形算術のような自明な部分は `lia` などの決定手続きに任せ、帰納法の骨組みだけを人が与える分担がよく使われる。

証明済みの関数は**抽出（Extraction）**で OCaml・Haskell・Scheme に書き出せる。ただし抽出器とその先のコンパイラはカーネルの検査の外にあり、信頼する部分に含まれる。

### Coq からの改名

名前は Inria の拠点 Rocquencourt にちなむ。コマンドとライブラリ名も変わった（旧来の書き方は当面動くが警告が出る）。

| 旧（Coq） | 新（Rocq 9.0 以降） |
|---|---|
| `coqc Foo.v` | `rocq compile Foo.v` |
| `coq_makefile` | `rocq makefile` |
| `From Coq Require Import ...` | `From Stdlib Require Import ...` |
| `Require Extraction.` | `From Corelib Require Extraction.` |

### 主な実績

- **CompCert**：検証済みの C コンパイラ。コンパイル後の機械語がソースの意味を保つことを証明
- **四色定理**（2005 年）と**ファイト・トンプソンの定理**（2012 年）：Georges Gonthier らが完全に形式化
- **ACM Software System Award**（2013 年）
- **Claude による大規模検証**（2026 年 10 月、Anthropic と Theorem 社）：123 のオープンソースライブラリについて「64 MB 未満のどの入力でもクラッシュしない」ことを、RISC-V と Linux プロセスの形式意味論の上で証明し、その過程で数百件のバグを見つけた

### Lean との違い

基本設計（依存型の型理論、カーネルが証明項を型検査）は [Lean](/blogs/wiki/tools/lean/) と同じで、違いは歴史・コミュニティ・重心にある。

| | Rocq | Lean 4 |
|---|---|---|
| 始まり | 1984 年、Inria | 2013 年、Microsoft Research |
| 主な強み | プログラム検証の蓄積（CompCert など） | 数学の形式化（Mathlib）、汎用言語としての使いやすさ |
| プログラムの実行 | 抽出して OCaml などで実行 | 直接コンパイルして実行 |
| 論理 | 標準ライブラリは構成的な論理が基本 | Mathlib は古典論理を積極的に使う |
| `+` の定義 | 左の引数で場合分け | 右の引数で場合分け（帰納法が要る側が逆） |

選び方の目安：数学の形式化や AI による定理証明を試すなら Lean、既存のプログラム検証の成果の上に積むなら Rocq。迷ったら使いたいライブラリと相談相手のいるほうを選ぶ。

### 始め方

- **インストール**：公式推奨は Rocq Platform。opam なら `opam init` のあと `opam repo add rocq-released https://rocq-prover.org/opam/released` → `opam install rocq-prover`。Docker イメージ `rocq/rocq-prover` もある
- **エディタ**：VS Code の [VsRocq](https://github.com/rocq-prover/vsrocq)、Emacs の [Proof General](https://proofgeneral.github.io)。ブラウザの [jsCoq](https://jscoq.github.io) は最新版への追従が遅れており、お試し用
- **教材**：[Software Foundations](https://softwarefoundations.cis.upenn.edu/) の第 1 巻 Logical Foundations

### 注意点

形式検証で保証されるのは「書いた定理について」だけである。定理（仕様）が意図とずれていれば証明が通っても意味がなく、Anthropic の研究でも仕様・意味論のモデル・検証の範囲は人が確かめる部分として残る。

## 関連ページ

- [形式手法（Formal Methods）](/blogs/wiki/concepts/formal-methods/) — 問いの形による道具の選び方と、検査器ごとの「違反なし」の意味
- [Lean 4（仕様記述言語として）](/blogs/wiki/tools/lean/) — 同じ設計の定理証明支援系。数学とプログラミング言語に重心
- [TLA+ と TLC](/blogs/wiki/tools/tla-plus/) — 有限の状態を総当たりするモデル検査器
- [SMT ソルバ（Z3）](/blogs/wiki/concepts/smt-solver/) — 有限の述語の反例を自動で探す
- [作る役と確かめる役の分離（maker-checker）](/blogs/wiki/concepts/maker-checker/) — 証明を書く AI と判定するカーネルを分ける構図
- [Claude Code](/blogs/wiki/tools/claude-code/) — 形式化や証明の作成を任せるエージェント

## ソース記事

- [Rocq（旧 Coq）とは？ 証明支援系の仕組みと書き方、Lean との違いを解説](/blogs/posts/2026/12/rocq-prover-intro/) — 2026-12-09
- [形式検証は「決めた範囲のすべての場合」を確かめる — Claude が 123 ライブラリの証明を書いた研究で学ぶ基本](/blogs/posts/2026/12/formal-verification-all-cases-rocq/) — 2026-12-09
