---
title: "PStack と TLA+ で始める AI 時代の形式検証 — 会議室予約の「二重予約」を TLC で見つけるまで"
date: 2026-12-09
lastmod: 2026-12-09
slug: "pstack-tla-plus-formal-verification-intro"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7541776050"
categories: ["AI/LLM"]
tags: ["TLA+", "形式手法", "モデル検査", "pstack", "Agent Skills"]
---

## はじめに

Agata さんが、仕事でも個人開発でも **PStack の形式検証（主に TLA+ を使ったモデル検査）** をよく使っている、と[投稿](https://x.com/agata/status/2125207613990375720)していました。通常のテストでは見落としていたバグや仕様の抜けが、実際に見つかっているそうです。あわせて、初心者向けにまとめたスライド「[AI時代の実践・形式検証入門](https://docs.google.com/presentation/d/1s-ie7b1rD47NUkwSIvdDYCJfrHzWOl-rt1c2hSgeerM/edit)」も公開されています。

スライドは、会議室の予約システムを例に「状態」「操作」「守るルール」の 3 つでシステムを捉え、TLA+ と TLC で二重予約の穴を見つけ、PStack の Skill で検証を開発フローに組み込むまでを、怖くない順番で説明しています。

この記事では、スライドの流れに沿って要点を整理したうえで、スライドが題材にしている予約モデルを**実際に TLA+ で書いて TLC で回してみた結果**を載せます。手で回すと、スライドの説明だけでは見えなかった躓きどころが大きく 2 つ（設定まわりのエラーと、反例の読み方）出てきました。

### 登場するプロダクトと用語

| 名前 | 説明 |
|---|---|
| TLA+ | Leslie Lamport が設計した仕様記述言語。システムの状態と、操作による状態の変化、守るべきルールを数式・論理で書く |
| TLC | TLA+ のモデル検査器。有限に絞ったモデルで、到達できる状態をすべてたどり、ルール違反があればそこに至る操作の順番（反例）を出す |
| PStack | Lauren Tan（[@poteto](https://x.com/poteto)）さんが公開している、AI エージェント向けの Skill 集。Cursor のプラグインとして配布され、Claude Code にもインストールできる |
| モデル検査 | 形式検証の一手法。定理証明のように「すべての場合で正しい」を証明するのではなく、決めた範囲の状態を総当たりで調べる |
| 不変条件 | 到達できるどの状態でも常に成り立つべきルール（安全性）。今回は「同じ枠の確定予約は 1 件まで」 |
| 活性 | 「いつか必ず起きる」ことを求める性質（liveness）。今回の例では扱わない |
| 反例 | 不変条件が破れる状態に至る、具体的な操作の順番 |

## テストとモデル検査の使い分け

スライドはまず、モデル検査がテストを置き換えるものではないことを押さえています。

| | 単体テスト・E2E テスト | モデル検査 |
|---|---|---|
| 対象 | 実コード | 抽象化したモデル |
| 確かめること | 指定した操作や入力の結果 | 許した操作から到達できるすべての状態 |
| 得意なこと | 用意したケースを回帰テストとして繰り返し実行する | 条件や操作順の組み合わせで起きるルール違反を探す |
| 苦手なこと | 複雑な条件・操作順の組み合わせを網羅すること | 実装そのものの正しさを保証すること |

スライドの方針は「**モデル検査で反例を見つけ、反例は実コードで再現してテストに残す**」です。モデル検査が見つけた穴を、テストという実コード側の資産に変えて残すわけです。同じ流れを Claude Code で Z3 と TLA+ を使って回した例は、「[形式手法を Claude Code で回す](/blogs/posts/2026/10/formal-methods-claude-code-spec-check/)」に書きました。

スライドには、リアルタイム編集の履歴復元で探索した状態数が 19,633、同じ機能の実コードのテストは 10 件という実測値も載っています。ただし、スライド自身の注記のとおり、状態数とテスト件数は別の指標なので、この 2 つの数字から網羅性を直接比べることはできません。

## システムを「状態」で捉える

形式検証の準備として、システムの振る舞いを**状態**と**操作による変化**で表します。これがステートマシン（状態機械）の考え方です。

スライドの例は会議室の予約です。

1. **空き**：誰も予約していない初期状態
2. **仮押さえ中**：枠を仮押さえして決済を待っている状態（制限時間 10 分）
3. **予約確定**：決済が完了して枠が確定した状態

正常な流れだけを見ると、空き → 仮押さえ → 決済完了 → 予約確定、という一本道です。

### 条件が重なると「二重予約」が起きる

守るべきルールは「**同じ枠の確定予約は 1 件まで**」です。ところが、次のように条件が重なると破れます。

1. A さんが枠を仮押さえし、決済を始める
2. 仮押さえの期限が切れ、枠が空く
3. B さんの予約が確定する
4. A さんの決済通知が遅れて届き、A さんの予約も確定してしまう

一つひとつの操作は正しく動いていても、**期限切れと遅れて届く通知が重なった順番**でだけ壊れます。こうした穴は、誰かが思いついてケースを書かない限り、テストでは見つかりません。

次の図は、後で TLA+ で書くモデルを、利用者 1 人分の状態遷移として描いたものです。利用者ごとに見るので、スライドの「空き」は「未予約」として表しています。

![会議室予約の状態遷移図。未予約から仮押さえで仮押さえ中になり、決済通知で予約確定になる。仮押さえ中は 10 分経過で期限切れになり枠が空く。バグ版では期限切れから遅れて届いた決済通知で予約確定に進む赤い破線の遷移があり、修正版では期限切れから返金に進む](/blogs/images/pstack-booking-state-machine.png)

## TLA+ と TLC

スライドは「TLA+ で設計を書き、TLC で到達できる状態を調べる」のが基本スタイルだ、と役割を分けています。TLA+ は実装の言語やフレームワークに依存しないので、どんなシステムの設計にも使えます。AWS などの大規模分散システムでも使われてきた実績があり、スライドでは参考として、AWS が 2015 年に公開した形式手法の活用事例を挙げています。TLC そのものについては「[TLA+ のモデル検査器 TLC とは](/blogs/posts/2026/11/tla-plus-tlc-model-checker/)」でも詳しく書きました。TLA+ と TLC の要点は、wiki の「[TLA+ と TLC](/blogs/wiki/tools/tla-plus/)」にもまとめています。

モデルで定義するのは次の 3 つです。

| 要素 | 役割 |
|---|---|
| 初期状態 | システムの開始時点の状態 |
| 状態遷移 | 操作によって状態がどう変わるか |
| 不変条件 | 到達できる状態で常に守るルール |

スライドに載っている不変条件の記述例は次のとおりです。

```tla
AtMostOneBooking ==
    Cardinality(confirmedBookings) <= 1
```

不変条件のほかに、「所定の前提のもとで処理がいつか完了する」といった**活性**も書いて検査できます。この記事の例では、不変条件だけを検査します。

## 予約モデルを実際に TLC で回してみた

スライドは図と要約で説明しているので、ここでは同じ題材を実際に TLA+ で書いて TLC 2.19 で検査してみます。利用者は A と B の 2 人、枠は 1 つだけのモデルです。

### バグ版のモデル

```tla
---- MODULE Booking ----
EXTENDS Naturals, FiniteSets

CONSTANT Users

VARIABLES status, holder

Init ==
    /\ status = [u \in Users |-> "none"]
    /\ holder = "nobody"

\* 空いている枠を仮押さえする
Hold(u) ==
    /\ holder = "nobody"
    /\ status[u] = "none"
    /\ status' = [status EXCEPT ![u] = "held"]
    /\ holder' = u

\* 仮押さえの期限（10 分）が切れて枠が空く
Expire(u) ==
    /\ status[u] = "held"
    /\ status' = [status EXCEPT ![u] = "expired"]
    /\ holder' = "nobody"

\* 決済完了の通知が届く（バグ版: 期限切れかどうかを見ていない）
PaymentArrives(u) ==
    /\ status[u] \in {"held", "expired"}
    /\ status' = [status EXCEPT ![u] = "confirmed"]
    /\ UNCHANGED holder

Next == \E u \in Users : Hold(u) \/ Expire(u) \/ PaymentArrives(u)

Spec == Init /\ [][Next]_<<status, holder>>

\* 守るルール: 同じ枠の確定予約は 1 件まで
AtMostOneBooking ==
    Cardinality({u \in Users : status[u] = "confirmed"}) <= 1
====
```

検査の設定ファイル `Booking.cfg` は次のとおりです。

```text
CONSTANT Users = {"A", "B"}
SPECIFICATION Spec
INVARIANT AtMostOneBooking
CHECK_DEADLOCK FALSE
```

Java の実行環境が必要です。`Booking.tla`・`Booking.cfg`・`tla2tools.jar`（[tlaplus/tlaplus のリリース](https://github.com/tlaplus/tlaplus/releases)から取得）を同じディレクトリに置いて、次のコマンドで実行します。

```bash
java -XX:+UseParallelGC -cp tla2tools.jar tlc2.TLC -workers 1 -config Booking.cfg Booking.tla
```

### 躓きどころ 1：`<=` が見つからない、デッドロックで止まる

最初に回したときは、2 つのエラーで止まりました。

#### `<=` が定義されていない

```text
Could not find declaration or definition of symbol '<='.
```

`Cardinality` を使うために `FiniteSets` は読み込んでいましたが、`<=` は `Naturals` で定義されている演算子です。`EXTENDS Naturals, FiniteSets` と両方を読み込む必要があります。スライドの例は不変条件の行だけを抜き出しているので、ここは自分で補う部分です。TLA+ の数学寄りの記法に馴染めない場合は、同じ論理をプログラマ向けの構文で書ける「[Quint](/blogs/posts/2026/11/quint-formal-specification-language/)」という選択肢もあります。

#### 終端の状態がデッドロックとして報告される

```text
Error: Deadlock reached.
```

A が予約を確定し、B が何もできなくなった状態は、次の操作が 1 つもない終端の状態です。TLC は既定で、次に進めない状態をデッドロックとして報告します。今回のモデルでは「予約が確定して終わる」のは正常な終わり方です。そこで、設定ファイルに `CHECK_DEADLOCK FALSE` を書いて、この検査を外しました。

### TLC が返した反例

設定を直して回すと、TLC は 18 個の異なる状態を見つけたところで不変条件の違反を報告しました（出力を抜粋）。

```text
Error: Invariant AtMostOneBooking is violated.
Error: The behavior up to this point is:
State 1: <Initial predicate>
/\ holder = "nobody"
/\ status = [A |-> "none", B |-> "none"]

State 2: <Hold line 14, col 5 to line 17, col 18 of module Booking>
/\ holder = "A"
/\ status = [A |-> "held", B |-> "none"]

State 3: <Expire line 21, col 5 to line 23, col 25 of module Booking>
/\ holder = "nobody"
/\ status = [A |-> "expired", B |-> "none"]

State 4: <PaymentArrives line 27, col 5 to line 29, col 23 of module Booking>
/\ holder = "nobody"
/\ status = [A |-> "confirmed", B |-> "none"]

State 5: <Hold line 14, col 5 to line 17, col 18 of module Booking>
/\ holder = "B"
/\ status = [A |-> "confirmed", B |-> "held"]

State 6: <PaymentArrives line 27, col 5 to line 29, col 23 of module Booking>
/\ holder = "B"
/\ status = [A |-> "confirmed", B |-> "confirmed"]

21 states generated, 18 distinct states found, 5 states left on queue.
```

### 躓きどころ 2：反例は、思い描いていた順番とは限らない

面白いのは、この反例が**スライドで想定していた順番と違う**ことです。スライドのシナリオは「B が先に確定し、その後に A の遅れた通知が届く」でした。TLC が返したのは「A の遅れた通知で A が先に確定し、枠は空いたままなので、B も仮押さえして確定できてしまう」という順番です。

TLC は既定で幅優先探索をするので、**違反に至る最短の操作列**を返します。人が思い描いたシナリオは、違反に至る経路のうちの 1 本にすぎません。どちらの経路も「期限切れの仮押さえを、決済通知で確定してしまう」という同じ欠陥から来ていますが、反例を読むときは「自分の想定と違う道筋が出てきた」こと自体が情報になります。

この反例からは、もう 1 つの欠陥も読み取れます。遅れた通知で A を確定するときに、枠の持ち主（`holder`）が更新されていません。そのため、A の予約が確定しているのに、枠は空いているように見えています。

### 修正版のモデル

修正は、決済通知を「仮押さえ中のときだけ確定する」に変え、期限切れの後に届いた通知は返金に回す、というものです。仮押さえ中なら `holder` は本人のままなので、確定した予約の枠が空いて見える穴も同時に塞がります。

`Init`・`Hold`・`Expire`・`Spec`・`AtMostOneBooking` はバグ版と同じなので、変更した部分だけを載せます。`PaymentArrives` と `Next` は差し替え、`LatePaymentArrives` は追加です。

```tla
\* 決済完了の通知が届く（修正版: 仮押さえ中のときだけ確定する）
PaymentArrives(u) ==
    /\ status[u] = "held"
    /\ status' = [status EXCEPT ![u] = "confirmed"]
    /\ UNCHANGED holder

\* 期限切れの後に届いた決済通知は確定せず、返金に回す
LatePaymentArrives(u) ==
    /\ status[u] = "expired"
    /\ status' = [status EXCEPT ![u] = "refunded"]
    /\ UNCHANGED holder

Next == \E u \in Users :
    Hold(u) \/ Expire(u) \/ PaymentArrives(u) \/ LatePaymentArrives(u)
```

同じ設定で回すと、21 個の異なる状態をすべて探索して違反なしで終わりました。

```text
Model checking completed. No error has been found.
29 states generated, 21 distinct states found, 0 states left on queue.
```

ここで、バグ版が先に**違反を出せていた**ことが意味を持ちます。一度も失敗したことのない検査は、何も確かめていないのと区別がつきません。壊れた版で反例が出ることを確かめてから、直した版で通ることを見る。これは「[陽性対照](/blogs/posts/2026/11/positive-control-in-systems/)」の考え方そのものです（wiki の「[陽性対照（ポジティブコントロール）](/blogs/wiki/concepts/positive-control/)」も参照）。

TLC が探索した状態グラフそのものを見たいときは、`-dump dot` で出力して Graphviz で描けます。手順は「[TLA+ の TLC が出力する .dot ファイルとは](/blogs/posts/2026/11/tlc-dot-state-graph/)」で紹介しました。

## PStack と AI を使った開発フロー

スライドの後半は、ここまでの手順を AI と PStack で普段の開発に組み込む話です。

### なぜ今、取り入れやすいのか

形式検証の従来の課題は、**モデルを書く負担**でした。AI がコードを大量に書くようになって、むしろ検証のほうが開発のボトルネックになる、という指摘もあります（「[AIコード生成時代に形式手法が実用段階へ](/blogs/posts/2026/06/formal-methods-ai-verification/)」）。記法の習得、状態の整理、モデルと実装の照合に時間がかかります。スライドは、AI と PStack によって役割分担が次のように変わったと整理しています。

| 担当 | 役割 |
|---|---|
| 人 | 業務ルール・モデルの前提・実装との整合性を確認する |
| AI | 実装を読んでモデル案を書き、反例を実コードで試すテストを作る |
| PStack | 適した検証器を選び、検証・反例・変更時の見直しの手順を揃える |
| TLC | 状態を探索する |

### 4 ステップのワークフロー

スライドの実践ワークフローは 4 ステップで、どのステップも「人間 ＋ AI」の担当です。

1. **ルールと範囲の決定**：業務ルール・検証範囲・前提を整理する
2. **モデル作成と探索**：AI がモデルを作り、人が確認し、TLC で探索する
3. **実コードで再現**：反例を実コードで再現してテストにする。再現できなければモデルの前提を見直す
4. **コード修正と再検証**：修正後、モデルと実装を照合し、再検査とテストを行う

TLC を AI の開発ループに組み込んだ別の実装例として、筆者がメンテナンスしている spec-loop の作りを「[spec-loop は TLC をどう使っているか](/blogs/posts/2026/11/spec-loop-tlc-formal-checker/)」で紹介しています。

対話のイメージは次のようになります。

> 開発者：「予約確定処理で『同じ枠に二重予約されないこと』を形式検証して」
>
> AI：「TLA+ モデルを書き、TLC で到達できる状態を調べました。期限切れ後の遅延決済通知で二重予約になる反例を検出しました」
>
> AI：「実コードで反例を再現しました。失効済みの予約を確定しないよう修正し、回帰テストを追加しました」

### PStack の関連 Skill

スライドが挙げている PStack の Skill は次の 3 つです。どれも `disable-model-invocation: true` が付いていて、ユーザーが明示的に呼んだときだけ動きます。

| Skill | 役割 |
|---|---|
| `/create-formal-verification-skill` | 対象コードと守る性質を選び、適した検証器で 1 つ検証して、次のエージェントが変更のたびに再検査できる**プロジェクト専用の検証 Skill** を生成する |
| `/statechart` | TLA+ のモデルから、状態遷移図と、違反状態に至る最短経路を可視化する |
| `/maintain-formal-verification-skill` | コードが変わった後に、検証がまだコードを正しく表しているかを見直し、モデル・ハーネス・性質を更新して再検査する |

スライドが注記しているとおり、PStack は TLA+ 専用ではありません。`/create-formal-verification-skill` の `SKILL.md` は「問いが道具を選ぶ」として、操作の順番が問題ならモデル検査器（既定は TLA+）、コードがすべての入力で正しく振る舞うかなら実コード上で動く検証器、サイズによらず成り立つ必要がある性質なら証明、と使い分ける方針を書いています。SMT ソルバについては「[Z3 とは？](/blogs/posts/2026/11/z3-smt-solver-intro/)」、証明で仕様を書くやり方については「[Lean の形式仕様を正本にしてテストを生成する](/blogs/posts/2026/11/lean-formal-spec-as-source/)」で扱いました。

`SKILL.md` を読むと、スライドの 4 ステップを支える約束事がいくつも書かれています。

- **失敗できること**：一度も失敗したことのない検査は何も証明しない。守る性質を壊した版（チェックを外す、手順を入れ替える）で、検査が失敗することを見せる
- **発見は発見のまま**：現在のコードが性質を破るなら、反例をコードの言葉で報告する。検査を通すために性質やモデルを弱めない
- **範囲に正直**：何をどの範囲・前提で検証し、何を外したかを書く。成功が保証するのはモデルの範囲だけ
- **コードと歩調を合わせる**：各検査がどのファイル・関数を対象にし、どのコミットで最後に照合したかを記録する

`/maintain-formal-verification-skill` は、この最後の点を受け持ちます。コードが変わったのに検証が変わらないと、**もう存在しないコードを表したモデルが通り続ける**ことがあります。それが証明に見えてしまうのが一番危ない、というのがこの Skill の問題意識です。各検査を「in sync」「updated」「bug」「blocked」のどれかに判定し、失敗したときはそれが検証のずれ（drift）なのかコードのバグなのかを、反例を実コードで再生して見分けます。

`/statechart` を使って、検証の前に状態遷移をモデルにして図で確かめるやり方は、「[形式検証 Skill を作る前に状態遷移をモデルにする](/blogs/posts/2026/11/statechart-before-formal-verification/)」で詳しく書きました。

### PStack を Claude Code にインストールする

PStack は Claude Code にもプラグインとして入れられます。シェルではなく、Claude Code のプロンプトで実行します。

```text
/plugin marketplace add cursor/plugins
/plugin install pstack@cursor-plugins
```

Claude Code ではプラグインのコマンドに接頭辞が付くので、`/pstack:create-formal-verification-skill` のように呼びます。

## モデル検査の限界

スライドが繰り返し強調しているのが限界です。

- 検査の結果は、**モデル化した範囲・前提・検証対象の性質に限られる**
- 検査が成功しても、**実装の正しさは保証されない**。実装との整合性は別に確かめる必要がある
- モデルの規模によっては**状態爆発**が起きる（状態数を減らすモデリングの工夫は「[TLA+ のモデル検査器 TLC を速くする](/blogs/posts/2026/11/tla-plus-tlc-performance-tuning/)」を参照）

今回の予約モデルでも、利用者 2 人・枠 1 つという範囲で「違反なし」と言えたにすぎません。そして、モデルの `PaymentArrives` が実装の決済通知の処理を正しく表しているかどうかは、TLC には分かりません。だからこそ、ワークフローのステップ 3 で反例を実コードで再現し、ステップ 4 でモデルと実装を照合する手順が入っています。

## まとめ

スライドは、形式検証を取り入れる利点を 3 つにまとめています。

- **仕様の抜けを早期に発見できる**：複雑な条件の重なりで起きるルール違反を、実装やリリースの前に見つけられる
- **仕様と検証手順を共有できる**：モデルと回帰テストを資産として残し、改修時の確認に使える
- **記述の負担が減る**：AI がモデルやテストを下書きし、人は前提と整合性の確認に集中できる

導入のコツは、すべての機能に適用しようとしないことです。予約・決済・承認のような、**壊れると影響が大きく、条件が複雑に絡む処理**の 1 ルールから始めるのがおすすめ、とスライドは締めくくっています。

実際に手で回してみると、モデルはこの記事に載せた 40 行ほどのコードで書け、TLC は一瞬で反例を返しました。むしろ時間を使ったのは、`EXTENDS` の不足やデッドロック検査、想定と違う反例の読み解きといった周辺の部分です。こうした部分こそ、AI と PStack の手順に任せやすいところだと感じました。

## 参考

- [Agata さんの投稿（X）](https://x.com/agata/status/2125207613990375720)
- [AI時代の実践・形式検証入門（Google スライド）](https://docs.google.com/presentation/d/1s-ie7b1rD47NUkwSIvdDYCJfrHzWOl-rt1c2hSgeerM/edit)
- [pstack（cursor/plugins）](https://github.com/cursor/plugins/tree/main/pstack)
- [create-formal-verification-skill の SKILL.md](https://github.com/cursor/plugins/blob/main/pstack/skills/create-formal-verification-skill/SKILL.md)
- [maintain-formal-verification-skill の SKILL.md](https://github.com/cursor/plugins/blob/main/pstack/skills/maintain-formal-verification-skill/SKILL.md)
- [statechart の SKILL.md](https://github.com/cursor/plugins/blob/main/pstack/skills/statechart/SKILL.md)
- [The TLA+ Home Page](https://lamport.azurewebsites.net/tla/tla.html)
- [tlaplus/tlaplus（TLC を含む TLA+ Tools）](https://github.com/tlaplus/tlaplus)
