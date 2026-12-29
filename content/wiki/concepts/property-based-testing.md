---
title: "プロパティベーステスト（Hypothesis）"
description: "入力の例ではなく「どんな入力でも成り立つ性質」を書き、破る入力を道具に探させるテスト手法。Python の Hypothesis での書き方、性質の見つけ方、CI 設定、落とし穴をまとめる"
date: 2026-12-29
lastmod: 2026-12-29
aliases: ["property-based testing", "PBT", "Hypothesis", "プロパティテスト", "ステートフルテスト", "モンキーテスト", "縮小", "shrink", "RuleBasedStateMachine", "derandomize", "Ghostwriter"]
related_posts:
  - "/posts/2026/12/python-hypothesis-property-based-testing/"
tags: ["プロパティベーステスト", "Hypothesis", "python", "pytest", "テスト"]
---

## 概要

**どんな入力でも成り立つべき性質（プロパティ）**だけを書き、それを破る入力（反例）は道具に探させるテスト手法。例を自分で考えるテストでは、思いつかなかった入力は試されない。その穴を埋める。Python では **Hypothesis** がこの手法のライブラリで、見つけた反例を失敗する範囲でできるだけ単純な形に**縮小（shrink）**してから報告する。

以下のコードと数値は、ソース記事が Hypothesis 6.177.3、pytest 9.2.0、Python 3.14.3 で動かしたもの（2026-12 時点）。Python 3.11 以上が必要。

## 詳細

### 基本の書き方

`pip install hypothesis pytest` で入れ、`@given` に引数ごとの**戦略（strategy）** = 入力の作り方を渡す。普通のテスト関数なので `pytest` で実行できる。

```python
from hypothesis import example, given, strategies as st

@given(total=st.integers(0, 1_000_000), people=st.integers(1, 100))
@example(total=1, people=2)          # 見つけた反例を回帰テストとして残す
def test_split_bill(total, people):
    shares = split_bill(total, people)
    assert len(shares) == people
    assert sum(shares) == total
    assert max(shares) - min(shares) <= 1
```

余りを捨てる `split_bill` なら、反例は「1 円を 2 人で割る」まで縮小されて出る。

- 1 テストにつき既定で **100 件**を試す
- 失敗した入力は `.hypothesis/` に保存され、次回は最初に試される。Hypothesis の更新やテストコードの変更で無効になりうるので、残したい反例は `@example` に書く

### 性質の見つけ方：4 つの型

いちばん難しいのは「何を性質にするか」。次の型から探す。最初の 1 つには往復が向く。

| 型 | 考え方 | 例 | 記事で見つかったバグ |
|---|---|---|---|
| 往復 | 変換して戻すと元に戻る | エンコードとデコード、保存と読み込み | 「個数 + 文字」の圧縮が、数字を含む文字列で壊れる（形式の設計ミス） |
| 不変条件 | 前後で変わらない、常に成り立つ | 合計金額、要素の数 | 割り勘の余りが消える |
| べき等性 | 2 回やっても 1 回と同じ | 正規化、整形 | 空白除去のあとの NFKC 正規化で空白が生まれる（正規化してから除去する） |
| 比較 | 遅くても明らかに正しい実装と一致する | 最適化、書き直し | 予約の重なり判定が、片方がもう片方を含む場合を見落とす |

### 戦略で入力を作る

| 書き方 | 作られる値 |
|---|---|
| `st.integers(0, 100)` | 0 から 100 の整数 |
| `st.floats(allow_nan=False)` | NaN を除く浮動小数点数（無限大は含む） |
| `st.text(min_size=1)` | 1 文字以上の文字列 |
| `st.lists(st.integers(), unique=True)` | 重複のない整数のリスト |
| `st.sampled_from(["a", "b"])` | 候補のどれか |
| `st.none() \| st.integers()` | `None` または整数 |
| `st.builds(User, age=st.integers(0, 120))` | クラスのインスタンス |

ある値が別の値に依存するときは `@st.composite` を使い、`draw` で取り出した値を次の戦略に渡す。

```python
@st.composite
def bookings(draw):
    start = draw(st.integers(0, 23))
    end = draw(st.integers(start + 1, 24))   # 終了は必ず開始より後
    return Booking(start, end)
```

`.filter()` や `assume()` で捨てすぎると `FailedHealthCheck` で止まる。**捨てるのではなく、最初から条件に合う値を作る**のが基本。

### ステートフルテスト：操作の順番を試す

キャッシュや在庫のように状態を持つものは、操作の順番でもバグが出る。`RuleBasedStateMachine` に操作を `@rule`、操作のたびに確かめる条件を `@invariant` で書くと、順番は Hypothesis が組み合わせる。記事の例では、テスト対象と、単純で正しいと分かっているモデルに同じ操作を行い、結果を比べている（「比較」を操作の列に広げた形）。

- 実行は `TestX = XMachine.TestCase` と書いて pytest に見つけさせる
- LRU キャッシュの例では「上書きしても最近使った扱いにならない」バグが、put 4 回と get 1 回の 5 手で報告された

### Playwright と組み合わせた画面のモンキーテスト

「操作」を画面のクリックや入力にすると、画面をでたらめに操作して異常を探すモンキーテストになる。単純なモンキーテストと違い、再現に必要な短い手順まで縮小される。記事の買い物かご画面では、「追加 → 削除 → 数量を増やす」の 3 手で JavaScript 例外が出た。

```python
def test_monkey(browser):   # browser は pytest-playwright のフィクスチャ
    run_state_machine_as_test(
        lambda: CartMonkey(browser),
        settings=settings(max_examples=30, stateful_step_count=20, deadline=None),
    )
```

- **フィクスチャは `run_state_machine_as_test` で渡す**（`TestCase` を使う書き方では引数で受け取れない）
- **ブラウザは使い回し、コンテキストは毎回 `new_context()` で作る**。サーバー側のデータは戻らないので、試行のたびに `__init__` で初期化する。残っていると再現も縮小もうまくいかない
- `--base-url` などを効かせるには `browser.new_context(**browser_context_args)` とする
- ボタンは座標ではなく名前で選び、押せないものは飛ばす
- 専用のテスト環境で動かし、メール送信や決済は止めるかモックにする
- 通信のある画面では、操作のあとに読み込み完了を待ってから確かめる
- 見つかるのは確かめた異常だけ。5xx 応答の収集や業務の性質を `@invariant` に足すと広がる
- 小さな画面でも成功時 7〜12 秒、失敗時は縮小込みで 12〜40 秒かかった。夜間の実行が現実的
- シナリオテストの代わりにはならない。見つかった手順は普通の Playwright テストに書き直して残す

### pytest と CI の設定

CI を検出すると `ci` プロファイルに切り替わり、**毎回同じ入力**になる。

| 設定 | 手元 | CI |
|---|---|---|
| `derandomize` | `False`（毎回違う入力） | `True`（毎回同じ入力） |
| `deadline`（1 件の制限時間） | 200 ミリ秒 | なし |
| 失敗の保存 | `.hypothesis/` | しない |
| `@reproduce_failure` の表示 | なし | あり |

新しい反例を CI で探すには、件数を増やし `derandomize=False` を**明示した**プロファイルを別ジョブで回す。プロファイルは登録時点で有効な設定を引き継ぐので、`max_examples` だけの指定では `derandomize=True` が残る。

```python
# conftest.py
from hypothesis import settings

settings.register_profile("dev", max_examples=20)
settings.register_profile("nightly", max_examples=5000, deadline=None, derandomize=False)
```

```bash
pytest --hypothesis-profile=nightly
pytest --hypothesis-show-statistics   # 何件試したかを表示
```

CI の失敗ログに出る `@reproduce_failure(...)` は、`@given` のテストに一時的に貼って手元で再現するためのもの。Hypothesis のバージョンが変わると使えない。

### 落とし穴

- **100 件で足りるとは限らない**：乱数の種を変えて 20 回ずつ探すと、割り勘・圧縮・予約・キャッシュのバグは 100 件で毎回見つかったが、名前の正規化は 100 件で 13 / 20、500 件で 20 / 20 だった。範囲が広い入力は件数を増やすか、怪しい値を `st.sampled_from` で混ぜる。通っても**バグがない証明ではない**
- **フィクスチャは 1 件ごとに初期化されない**：テスト 1 つにつき 1 回だけ作られ、全入力で使い回される。`FailedHealthCheck` を無効にするより、テストの中で作る。データベースのテストも同じ
- **遅いテストは止まる**：手元では 1 件 200 ミリ秒超で `DeadlineExceeded`。遅くて当然なら `@settings(deadline=None)`
- **`if` と `return` で飛ばさない**：確かめていないのに成功と数えられる。`assume()` なら代わりの入力が試される
- **実装をなぞらない**：同じ計算をテストに書くと同じ間違いをする
- **例を使うテストも残す**：公式ドキュメントも、単体テストへの「追加」でありいつも置き換えになるわけではないとしている

### どれくらい効くか

2025 年の論文 [An Empirical Evaluation of Property-Based Testing in Python](https://doi.org/10.1145/3764068) は、40 プロジェクトにわざとバグを入れて検出力を測った。要旨によると、プロパティベーステスト 1 つが見つけたバグは平均的な単体テスト 1 つの**約 50 倍**で、見つかったバグの 76% は最初の 20 件の入力で見つかっている。テスト 1 つあたりの比較で、実行時間をそろえたものではない。

### 書き始めを助ける道具

- **Ghostwriter**：`pip install "hypothesis[cli,ghostwriter]"` のあと `hypothesis write --roundtrip json.dumps json.loads`。ほかに `--idempotent`、`--equivalent`。あくまで下書きで、戦略が `st.nothing()` のまま TODO になることがある
- **AI エージェント**：Anthropic などの研究者が、Claude Code に性質を考えさせ Hypothesis で確かめるエージェントで 100 の Python パッケージを調べた（[arXiv:2510.09907](https://arxiv.org/abs/2510.09907)）。5 件を報告し 3 件の修正が取り込まれた一方、人が確認した 50 件の報告のうち本物のバグは 56%。`python-dateutil` の `easter()` のように仕様どおりだった例もあり、**性質が正しいかは人が確かめる**。同じ仕組みをもとにした Claude Code 用の `/hypothesis` コマンドも公開されている

## 関連ページ

- [ミューテーションテスト](/blogs/wiki/concepts/mutation-testing/) — テストがバグを見つける力そのものを測る
- [形式手法（Formal Methods）](/blogs/wiki/concepts/formal-methods/) — 性質をモデルの全入力・全実行順で検査する
- [TLA+ と TLC](/blogs/wiki/tools/tla-plus/) — 操作の順番を設計のモデル上で全探索する
- [Specular](/blogs/wiki/tools/specular/) — 並行処理・分散システムのバグをモデル検査で探し、実コードで再現する
- [テストの導出元（ホワイトボックスとブラックボックス）](/blogs/wiki/concepts/whitebox-blackbox-testing/) — テストを何から導くか
- [AI エージェントのブラウザ操作](/blogs/wiki/guides/ai-agent-browser-automation/) — Playwright をエージェントから使う場合

## ソース記事

- [Python の Hypothesis 入門 — プロパティベーステストで思いつかないバグを見つける](/blogs/posts/2026/12/python-hypothesis-property-based-testing/) — 2026-12-23
