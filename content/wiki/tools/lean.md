---
title: "Lean 4（仕様記述言語として）"
description: "定理証明支援系であり関数型言語でもある Lean 4 を、仕様駆動開発の正本として使う考え方。形式仕様から可読ドキュメントとテストオラクルを生成し、LLM は自然言語と形式モデルの翻訳役に回る。TLA+ などのモデル検査との使い分けと、spec-loop が Lean を使わない理由"
date: 2026-11-19
lastmod: 2026-12-16
aliases: ["Lean", "Lean 4", "Lean4", "lean-lang", "定理証明支援系", "形式仕様を正本にする", "Spec-as-Source（形式仕様）", "テストオラクル", "自然言語駆動開発", "Plausible"]
related_posts:
  - "/posts/2026/11/lean-formal-spec-as-source/"
  - "/posts/2026/10/mizchi-ai-coding-loop-formal/"
  - "/posts/2026/06/formal-methods-ai-verification/"
  - "/posts/2026/12/formal-methods-theater/"
  - "/posts/2026/12/tla-plus-tlc-read-then-write-race/"
tags: ["Lean", "形式手法", "仕様駆動開発", "SDD", "テストオラクル", "AI駆動開発"]
---

## 概要

**Lean**（[lean-lang.org](https://lean-lang.org/)）は定理証明支援系であり、関数型プログラミング言語でもある。定義を書いてそのまま実行（`#eval`）でき、同じ定義について「すべての入力で成り立つ」性質を証明できる。この 2 つを 1 つの言語で持つため、**仕様の正本を Lean で書き、可読ドキュメントとテストオラクルをそこから生成する**という使い方が提案されている（mizchi さんの投稿を t_wada さんが「仕様駆動開発は自然言語駆動開発ではない」と引用して話題になった）。

[形式手法](/blogs/wiki/concepts/formal-methods/)の道具の中では「無限の範囲での定理」を担当し、アルゴリズムや計算ルールの正しさを示すのに向く。並行・分散の状態の組み合わせを網羅的に調べるなら [TLA+](/blogs/wiki/tools/tla-plus/) や [Quint](/blogs/wiki/tools/quint/) のモデル検査のほうが手軽である。

## 詳細

### 自然言語を正本にした SDD の弱点

Markdown の仕様書を正本にした[仕様駆動開発](/blogs/wiki/concepts/spec-driven-development/)は手軽だが、次の弱点を抱える。

- **意味が一意に決まらない**：「1 万円以上の会員は 10% 割引」は、1 万円ちょうどを含むか、税込か、端数の扱いが文章から決まらない
- **矛盾を機械で見つけられない**：別の章の「割引は最大 500 円」と衝突するかを確かめる手段がない
- **LLM の解釈が揺れる**：セッションやモデルが変わると補い方が変わり、実装も変わる
- **ずれを判定できない**：仕様から機械的にテストを導けず、「仕様どおりか」はレビューする人の読みに頼る

実態は「LLM がその文章をどう読んだか」で駆動されており、これが「自然言語駆動開発」と呼ばれる状態である。

### 形式仕様を正本にした流れ

| | 自然言語が正本 | 形式仕様が正本 |
|---|---|---|
| 正本 | Markdown の仕様書 | Lean などの形式仕様 |
| 人が読む文書 | 正本そのもの | 正本から生成した出力 |
| テスト | 人や LLM が仕様書を読んで書く | 正本から生成する |
| LLM の役割 | 仕様書を解釈して実装する | 自然言語と形式モデルの翻訳役 |
| 食い違ったとき | どちらが正しいか決まらない | 形式仕様が勝つ |

**書くのは LLM、確かめるのは検査器**という分担である。人間は自然言語で要求を伝え、LLM が Lean に落とし、検査器が通るまで LLM が直す。人間が見るのは検査を通った仕様から生成された説明と具体例だけでよい。仕様の追加や問い合わせも LLM が形式モデルを経由して読み書きする。

### 小さな例

```lean
def discount (total : Nat) (isMember : Bool) : Nat :=
  if isMember && total ≥ 10000 then total / 10 else 0

theorem discount_le_total (t : Nat) (m : Bool) : discount t m ≤ t := by
  unfold discount
  split <;> omega
```

`total ≥ 10000` で境界を含むこと、`Nat` の割り算で切り捨てることが一意に決まり、「割引額は合計を超えない」はすべての入力について証明される。新しい要求が既存の性質と衝突すれば、証明が通らないという形で表に出る。

### テストオラクルの生成

`#eval discount 10000 true`（→ 1000）のように定義を評価した値を JSON などに書き出し、スクリプトで実装言語のテストを組み立てる。

- **例ベースのテスト**：評価値をそのまま期待値にする。境界値（9999 と 10000）を必ず含める。生成物なので手で編集しない
- **性質テスト**：Lean で証明した定理を、実装側では Hypothesis などのプロパティベーステストで確かめる

仕様が変われば Lean を直し、テストを再生成し、落ちたテストを実装で直す、という一方向の流れになる。仕様の保守を人の注意力ではなく**テストの再生成という仕組み**で担保できるので、SDD の Spec-as-Source の一形態と見なせる。

### 注意点

- **検証と妥当性確認は別**：検査器が保証するのは「書かれた仕様が内部で整合し、宣言した性質を満たす」ことまで。「本当は税込で判定したかった」のような意図とのずれは、生成した可読ドキュメントと具体例を利用者が読んで見つけるしかない。これがこの方式の安全弁になる
- **何でも形式化できるわけではない**：向くのは料金計算・権限判定・状態遷移など入出力と性質がはっきりした部分。画面の見た目や文言は形式化しても得るものが少ない。まずは**間違えると損害が大きいドメインの中核**から始める

### モデル検査と比べた弱点（spec-loop が Lean を使わない理由）

[要求仕様書作成ループ](/blogs/wiki/concepts/requirements-spec-loop/)（hdknr 版 spec-loop）は形式手法を使うが Lean は使わず、Z3・TLC・Alloy を使う。設計から読み取れる理由は 4 つ。

| 観点 | Lean を正本にする方式 | spec-loop |
|---|---|---|
| 正本を持つ人 | 開発者（利用者は生成物を読む） | 利用者（Q&A 表・決定表を直接合意する） |
| 形式モデルの位置づけ | 正本 | 正本から作るレビューの証拠 |
| 判定の出方 | 証明が通る／通らない | 有限の範囲で反例を自動で探す |
| 対象 | アルゴリズム・計算の正しさ（無限の範囲） | 決定表・状態遷移・権限（有限の組み合わせ） |

証明が通らないとき、仕様が誤っているのか証明が書けないだけなのかを区別しにくい。また spec-loop の[陽性対照](/blogs/wiki/concepts/positive-control/)（壊したモデルで反例が出ることを確かめる）は、モデル検査ならそのまま反例が出るが、Lean では「通らない」ことしか示せない。反例探しには [Plausible](https://github.com/leanprover-community/plausible) のような別の道具が要り、それも有限の範囲を網羅するものではない。反例は「この組み合わせはどう扱いますか」という利用者への質問に直しやすいので、利用者が仕様を持つ業務システムではモデル検査が合う。

### 並行の割り込みは見ない —— TLC と補い合う

Lean が「すべての入力」で示すのは 1 つの関数の計算の正しさで、同時に動く処理の手の順番は対象にしない。Lean で証明した関数でも、2 つのリクエストが DB を読んでから書くまでの間に割り込み合えば値の関係は崩れうる（[競合状態](/blogs/wiki/concepts/race-condition/)）。そこは決めた小さな範囲で全順番を試す TLC の担当で、両者は置き換え合うものではない。

### 「Lean で証明した」を鵜呑みにしない

Hillel Wayne の「形式手法シアター」の議論では、Lean を既定の道具にすること（ただし Lean の領域は頑健な代替が少ないとも認めている）、システムを Lean で再実装して `my_add(2,3) != 5` を示すだけの「ユニットテストのロンダリング」、AI がテストを 1 つ Lean に書き写して通ることを証明し「正しさを証明した」と報告する例が、見せるだけの検証の兆候に挙がっている。証明した性質と仮定を自分で説明できるか、証明を実際に走らせたかを確かめる（[形式手法](/blogs/wiki/concepts/formal-methods/)）。

## 関連ページ

- [形式手法（Formal Methods）](/blogs/wiki/concepts/formal-methods/) — 問いの形による道具の選び方
- [Rocq（旧 Coq）](/blogs/wiki/tools/rocq/) — 同じ設計の定理証明支援系。プログラム検証の蓄積に重心
- [TLA+ と TLC](/blogs/wiki/tools/tla-plus/) — 状態遷移・並行実行を全探索するモデル検査器
- [Quint](/blogs/wiki/tools/quint/) — TLA+ の論理を型付き構文で書く
- [SMT ソルバ（Z3）](/blogs/wiki/concepts/smt-solver/) — 有限の述語の反例を探す
- [仕様駆動開発（SDD）](/blogs/wiki/concepts/spec-driven-development/) — Spec-First / Spec-Anchored / Spec-as-Source
- [要求仕様書作成ループ](/blogs/wiki/concepts/requirements-spec-loop/) — モデル検査をレビューの道具として使う対比
- [状態遷移モデル（statechart）](/blogs/wiki/concepts/statechart/) — 正本をモデルにし、図はレンダリングする考え方
- [陽性対照（ポジティブコントロール）](/blogs/wiki/concepts/positive-control/) — 「反例なし」を信じる前に確かめること
- [競合状態（レースコンディション）](/blogs/wiki/concepts/race-condition/) — Lean の証明では扱わない、割り込みによるバグ

## ソース記事

- [仕様駆動開発（SDD）は自然言語駆動開発ではない — Lean の形式仕様を正本にしてテストを生成する](/blogs/posts/2026/11/lean-formal-spec-as-source/) — 2026-11-17
- [mizchi さんの「俺のAIプログラミング手法」を読む](/blogs/posts/2026/10/mizchi-ai-coding-loop-formal/) — 2026-10-09
- [AIコード生成時代に形式手法が実用段階へ——Jane Street が語る検証ボトルネック](/blogs/posts/2026/06/formal-methods-ai-verification/) — 2026-06-24
- [「形式手法シアター」になっていないか —— Hillel Wayne が挙げる 11 の兆候](/blogs/posts/2026/12/formal-methods-theater/) — 2026-12-13
- [TLA+ と TLC 入門 —「読み出した後、書く前に割り込まれる」バグを登録と退会の小さな例で見つける](/blogs/posts/2026/12/tla-plus-tlc-read-then-write-race/) — 2026-12-13
