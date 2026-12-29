---
title: "TLA+ と TLC 入門 —「読み出した後、書く前に割り込まれる」バグを登録と退会の小さな例で見つける"
date: 2026-12-13
lastmod: 2026-12-13
slug: "tla-plus-tlc-read-then-write-race"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/897#issuecomment-7668063779"
description: "競合状態（レースコンディション）を TLA+ と TLC で見つける入門。処理を「状態」「手」「守るべきルール」に分けて書き、TLC で手の順番を総当たりして、登録カウンターが読み出しと書き込みの間に割り込まれるバグを見つける。手元の TLC 2026.11.26 で実際に動かした反例、終了コード、修正後の結果まで。"
categories: ["ツール/開発環境"]
tags: ["TLA+", "TLC", "モデル検査", "形式手法", "同時実行制御"]
---

## はじめに

同時に動く登録処理と退会処理のあいだで起きる競合状態（レースコンディション）を TLA+ で書き、TLC で反例を出して直すまでを、手元の TLC で再現します。

題材は、勝又健太さん（[@poly_soft](https://x.com/poly_soft)）が Zenn で公開した入門記事「[TLA+とTLC入門：順番によって起きるバグを形式検証で発見する](https://zenn.dev/polysoft/articles/613da360ca673c)」です。[告知の投稿](https://x.com/poly_soft/status/2130444079817466128)で挙げられている要点は次の 4 つです。

- TLA+ で処理を「状態」と「手」と「守るべきルール」に分けて記述する
- 通常のテストでは見つけにくい「読み出した後、書く前に割り込まれる」バグを、登録と退会の小さな例で実際に見つける
- TLC は起きうる手の順番をすべて試し、ルールが崩れたらそこまでの順番を表示する
- バグを直し、もう一度動かして「エラーなし」になるまでを追う

この記事では、元記事の流れに沿って考え方と書き方を整理したうえで、元記事のモデルを**手元の TLC で実際に動かした結果**を載せます。反例の手順と終了コードは元記事と一致しましたが、TLC の版が違うためか、表示の細部にいくつか違いがありました。

### 登場するプロダクトと用語

| 名前 | 説明 |
|---|---|
| TLA+ | Leslie Lamport が設計した仕様記述言語。システムの状態、状態を変える動き、守るべきルールを論理式で書く |
| TLC | TLA+ のモデル検査器。決めた小さな範囲で、到達できる状態をすべてたどってルール違反を探す |
| 状態 | ある時点の変数の値をまとめたもの |
| 手（アクション） | 状態を変える 1 つの動き。元記事では「途中にほかの処理が割り込めない単位」として定義している |
| 不変条件（invariant） | どの状態でも成り立っていなければならない、値と値の関係。元記事の「守るべきルール」 |
| 反例 | 不変条件が崩れる状態に至るまでの、手の順番 |
| デッドロック | 進めてよい手が 1 つもない状態。TLC は既定でこれをエラーにする |
| 競合状態（レースコンディション） | 同時に動く処理の実行順によって結果が変わってしまう不具合。今回の例は、読み出した古い値で上書きしてしまうロストアップデート型 |
| 状態爆発 | 変数や登場人物を増やすと、調べる状態の数が組み合わせで急増すること。モデル検査のよく知られた弱点 |

## 何が困るのか：読み出した後、書く前に割り込まれる競合状態

登録した人数を数える「登録カウンター」（いまは 0）があり、登録処理が「カウンターを読む → 読んだ値に 1 を足して書く」の 2 段階だとします。X さんと Y さんがほぼ同時に登録すると、2 人の手の並び方は 6 通りあります（後の題材の a〜c さんとは別の例です）。

| # | 順番 | 最後のカウンター |
|---|---|---|
| 1 | X 読む → X 書く → Y 読む → Y 書く | 2（正しい） |
| 2 | X 読む → Y 読む → X 書く → Y 書く | 1（誤り） |
| 3 | X 読む → Y 読む → Y 書く → X 書く | 1（誤り） |
| 4 | Y 読む → X 読む → X 書く → Y 書く | 1（誤り） |
| 5 | Y 読む → X 読む → Y 書く → X 書く | 1（誤り） |
| 6 | Y 読む → Y 書く → X 読む → X 書く | 2（正しい） |

テストではたいてい 1 人ずつ順に進むので、1 番か 6 番しか通りません。2 人がちょうど割り込み合ったときだけ壊れるので、気づかないまま本番に出てしまいます。

6 通りなら手で書き出せますが、処理が長くなったり人数が増えたりすると無理です。そこで役割を分けます。

- **人か AI が書くもの（モデル）**：処理の手と、守るべきルール
- **TLC がすること**：起きうる順番を全部作り、1 手進むごとにルールを確かめる。崩れたら、最初の状態からそこまでの手の順番を表示する

ルールは「最後のカウンターは 2」のような最終値ではなく、「カウンターは登録した人数と常に同じ」のように**値と値の関係**で書くのがポイントです。

## 題材：退会と登録が同時に動くサイト

元記事は、この例を少し広げて、退会と登録が同時に動くケースを扱います。

- 最初の DB：ユーザーテーブル（`users`）に a さんと b さん、登録カウンター（`userCount`）は 2
- 守るべきルール：**登録カウンターの値は、ユーザーテーブルにいる人数と常に同じ**（`UserCountMatches`）
- b さんが退会し、c さんが登録する。2 つの処理は同時に動く

ここで、登録処理にわざとバグを入れます。カウンターを**先に読み出して覚えておき**、あとで「覚えた値 + 1」を書くという実装です。

| 処理 | 手 | 中身 |
|---|---|---|
| 退会 | `DeleteUser(user)` | 1 つのトランザクションで、その人を消し、カウンターから 1 を引く |
| 登録（1 手目） | `ReadUserCount(user)` | カウンターを読み出して覚えておく |
| 登録（2 手目） | `InsertUser(user)` | 1 つのトランザクションで、その人を書き込み、カウンターを「覚えた値 + 1」にする |

### 1 手をどう区切るか

TLA+ の 1 手は「途中にほかの処理が割り込めない単位」です。この例では DB 操作 1 回（1 回の読み出しか、1 回のトランザクション）が 1 手なので、退会は 1 手、登録は 2 手になります。

読み出すだけの `ReadUserCount` も 1 手にするのが重要です。読み出しと書き込みを 1 手にまとめてしまうと、TLC は「読んだ後、書く前に割り込まれる」順番を試せず、バグも見つけられません。元記事は手にするかどうかを次のように整理しています。

| 操作 | 手にするか |
|---|---|
| DB の値を書き換える操作 | する |
| DB の値を読み出し、その値を同じ処理があとで使う操作 | する |
| 読むだけで、守るべきルールに出てくる値を一切書き換えない処理（ログイン時のユーザー検索など） | しない |

### TLC に覚えさせる変数

DB の値（`users`, `userCount`）だけでは足りず、次の 2 つも変数にします。

- `steps`：人ごとに、その人の処理が何手まで済んだか。次にどの手を進めてよいかを決めるのに使う
- `readCounts`：登録処理が 1 手目で読み出したカウンターの値。これを覚えさせないとバグを表現できない

## TLA+ でモデルを書く（状態・手・不変条件）

元記事のモデルに、後述するデッドロック回避の `AllDone` と `Terminating` を足した全体です。`UserCount.tla` として保存します。

```tla
---- MODULE UserCount ----
EXTENDS Naturals, FiniteSets

Withdrawers == {"b@example.com"}          \* 退会処理の引数になる人
Registrants == {"c@example.com"}          \* 登録処理の引数になる人
People == Withdrawers \cup Registrants

VARIABLES users, userCount, steps, readCounts

Init ==
    /\ users = {"a@example.com", "b@example.com"}
    /\ userCount = 2
    /\ steps = [user \in People |-> 0]
    /\ readCounts = [user \in Registrants |-> 0]

DeleteUser(user) ==
    /\ steps[user] = 0
    /\ users' = users \ {user}
    /\ userCount' = userCount - 1
    /\ steps' = [steps EXCEPT ![user] = 1]
    /\ UNCHANGED readCounts

ReadUserCount(user) ==
    /\ steps[user] = 0
    /\ readCounts' = [readCounts EXCEPT ![user] = userCount]
    /\ steps' = [steps EXCEPT ![user] = 1]
    /\ UNCHANGED <<users, userCount>>

InsertUser(user) ==
    /\ steps[user] = 1
    /\ users' = users \cup {user}
    /\ userCount' = readCounts[user] + 1   \* わざと入れたバグ：覚えておいた値に 1 を足す
    /\ steps' = [steps EXCEPT ![user] = 2]
    /\ UNCHANGED readCounts

AllDone ==
    /\ \A user \in Withdrawers : steps[user] = 1
    /\ \A user \in Registrants : steps[user] = 2

Terminating ==
    /\ AllDone
    /\ UNCHANGED <<users, userCount, steps, readCounts>>

Next ==
    \/ \E user \in Withdrawers : DeleteUser(user)
    \/ \E user \in Registrants : ReadUserCount(user) \/ InsertUser(user)
    \/ Terminating

UserCountMatches ==
    userCount = Cardinality(users)
====
```

読むときの要点は次のとおりです。

- **`'` のない行は条件、`'` のある行は代入**。`steps[user] = 0` は「この手を進めてよい条件」、`users' = ...` は「この手を進めた後の値」
- `UNCHANGED x` は `x' = x` の省略形。**手の中で触れない変数は必ず `UNCHANGED` に書く**。書かないと、TLC はその変数が任意の値になってよいと解釈する
- `[user \in People |-> 0]` は、People の全員に 0 を対応させた関数（JavaScript のオブジェクトのようなもの）。`[steps EXCEPT ![user] = 1]` は「user の分だけ 1 にした steps」
- `Next` は、TLC に使わせる手と引数の集合を `\/`（または）で並べたもの。`Next` に並べない手は一度も使われない
- `People` を `\cup` で組み立てておくと、`Registrants` に人を足すだけで `Init` や `Next` にも自動で反映される

### Terminating を足す理由

TLC は、進めてよい手が 1 つもない状態をデッドロックとしてエラーにします。このままだと、全員の処理が終わった正常な状態までデッドロック扱いになってしまいます。

そこで「全員が終わった」ことを表す `AllDone` と、そのときだけ進める何も変えない手 `Terminating` を `Next` に足します。途中で処理が止まった状態では `AllDone` が偽なので、本物のデッドロックはこれまでどおり検出されます。

### 設定ファイル

`Init`、`Next`、`UserCountMatches` は TLA+ の予約語ではなく、自分で付けた名前です。どれが何かを TLC に教えるのが、`.tla` と拡張子だけが違う `UserCount.cfg` です。TLC は同じフォルダにあるこの名前の設定ファイルを自動で読みます。

```text
INIT Init
NEXT Next
INVARIANT UserCountMatches
```

不変条件が複数あるときは `INVARIANT` 行を並べます。`'` を含む式（手）は 1 つの状態だけでは評価できないので、`INVARIANT` には書けません。試しに `INVARIANT Terminating` と書くと、手元の TLC は `The invariant Terminating is not a state predicate` というエラーで止まりました。

## TLC を実行して反例を読む

Java 11 以上と、[TLA+ の GitHub Releases](https://github.com/tlaplus/tlaplus/releases) から入手した `tla2tools.jar` を用意し、`.tla` と `.cfg` と同じフォルダで次を実行します。2 行目で終了コードを確かめられます。

```bash
java -cp tla2tools.jar tlc2.TLC UserCount.tla
echo $?
```

Releases には、安定版（執筆時点の最新は 2024 年 8 月の v1.7.4）と、より新しいプレリリース（v1.8.0 や `rolling`）が並んでいます。版によって出力の細部が変わるので、手元の jar は起動時の表示（`TLC2 Version 2026.11.26.020825`）で示します。Java は 22 です。

以下がその結果です。冒頭のパース関連の行は省きました。

```text
Error: Invariant UserCountMatches is violated.
Error: The behavior up to this point is:
State 1: <Initial predicate>
/\ readCounts = ("c@example.com" :> 0)
/\ users = {"b@example.com", "a@example.com"}
/\ steps = ("b@example.com" :> 0 @@ "c@example.com" :> 0)
/\ userCount = 2

State 2: <ReadUserCount("c@example.com") line 24, col 5 to line 27, col 37 of module UserCount>
/\ readCounts = ("c@example.com" :> 2)
/\ users = {"b@example.com", "a@example.com"}
/\ steps = ("b@example.com" :> 0 @@ "c@example.com" :> 1)
/\ userCount = 2

State 3: <DeleteUser("b@example.com") line 17, col 5 to line 21, col 27 of module UserCount>
/\ readCounts = ("c@example.com" :> 2)
/\ users = {"a@example.com"}
/\ steps = ("b@example.com" :> 1 @@ "c@example.com" :> 1)
/\ userCount = 1

State 4: <InsertUser("c@example.com") line 30, col 5 to line 34, col 27 of module UserCount>
/\ readCounts = ("c@example.com" :> 2)
/\ users = {"c@example.com", "a@example.com"}
/\ steps = ("b@example.com" :> 1 @@ "c@example.com" :> 2)
/\ userCount = 3

8 states generated, 8 distinct states found, 2 states left on queue.
The depth of the complete state graph search is 4.
```

`:>` と `@@` は関数の表記で、`("b@example.com" :> 0 @@ "c@example.com" :> 1)` は JavaScript でいう `{"b@example.com": 0, "c@example.com": 1}` です。

c さんが登録カウンター（2）を読み出した後、書き込む前に b さんの退会が 1 を引き、最後に c さんが「覚えた 2 + 1 = 3」を書きます。登録されているのは a さんと c さんの 2 人なのに、カウンターは 3 です。

![TLC が見つけた反例のシーケンス図。c さんの登録処理が ReadUserCount で登録カウンター 2 を読み出して覚えた後、b さんの退会処理が DeleteUser で b を消してカウンターを 1 にし、その後 c さんが InsertUser で覚えておいた 2 に 1 を足した 3 を書き込むため、users は a と c の 2 人なのに userCount が 3 になり、不変条件 UserCountMatches が崩れる](/blogs/images/tla-plus-tlc-read-then-write-race-sequence.png)

TLC は既定で幅優先（1 手で行ける状態を全部調べてから 2 手目に進む順番）で探索します。そのため、表示される反例は、ルールが崩れるまでの手数が最も少ないものになります。

### 元記事の表示との違い

反例の手順（Read → Delete → Insert）と結論は元記事と同じですが、手元の版では表示に 2 つ違いがありました。

- **手の引数が表示される**。元記事の出力は `<ReadUserCount line 30, ...>` のように手の名前だけで、「だれの手かは steps の値が変わった人を見て読み取る」と説明しています。手元の 2026.11.26 では `<ReadUserCount("c@example.com") ...>` と引数まで出ました
- **状態数の行が違う**。元記事は `11 states generated, 9 distinct states found, 0 states left on queue.` ですが、手元では `8 states generated, 8 distinct states found, 2 states left on queue.` でした。TLC は違反を見つけた時点で探索を打ち切ります。そのため、この行は「そこまでに作った状態の数」を表し、版や探索の進み方で変わりえます

反例の読み方を学ぶうえでは、どちらの版でも困ることはありません。ただ、記事の出力と 1 文字ずつ見比べながら試すと戸惑うかもしれないので、書き留めておきます。

### TLC の終了コードは CI でそのまま使える

TLC は結果に応じて終了コードを変えます。元記事の表をもとに、手元でも 3 通りを確かめました（デッドロックは、修正版モデルから `\/ Terminating` を外して発生させています）。

| 終了コード | 結果 |
|---|---|
| 0 | 不変条件違反もデッドロックもなかった |
| 11 | デッドロックが見つかった |
| 12 | 不変条件違反が見つかった |

0 以外は失敗なので、CI に組み込めばそのまま「落ちたらバグあり」として扱えます。

## トランザクションで 1 手にまとめて直し、TLC で再検証する

原因は、登録処理の「読み出す」と「書く」が別の手に分かれ、その間に退会が割り込めることでした。修正は、先読みをやめ、**トランザクションの中で現在のカウンターに 1 を足す**ことです。これで登録は 1 手になり、`readCounts` も不要になります。バグ入りのモデルからの変更点は次の 3 つです。

- `ReadUserCount` と `InsertUser` を、1 手の `RegisterUser` にまとめた
- 変数 `readCounts` を消した（関連する `UNCHANGED` も削除）
- `AllDone` の登録側の条件を `steps[user] = 2` から `steps[user] = 1` に変えた

```tla
---- MODULE UserCount ----
EXTENDS Naturals, FiniteSets

Withdrawers == {"b@example.com"}
Registrants == {"c@example.com"}
People == Withdrawers \cup Registrants

VARIABLES users, userCount, steps

Init ==
    /\ users = {"a@example.com", "b@example.com"}
    /\ userCount = 2
    /\ steps = [user \in People |-> 0]

DeleteUser(user) ==
    /\ steps[user] = 0
    /\ users' = users \ {user}
    /\ userCount' = userCount - 1
    /\ steps' = [steps EXCEPT ![user] = 1]

RegisterUser(user) ==                  \* 読み出しと書き込みを 1 トランザクション = 1 手に
    /\ steps[user] = 0
    /\ users' = users \cup {user}
    /\ userCount' = userCount + 1
    /\ steps' = [steps EXCEPT ![user] = 1]

AllDone ==
    /\ \A user \in Withdrawers : steps[user] = 1
    /\ \A user \in Registrants : steps[user] = 1

Terminating ==
    /\ AllDone
    /\ UNCHANGED <<users, userCount, steps>>

Next ==
    \/ \E user \in Withdrawers : DeleteUser(user)
    \/ \E user \in Registrants : RegisterUser(user)
    \/ Terminating

UserCountMatches ==
    userCount = Cardinality(users)
====
```

同じコマンドで動かすと、終了コード 0 で次のように終わりました。こちらの状態数は元記事と同じです。

```text
Model checking completed. No error has been found.
6 states generated, 4 distinct states found, 0 states left on queue.
The depth of the complete state graph search is 3.
```

「エラーなし」は、**決めた小さな範囲（b さんと c さんの 2 人）の中では**ルールが崩れる順番がなかった、という意味です。人数を増やしても大丈夫だという保証ではありません。

## Lean（定理証明）との違い

元記事は、著者が前回の記事で扱った Lean による形式検証と対比して、TLA+ と TLC を位置づけています。どちらも「テストで用意したケースだけ」ではなく「すべてのケース」を調べますが、何を「すべて」調べるかが違います。

| | Lean | TLA+ と TLC |
|---|---|---|
| 調べ方 | 命題を証明する（定理証明） | 起きうる順番を全部試す（モデル検査） |
| 何を「すべて」調べるか | すべての入力 | 決めた小さな範囲（人数や件数）の中の、すべての手の順番 |
| 得意なこと | 1 つの関数の計算が仕様どおりか | 同時に動く処理が割り込み合ったとき、値の関係が崩れないか |
| 証明 | 書く必要がある | 不要。TLC が自動で調べる |
| バグがあるとき | 証明が通らない | ルールが崩れるまでの手の順番を 1 手ずつ表示する |

Lean で正しさを証明した関数でも、2 つのリクエストが同時に来て、DB の値を読んでから書くまでの間に割り込まれると、値の関係が崩れることがあります。元記事はこの点から、両者は置き換え合うものではなく補い合うものだ、としています。

## 使える範囲と、モデルの切り出し方

元記事は FAQ で、実務に持ち込むときの勘所をまとめています。

- **状態爆発は実際に起きる**。TLC は同じ状態（変数の値がすべて同じ）に 2 回目に着いたときはその先を調べ直さないので、順番の数ほどは増えない。それでも「リクエストは 3 件まで」「メールアドレスは 2 種類」のように範囲を小さく決める
- **同時実行のバグの多くは 2〜3 件のリクエストの間で起きる**、というのが TLA+ 利用者の経験則だという
- **DB の列は全部書かない**。守るべきルールに出てくる値（メールアドレス、登録カウンターなど）だけを書き、ニックネームや作成日時のようにほかの値と決まりがない列は書かない
- **ルールに出てくる値を書き換える処理は、すべて 1 つのモデルに書く**。書き忘れた処理との割り込みは TLC が試せない。管理者がユーザーを消す処理を足したら、モデルにも足す
- **1 手の区切りはストア層（`store`、DB を読み書きする所）を見て決める**。リポジトリ（`repository`）のようなインターフェースだけでは、トランザクションでまとまっているかどうかがわからない

つまり TLC は、サービス全体の正しさを調べる道具ではありません。お金や登録数のように「増えたり消えたりしたら困る値」に絞り、同時に書き換える数か所を深く調べる道具です。モデルは本体のコードとは別に書くので、コードとずれれば不具合を見落とす、という限界も元記事は明記しています。

## まとめ

- TLA+ では、処理を「状態」「手（割り込めない単位）」「守るべきルール（値どうしの関係）」に分けて書く
- 「読み出した後、書く前に割り込まれる」バグを見つけるには、**読み出しも 1 手として独立させる**のが鍵になる
- TLC は手の順番を総当たりし、ルールが崩れたら最短の反例を 1 手ずつ表示する。終了コード（0 / 11 / 12）でそのまま CI に載せられる
- 「エラーなし」は決めた範囲の中での話。モデルに入れる値と処理の選び方が、見落としと状態爆発のバランスを決める

TLA+ の構文に初めて触れる人でも、`'` の有無で条件と代入を見分ける、触れない変数は `UNCHANGED` に書く、という 2 点を押さえれば、元記事のモデルは十分に読めます。TLC そのものの仕組み（検証できる性質や状態爆発の扱い）は「[TLA+ のモデル検査器 TLC とは](/blogs/posts/2026/11/tla-plus-tlc-model-checker/)」に、AI エージェントの Skill から TLA+ を回す例は「[PStack と TLA+ で始める AI 時代の形式検証](/blogs/posts/2026/12/pstack-tla-plus-formal-verification-intro/)」にまとめています。
