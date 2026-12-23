---
title: "LLM のスロップをどう防ぐか — テストでは言えない「ここまでは終わり」を形式検証で言う（cvc5 と Lean で試す）"
description: "テストや AI レビューでは「バグを全部見つけた」と言えない。形式検証なら、決めた前提と性質の範囲で言い切れる。SMT ソルバ cvc5 と証明支援系 Lean を実際に動かし、反例の見つけ方、sorry の落とし穴、AI と組み合わせる各社の動向、人に残る仕事を整理する。"
date: 2026-12-09
lastmod: 2026-12-09
slug: "formal-verification-slop-when-done"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/897#issuecomment-7542298240"
categories: ["AI/LLM"]
tags: ["形式手法", "Lean", "cvc5", "ソフトウェア検証", "AI駆動開発"]
---

## はじめに

AI が出す質の低いコード、いわゆる**スロップ**をどう防ぐか。テストに通し、別の AI にレビューさせ、見つかったバグを直す。これを繰り返せば品質は上がります。では、**いつ「もう終わり」と言えるのでしょうか**。

この問いを軸に形式検証の動向をまとめたのが、Latent Space の記事「[The War Against Slop and an Emerging Weapon to Fight it: Formal Verification](https://latent.space/p/formal-verification/)」（2026 年 11 月 20 日）です。岩瀬義昌さん（[@iwashi86](https://x.com/iwashi86/status/2126890176467358132)）が X で要点を紹介していました。

先に結論を言うと、形式検証で言えるのは「この前提で、この性質については終わり」までです。それでも、テストには言えないことが言えます。この記事では、次の順に整理します。

1. テストや AI レビューに足りないものは何か
2. 形式検証の 2 つの道具を手元で動かす（cvc5 と Lean）
3. AI と形式検証を組み合わせる各社の取り組み
4. 開発者の仕事はどう変わるか、何が残るか

コード例は cvc5 1.5.0 と Lean 4.37.1 で実際に動かし、その出力を載せています。

## 登場するプロダクトと用語

| 名前 | 何か |
|---|---|
| スロップ（slop） | LLM が出す質の低い生成物 |
| 形式検証 | 数学的な証明や論理を使って、ソフトウェアやハードウェアの正しさを確かめる手法 |
| 性質 | 常に成り立ってほしい条件。「中点は範囲に収まる」など |
| 反例 | 性質を破る具体的な入力 |
| 公理 | 証明なしで正しいと認める出発点 |
| SMT ソルバ | 整数や不等式などを含む条件式を、同時に満たす値があるかを自動で判定する道具 |
| cvc5 | オープンソースの SMT ソルバ。スタンフォード大学の Clark Barrett 氏らが開発 |
| 証明支援系 | 人や AI が書いた証明を、1 ステップずつ機械的に検査する道具。この記事では検査器とも呼ぶ |
| Lean | オープンソースのプログラミング言語で、証明支援系でもある |
| Rocq | 証明支援系の 1 つ（旧名 Coq） |
| TLA+ / TLC | 設計を状態の移り変わりとして書く仕様記述言語と、その状態を自動で調べ尽くすモデル検査器 |
| &Truth | Barrett 氏が共同創業者・共同 CEO を務める企業。読みは "and truth" |
| Axiom Math / Harmonic / Theorem | AI と形式検証を組み合わせる企業 |

## テストと AI レビューに足りないのは「終わりの判定」

コーディングエージェントが「検証しました」と言うとき、その中身はたいてい、テストの実行、自分の出力の見直し、別のモデルによる判定です。「それは本当の検証とどう違うのか」と問われた Barrett 氏は、Latent Space の記事でこう答えています。

> The main difference is really just, how do you know when you're done.
> （いちばんの違いは、終わったことをどうやって知るか、です）

Barrett 氏は既存の道具を否定していません。テストもスキャンも「かなり優秀」で、大量の問題を見つけます。ただ、全部見つけたのか、道具では見つけられないものがまだ 1 つ潜んでいるのかは、最後まで分かりません。

形式検証は、この問いに条件付きで答えます。**決めた前提のもとで、決めた性質を破る場合は存在しない**、と言えるからです。

## 道具その 1：SMT ソルバ cvc5 に反例を探させる

小さな例で違いを見てみます。二分探索でおなじみの、2 つの添字の中点を求める計算です。

```c
int mid = (lo + hi) / 2;
```

確かめたい性質は「`0 <= lo <= hi` なら、中点は `lo` 以上 `hi` 以下」です。全部の入力は多すぎて試しきれないので、範囲を絞ります。32 ビット整数の動きをまねた関数を作り、`0 <= lo <= hi < 1000` の全組み合わせ 500,500 通りをテストすると、すべて通りました。

次に、同じ性質を cvc5 に問い合わせます。ソルバには「性質を**破る**入力はあるか」と逆向きに尋ねます。`sat` なら破る入力（反例）が見つかった、`unsat` ならそのような入力は存在しない、という意味です。

cvc5 は Python から使えます。

```bash
pip install cvc5
```

```python
from cvc5.pythonic import *

lo, hi = BitVecs("lo hi", 32)  # C の int と同じ 32 ビット整数

def check(name, mid):
    s = Solver()
    s.add(0 <= lo, lo <= hi)                 # 前提：0 <= lo <= hi
    s.add(Not(And(lo <= mid, mid <= hi)))    # 性質「lo <= mid <= hi」を破る入力はあるか
    result = s.check()
    if result == sat:
        m = s.model()
        l, h = m[lo].as_signed_long(), m[hi].as_signed_long()
        print(f"{name}: 反例あり lo={l} hi={h} mid={m.eval(mid).as_signed_long()}")
    elif result == unsat:
        print(f"{name}: unsat（破る入力は存在しない）")
    else:
        print(f"{name}: {result}（判定できなかった）")

check("(lo + hi) / 2     ", (lo + hi) / 2)
check("lo + (hi - lo) / 2", lo + (hi - lo) / 2)
```

```text
(lo + hi) / 2     : 反例あり lo=805306368 hi=1342177280 mid=-1073741824
lo + (hi - lo) / 2: unsat（破る入力は存在しない）
```

`lo + hi` が 32 ビットの上限を超え、中点が負の数になる入力が見つかりました。なお、C の符号付き整数のオーバーフローは未定義動作です。ここでは、多くの環境で見られる「桁あふれで負の数に回り込む」動きをモデルにしています。

注目したいのは 2 行目です。書き直した式に対する `unsat` は「探したが見つからなかった」ではなく、**前提を満たす 32 ビット整数のすべての組み合わせに、性質を破るものがない**という意味です。50 万件のテストが通ることとは、言えることの強さが違います。

ここでは元記事に合わせて cvc5 を使いましたが、広く使われている Z3 でも同じように書けます。上のコードは、1 行目を `from z3 import *` に変えるだけで Z3 5.5.0 でも動き、判定も同じでした（見つかる反例の値は変わります）。Z3 については「[Z3 とは？SMT ソルバの仕組みと Python での使い方入門](/blogs/posts/2026/11/z3-smt-solver-intro/)」で紹介しています。

cvc5 は研究室の道具にとどまりません。Barrett 氏は「Amazon の本番パイプラインで 1 日に数十億回呼ばれている」と話しています。Amazon 側の [2026 年 2 月の記事](https://www.amazon.science/news/how-academic-collaboration-delivers-real-world-security-to-amazon-customers)では 1 日およそ 10 億回とされ、用途として次の 3 つが挙がっています。

- **IAM Access Analyzer**：AWS リソースへのアクセス権の分析
- **Amazon Bedrock の Automated Reasoning checks**：自然言語の内容が組織のポリシーに沿うかの検証
- **Kiro**：エージェント型開発環境での、仕様の分析とテスト生成

SMT ソルバの使い方は「[SMT ソルバ（Z3）](/blogs/wiki/concepts/smt-solver/)」にもまとめています。

## 道具その 2：Lean に証明を検査させる

SMT ソルバは答えを自動で探しますが、扱える問題には限りがあり、`unknown`（判定できない）が返ることもあります。より複雑な性質では、証明を書き、それを証明支援系に検査させます。Barrett 氏は Lean を「数学のための、とても高度なチェッカー」と説明しています。

同じ中点の性質を Lean で書くと、こうなります。`Nat` は上限のない自然数なので、桁あふれは対象外です。

```lean
def mid (lo hi : Nat) : Nat := lo + (hi - lo) / 2

-- どんな lo, hi でも、lo ≤ hi なら中点は範囲に収まる
theorem mid_in_range (lo hi : Nat) (h : lo ≤ hi) :
    lo ≤ mid lo hi ∧ mid lo hi ≤ hi := by
  unfold mid
  omega

#print axioms mid_in_range
```

`theorem` の行が主張、`by` から後ろが証明です。`omega` は整数の一次式を自動で解く戦術（証明を組み立てる命令）です。`(h : lo ≤ hi)` は前提、`∧` は「かつ」、`unfold mid` は `mid` を定義の式に展開する命令です。

[Lean を導入](https://lean-lang.org/install/)したら、ファイルに保存して検査します。エラーなく通りました。

```bash
lean Mid.lean
```

では、もっともらしい間違いを主張させるとどうなるでしょうか。「中点は必ず `hi` より小さい」は、`lo = hi` のとき成り立ちません。

```lean
def mid (lo hi : Nat) : Nat := lo + (hi - lo) / 2

-- 誤った主張：中点は必ず hi より小さい
theorem mid_lt_hi (lo hi : Nat) (h : lo ≤ hi) : mid lo hi < hi := by
  unfold mid
  omega
```

```text
Wrong.lean:6:2: error: omega could not prove the goal:
（以下略）
```

Lean は受け付けません。このエラーは「証明できていない」という意味で、主張が誤りだと示したわけではありません。そこは反例を返す cvc5 と違います。それでも、証明のない主張が合格になることはありません。

証明を書いたのが人でも AI でも、検査の厳しさは同じです。Harmonic は自社の AI「Aristotle」について、AI が証明を書き、Lean が全ステップを検査するのでAI が正しいかどうかに結果は左右されない、と[説明しています](https://www.harmonic.fun/aristotle/)。

### 落とし穴：`sorry` は警告だけで通ってしまう

ただし、AI に証明を書かせるなら知っておきたい抜け道があります。Lean には、証明を「あとで書く」ための `sorry` があります。

```lean
def mid (lo hi : Nat) : Nat := lo + (hi - lo) / 2

theorem mid_lt_hi (lo hi : Nat) (h : lo ≤ hi) : mid lo hi < hi := by
  sorry

#print axioms mid_lt_hi
```

```text
Sorry.lean:3:8: warning: declaration uses `sorry`
'mid_lt_hi' depends on axioms: [sorryAx]
```

さきほど拒否された誤った主張なのに、出たのは警告だけで、`lean` コマンドの終了コードは 0（成功）でした。CI で終了コードだけを見ていると、証明されていない定理が合格扱いになります。

見分けるには `#print axioms` を使います。これは、その定理が何を前提にしているかを表示します。`sorryAx` があれば未証明です。正しく証明した `mid_in_range` では、Lean の標準的な公理だけが並びました。

```text
'mid_in_range' depends on axioms: [propext, Classical.choice, Quot.sound]
```

「Lean で証明しました」という報告を受けたら、定理の文と `#print axioms` の結果を確かめる。これが最低限の受け入れ検査になります。

## AI × 形式検証に取り組む 4 社

Latent Space の記事に登場する 4 社を並べます。この分野の企業を網羅したものではなく、TLA+ を使う取り組みは後で補います。どこも「AI が証明を書き、検査器が確かめる」という形は共通で、狙いが違います。Harmonic は前の節で触れたので、表の後では残りの 3 社を補足します。

| 企業 | 狙い | 検査器 |
|---|---|---|
| &Truth | どの言語のコードでも読み、要件を満たすことを証明する「検証マシン」 | Lean |
| Axiom Math | 検証の結果を、数学的推論モデルの学習に生かす | Lean |
| Harmonic | 開発チームのコードをコミットごとに検証する Aristotle | Lean |
| Theorem | コンパイル後の機械語の性質を証明する（共同研究では RISC-V） | Rocq（Anthropic との共同研究） |

**&Truth** が有力な用途に挙げるのは、オープンソースもクローズドソースも含めた「世界中の C のコード」のメモリ安全性です。安全なら証明し、そうでなければ問題の箇所を示します。[ミッションのページ](https://andtruth.com/mission/)では、課題は AI の能力ではなく**語彙の不足**だと述べています。数学には、定義と定理を 200 万行以上集めた Lean のライブラリ Mathlib があります。一方、プログラミング言語や計算機システムを語るための同じような土台は、まだ整っていません。

**Axiom Math** の CEO である Carina Hong 氏は、形式検証は間違いを取り除くだけのものではなく「優れたものをスケールさせる」ものだと語っています。証明が正しいかどうかは機械で判定できるので、モデルを鍛えるときの確かなフィードバックになります。

**Theorem** は Anthropic と共同で、LLM による大規模な形式検証の研究を公開しました。123 のオープンソースライブラリを対象にした研究で、内容は「[形式検証は「決めた範囲のすべての場合」を確かめる](/blogs/posts/2026/12/formal-verification-all-cases-rocq/)」で詳しく紹介しています。

### 課題は費用

[研究のページ](https://www.anthropic.com/research/formal-verification)によれば、1 つの証明に数億トークンかかることもあります。ただ、効率は上がっています。36 個の小さな検証タスクの半分を証明するのに、Opus 5.5 が使ったトークンは Opus 5 より約 40% 少なかったと報告されています。

### TLA+/TLC を使う取り組み — Specular

4 社の検査器は Lean か Rocq ですが、AI と TLA+ を組み合わせる取り組みもあります。その 1 つが、オープンソースの [Specular](https://github.com/specular-org/Specular)（旧 Specula）です。並行処理や分散システムのコードを対象に、次の流れでバグを探します。

1. AI エージェントが既存のコードなどを読み、守るべき性質とモデルを TLA+ で書く
2. モデル検査で、性質が破れる手順を探す
3. 見つかった違反を、元のコードで再現するテストにする

[論文](https://arxiv.org/abs/2607.25333)の要旨では、大手企業のエンジニアにも使われ、オープンソースと企業の本番システムで数千件の重大なバグを見つけたと報告されています（開発者自身による報告です）。

4 社との違いは、AI が書くものです。Lean や Rocq では、AI は主に**証明**を書きます。TLC は状態を自動で調べるので証明は要らず、AI が書くのは**モデルと性質**です。その代わり、モデルが実際のコードと合っているかを確かめる必要があります。Specular は、コードを動かして取った実行記録をモデルが再現できるかを調べます（trace validation）。さらに 3 の再現テストで、見つけた違反が本物かどうかを元のコードで確かめます。

なお、Specular はバグを探す道具で、「バグがない」ことを証明するものではありません。違反が見つからなくても、「ここまでは終わり」とは言い切れない点に注意してください。

Specular の仕組み、論文の評価と費用、使い方は「[Specular とは？](/blogs/posts/2026/12/specular-push-button-model-checking/)」で詳しく紹介しています。

TLA+ そのものは、AI 以前から AWS や Microsoft、MongoDB などが分散システムの設計に使ってきました。AWS の事例は「[AWS は形式手法をどう使ったか](/blogs/posts/2026/12/aws-formal-methods-tla-plus/)」で詳しく紹介しています。

## 開発者の仕事は「仕様」と「前提」に寄る

&Truth は、開発が vibe coding（AI に任せ、コードを細かく確かめずに進める開発）から **veri-coding** へ移ると表現しています。検証が開発の流れに組み込まれた状態のことです。Barrett 氏の描く流れはこうです。まず、これまでどおりエージェントに「これを作って」と頼みます。次に、何を作りたいのかという仕様を一緒に詰めます。あとはエージェントが裏で検証ツールとやり取りします。

![AI と形式検証を組み合わせた開発の流れ。人間と AI が仕様を決め、AI がコードと証明を書き、検査器が 1 ステップずつ検査する。不合格なら AI に戻してやり直し、合格したら人間が証明された性質と前提を確認する。意図と違っていれば仕様に戻って直す](/blogs/images/formal-verification-slop-workflow.png)

Barrett 氏は「違いはほとんど見えないが、コードが一発で動くようになる」と言います。これは検証ツールを作る側が語る将来像で、今どんな開発でもそうなるという話ではありません。

また、検査器が合格を出しても、人に残る仕事があります。

- **仕様が意図と合っているか**：検査器は、書かれた性質が成り立つかどうかしか見ません。性質そのものが的外れでも合格します
- **前提が現実と合っているか**：上の Lean の例は、上限のない自然数で証明しました。32 ビット整数で動くコードについては、何も言っていません。`(lo + hi) / 2` も自然数の上でなら正しい式です
- **範囲の外に何があるか**：証明していない性質や、対象にしなかった部分には、バグが残りえます

「もうバグはない」と無条件に言えるわけではなく、「この前提で、この性質については終わり」と言えるようになる、というのが正確なところです。

## 形式検証を手元で始めるなら

全部を証明する必要はありません。次の順に試すのが現実的です。

1. **性質を 1 行で書く**：「割引後の金額は 0 円以上」「中点は範囲に収まる」のように、常に成り立つべきことを書き出す
2. **性質ベーステストにする**：Python の Hypothesis などで入力を自動生成して反例を探す。証明の知識は要らない
3. **条件式や計算は SMT ソルバにかける**：料金計算、権限判定、境界値など。cvc5 や Z3 が反例を返す
4. **損害の大きい中核だけを証明する**：AI に Lean などの証明を書かせ、定理の文と `#print axioms` を人が確かめる

証明の手前には、型や lint のような安い検査もあります。層の組み方は「[AI エージェント時代は検証がボトルネック](/blogs/posts/2026/12/verification-at-scale-layers/)」と「[AI が書くコードを「スロップ」にしない](/blogs/posts/2026/12/agent-code-slop-deterministic-checks/)」で扱っています。

## まとめ

- テストや AI レビューは多くのバグを見つけるが、「全部見つけた」とは言えない
- 形式検証は、前提と性質を決めたうえで「破る場合は存在しない」と言える
- SMT ソルバは反例を自動で探し、証明支援系は人や AI が書いた証明を検査する
- Lean の `sorry` は警告だけで通る。証明を受け取ったら `#print axioms` で確かめる
- 開発者の時間は、コードを書いて読むことから、仕様を決めて前提を確かめることへ移っていく、というのが検証ツールを作る側の描く将来像

## 参考

- [The War Against Slop and an Emerging Weapon to Fight it: Formal Verification（Latent Space）](https://latent.space/p/formal-verification/)
- [iwashi86 さんの X の投稿](https://x.com/iwashi86/status/2126890176467358132)
- [How academic collaboration delivers real-world security to Amazon customers（Amazon Science）](https://www.amazon.science/news/how-academic-collaboration-delivers-real-world-security-to-amazon-customers)
- [LLMs are making formal software verification feasible at a much larger scale（Anthropic）](https://www.anthropic.com/research/formal-verification)
- [Our Mission（&Truth）](https://andtruth.com/mission/)
- [Aristotle（Harmonic）](https://www.harmonic.fun/aristotle/)
- [Specular: Push-Button Model Checking of Real-World Systems（arXiv）](https://arxiv.org/abs/2607.25333)
- [specular-org/Specular（GitHub）](https://github.com/specular-org/Specular)
- [Industrial Use of TLA+（TLA+ Foundation）](https://foundation.tlapl.us/industry/index.html)
- [cvc5](https://cvc5.github.io/)
- [Lean](https://lean-lang.org/)
