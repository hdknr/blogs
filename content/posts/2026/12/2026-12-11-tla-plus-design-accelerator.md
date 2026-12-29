---
title: "TLA+ は「設計を加速する道具」—— Murat Demirbas が 8 つの実案件から引き出した教訓"
date: 2026-12-11
lastmod: 2026-12-11
slug: "tla-plus-design-accelerator"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/897#issuecomment-7604933534"
description: "Murat Demirbas が WPaxos・Cosmos DB・Aurora DSQL・MongoDB など 8 つの案件で TLA+ を使った経験から、TLA+ は検証ではなく設計を加速する道具だと論じた記事を読み、案件ごとの教訓を整理する。"
categories: ["ツール/開発環境"]
tags: ["TLA+", "形式手法", "モデル検査", "分散システム", "aws"]
---

## はじめに

TLA+ というと「設計が正しいことを証明する（検証する）ための道具」という印象が強いかもしれません。Murat Demirbas は分散システムの研究者で、AWS を経て現在は MongoDB Research に所属しています。彼は 2026 年 3 月のブログ記事 [TLA+ as a Design Accelerator: Lessons from the Industry](https://muratbuffalo.blogspot.com/2026/03/tla-as-design-accelerator-lessons-from.html) で、少し違う見方を示しています。

15 年以上 TLA+ を使ってきた彼の結論は、**TLA+ は「設計を加速する道具（design accelerator）」だ**というものです。コードを書く前に、プロトコルの候補を素早く試し、まずい設計を捨て、筋の良い設計に早く収束させる。検証はその副産物にすぎない、という立場です。

元記事は、TLA+ が AWS、Microsoft Azure、MongoDB、Oracle Cloud、Google、LinkedIn、Datadog、Nike、Intel などで使われていることに触れ、TLA+ Foundation の[産業界での採用事例一覧](https://foundation.tlapl.us/industry/index.html)も紹介しています。そのうえで、大学・Microsoft Azure・AWS・MongoDB で彼が関わった 8 つの TLA+ 案件を振り返り、案件ごとに 1 つずつ教訓を引き出しています。

本稿ではその内容を整理して紹介し、最後に教訓を「いつ・何を・何のために・その後どうつなぐか」の 4 つの軸でまとめ直します。

## 用語の整理

先に、本稿で出てくる用語をまとめておきます。

| 用語 | 意味 |
|---|---|
| TLA+ | Leslie Lamport が考案した仕様記述言語。システムを「状態」と「状態遷移」で記述する |
| PlusCal | TLA+ に変換される、擬似コード風のアルゴリズム記述言語 |
| P 言語 | Microsoft 発の、状態機械ベースでシステムをモデル化・テストする言語 |
| モデル検査 | 仕様から到達しうる状態を機械的に探索し、性質が破れないかを調べる手法 |
| 安全性（safety） | 「悪いことは決して起きない」という性質。不変条件として書く |
| 活性（liveness） | 「良いことはいつか必ず起きる」という性質 |
| 状態爆発 | 考慮すべき状態の組み合わせが指数的に増え、モデル検査が終わらなくなる現象 |
| Paxos / Raft | 複数ノードで 1 つの値（ログ）に合意するための合意アルゴリズム |
| クォーラム | 合意に必要なノードの集合（多数派など） |
| MVCC | 多版型同時実行制御。データの複数バージョンを保持し、読み取りがスナップショットを参照できるようにする方式 |

## なぜ TLA+ は「設計の加速」に効くのか

Demirbas の主張の核は、TLA+ が**考え方の水準を変える**点にあります。

実装を書いているとき、私たちは「この関数がこう呼ばれて、次にこの分岐に入って……」という操作的（operational）な考え方をしています。TLA+ では、システム全体の状態がどう遷移するかを宣言的に書きます。すると、安全性や活性といった性質が、システム全体の状態に対するコンパクトな述語として書けるようになります。

もう 1 つの論点は、**テストだけでは設計の誤りを見つけられない**ことです。並行システムの微妙なバグは、コードの書き間違いではなく設計そのものに潜んでいることがあります。その場合、コードは「誤った設計を忠実に実装している」ので、実装に対するテストをいくら厚くしても設計の欠陥は見えてきません。

## TLA+ 実案件 8 件と教訓

まず全体を表で示します。

| # | 案件 | 年 | 所属 | 教訓 |
|---|---|---|---|---|
| 1 | WPaxos | 2016 | SUNY Buffalo | 早くモデル化せよ |
| 2 | Cosmos DB | 2018 | Microsoft Azure | 最小限にモデル化せよ |
| 3 | Aurora DSQL | 2022〜2023 | AWS | TLA+ はコミュニケーションの道具であり、後続の形式手法やテストの足場になる |
| 4 | StableEmptySet | 2022 | AWS | アトミック性の粒度は慎重に選び、できるだけ細かくせよ |
| 5 | PowerSet Paxos | 2022 | AWS | コードは安い。壊れたアルゴリズムをテストするのは高い |
| 6 | Secondary Index | 2023 | AWS | 実装の発想を捨て、プロトコルの解空間を探せ |
| 7 | LeaseGuard | 2024 | MongoDB Research | 検証よりも設計の発見 |
| 8 | MongoDB 分散トランザクション | 2025 | MongoDB Research | モデルは後付けでも価値があり、設計段階を過ぎても生き続ける |

以下、案件ごとに見ていきます。

### 1. WPaxos —— 早くモデル化せよ

WPaxos は、Demirbas が SUNY Buffalo で博士課程の学生たちと設計した広域（WAN）向けの Paxos です。8 案件のうち唯一の大学での研究案件です。

WPaxos は、柔軟なクォーラム（Flexible Paxos）と多数の並行リーダーを組み合わせています。フェーズ 1 のクォーラムでオブジェクトのリーダー権を確立（または奪取）し、フェーズ 2 のクォーラムで更新をコミットします。フェーズ 2 のクォーラムは主に 1 つのリージョン内に収まるため、ローカルでは低レイテンシでコミットできます。

TLA+ は設計の初期から使われ、ゾーンをまたぐクォーラムの定義を詰めるのに役立ちました。[論文](https://arxiv.org/pdf/1703.08905)の中でも、概念の説明に TLA+/PlusCal の断片が使われています。仕様は [GitHub](https://github.com/ailidani/paxi/blob/master/tla/wpaxos.tla) で公開されています。

**教訓: 早くモデル化せよ（Model early!）**

### 2. Cosmos DB —— 最小限にモデル化せよ

2018 年、Demirbas はサバティカルで Microsoft Azure に滞在し、Cosmos DB の TLA+ モデルに取り組みました。

ここでの工夫は、**内部のレプリケーションエンジンではなく、クライアントから見える整合性の意味論だけをモデル化した**ことです。内部実装まで書き込むと状態爆発を起こします。そこでクライアントの読み書きを「ログとしての履歴（history as a log）」として扱い、各整合性レベルをその履歴に対する性質として定義しました。

| Cosmos DB の整合性レベル | 履歴に対して検査する性質 |
|---|---|
| Strong | 線形化可能性（Linearizability） |
| Bounded Staleness | ReadYourWrite ＋ 古さが K 操作以内 |
| Session | クライアントごとの単調読み取り（MonotonicReadPerClient） |
| Consistent Prefix | リージョンごとの単調書き込み（MonotonicWritePerRegion） |
| Eventual | 最終的な収束（Eventual Convergence） |

レプリケーションも、両リージョンの書き込み履歴をマージ・ソート・重複除去し、最後の値をデータに反映する、という程度の抽象化で表現されています。モデルは [Azure/azure-cosmos-tla](https://github.com/Azure/azure-cosmos-tla) で公開されており、2023 年にはこれを土台にした改良モデルの論文も出ています。

「履歴に対する述語」という発想を、筆者なりに簡略化して書くと次のようなイメージです（元のモデルのコードではありません）。

```tla
\* history: <<[client |-> c, op |-> "read"/"write", val |-> v], ...>> という操作列
\* セッション整合性の一部: 同じクライアントの読み取りは時間を遡らない
MonotonicReadPerClient ==
  \A i, j \in DOMAIN history :
    ( /\ i < j
      /\ history[i].client = history[j].client
      /\ history[i].op = "read"
      /\ history[j].op = "read" )
    => history[i].val <= history[j].val
```

内部で何台のレプリカがどう通信しているかには一切触れず、クライアントが観測した結果だけで性質を書いている点がポイントです。

**教訓: 最小限にモデル化せよ（model minimalistically）**

### 3. Aurora DSQL —— 共通言語として、後続手法の足場として

Aurora DSQL（社内では DistSQL と呼ばれていた）は、AWS の広域分散 SQL データベースです。ステートレスな SQL 計算層、永続ストレージ、レプリケーションされたジャーナル、トランザクションの裁定役（adjudicator）に分かれています。トランザクションは楽観的に、ほぼローカルで実行されます。MVCC のスナップショットで読み、書き込みはバッファしておき、コミット時にだけ全体での競合検証と順序付けを行います。

Demirbas は最初の TLA+ モデルを書きました。このモデルはプロトコルへの確信を高め、不変条件を明確にし、大人数のチームの認識をそろえるのに役立ちました。並行して Marc Brooker が 100 ページを超える設計書と P 言語のモデルを書いています。その後、TLA+ と P のモデルは、より実装に近い Rust のモデルとテストに置き換えられました。DSQL の TLA+ モデルは公開されていません。

DSQL の設計の背景（CAP 定理との関係）は、Demirbas が参照している [Brooker のブログ記事](https://brooker.co.za/blog/2024/12/06/inside-dsql-cap.html)で読めます。AWS 社内での形式手法の歴史については [AWS は形式手法をどう使ったか](/blogs/posts/2026/12/aws-formal-methods-tla-plus/) も参照してください。

**教訓: TLA+ はコミュニケーションの道具であり、後続の形式手法やテストの足場になる**

### 4. StableEmptySet —— アトミック性の粒度はできるだけ細かく

StableEmptySet は、「一度空になったら永遠に空のままである」ことを保証する分散集合です。安全なガベージコレクションのために必要になります。

難しいのは、分散集合では「空かどうか確かめてから追加する」がアトミックにならない点です。複数マシンにまたがって要素の一覧を取得する走査（LIST）はアトミックではないからです。

プロトコルは Ernie Cohen が設計し、Demirbas が TLA+ に翻訳しました。このプロトコルは分散ロックを避けるため、非常に細かい粒度のアトミックな操作で組み立てられています。粒度が細かいほどインターリーブ（操作の割り込み方）の組み合わせが爆発的に増えるため、モデル検査は欠かせないものだったといいます。

避けるべきパターンとして挙げられているのは、分散ロックで擬似的にアトミックな検査を作ることと、コーナーケースを場当たり的に処理することです。

**教訓: アトミック性の粒度は慎重に選び、TLA+ を探索の道具として使って、できるだけ細かくせよ**

### 5. PowerSet Paxos —— コードは安い、壊れたアルゴリズムのテストは高い

Demirbas の AWS での同僚 Chuck Carman は、自身が設計した分散トランザクションプロトコルで状態空間の指数的な爆発に悩んでおり、Demirbas が短期間手伝いました。

記事には Carman 本人の振り返りが引用されていて、工数の内訳が具体的です。

- 設計: 数週間（仕事の後にコーヒーショップで）
- TLA+ による設計の洗練: 約 3 か月
- コードへの翻訳: 約 1 週間
- テストコード: 実装よりずっと長い
  - コードの 75〜80% は、TLA+ 仕様で検査した不変条件をすべて確かめるテスト
  - そのための Java DSL の構築に 1〜2 か月

Carman は、状態機械の遷移まで TLA+ でモデル化しなかったことを悔やんでおり、チームは現在、システムの別の部分のために PlusCal を学んでいるそうです。

設計を TLA+ で固めてしまえば実装自体は 1 週間で済む。高くつくのは、壊れた設計をコードにしてからテストで直そうとすることだ、という対比が印象的です。

**教訓: コードは安い。壊れたアルゴリズムをテストするのは高い（Code is cheap, testing broken algorithms is expensive.）**

### 6. Secondary Index —— 実装の発想を捨てて解空間を探せ

Aurora DSQL で、稼働中のデータベースに一意な二次インデックスを作るプロトコルの案件です。既存データをある時点までさかのぼってインデックスに埋め（バックフィル）、並行して新しい更新も反映し、最後に重複がないかを検査します。

あるエンジニアが 6 ページの設計文書（AWS の「six-pager」）を書いていましたが、コーナーケースが次々に見つかっていました。Demirbas はシアトルのオフィスを訪れた際に TLA+ を勧め、粗い初期モデルを書きました。すると、TLA+ の経験がなかったそのエンジニアが、週末のうちにモデルを改良したそうです。

ここで挙げられている避けるべきパターンは、**制御フローを継ぎ足してプロトコルを育て、コーナーケースを 1 つずつパッチしていく**ことです。実装の発想のままでは、分岐が増えるだけで設計は良くなりません。

**教訓: 実装の発想を捨て、プロトコルの解空間を探せ**

### 7. LeaseGuard —— 検証よりも設計の発見

LeaseGuard は、Raft 向けに設計されたリーダーリースのプロトコルで、リーダーがクラッシュしたときの回復を速くします。Demirbas が MongoDB に移って最初の案件です（詳細は [LeaseGuard: Raft Leases Done Right](https://muratbuffalo.blogspot.com/2025/12/leaseguard-raft-leases-done-right.html)）。

最初の粗いアイデアを TLA+ で書いてみたところ、2 つの最適化が見つかりました。そのうち「継承したリースでの読み取り（inherited lease reads）」は、本人にとっても意外なものだったといいます。もちろん Read Your Writes などの正しさの性質も TLA+ で検査しています。

TLA+ は「できあがった設計が正しいか確かめる」だけでなく、**書いている最中に新しい設計を見つける**ための道具にもなる、という例です。

**教訓: 検証よりも設計の発見（Design discovery over verification.）**

### 8. MongoDB 分散トランザクション —— 後付けのモデルにも価値がある

最後は、MongoDB の分散トランザクションプロトコルを、初めてモジュール化された TLA+ 仕様として書いた案件です。シャード化されたトランザクションのロジックを、ストレージやレプリケーションから切り離して記述しています。

このモデルで、分離性の保証を確かめ、ReadConcern / WriteConcern の設定ごとに起こりうる異常を調べ、prepared トランザクションとの相互作用を明確にしました。Demirbas は、自分の知る限り最も詳細な分散トランザクションプロトコルの TLA+ モデルだと述べています。仕様は [muratdem/MDBTLA](https://github.com/muratdem/MDBTLA/tree/main/MultiShardTxn) で公開されています。

注目すべきは、**モデルのトレースから数千件の単体テストを生成**し、実際のストレージエンジン WiredTiger の実装に対して実行したことです。すでに動いているシステムに後からモデルを書いても、そのモデルは設計の理解を深めるだけでなく、実装を検査するテストの供給源にもなります。

**教訓: モデルは後付けでも価値があり、設計段階を過ぎても生き続ける**

## 8 つの教訓から見える TLA+ の使いどころ

8 つの教訓を並べると、TLA+ の使いどころがいくつかの軸に整理できます。

- **いつ書くか**: 早いほどよい（WPaxos）。ただし後付けでも価値はある（MongoDB 分散トランザクション）
- **何を書くか**: 内部実装ではなく、外から観測できる性質に絞る（Cosmos DB）。アトミック性の粒度は細かく取って、インターリーブを検査器に網羅させる（StableEmptySet）
- **何のために書くか**: 正しさの確認より、設計の探索と発見（LeaseGuard、Secondary Index）。チーム内の共通言語としても効く（Aurora DSQL）
- **その後どうつなぐか**: P 言語や Rust のモデル、仕様から生成したテストへと引き継ぐ（Aurora DSQL、PowerSet Paxos、MongoDB 分散トランザクション）

特に PowerSet Paxos の工数配分（TLA+ に 3 か月、実装に 1 週間）は、「形式手法はコストが高い」という通説への反証として読めます。高いのは形式手法ではなく、壊れた設計をコードにしたあとでテストによって直そうとすることのほうだ、というのが Demirbas の主張です。

なお元記事は、TLA+ の始め方や、LLM 以後の世界で何が変わるかについては、今後の記事で扱う予定だと結ばれています。

## まとめ

- Murat Demirbas は 15 年以上の経験から、TLA+ を「検証ツール」ではなく「設計を加速する道具」と位置づけている
- テストは誤った設計を忠実に実装したコードを見逃す。設計の誤りは設計の段階で潰す必要がある
- 8 つの案件の教訓は「早く・最小限に・細かい粒度で・実装の発想を捨てて・発見のために」モデルを書くこと、そしてモデルを後続の手法やテストにつなげること

## 関連記事

- [AWS は形式手法をどう使ったか —— 論文「How Amazon Web Services Uses Formal Methods」を読む](/blogs/posts/2026/12/aws-formal-methods-tla-plus/)
- [TLA+ のモデル検査器 TLC とは — 起こりうる全状態を総当たりして設計バグを見つける](/blogs/posts/2026/11/tla-plus-tlc-model-checker/)

## 参考

- [TLA+ as a Design Accelerator: Lessons from the Industry](https://muratbuffalo.blogspot.com/2026/03/tla-as-design-accelerator-lessons-from.html)（Murat Demirbas, 2026-03-10）
- [TLA+ Foundation: Industry](https://foundation.tlapl.us/industry/index.html)
- [Azure/azure-cosmos-tla](https://github.com/Azure/azure-cosmos-tla)
- [muratdem/MDBTLA](https://github.com/muratdem/MDBTLA)
- [tlaplus/tlaplus](https://github.com/tlaplus/tlaplus)
