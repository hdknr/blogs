---
title: "Python の Hypothesis 入門 — プロパティベーステストで思いつかないバグを見つける"
description: "Python のプロパティベーステストライブラリ Hypothesis の使い方を、実際に動かした例で解説。性質の見つけ方、@given と独自の戦略、ステートフルテスト、Playwright での画面のモンキーテスト、pytest と CI の設定、はまりやすい落とし穴まで紹介する。"
date: 2026-12-23
lastmod: 2026-12-23
slug: "python-hypothesis-property-based-testing"
draft: false
categories: ["プログラミング言語"]
tags: ["python", "Hypothesis", "プロパティベーステスト", "pytest", "テスト"]
---

## はじめに

テストを書くとき、入力の例は自分で考えます。そのため、自分が思いつかなかった入力はテストされません。そういう入力は、実装でも見落としている可能性が高いものです。

**[Hypothesis](https://hypothesis.readthedocs.io/)** は、この入力を自動で作る Python のライブラリです。書くのは「どんな入力でも成り立つべき性質」だけで、それを破る入力は Hypothesis が探します。この手法を**プロパティベーステスト**と呼びます。

この記事では、割り勘の計算やキャッシュなどの小さな例を使って、次の内容を説明します。

1. 基本の書き方と、失敗したときの読み方
2. 何をテストすればよいか（性質の見つけ方）
3. 独自の入力の作り方と、操作の順番のテスト（Playwright での画面のモンキーテストを含む）
4. pytest や CI での設定と、はまりやすい落とし穴
5. 効果を調べた研究と、テスト作成を助ける道具

コードと実行結果は、Hypothesis 6.177.3、pytest 9.2.0、Python 3.14.3 で実際に動かしたものです。

## 用語

| 用語 | 意味 |
|---|---|
| 性質（プロパティ） | どんな入力でも成り立つべきこと。例：「割り勘の合計は、元の金額と同じ」 |
| 戦略（strategy） | 入力の作り方。`st.integers()` なら整数、`st.text()` なら文字列を作る |
| 反例 | 性質が破れる入力 |
| 縮小（shrink） | 見つけた反例を、失敗する範囲でできるだけ単純にすること |
| ステートフルテスト | 値だけでなく、操作の順番も自動で作るテスト |

## 基本の使い方 — 割り勘の例

インストールは pip でできます。Python 3.11 以上が必要です。

```bash
pip install hypothesis pytest
```

合計金額を人数で割る関数を考えます。`test_example` は普通のテスト、`test_sum_is_preserved` は Hypothesis のテストです。

```python
# test_split.py
from hypothesis import given, strategies as st


def split_bill(total: int, people: int) -> list[int]:
    """合計金額を人数で割り、1 人ずつの金額を返す"""
    return [total // people] * people


def test_example():
    assert split_bill(3000, 3) == [1000, 1000, 1000]


@given(total=st.integers(0, 1_000_000), people=st.integers(1, 100))
def test_sum_is_preserved(total, people):
    assert sum(split_bill(total, people)) == total
```

`@given` に、引数ごとの戦略を渡します。普通のテスト関数なので、いつもどおり `pytest` で実行できます。以下、実行結果は要点だけを抜粋します。乱数を使うので、反例や手順は実行によって少し変わることがあります。

```text
E   assert 0 == 1
E    +  where 0 = sum([0, 0])
E    +    where [0, 0] = split_bill(1, 2)
E   Failing test case: test_sum_is_preserved(
E       total=1,
E       people=2,
E   )
1 failed, 1 passed
```

`test_example` は通りますが、Hypothesis のテストは失敗しました。割り切れないときの余りが消えています。

注目したいのは、反例が「1 円を 2 人で割る」という最小の形で出ている点です。乱数で見つかった入力は、もっと大きな数だったかもしれません。Hypothesis は縮小してから報告するので、原因がすぐ分かります。

余りを 1 円ずつ配るように直し、性質も増やします。

```python
# test_split_fixed.py
from hypothesis import example, given, strategies as st


def split_bill(total: int, people: int) -> list[int]:
    base, rest = divmod(total, people)
    return [base + 1] * rest + [base] * (people - rest)


@given(total=st.integers(0, 1_000_000), people=st.integers(1, 100))
@example(total=1, people=2)
def test_split_bill(total, people):
    shares = split_bill(total, people)
    assert len(shares) == people
    assert sum(shares) == total
    assert max(shares) - min(shares) <= 1
```

`@example` を付けると、その入力を毎回必ず試します。見つけた反例をここに残せば、回帰テストになります。

## 裏側で何が起きているか

先ほどのテストを実行したとき、Hypothesis の中では次のことが起きています。

![Hypothesis がテストを 1 つ実行するときの流れ。利用者が書いた戦略と性質をもとに、1 で入力を生成し、2 でテスト関数を実行する。成功すれば既定では 100 件までくり返し、すべて成功ならテスト成功になる。失敗したら 3 で入力をできるだけ単純に縮小し、4 で反例を報告する。失敗した入力は .hypothesis ディレクトリに保存され、次回は最初に試される](/blogs/images/hypothesis-test-flow.png)

- 1 つのテストにつき、既定で **100 件**の入力を試します
- 失敗した入力は `.hypothesis/` に保存され、次の実行で最初に試されます。直ったかどうかをすぐ確かめられます
- ただし、この保存データは Hypothesis の更新やテストコードの変更で無効になることがあります。ずっと残したい反例は `@example` に書きます

## 性質の見つけ方 — 4 つの型

いちばん難しいのは「何を性質にするか」です。次の 4 つの型から探すと見つけやすくなります。

| 型 | 考え方 | 例 |
|---|---|---|
| 往復 | 変換して戻すと、元に戻る | エンコードとデコード、保存と読み込み |
| 不変条件 | 処理の前後で変わらない、または常に成り立つ | 合計金額、要素の数 |
| べき等性 | 2 回やっても、1 回と同じ結果 | 正規化、整形 |
| 比較 | 遅くても明らかに正しい実装と、同じ結果になる | 最適化、書き直し |

割り勘の「合計が同じ」は不変条件でした。残りの 3 つを順に見ます。

### 往復 — 圧縮して戻す

同じ文字の連続を「個数 + 文字」に縮める関数です。

```python
# test_rle.py
import re
from itertools import groupby

from hypothesis import given, strategies as st


def encode(text: str) -> str:
    """'aaab' -> '3a1b'"""
    return "".join(f"{len(list(g))}{ch}" for ch, g in groupby(text))


def decode(data: str) -> str:
    return "".join(ch * int(n) for n, ch in re.findall(r"(\d+)(\D)", data))


def test_example():
    assert encode("aaab") == "3a1b"
    assert decode("3a1b") == "aaab"


@given(st.text())
def test_round_trip(text):
    assert decode(encode(text)) == text
```

```text
E   AssertionError: assert '' == '0'
E   Failing test case: test_round_trip(
E       text='0',
E   )
```

元の文字列に数字が入ると壊れます。`"0"` は `"10"` になり、個数と文字の区別がつきません。これは実装のミスというより、**形式の設計ミス**です。`[(3, "a"), (1, "b")]` のように、個数と文字を分けて持てば解決します。

### べき等性 — 名前の表記ゆれをそろえる

全角の英数字を半角にそろえ、前後の空白を取る関数です。

```python
# test_normalize.py
import unicodedata

from hypothesis import given, strategies as st


def normalize_name(name: str) -> str:
    """前後の空白を除き、全角英数などの表記ゆれをそろえる"""
    return unicodedata.normalize("NFKC", name.strip())


def test_example():
    assert normalize_name("　Ｐｙｔｈｏｎ ") == "Python"


@given(st.text())
def test_idempotent(name):
    once = normalize_name(name)
    assert normalize_name(once) == once
```

```text
E   Failing test case: test_idempotent(
E       name='¨',
E   )
```

`¨`（ウムラウトの記号）は、NFKC 正規化で「空白 + 結合文字」に変わります。先に空白を取っても、**後から空白が生まれる**わけです。正規化してから空白を取る順番に直します。

```python
    return unicodedata.normalize("NFKC", name).strip()
```

これで 2 万件試しても、反例は出ませんでした。

### 比較 — 予約の重なり

2 つの予約が重なるかを調べる関数です。速い実装を、素朴な実装と比べます。`bookings` は、終了が開始より後になる予約を作る独自の戦略です。`@st.composite` の書き方は、次の章で説明します。

```python
# test_overlap.py
from dataclasses import dataclass

from hypothesis import given, strategies as st


@dataclass(frozen=True)
class Booking:
    start: int  # 開始時刻（時）
    end: int  # 終了時刻（時）。この時刻は含まない


def overlaps(a: Booking, b: Booking) -> bool:
    return a.start <= b.start < a.end or a.start < b.end <= a.end


@st.composite
def bookings(draw):
    start = draw(st.integers(0, 23))
    end = draw(st.integers(start + 1, 24))
    return Booking(start, end)


@given(bookings(), bookings())
def test_same_as_naive(a, b):
    naive = bool(set(range(a.start, a.end)) & set(range(b.start, b.end)))
    assert overlaps(a, b) == naive
```

```text
E   Failing test case: test_same_as_naive(
E       a=Booking(start=1, end=2),
E       b=Booking(start=0, end=3),
E   )
```

`b` が `a` をすっぽり含む場合を見落としていました。正しくは `a.start < b.end and b.start < a.end` です。

## 戦略で入力を思いどおりに作る

### よく使う戦略

| 書き方 | 作られる値 |
|---|---|
| `st.integers(0, 100)` | 0 から 100 の整数 |
| `st.floats(allow_nan=False)` | NaN を除く浮動小数点数（無限大は含む） |
| `st.text(min_size=1)` | 1 文字以上の文字列 |
| `st.lists(st.integers(), unique=True)` | 重複のない整数のリスト |
| `st.sampled_from(["a", "b"])` | 候補のどれか |
| `st.none() \| st.integers()` | `None` または整数 |
| `st.builds(User, age=st.integers(0, 120))` | クラスのインスタンス |

どんな値が出るかは、対話モードで `st.text().example()` のように確かめられます。テストの中では使わないでください。

### `@st.composite` — 値どうしに関係があるとき

予約の例では、終了が開始より後でなければなりません。このように、ある値が別の値に依存するときは `@st.composite` を使います。`draw` で値を 1 つ取り出し、それを次の戦略に使います。

### 条件で絞るときは控えめに

`.filter()` や `assume()` で、不要な入力を捨てることもできます。ただし、捨てすぎると Hypothesis が止めます。

```python
# test_filter.py
from hypothesis import assume, given, strategies as st


@given(st.integers(), st.integers())
def test_too_much_filter(a, b):
    assume(a == b + 12345)  # ほとんどの入力が捨てられる
    assert a > b
```

```text
FailedHealthCheck: It looks like this test is filtering out a lot of inputs.
0 inputs were generated successfully, while 50 inputs were filtered out.
```

捨てるのではなく、**最初から条件に合う値を作る**のが基本です。この例なら、`b` だけを生成します。

```python
# test_without_filter.py
from hypothesis import given, strategies as st


@given(st.integers())
def test_without_filter(b):
    a = b + 12345
    assert a > b
```

## ステートフルテスト — 操作の順番をテストする

キャッシュや在庫のように状態を持つものは、値だけでなく操作の順番でもバグが出ます。そこで使うのが、ステートフルテストです。操作を `@rule` で並べると、Hypothesis が順番を組み合わせます。

次の例では、同じ操作を 2 つの実装に行います。テスト対象の `cache` と、単純で正しいと分かっている `model` です。`get` の結果が食い違えば、バグが見つかったことになります。先ほどの「比較」を、操作の列に広げた形です。

容量を超えたら、最後に使ってから最も時間がたったキーを捨てる LRU キャッシュを試します。

```python
# test_lru.py
from collections import OrderedDict

from hypothesis import strategies as st
from hypothesis.stateful import RuleBasedStateMachine, invariant, rule

CAPACITY = 2


class LRUCache:
    """最後に使ってから最も時間がたったキーを捨てるキャッシュ"""

    def __init__(self, capacity):
        self.capacity = capacity
        self.data = {}  # dict は挿入順を保つ

    def get(self, key):
        if key not in self.data:
            return None
        self.data[key] = self.data.pop(key)  # 末尾（最新）に移す
        return self.data[key]

    def put(self, key, value):
        if key not in self.data and len(self.data) >= self.capacity:
            del self.data[next(iter(self.data))]  # 先頭（最古）を捨てる
        self.data[key] = value


class LRUCacheMachine(RuleBasedStateMachine):
    keys = st.sampled_from(["a", "b", "c"])

    def __init__(self):
        super().__init__()
        self.cache = LRUCache(CAPACITY)
        self.model = OrderedDict()  # 単純で正しいと分かっている実装

    @rule(key=keys, value=st.integers())
    def put(self, key, value):
        self.cache.put(key, value)
        self.model[key] = value
        self.model.move_to_end(key)
        if len(self.model) > CAPACITY:
            self.model.popitem(last=False)

    @rule(key=keys)
    def get(self, key):
        expected = self.model.get(key)
        if key in self.model:
            self.model.move_to_end(key)
        assert self.cache.get(key) == expected

    @invariant()
    def within_capacity(self):
        assert len(self.cache.data) <= CAPACITY


TestLRUCache = LRUCacheMachine.TestCase
```

`@invariant` は、操作のたびに確かめる条件です。最後の `TestLRUCache = ...` は、pytest にテストとして見つけてもらうための行です。

実行すると、バグに至る手順が Python のコードに近い形で出ます。次は、途中の `within_capacity()` の行を省いたものです。

```text
E   state = LRUCacheMachine()
E   state.put(key='a', value=0)
E   state.put(key='b', value=0)
E   state.put(key='a', value=0)
E   state.put(key='c', value=0)
E   state.get(key='a')
E   state.teardown()
```

`a` を**上書き**しても「最近使った」扱いにならず、`c` を入れたときに `a` が捨てられました。dict の上書きでは順番が変わらないためです。`put` の代入の直前に 1 行足すと直ります。

```python
        self.data.pop(key, None)  # 追加：古い位置から取り除く
        self.data[key] = value
```

この 5 手の組み合わせを、人が最初から思いつくのは簡単ではありません。

## Playwright と組み合わせて、画面のモンキーテストをする

ステートフルテストの「操作」は、画面のクリックや入力でもかまいません。Playwright と組み合わせると、画面をでたらめに操作して異常を探す**モンキーテスト**になります。テスト担当者に渡す前の、自動チェックに向いています。

単純なモンキーテストとの違いは、失敗した操作の列を縮小してくれることです。何十回もクリックした記録ではなく、再現に必要な短い手順が残ります。

### 例 — 買い物かごの画面

「追加」「最後の商品を削除」「数量を増やす」の 3 つのボタンがある画面を試します。商品がないときは「削除」が、商品が選ばれていないときは「数量を増やす」が押せません。`selected` は、数量を変える商品の番号です。

```html
<!-- cart.html -->
<!DOCTYPE html>
<html lang="ja">
<meta charset="utf-8">
<label>商品名 <input id="name"></label>
<button id="add">追加</button>
<button id="remove" disabled>最後の商品を削除</button>
<button id="plus" disabled>数量を増やす</button>
<ul id="list"></ul>
<script>
  const $ = (id) => document.getElementById(id);
  const items = [];
  let selected = null; // 数量を変える商品の番号

  function render() {
    $("list").replaceChildren(...items.map((item) => {
      const li = document.createElement("li");
      li.textContent = `${item.name} × ${item.count}`;
      return li;
    }));
    $("remove").disabled = items.length === 0;
    $("plus").disabled = selected === null;
  }
  $("add").onclick = () => {
    items.push({ name: $("name").value, count: 1 });
    selected = items.length - 1;
    render();
  };
  $("remove").onclick = () => {
    items.pop();
    render();
  };
  $("plus").onclick = () => {
    items[selected].count += 1;
    render();
  };
</script>
</html>
```

テストには pytest-playwright を使います（動作確認は pytest-playwright 0.10.0、Playwright 1.66.1）。

```bash
pip install pytest-playwright
playwright install chromium
```

```python
# test_monkey.py（画面は同じディレクトリの cart.html）
from pathlib import Path

from hypothesis import settings, strategies as st
from hypothesis.stateful import (
    RuleBasedStateMachine, invariant, rule, run_state_machine_as_test,
)

URL = Path(__file__).with_name("cart.html").as_uri()


class CartMonkey(RuleBasedStateMachine):
    def __init__(self, browser):
        super().__init__()
        self.errors = []
        self.context = browser.new_context()  # 毎回まっさらな状態で始める
        self.page = self.context.new_page()
        self.page.on("pageerror", lambda e: self.errors.append(str(e)))
        self.page.goto(URL)

    @rule(text=st.text(max_size=20))
    def fill_name(self, text):
        self.page.get_by_label("商品名").fill(text)

    @rule(name=st.sampled_from(["追加", "最後の商品を削除", "数量を増やす"]))
    def click(self, name):
        button = self.page.get_by_role("button", name=name)
        if button.is_enabled():
            button.click()

    @invariant()
    def no_js_error(self):
        assert self.errors == []

    def teardown(self):
        self.context.close()


def test_monkey(browser):
    run_state_machine_as_test(
        lambda: CartMonkey(browser),
        settings=settings(max_examples=30, stateful_step_count=20, deadline=None),
    )
```

ポイントは 3 つです。

- **ブラウザは使い回し、コンテキストは毎回作る**：`browser` は pytest-playwright のフィクスチャです。`new_context()` で、Cookie などを引き継がない状態から始めます
- **フィクスチャは `run_state_machine_as_test` で渡す**：前の節の `TestCase` を使う書き方では、`browser` を引数で受け取れません。そこで、普通のテスト関数から実行します
- **ボタンは名前で選ぶ**：座標で押すより、失敗したときの手順が読みやすくなります。押せないボタンは飛ばします

実行すると、3 手で壊れる手順が見つかりました。`no_js_error()` の行は省いています。

```text
E   assert ["Cannot read...ing 'count')"] == []
E   state = CartMonkey()
E   state.click(name='追加')
E   state.click(name='最後の商品を削除')
E   state.click(name='数量を増やす')
E   state.teardown()
```

商品を削除しても `selected` が古い番号のままなので、もうない商品の数量を増やそうとしています。`items.pop();` の次に `selected = null;` を足すと直ります。乱数の種を変えて 10 回試したところ、10 回とも同じ 3 手まで縮小されました。

### 実際の画面で使うときの注意

- **毎回同じ状態から始める**：`new_context()` で戻るのはブラウザ側だけです。サーバーのデータは、試行のたびに `__init__` で初期化します。前の試行のデータが残ると、失敗を再現できず、縮小もうまくいきません
- **`--base-url` などの設定を引き継ぐ**：`browser.new_context()` を直接呼ぶと、pytest-playwright の設定は反映されません。`browser_context_args` フィクスチャも受け取り、`browser.new_context(**browser_context_args)` とします
- **専用のテスト環境で動かす**：何を押すか分かりません。メール送信や決済などの外部連携は、止めるかモックにします
- **時間がかかる**：この小さな画面でも、失敗時は縮小を含めて 12〜40 秒、成功時は 7〜12 秒でした。通信のある画面ではもっと長くなります。プルリクエストごとではなく、夜間の実行が現実的です
- **通信の完了を待つ**：この例は通信がないので待っていません。実際の画面では、操作のあとに読み込み中の表示が消えるのを待つなどしてから確かめます
- **見つかるのは、確かめた異常だけ**：上の例が見ているのは JavaScript の例外だけです。`page.on("response", ...)` で 5xx の応答を集めたり、「合計金額は明細の合計と同じ」といった業務の性質を `@invariant` に足したりすると、見つかるものが増えます

モンキーテストは、決まった手順を確かめるシナリオテストの代わりにはなりません。シナリオテストは残し、状態が複雑な画面から足していくのがおすすめです。見つかった手順は、普通の Playwright のテストに書き直して残します。この例なら、直したあとは 3 手目のボタンが押せなくなるので、「追加して削除したら、『数量を増やす』が無効になっている」ことを確かめます。

## pytest と CI での設定

### 件数を使い分ける

`conftest.py` にプロファイルを登録すると、場面ごとに件数を変えられます。

```python
# conftest.py
from hypothesis import settings

settings.register_profile("dev", max_examples=20)
# derandomize=False：CI でも毎回違う入力を試す（理由は次の節）
settings.register_profile("nightly", max_examples=5000, deadline=None, derandomize=False)
```

```bash
pytest                                  # 既定のプロファイル
pytest --hypothesis-profile=dev         # 手元で素早く
pytest --hypothesis-profile=nightly     # 夜間にじっくり
pytest --hypothesis-show-statistics     # 何件試したかを表示
```

### CI では、毎回同じ入力になる

Hypothesis は CI で動いていることを検出すると、`ci` プロファイルに切り替わります。手元との主な違いは次のとおりです。

| 設定 | 手元 | CI |
|---|---|---|
| `derandomize` | `False`（毎回違う入力） | `True`（**毎回同じ入力**） |
| `deadline`（1 件の制限時間） | 200 ミリ秒 | なし |
| 失敗の保存 | `.hypothesis/` | しない |
| `@reproduce_failure` の表示（後述） | なし | あり |

CI の結果が安定する代わりに、コードを変えずに何度回しても、新しい入力は試されません。新しい反例を探したいなら、`derandomize=False` のジョブを別に用意します。

上の `nightly` に `derandomize=False` を書いたのは、このためです。プロファイルは、登録した時点で有効な設定を引き継ぎます。CI では `ci` プロファイルが有効なので、`max_examples` だけを指定しても `derandomize=True` が残ります。

CI で失敗すると、`@reproduce_failure(...)` という行が表示されます。`@given` のテストなら、これを一時的に貼れば手元で再現できます。Hypothesis のバージョンが変わると使えないので、残すのは `@example` のほうです。

## はまりやすい落とし穴

### 100 件で足りるとは限らない

この記事の 5 つのバグを、乱数の種を変えて 20 回ずつ探しました。毎回、保存データを消してから実行しています。

| 例 | 1 テストの件数 | 見つかった回数 |
|---|---|---|
| 割り勘、圧縮、予約、キャッシュ | 100 | それぞれ 20 / 20 |
| 名前の正規化 | 100 | **13 / 20** |
| 名前の正規化 | 500 | 20 / 20 |

特定の文字でしか起きないバグは、100 件では見逃すことがあります。テストが通っても、**バグがないことの証明ではありません**。

入力の範囲が広いテストは、件数を増やします。問題の出そうな値が分かっているなら、`st.sampled_from` で混ぜるのも手です。

### フィクスチャは 1 件ごとに初期化されない

```python
# test_cart.py
import pytest
from hypothesis import given, strategies as st


@pytest.fixture
def cart():
    return []


@given(item=st.integers())
def test_cart(cart, item):
    cart.append(item)
    assert len(cart) == 1
```

pytest のフィクスチャが作られるのは、テスト 1 つにつき 1 回です。100 件の入力で、同じ `cart` を使い回すことになります。Hypothesis はこれを検出し、`FailedHealthCheck` で止めます。このチェックを無効にするより、テストの中で `cart = []` と作るほうが安全です。データベースを使うテストでも、同じ注意が必要です。

### ほかの注意点

- **遅いテストは止まる**：手元では 1 件 200 ミリ秒を超えると `DeadlineExceeded` になります。遅くて当然の処理なら `@settings(deadline=None)` を付けます
- **`if` で抜けない**：条件に合わない入力を `return` で飛ばすと、確かめていないのに成功と数えられます。`assume()` を使えば、その分の入力が追加で試されます
- **実装をなぞらない**：テストの中に同じ計算を書くと、同じ間違いをします。往復や合計など、別の角度から確かめます
- **例を使うテストも残す**：公式ドキュメントも、プロパティベーステストは単体テストへの「追加」であり、いつも置き換えになるわけではないとしています。仕様を伝えるには、具体例のほうが分かりやすいこともあります

## どれくらい効くのか

2025 年の論文「[An Empirical Evaluation of Property-Based Testing in Python](https://doi.org/10.1145/3764068)」は、Hypothesis を使う Python プログラムを調べています。そのうち 40 プロジェクトでは、わざとバグを入れて、テストが検出できるかを測りました。要旨によると、プロパティベーステスト 1 つが見つけたバグは、平均的な単体テスト 1 つの**約 50 倍**でした。見つかったバグの 76% は、最初の 20 件の入力で見つかっています。

テスト 1 つあたりの比較で、実行時間をそろえたものではない点には注意してください。

## テストを書き始めるのを助ける道具

### Ghostwriter

関数名や型から、テストの下書きを作るコマンドが付いています。

```bash
pip install "hypothesis[cli,ghostwriter]"
hypothesis write --roundtrip json.dumps json.loads
```

往復（`--roundtrip`）、べき等性（`--idempotent`）、比較（`--equivalent`）などを選べます。ただし、あくまで下書きです。`json.dumps` の例では、値の部分が `st.nothing()` になり、自分で戦略を書くよう TODO が付きました。

### AI エージェントに書かせる

性質探しは、AI にも任せられます。Anthropic などの研究者は、Claude Code でコードを読み、性質を考え、Hypothesis で確かめるエージェントを作りました。[論文](https://arxiv.org/abs/2510.09907)では 100 の Python パッケージを調べ、NumPy などに 5 件を報告し、3 件の修正が取り込まれています。

一方、抜き出して人が確認した 50 件の報告のうち、本物のバグは 56% でした。[Anthropic の記事](https://red.anthropic.com/2026/property-based-testing)は、`python-dateutil` の `easter()` が日曜以外を返すという報告が、実は仕様どおりだった例も紹介しています。**性質が正しいかどうかは、人が確かめる**必要があります。

同じ仕組みをもとにした Claude Code 用の `/hypothesis` コマンドも、[公式ブログ](https://hypothesis.works/articles/claude-code-plugin/)で公開されています。

## まとめ

- Hypothesis では、入力の例ではなく「いつも成り立つ性質」を書く。入力は自動で作られ、反例は単純な形に縮小される
- 性質は、往復、不変条件、べき等性、比較の 4 つの型から探す
- 値どうしの関係は `@st.composite`、操作の順番はステートフルテストで扱う
- Playwright と組み合わせると、画面のモンキーテストになる。失敗した操作は短い手順に縮小される
- CI では毎回同じ入力になる。新しい反例を探すなら、件数を増やして `derandomize=False` にしたジョブを別に回す
- 100 件通っても、バグがない証明ではない。見つかった反例は `@example` で残す

最初の 1 つには、往復のテストがおすすめです。手元のコードに「保存と読み込み」や「変換と逆変換」の組があれば、数行で書けます。

テストがバグを見つける力を測る方法は「[テストを信じる前に、テストを壊す](/blogs/posts/2026/09/mutation-harness/)」、AI が書いたコードの検証全体での位置づけは「[AI エージェント時代は検証がボトルネック](/blogs/posts/2026/12/verification-at-scale-layers/)」で紹介しています。

## 参考

- [Hypothesis 公式ドキュメント](https://hypothesis.readthedocs.io/)
- [HypothesisWorks/hypothesis（GitHub）](https://github.com/HypothesisWorks/hypothesis)
- [Playwright の pytest プラグイン（公式ドキュメント）](https://playwright.dev/python/docs/test-runners)
- [An Empirical Evaluation of Property-Based Testing in Python](https://doi.org/10.1145/3764068)
- [Agentic Property-Based Testing: Finding Bugs Across the Python Ecosystem（arXiv）](https://arxiv.org/abs/2510.09907)
- [Finding bugs with Claude and property-based testing（Anthropic）](https://red.anthropic.com/2026/property-based-testing)
- [A Claude Code command for Hypothesis](https://hypothesis.works/articles/claude-code-plugin/)
