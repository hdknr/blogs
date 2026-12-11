---
title: "Rocq（旧 Coq）とは？ 証明支援系の仕組みと書き方、Lean との違いを解説"
date: 2026-12-09
lastmod: 2026-12-09
slug: "rocq-prover-intro"
draft: false
categories: ["ツール/開発環境"]
tags: ["Rocq", "Coq", "Lean", "形式手法", "定理証明"]
---

## はじめに

Rocq（ロック）は、数学の定理やプログラムの性質を厳密に証明し、その証明が正しいかを機械に確かめさせる道具です。こうした道具を**定理証明支援系**（証明支援系、proof assistant）と呼びます。以前は **Coq** という名前で、2025 年 3 月にリリースされた 9.0 から「The Rocq Prover」に改名されました。

Rocq は、小さなカーネルだけを信頼すればよい設計です。そのため、AI が書いた大量の証明でも機械的に検査できます。2026 年 10 月、Anthropic は Claude に Rocq の証明を書かせる研究（[LLMs are making formal software verification feasible at a much larger scale](https://www.anthropic.com/research/formal-verification)）を公開しました。123 のオープンソースライブラリについて「64 MB 未満のどの入力でもクラッシュしない」ことを、合計約 1.8 億行の証明で示したものです。AI が証明を書く時代になり、Rocq のような道具が改めて注目されています。

この記事は、プログラミングの経験はあるが定理証明は初めて、という人を想定し、次の順で Rocq を解説します。

1. Rocq の成り立ちと Coq からの改名
2. 仕組み（カーネル・タクティク・カリー＝ハワード対応）
3. 実際の書き方（定義・計算・証明・抽出）
4. 主な実績
5. Lean との違い
6. AI との関係
7. 始め方

## 登場する用語

| 用語 | 意味 |
|---|---|
| 定理証明支援系 | 定理と証明を書き、証明が正しいかを機械が検査する道具。Rocq や Lean が代表例 |
| カーネル | 証明を最終的に検査する、小さな中核部分。ここだけを信頼すればよい |
| タクティク | 証明を組み立てるための命令（`intros`・`induction` など）。カーネルの外で動く |
| 証明項 | タクティクが組み立てる、証明の実体。定理の型を持つプログラムになっている |
| 依存型 | 値に依存して決まる型。「長さ n のリスト」のように、型の中に値を書ける。これがあるので、命題を型として表せる |
| 帰納型 | 「ゼロ」と「次の数」のように、いくつかの作り方を並べて定義する型 |
| 構成の計算体系（CoC） | Rocq の出発点になった型理論。Calculus of Constructions の略 |
| 帰納的構成の計算体系（CIC） | CoC に帰納型を加えた型理論で、現在の Rocq の土台。Calculus of Inductive Constructions の略 |
| カリー＝ハワード対応 | 「命題 = 型」「証明 = プログラム」と見なせる、論理とプログラムの対応関係 |
| 決定手続き | ある種類の問題について、正しいかどうかを必ず自動で判定できる手順 |
| 構成的（直観主義的）論理 | 「存在する」と言うには実際に作って見せることを求める論理。排中律（P か P でないかのどちらか）を無条件には使わない |
| 抽出（Extraction） | 証明済みの関数を OCaml などのプログラムとして書き出す機能 |

## Rocq の成り立ち — Coq からの改名

Rocq の歴史は 1984 年にさかのぼります。フランスの国立研究所 Inria の Rocquencourt 拠点で、Thierry Coquand と Gérard Huet が「構成の計算体系（CoC）」の実装を始めました。1989 年ごろ、Coquand と Christine Paulin-Mohring が帰納的な定義を組み込み、現在の土台である「帰納的構成の計算体系（CIC）」になりました。

その後、名前は CoC から Coq に変わりました。開発者 Coquand の名前にかけたものです。そして 2025 年の 9.0 で、Inria の拠点名 Rocquencourt にちなむ「Rocq」に改名されました。

改名に伴い、コマンドやライブラリ名も変わっています。

| 旧（Coq） | 新（Rocq 9.0 以降） |
|---|---|
| `coqc Foo.v` | `rocq compile Foo.v` |
| `coq_makefile` | `rocq makefile` |
| `From Coq Require Import ...` | `From Stdlib Require Import ...` |

旧来の書き方も当面は動きますが、警告が出ます。

## Rocq の仕組み: タクティクが組み立て、カーネルだけが判定する

全体像は次の図のとおりです。人（または AI）が書いたタクティクから証明項が組み立てられ、それをカーネルが型検査します。

![Rocq でタクティクが証明項を組み立て、カーネルだけがそれを判定する仕組みの図](/blogs/images/rocq-prover-kernel-architecture.png)

### 証明はプログラム、検査は型検査

Rocq の根本にあるのが**カリー＝ハワード対応**です。

- 命題「P ならば Q」は、「P 型の値を受け取って Q 型の値を返す関数」の型
- 命題「P かつ Q」は、「P 型の値と Q 型の値の組」の型
- 命題の証明は、その型を持つプログラム（値）

つまり「証明が正しいか」は、「そのプログラムの型が、定理の型と合っているか」と同じ問題になります。型検査は機械的に決着がつく手続きなので、証明の正しさも機械的に判定できます。

### タクティクとカーネルの分業

人が証明項を直接書くのは大変なので、ふだんは**タクティク**で証明を組み立てます。`induction n` と書けば帰納法の形の証明項が、`lia` と書けば線形算術の証明項が、自動で作られます。

ポイントは、**タクティクがどれだけ複雑でも、最後はカーネルが証明項を検査し直す**ことです。タクティクにバグがあって誤った証明項を作っても、カーネルを通らなければ定理として登録されません。信頼する必要があるのは小さなカーネルだけです。それ以外の部分（タクティク・自動化・そして AI）は信頼しなくてよい、という設計です。この考え方は、オランダの数学者 N. G. de Bruijn（ド・ブラウン）の名を取って「ド・ブラウン基準（de Bruijn criterion）」と呼ばれます。

冒頭で触れた Anthropic の研究で、Claude が書いた約 1.8 億行の証明を人が読まずに済むのも、この設計があるからです。

## Rocq の書き方（定義・証明・自動化・抽出）

以下の例は、Rocq の定番の入門教材 Software Foundations（後述）でもおなじみの、自然数（`nat`）を使ったものです。1 つの `.v` ファイルに上から順に書く前提です（後の例は前の例の `double` を使います）。

なお、筆者の環境では Rocq を実行できなかったため、以下のコードは公式ドキュメントと Software Foundations の書き方に沿って書いたもので、手元で実行した結果ではありません。

### 定義と計算

```coq
Fixpoint double (n : nat) : nat :=
  match n with
  | O => O
  | S n' => S (S (double n'))
  end.

Compute double 3.
(* = 6 : nat *)
```

`nat` は `O`（ゼロ）と `S`（次の数）で作られる帰納型です。`Fixpoint` で再帰関数を定義し、`Compute` で評価できます。Rocq では、停止することが確かめられた再帰しか書けません。無限ループする関数は定義の時点で拒否されます。

### 定理と証明

```coq
Theorem add_0_l : forall n : nat, 0 + n = n.
Proof.
  intros n. simpl. reflexivity.
Qed.

Theorem add_0_r : forall n : nat, n + 0 = n.
Proof.
  induction n as [| n' IH].
  - reflexivity.                     (* n = 0 のとき *)
  - simpl. rewrite IH. reflexivity.  (* n = S n' のとき。帰納法の仮定 IH を使う *)
Qed.
```

似た 2 つの定理なのに、証明の手間が違います。Rocq の `+` は**左の引数**で場合分けして定義されているので、`0 + n` は計算（`simpl`）だけで `n` になります。一方 `n + 0` は計算が進まないので、帰納法が必要です。定理証明では、定義の書き方が証明の難しさに直結します。

### 自動化を使う

算術の自明な部分は、決定手続きのタクティクに任せられます。

```coq
From Stdlib Require Import Lia.

Theorem double_plus : forall n : nat, double n = n + n.
Proof.
  induction n as [| n' IH]; simpl; lia.
Qed.
```

`lia` は整数・自然数の線形算術を自動で証明するタクティクです。帰納法の骨組みだけを人が与え、細かい式変形は任せる、という分担がよく使われます。

### 証明をプログラムとして書く

カリー＝ハワード対応を実感するために、タクティクを使わずに証明項を直接書くこともできます。

```coq
Definition and_comm' (P Q : Prop) (H : P /\ Q) : Q /\ P :=
  match H with
  | conj HP HQ => conj HQ HP
  end.

Check and_comm'.
(* and_comm' : forall P Q : Prop, P /\ Q -> Q /\ P *)
```

「P かつ Q ならば Q かつ P」の証明が、組の要素を入れ替えるだけの関数になっています。`Check` で型を表示すると、命題そのものが関数の型として現れます。

### プログラムとして取り出す

証明済みの関数は、**抽出**で OCaml・Haskell・Scheme のコードとして書き出せます。Rocq 9 では、抽出の機能を明示的に読み込んでから使います。

```coq
From Corelib Require Extraction.
Extraction Language OCaml.
Extraction double.
```

性質を Rocq で証明し、実行は OCaml で、という使い方ができます。ただし、抽出の仕組みはカーネルの検査の外にあります。そのため、抽出器と、出力をコンパイルする OCaml コンパイラも信頼する部分に含まれます。この部分を Rocq の中で検証する研究（verified extraction）も進んでいます。

## Rocq の主な実績（CompCert・四色定理）

- **CompCert**: 検証済みの C コンパイラ。コンパイル後の機械語が、ソースの意味を保つことを Rocq で証明しています
- **四色定理**: 2005 年に Georges Gonthier らが、Rocq（当時の Coq）で完全に形式化した証明を完成させました
- **ファイト・トンプソンの定理**（奇数位数定理）: 2012 年に Gonthier らのチームが、同じく Coq で形式化を完了しました
- **ACM Software System Award**: 2013 年、Rocq（当時の Coq）の開発者たちが受賞しています

数学の大定理と、コンパイラのような実用ソフトウェアの両方で実績があるのが Rocq の特徴です。

## Rocq と Lean の違い

Rocq とよく比べられるのが **Lean** です。どちらも依存型の型理論にもとづく定理証明支援系で、「カーネルが証明項を型検査する」という基本設計は同じです。違いは、歴史・コミュニティ・設計の重心にあります。

### 概要の比較

| | Rocq | Lean（Lean 4） |
|---|---|---|
| 始まり | 1984 年、Inria（Coq として） | 2013 年、Microsoft Research（Leonardo de Moura） |
| 現在の開発体制 | Inria を中心とするコミュニティ | Lean FRO が中心 |
| 型理論 | 帰納的構成の計算体系（CIC） | CIC に近い依存型理論（商型をカーネルに組み込み） |
| 実装言語 | OCaml | Lean 自身と C++ |
| 主な強み | プログラム検証の長い蓄積（CompCert など） | 数学の形式化（Mathlib）と、汎用プログラミング言語としての使いやすさ |
| 代表的なライブラリ | Stdlib、Mathematical Components | Mathlib |
| 実行可能なプログラム | 抽出で OCaml などに書き出す | Lean のコードを直接コンパイルして実行できる |
| メタプログラミング | Ltac / Ltac2、Elpi、OCaml のプラグイン | Lean 自身でタクティクやマクロを書ける |

商型とは、「同値なものを同じと見なす」ための型です。たとえば分数の 1/2 と 2/4 を同じ値として扱うときに使います。

### 同じ定理を Rocq と Lean で書き比べる

`0 + n = n` と `n + 0 = n` を、Lean 4 でも書いてみます（こちらも手元では実行していません）。

```lean
theorem add_zero' (n : Nat) : n + 0 = n := rfl

theorem zero_add' (n : Nat) : 0 + n = n := by
  induction n with
  | zero => rfl
  | succ n ih => rw [Nat.add_succ, ih]
```

Rocq とは**難しさが逆**になっています。Lean の `Nat` の `+` は**右の引数**で場合分けして定義されています。そのため `n + 0 = n` は計算だけで成り立ち（`rfl`）、`0 + n = n` に帰納法が要ります。書き方は違っても、「定義の形が証明の形を決める」という事情は同じです。

### 論理の扱いの違い

Lean の Mathlib は、選択公理などの古典論理を積極的に使い、学部から研究レベルまでの数学を 1 つの巨大なライブラリにまとめる方針です。Rocq の標準ライブラリは構成的な論理が基本で、古典論理の公理は必要なときに明示的に読み込みます。構成的な証明は、そのまま計算できるプログラムになる、という利点があります。

蓄積の面では、Rocq は 40 年以上の歴史があり、CompCert をはじめとするプログラム検証の成果と、それを支えるライブラリ群を持っています。Lean は Mathlib を中心に数学者のコミュニティが急速に広がり、ここ数年の勢いでは Lean が目立ちます。

### どちらを選ぶか

- **数学の形式化**や、AI を使った定理証明を試したい → Lean（Mathlib のコミュニティが大きい）
- **既存のプログラム検証の成果**（CompCert、検証済みのライブラリ群）の上に積みたい → Rocq
- **証明したコードを実行**したい → どちらでもできる。Lean は直接実行、Rocq は抽出して OCaml などで実行
- 迷ったら → 使いたいライブラリと、周りに相談できる人がいるほう

Lean で仕様を書く実践例は「[仕様駆動開発（SDD）は自然言語駆動開発ではない — Lean の形式仕様を正本にしてテストを生成する](/blogs/posts/2026/11/lean-formal-spec-as-source/)」や「[米国の法律を Lean 4 で書いたら 6 万件超の「バグ」が出た](/blogs/posts/2026/12/lean-us-law-formal-verification/)」で紹介しています。

## AI との関係

AI に証明を書かせる研究では、Rocq と Lean の両方が使われています。

- Lean は、数学の問題を AI に解かせる研究で広く使われています。Mathlib という大きな共通基盤があり、学習データも豊富だからです
- Rocq は、Anthropic の研究のように、既存のソフトウェア（機械語）を検証する用途で使われています。機械語の意味論のような、プログラム検証の土台がそろっているからです

どちらの場合も、AI が書いた証明を信頼できる理由は同じです。証明を書く者と、証明を検査するカーネルが分かれているからです。

## Rocq の始め方（インストールとエディタ）

### インストール

公式に推奨されているのは **Rocq Platform** です。Rocq 本体と、よく使うライブラリ・エディタ連携をまとめて入れられます（Windows・macOS・Linux 向け）。

OCaml のパッケージマネージャ opam を使う場合は、opam をインストールして `opam init` を済ませたうえで、Rocq のリポジトリを追加してから入れます。ソースからビルドするので数分かかります。

```bash
opam repo add rocq-released https://rocq-prover.org/opam/released
opam install rocq-prover
```

公式の Docker イメージ `rocq/rocq-prover` も Docker Hub で公開されています。

### エディタ

- **[VsRocq](https://github.com/rocq-prover/vsrocq)**: VS Code 向けの公式拡張
- **[Proof General](https://proofgeneral.github.io)**: Emacs 向け
- **[jsCoq](https://jscoq.github.io)**: ブラウザで動く環境で、インストールせずに試せる。ただし公式のインストール手順には載っておらず、最新の Rocq への追従は遅れているので、お試し用と考えるのが無難

定理証明は、ゴール（いま証明すべきこと）を見ながら 1 ステップずつ進める作業なので、エディタ連携はほぼ必須です。

### 学習教材

- **[Software Foundations](https://softwarefoundations.cis.upenn.edu/)**: Rocq の定番の教材で、Web で公開されている。第 1 巻 Logical Foundations から始める。この記事の例も、その流れに沿っている

## まとめ

- Rocq（旧 Coq）は 1984 年に始まった定理証明支援系で、2025 年の 9.0 で改名された
- 証明はプログラム、証明の検査は型検査（カリー＝ハワード対応）。最後に判定するのは小さなカーネルだけ
- タクティクや AI が書いた証明でも、カーネルを通れば信頼できる。Anthropic の研究はこの性質を活かしている
- CompCert・四色定理などの実績があり、抽出で OCaml などのプログラムを書き出せる
- Lean とは基本設計が同じで、数学とプログラミング言語の Lean、プログラム検証の蓄積の Rocq、という重心の違いがある

## 参考

- [The Rocq Prover 公式サイト](https://rocq-prover.org/)
- [Install Rocq（公式のインストール手順）](https://rocq-prover.org/install)
- [Rocq リファレンスマニュアル: Early history of Coq](https://rocq-prover.org/refman/history.html)
- [Software Foundations](https://softwarefoundations.cis.upenn.edu/)
- [LLMs are making formal software verification feasible at a much larger scale（Anthropic）](https://www.anthropic.com/research/formal-verification)
- [Lean 公式サイト](https://lean-lang.org/)
