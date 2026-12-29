---
title: "TLA+ と TLC"
description: "Leslie Lamport が考案した形式仕様記述言語 TLA+ と、そのモデル検査器 TLC。設計の到達しうる全状態を探索し、不変条件違反・デッドロック・活性の破れを反例トレースつきで返す。並行処理や分散システムの設計バグを実装前に見つける道具"
date: 2026-11-09
lastmod: 2026-12-29
aliases: ["TLA+", "TLC", "tla2tools", "-dump dot", "状態グラフ", "tla2tools.jar", "TLAPS", "TLA+ Toolbox", "Temporal Logic of Actions", "モデル検査器", "PlusCal", "design accelerator", "TLC の終了コード", "UNCHANGED", "トレース検証"]
related_posts:
  - "/posts/2026/11/tla-plus-tlc-model-checker/"
  - "/posts/2026/11/quint-formal-specification-language/"
  - "/posts/2026/11/spec-loop-tlc-formal-checker/"
  - "/posts/2026/10/formal-methods-claude-code-spec-check/"
  - "/posts/2026/11/contract-formal-verification/"
  - "/posts/2026/11/positive-control-in-systems/"
  - "/posts/2026/11/tla-plus-tlc-performance-tuning/"
  - "/posts/2026/11/tlc-dot-state-graph/"
  - "/posts/2026/12/pstack-tla-plus-formal-verification-intro/"
  - "/posts/2026/12/tla-plus-design-accelerator/"
  - "/posts/2026/12/tlc-performance-issues/"
  - "/posts/2026/12/tla-plus-tlc-read-then-write-race/"
  - "/posts/2026/12/specular-push-button-model-checking/"
tags: ["TLA+", "TLC", "形式手法", "モデル検査", "ソフトウェア検証", "同時実行制御", "分散システム"]
---

## 概要

**TLA+**（Temporal Logic of Actions）は、Leslie Lamport（2013 年チューリング賞）が考案した形式仕様記述言語。システムの状態（変数）と、状態がどう変わりうるか（アクション）を数学的に書く。**TLC** はその仕様を読み込み、到達しうる状態をすべて列挙して性質を検査するモデル検査器で、「TLA+ の検査器」と言えばふつう TLC を指す。

テストが人間の思いついた実行順しか試さないのに対し、TLC は**ありうる実行順（インターリーブ）をすべて試す**。並行処理・分散システムの競合状態を、コードを書く前の設計段階で見つけるのが役目。AWS や Microsoft Azure の設計検証で使われてきた。

## 詳細

### 道具の構成

| 名前 | 役割 |
|---|---|
| TLA+ | 仕様を書く言語。型は持たない |
| TLC | 到達状態を列挙して性質を検査するモデル検査器。`tla2tools.jar` に含まれる |
| TLAPS | TLA+ Proof System。性質を数学的に証明する対話的な証明系 |
| TLA+ Toolbox / VS Code 拡張 | TLC を呼び出す IDE（Toolbox は Eclipse ベース） |

いずれも公式の `tlaplus` プロジェクトが提供し、`tla2tools.jar` は tlaplus/tlaplus の GitHub Releases から入手できる。コマンドラインからは次のように実行する（仕様 `.tla` と、定数や検査する性質を書く設定 `.cfg` を渡す）。

```bash
java -cp tla2tools.jar tlc2.TLC -config Stock.cfg Stock.tla
```

### 書き方の要点

- 次の状態はプライム付き（`stock'`）で書き、各アクションは割り込まれずに実行される 1 ステップを表す
- `Init`（初期状態）と `Next`（遷移ルール）を書き、`Spec == Init /\ [][Next]_vars /\ WF_vars(Next)` のようにまとめる
- 設定ファイルの `CONSTANTS` で定数（購入者 `{b1, b2}` などのモデル値）を与え、`INVARIANT` に不変条件、`PROPERTY` に時相性質を指定する
- 全員が終わったあとに何も変えないステップ（`Done`）を置かないと、正常終了がデッドロックとして報告される
  - 「確定して終わる」のが正常な終わり方なら、`.cfg` に `CHECK_DEADLOCK FALSE` を書いて検査自体を外してもよい（CLI の `-deadlock` と同じ）
- `Cardinality` を使うには `FiniteSets`、`<=` などの比較演算子には `Naturals` が要る。`EXTENDS Naturals, FiniteSets` を忘れると `Could not find declaration or definition of symbol '<='` で止まる
- `'` のない行はその手を進めてよい条件、`'` のある行は手の後の値。**手の中で触れない変数は `UNCHANGED` に必ず書く**（書かないと任意の値になってよいと解釈される）。`Next` に並べなかった手は一度も使われない
- `INVARIANT` に書けるのは 1 つの状態で評価できる述語だけで、`'` を含む手を書くと `is not a state predicate` で止まる。不変条件は「最終値が 2」ではなく「カウンター = 登録人数」のような**値と値の関係**で書く
- **1 手の区切りが検出力を決める**：1 手は割り込まれない単位（DB の 1 回の読み出しや 1 トランザクション）。後で使う値を読み出す操作も独立した手にしないと、「読んだ後、書く前に割り込まれる」順番を TLC が試せない（[競合状態](/blogs/wiki/concepts/race-condition/)）。区切りはリポジトリのインターフェースではなく、トランザクションの境界が見えるストア層を見て決める
- 終了コードは 0（違反なし）・11（デッドロック）・12（不変条件違反）で、そのまま CI の成否に使える

### 探索の仕組み

1. `Init` を満たす初期状態をすべて作る
2. `Next` を各状態に適用し、到達できる状態をすべて辿る。どのプロセスが次に動くかの組み合わせも別々の遷移として扱う
3. 性質を破る状態を見つけたら、初期状態からの手順（トレース）を出して止まる

既定は**幅優先**なので、安全性の違反は**最短の反例トレース**として返る（複数ワーカーでは厳密に最短とは限らない）。`-dfid` で反復深化の深さ優先、`-simulate` でランダムシミュレーション、`-continue` で最初の違反で止めずに続行する。

例：在庫 1 個を 2 人が「確認 → 減算」の 2 ステップで買うモデルでは、到達状態は 10 個。「b1 確認 → b2 確認 → b1 減算 → b2 減算」の 4 ステップで在庫が -1 になる反例を TLC が返す。確認と減算を 1 ステップ（アトミック）にすると、この実行順は存在しなくなる。

最短の反例は、人が思い描いたシナリオと一致するとは限らない。会議室予約のモデル（仮押さえ → 期限切れ → 遅れて届く決済通知）では、想定した「B が先に確定し、A の遅延通知で二重予約」ではなく、「A の遅延通知で A が確定し、枠は空いたままなので B も確定」という別の経路が返った。同じ欠陥から来る別の道筋で、反例が想定とずれたこと自体が「枠の持ち主を更新していない」という 2 つ目の欠陥の手がかりになった。修正版（仮押さえ中だけ確定し、期限切れ後の通知は返金に回す）は 21 状態を探索して違反なし。壊れた版で違反が出ることを先に見ておくのが[陽性対照](/blogs/wiki/concepts/positive-control/)になる。

### 検証できる性質

| 種類 | 意味 | 指定 | 反例の形 |
|---|---|---|---|
| 不変条件（安全性） | どの実行順でも常に成り立つ | `INVARIANT` | 違反に至る有限の手順 |
| デッドロック（安全性） | どのアクションも実行できない状態 | 既定で検査。`-deadlock` で外す | 止まった状態までの手順 |
| 活性 | いつか必ず良いことが起きる（`<>P`、`P ~> Q`） | `PROPERTY` | 同じ状態に戻るループを含むトレース |

活性の検査には**公平性**の仮定（`WF_vars(Next)` など）が要る。仮定がないと「ずっと足踏みする」実行が許され、「いつか終わる」が成り立たない。

### 実績

2015 年の論文「How Amazon Web Services Uses Formal Methods」（Communications of the ACM）は、S3 や DynamoDB の設計に TLA+ を使った経験を報告している。DynamoDB では、TLC が見つけたバグの最短反例が **35 ステップ**に及んだ。Microsoft は Azure Cosmos DB の 5 つの一貫性レベルの仕様を [Azure/azure-cosmos-tla](https://github.com/Azure/azure-cosmos-tla) で公開している。

### 検証より「設計を加速する道具」として

Murat Demirbas（AWS を経て MongoDB Research）は、WPaxos・Cosmos DB・Aurora DSQL・LeaseGuard・MongoDB 分散トランザクションなど 8 つの案件の経験から、TLA+ の主な価値は検証ではなく**設計の探索を速めること**だと論じている（2026-03）。実装の操作的な発想から離れ、システム全体の状態に対する述語で考えるので、プロトコル案を素早く試して捨てられる。誤った設計を忠実に実装したコードは、実装のテストをいくら厚くしても欠陥が見えない。教訓は 4 つの軸にまとまる。

| 軸 | 教訓 | 案件 |
|---|---|---|
| いつ書くか | 早いほどよい。ただし稼働中のシステムに後付けしたモデルも、理解の深化とテストの供給源として生き続ける | WPaxos、MongoDB（トレースから数千件の単体テストを生成し WiredTiger に適用） |
| 何を書くか | 内部の実装ではなく、外から観測できる性質（クライアントの操作履歴に対する述語）だけを最小限に書く。アトミック性の粒度は細かく取り、インターリーブを検査器に網羅させる | Cosmos DB、StableEmptySet |
| 何のために | 正しさの確認より設計の発見。コーナーケースを制御フローの継ぎ足しで塞ぐのをやめ、解空間を探す。大人数チームの共通言語にもなる | LeaseGuard（書く途中で最適化を 2 つ発見）、Secondary Index、Aurora DSQL |
| その後どうつなぐか | P 言語や Rust のモデル、仕様から作るテストへ引き継ぐ | Aurora DSQL、PowerSet Paxos |

PowerSet Paxos では TLA+ での設計の洗練に約 3 か月、コードへの翻訳は約 1 週間だった。「コードは安い。壊れたアルゴリズムをテストするのが高い」が Demirbas の要約で、形式手法が高コストだという通説への反証として読める。

### 限界と対策

- **状態爆発**：ノード数・バッファサイズ・メッセージ数が増えると状態が組み合わせ的に増える。まず TLC の出力の Distinct states を見て、状態数が多すぎるのか、状態数は少ないのに活性の検査や実行環境が重いのかを切り分ける。対策は効果の大きい順に次のとおり
  - **モデリングで状態を減らす**（効果が最も大きい）
    - 定数を小さく取る（並行処理のバグの多くはノード 2〜3 台で再現する。small scope hypothesis）
    - 対称性：`Permutations(Buyers)` を返す演算子を `SYMMETRY` に指定して同一視する。活性の検査と組み合わせると違反を見逃すことがあるので、不変条件だけの構成で使う
    - `CONSTRAINT`：キュー長やカウンタに上限を置き、超えた状態から先を探索しない
    - ローカルな処理は 1 つのアクションにまとめ、インターリーブを減らす。検証に関係しない変数は削るか最小限の値に抽象化する
    - `VIEW`：デバッグ用の変数を状態の同一性判定から外す。外した変数が遷移や不変条件に効くと探索漏れになる
  - **実行の調整**：`-workers auto` で並列化（CLI の既定は 1）、`-Xmx` でヒープを増やし `-XX:+UseParallelGC` を付ける、`-fpmem` で指紋の保存に回すメモリを増やす。修正中は `PROPERTY` を外して `INVARIANT` だけを回す（活性の検査は強連結成分の解析が要り重い）
  - **検証方法の切り替え**：`-simulate` でランダムな実行を深くたどる、大きい構成は CI や夜間に回す、[Quint](/blogs/wiki/tools/quint/) でも使う SMT ベースの Apalache で有界モデル検査をする
  - `CONSTRAINT` や `VIEW` で絞った後の「違反なし」は、下の空振りの確認とセットで扱う
- **TLC 本体の未解決の性能課題**（tlaplus/tlaplus の open Issue、2026-12 時点）：利用者側で避けられるものと、待つしかないものがある
  - 並列化の頭打ち（#396）：未探索状態のキューが 1 本のグローバルロックで守られ、`-workers` を増やしてもある所から伸びない。ワーカーごとのキューの試作はほぼ線形に伸びたが本体には入っていない
  - 束縛の探索（#35）：2017 年の計測で実行時間の約 25% が `Context`（名前→値の連結リスト）のたどりだった。深い `LET` や量化子の入れ子はそれだけで遅くなりうる
  - `INSTANCE` の書き方（#482）：重い定数（ファイルから読む大きな列など）は名前つきの `INSTANCE` で取り込みトップレベルの定義に束ねる。名前なしや `LET` 内の取り込みでは定数のキャッシュが効かず、同じ意味で約 20 倍遅くなった例がある
  - 対称性（#126）：状態ごとに全置換を当てて最小の指紋を探すので、置換の数（集合の大きさの階乗）が勝つと `SYMMETRY` を入れたほうが遅い。入れた場合と入れない場合の両方で測る
  - 起動時のゼロ埋め（#227）：既定の `OffHeapDiskFPSet` は確保した領域をゼロで埋める。小さなモデルを何度も回すなら割り当てを減らすか `-Dtlc2.tool.fp.FPSet.impl=tlc2.tool.fp.MSBDiskFPSet`
  - 状態ファイルの圧縮（#754）：`-gzip` でディスク使用量は約 88% 減るが、仕様によっては 2 割ほど遅くなる。既定は off
- **モデルと実装の差**：TLC が見るのはモデルであって実装ではない。反例は実装のテストで再現させてからバグと判断する
- **「違反なし」は空振りを疑う**：ガード条件の書き間違いで肝心の状態に到達しないモデルでも検査は「成功」する。`stock = InitStock` のような**破られるべき性質**を置き、違反が出ることを確かめる

### 状態グラフを出力する（`-dump dot`）

`-dump dot <ファイル>` を付けると、TLC が到達した**全状態（ノード）と遷移（エッジ）**を Graphviz の DOT 言語で書き出す（`dot` を省くと TLA+ の式で状態を列挙した `.dump`）。Toolbox では「TLC Options」の「Visualize state graph after completion of model checking」に当たる。既定はオフ。

- `dot` の後ろにカンマ区切りで `colorize`（アクションごとに色分けと凡例）、`actionlabels`（矢印にアクション名）、`constrained`（`CONSTRAINT` で外れた状態も薄い黄色で含める）、`snapshot`（途中経過の DOT を書き出す）を足せる
- ノード ID は状態のフィンガープリント（64 ビット）、`label` に `/\ 変数 = 値`、塗りつぶし（`style = filled`）が初期状態、`{rank = same; ...}` は初期状態からの深さでそろえる指定
- **出ていく矢印のないノードがデッドロック**。`-deadlock` で検査を外すと探索が最後まで進み、行き止まりがグラフに残る
- 画像化は `dot -Tpng` / `-Tsvg`。SVG ならツールチップで状態の値を見られる。オンラインの描画ツールに貼るときは仕様の値が外に出る点に注意
- 出力のオン・オフで検査結果は変わらない（失うのは全体図だけ）。数十〜数百状態の小さなモデルで、遷移の形を確かめる・学習する・ツールの入力にする用途に限り、**大きなモデルでオンのままにしない**（ファイルが巨大になり描画が終わらず、検査も遅くなる）
- 反例だけを図にするなら `-dumpTrace dot <ファイル>`（CommunityModules がクラスパスに必要）

プログラムで読むときは `-continue`（違反後も探索を続けてグラフを最後まで書き、違反した全状態を報告）と `-fp 0`（実行ごとにランダムな多項式を固定してノード ID を安定させる）を付ける。spec-loop の `formal-statechart.py` は `-continue -dump dot,actionlabels` の出力を読み、対応表で利用者の言葉に置き換えて Mermaid の状態遷移図にする。図を LLM に描かせずに TLC が到達した状態だけから作るためで、対応表の当て漏れも全ノード・全エッジと突き合わせて検出する（[状態遷移モデル](/blogs/wiki/concepts/statechart/)）。

### TLAPS との使い分け

TLC は有限のモデルを総当たりするので、保証は絞った範囲内に限られる。任意の台数・任意の長さで成り立つことを示すには TLAPS で証明する（人間が証明の構造を書き、各ステップを自動証明器に検査させる）。手間が大きいので、まず TLC で設計の穴を潰し、特に重要な性質だけを TLAPS で証明するのが現実的な順番。

[Lean](/blogs/wiki/tools/lean/) のような定理証明とは補い合う関係にある。Lean が「1 つの関数の計算がすべての入力で仕様どおりか」を証明で示すのに対し、TLC は「決めた小さな範囲で、同時に動く処理のすべての手の順番」を証明なしで試し、崩れた順番を 1 手ずつ返す。証明済みの関数でも、DB を読んでから書くまでに割り込まれれば値の関係は崩れうる。

### Quint から使う

TLA+ と同じ論理をプログラマ向けの構文で書ける [Quint](/blogs/wiki/tools/quint/) は、`quint verify --backend=tlc` で仕様を TLA+ に変換して TLC に渡せる。在庫の例では TLA+ 版と同じ 10 状態を探索した。ただし Quint 経由の TLC は `-deadlock` 付きで起動されるのでデッドロックを検査しない。

### エージェントの検査役として

[要求仕様書作成ループ](/blogs/wiki/concepts/requirements-spec-loop/)の Claude Code プラグイン spec-loop では、仕様レビューの判定役 Formal Checker が、並行・リトライ・取り消しを含む業務フローの検査に TLC を使う。Java と `tla2tools.jar` が手元に無ければ判定役を起動せず、業務フローの検査を手作業の総当たりで代用することもしない。

TLC の起動コマンドは環境で違うので、spec-loop は付属の `check-tlc.py` で**通るモデル**（終了コード 0 と `No error has been found`）と**違反するモデル**（`is violated`）の 2 つを実際に検査させてから「TLC が使える」とみなす。後者は、起動コマンドを書き間違えて何も検査していないのに「エラーなし」と言う状態を弾く[陽性対照](/blogs/wiki/concepts/positive-control/)。

### 既存のコードから AI にモデルを書かせる

[Specular](/blogs/wiki/tools/specular/) は、AI エージェントが既存のコードから TLA+ モデルを書き、TLC の反例を実コードのテストで再現する。上の「モデルと実装の差」は、実行記録をモデルが再現できるかを調べる**トレース検証**で縮める。ただし確かめられるのは記録した動きだけで、変換の正しさは保証されない。モデルは「リーダーが古くなったときの読み取り」のような場面ごとに小さく分け、状態爆発を避ける。

### ソフトウェア以外のモデル化：契約書

契約の状態（発効・履行中・停止・解除）と、通知・支払い・期限経過によるアクションを TLA+ で書くと、「解除後に新たな履行義務が発生しない」のような不変条件や、終了状態なのにアクションが要求されるデッドロックを反例つきで検出できる。期日や計算式の両立は [SMT ソルバ](/blogs/wiki/concepts/smt-solver/) の担当。

## 関連ページ

- [PStack](/blogs/wiki/tools/pstack/) — TLA+ を既定の検査器にして、形式検証をプロジェクト専用の Skill として組み込む
- [Specular](/blogs/wiki/tools/specular/) — AI がコードから TLA+ モデルを書き、TLC でバグを探す
- [プロパティベーステスト](/blogs/wiki/concepts/property-based-testing/) — 操作の順番を実装に当てて試すステートフルテスト
- [状態遷移モデル（statechart）](/blogs/wiki/concepts/statechart/) — `-dump dot` の状態グラフを図の正本にする
- [形式手法（Formal Methods）](/blogs/wiki/concepts/formal-methods/) — 道具の選び方と LLM との役割分担
- [Quint](/blogs/wiki/tools/quint/) — TLA+ の論理を型付きの構文で書き、Apalache・TLC で検査する
- [要求仕様書作成ループ](/blogs/wiki/concepts/requirements-spec-loop/) — Formal Checker が TLC で業務フローを検査する
- [分散ロック](/blogs/wiki/concepts/distributed-lock/) — 反例で見つかった競合を実装で防ぐ手段の 1 つ
- [ミューテーションテスト](/blogs/wiki/concepts/mutation-testing/) — 「破られるべき性質」で空振りを確かめる考え方が共通
- [陽性対照（ポジティブコントロール）](/blogs/wiki/concepts/positive-control/) — 検査器の呼び方とモデルの両方を疑う
- [SMT ソルバ（Z3）](/blogs/wiki/concepts/smt-solver/) — 数値・条件式の両立を調べる相方
- [競合状態（レースコンディション）](/blogs/wiki/concepts/race-condition/) — 読み出しと書き込みの間の割り込みを TLC で見つける
- [Lean 4](/blogs/wiki/tools/lean/) — 定理証明で計算の正しさを示す。並行の割り込みは TLC の担当

## ソース記事

- [TLA+ のモデル検査器 TLC とは — 起こりうる全状態を総当たりして設計バグを見つける](/blogs/posts/2026/11/tla-plus-tlc-model-checker/) — 2026-11-06
- [Quint とは — TLA+ の論理をプログラマ向けの構文で書く形式仕様記述言語と、TLC との使い分け](/blogs/posts/2026/11/quint-formal-specification-language/) — 2026-11-09
- [spec-loop は TLC をどう使っているか — Formal Checker の設計と、実案件で見えた 2 つの穴](/blogs/posts/2026/11/spec-loop-tlc-formal-checker/) — 2026-11-08
- [形式手法を Claude Code で回す — Z3 と TLA+ で仕様の穴を見つけ、反例をテストに落とす](/blogs/posts/2026/10/formal-methods-claude-code-spec-check/) — 2026-10-09
- [契約書を形式手法で検証する — モデル検査と SMT ソルバで条項の矛盾・デッドロックを見つける](/blogs/posts/2026/11/contract-formal-verification/) — 2026-11-11
- [陽性対照（ポジティブコントロール）とは？ IT の監視・テストで「異常なし」を信じる前に確かめること](/blogs/posts/2026/11/positive-control-in-systems/) — 2026-11-13
- [TLA+ のモデル検査器 TLC を速くする — 状態数を減らすモデリングと実行オプションの調整](/blogs/posts/2026/11/tla-plus-tlc-performance-tuning/) — 2026-11-20
- [TLA+ の TLC が出力する .dot ファイルとは — 状態グラフを Graphviz で可視化する](/blogs/posts/2026/11/tlc-dot-state-graph/) — 2026-11-27
- [PStack と TLA+ で始める AI 時代の形式検証 — 会議室予約の「二重予約」を TLC で見つけるまで](/blogs/posts/2026/12/pstack-tla-plus-formal-verification-intro/) — 2026-12-09
- [TLA+ は「設計を加速する道具」—— Murat Demirbas が 8 つの実案件から引き出した教訓](/blogs/posts/2026/12/tla-plus-design-accelerator/) — 2026-12-11
- [TLC はどこが遅いのか —— tlaplus/tlaplus の未解決の高速化 Issue を読む](/blogs/posts/2026/12/tlc-performance-issues/) — 2026-12-11
- [TLA+ と TLC 入門 —「読み出した後、書く前に割り込まれる」バグを登録と退会の小さな例で見つける](/blogs/posts/2026/12/tla-plus-tlc-read-then-write-race/) — 2026-12-13
- [Specular とは？AI が TLA+ モデルを書き、並行処理・分散システムのバグを見つけて再現するツール](/blogs/posts/2026/12/specular-push-button-model-checking/) — 2026-12-23
