---
title: "判定モデルをハーネスに組み込む — 「判断の台帳」で評価済みの判断だけを自動化する設計"
date: 2026-12-15
lastmod: 2026-12-15
slug: "judgment-registry-harness"
draft: false
categories: ["AI/LLM"]
tags: ["Jev", "AIエージェント", "ハーネスエンジニアリング", "キャリブレーション", "設計パターン"]
---

Jev のような判定モデルをエージェントのハーネスに組み込むとき、守るべきルールは 1 つです。**評価していない判断は、自動で動かさない。** この記事では、そのルールをコードで強制する「判断の台帳」を中心にしたハーネスの組み方を説明します。

[前回の記事](/blogs/posts/2026/12/jev-calibration-evaluation/) では、判定モデルが返す確率を自分の問いで評価する手順をまとめました。シャドーモードで集め、人がラベルを付け、閾値以上の正答率を測る、という流れです。ただ、手順が分かっても、実際のハーネスに組み込むと別の問題が出てきます。評価したはずの判断の質問文を誰かがこっそり直したら？ モデルの版が上がったら？ 評価していない判断が、いつの間にか自動で動いていたら？

例として、このブログの記事作成バッチに「この話題は既存記事と重複しているか」という判断を 1 つ組み込む場合を取り上げます。台帳の YAML と Python のコード一式も示します。

## 用語

| 用語 | 意味 |
|---|---|
| 判定モデル | 文章を生成せず、型付きの質問に確率で答えるモデル。この記事では Jev を例にする |
| ハーネス | エージェントの周りに置くフック・スクリプト・ルールの総称 |
| 判断の台帳 | 判断ごとの質問文・モデル・モード・閾値・評価記録をまとめたファイル（この記事では `registry.yaml`） |
| `off` | 判定モデルを呼ばず、常に人に回すモード |
| `shadow`（シャドーモード） | 判定モデルを呼ぶが結果は使わず、記録だけ取るモード |
| `enforce` | 閾値以上なら判定モデルの結果で自動処理するモード |
| 評価記録 | 前回の記事の手順で測った結果（ラベル件数、閾値以上の正答率と 95% 信頼区間、ECE など） |
| ECE・信頼性図 | 予測確率と実際の正答率のずれを測る指標と図。詳しくは [前回の記事](/blogs/posts/2026/12/jev-calibration-evaluation/) |
| 検証役 | 計算したエージェントとは別のモデル（別のティア）に、結果を確かめ直させる役 |

## 全体像

![判断の台帳を中心にしたハーネスの構成図。上段は実行時の 1 回の判断の流れで、ルール、台帳の参照、判定モデルの呼び出し、モードと閾値による分岐を経て自動処理か人への回付に分かれ、すべてをログに残す。下段は判断の一生で、候補、定義、shadow、ラベル、評価、enforce、監視と進み、評価記録が台帳に書かれる。正答率が落ちたり版が変わったりすると shadow に戻る](/blogs/images/judgment-registry-harness.png)

ハーネスは 2 つの流れでできています。

- **実行時の流れ**（図の上段）: エージェントの作業中に判断が 1 回起きるたびに通る経路
- **判断の一生**（図の下段）: 1 つの判断が候補から自動化されるまでの段階

2 つをつなぐのが台帳です。実行時の流れは台帳を読み、判断の一生の「評価」の段階が台帳に評価記録を書きます。

## 台帳: ハーネスは判定モデルを直接呼ばない

ハーネスのコードは判定モデルを直接呼ばず、必ず台帳を通して呼びます。台帳には、判断 1 つにつき次の項目を持たせます。

```yaml
# judgments/registry.yaml
duplicate_topic:
  version: 2                     # 質問文を変えたら上げる
  model: jev-1.13.0              # jev-latest は使わない
  instructions: >
    Is the topic of `new_source` already covered by one of `candidates`?
    A newer version of the same tool, or a different use case of it,
    is NOT the same topic.
  mode: enforce                  # off / shadow / enforce
  threshold: 0.9                 # これ以上なら自動で「重複」として処理
  audit_rate: 0.05               # 自動処理の 5% を人のラベル待ちに回す
  evaluation:                    # 評価の段階が書く。人は手で書かない
    version: 2
    model: jev-1.13.0
    labels: 240
    above_threshold: {n: 61, precision: 0.967, ci95: [0.888, 0.991]}
    ece: 0.06
    measured_at: 2026-12-01
```

この台帳の決まりは 1 つです。次のどちらかに当てはまる判断は、`enforce` と書いてあっても **`shadow` として動きます**。

- 評価記録がない
- 評価記録の `version`・`model` が、今の設定と一致しない

質問文を直して `version` を上げれば、評価記録は古い版のものになるので、自動的に `shadow` に戻ります。評価し直すまで、自動処理は止まります。

```python
# judgments/registry.py
import sys
from dataclasses import dataclass

import yaml


@dataclass
class Judgment:
    id: str
    version: int
    model: str
    instructions: str
    mode: str
    threshold: float
    audit_rate: float
    evaluation: dict | None

    @property
    def effective_mode(self) -> str:
        """評価記録が今の版・モデルと一致するときだけ enforce を許す。"""
        if self.mode != "enforce":
            return self.mode
        ev = self.evaluation or {}
        if ev.get("version") != self.version or ev.get("model") != self.model:
            print(f"[registry] {self.id}: 評価記録が版・モデルと一致しないため "
                  "shadow で動かします", file=sys.stderr)
            return "shadow"
        return "enforce"


def load(path: str = "judgments/registry.yaml") -> dict[str, Judgment]:
    with open(path) as f:
        raw = yaml.safe_load(f)
    return {k: Judgment(id=k, evaluation=v.pop("evaluation", None), **v)
            for k, v in raw.items()}
```

同じチェックを CI にも入れておくと、評価記録のない `enforce` がそもそもマージされなくなります。

```python
# tests/test_registry.py
from judgments.registry import load


def test_enforce_requires_matching_evaluation():
    for j in load().values():
        if j.mode == "enforce":
            assert j.effective_mode == "enforce", f"{j.id} は評価記録が古いか、ない"
```

## 実行時: 1 回の判断の流れ

エージェントの作業中に判断が起きるたびに、次の順で処理します。

1. **ルールで決まるものはルールで決める**。決まれば判定モデルは呼ばない
2. **台帳を引く**。`off` なら人に回す
3. **判定モデルを呼ぶ**。失敗したら人に回す
4. **モードと閾値で分岐する**。`enforce` かつ閾値以上なら自動で処理し、それ以外は人に回す
5. **全部をログに残す**。人が決めた分も同じログに残す

判定モデルを呼ぶ `ask_noul` は、[「主観的判断の終焉」の記事](/blogs/posts/2026/12/end-of-judgment-call-jev-hooks/) の関数を、モデル名を引数で受けるように変えたものです。

```python
# judgments/judge.py
import json
import random
import time
from dataclasses import asdict, dataclass

from judgments.jev_ask import ask_noul
from judgments.registry import load

REGISTRY = load()


@dataclass
class Decision:
    judgment: str
    version: int
    by: str                 # "rule" / "judge" / "human"
    value: bool | None      # by == "human" のときは人が決めるまで None
    p: float | None = None
    audit: bool = False
    state: dict | None = None


def log(d: Decision) -> Decision:
    with open("judgments/decisions.jsonl", "a") as f:
        f.write(json.dumps({"ts": time.time(), **asdict(d)},
                           ensure_ascii=False) + "\n")
    return d


def judge(judgment_id: str, state: dict, rule=None) -> Decision:
    j = REGISTRY[judgment_id]

    # 1. ルール
    if rule is not None and (r := rule(state)) is not None:
        return log(Decision(judgment=j.id, version=j.version, by="rule",
                            value=r, state=state))

    # 2. 台帳
    mode = j.effective_mode
    if mode == "off":
        return log(Decision(judgment=j.id, version=j.version, by="human",
                            value=None, state=state))

    # 3. 判定モデル
    try:
        p = ask_noul(state, j.instructions, model=j.model)   # 台帳のモデルで呼ぶ
    except Exception:
        return log(Decision(judgment=j.id, version=j.version, by="human",
                            value=None, state=state))

    # 4. モードと閾値
    if mode == "enforce" and p >= j.threshold:
        audit = random.random() < j.audit_rate
        return log(Decision(judgment=j.id, version=j.version, by="judge",
                            value=True, p=p, audit=audit, state=state))
    return log(Decision(judgment=j.id, version=j.version, by="human",
                        value=None, p=p, state=state))
```

ここでは、自動で処理するのを **yes 側だけ** にしています。確率 `p` が低くても、自動で「no」とは決めず、人に回します（重複判定の例では、これまでどおり記事にする動作に戻します）。理由は次の節で説明します。

## 例: 記事作成バッチの「重複判定」

このブログは、GitHub の issue コメントに貼ったメモを元に記事を作っています。同じ話題のメモが何度か貼られることがあり、今は人が重複に気づいたら記事にせず飛ばしています。この「重複か」の判断を台帳に載せてみます。

```python
# batch/dedupe.py
from judgments.judge import judge


def same_source(state: dict) -> bool | None:
    """元の URL が既存記事の source_url と一致すれば、確実に重複。"""
    urls = {c.get("source_url") for c in state["candidates"]} - {None}
    if state["new_source"]["url"] in urls:
        return True
    return None   # ルールでは決まらない


def should_skip(comment: dict, candidates: list[dict]) -> bool:
    state = {
        "new_source": {"url": comment["url"], "summary": comment["summary"]},
        # candidates: タグやキーワードの一致で絞った既存記事
        # （タイトル・要約と、あれば source_url）
        "candidates": candidates,
    }
    d = judge("duplicate_topic", state, rule=same_source)
    if d.by in ("rule", "judge"):
        return d.value
    return False   # 判定モデルが確信を持てないときは、これまでどおり記事にする
```

この判断では、誤りの重さが向きによって違います。

| 誤り | 起きること |
|---|---|
| 重複でないのに「重複」と判定して飛ばす | 書くべき記事が 1 本失われる。気づきにくい |
| 重複なのに「重複でない」と判定する | 似た記事が 1 本増える。レビューで気づける |

自動で処理する「重複である」側は、誤ると重い（気づきにくい）側でもあります。そこで閾値を 0.9 と高めにして、確信が強いときだけ自動で飛ばします。閾値に届かなければ、誤っても軽い側、つまりこれまでどおり記事にする動作に倒します。重い誤りにつながる判断は確信が強いときだけ自動化し、迷ったら軽い側に倒す、という設計です。

## 判断の一生: 評価が enforce への関門

1 つの判断は、次の段階を経て自動化されます。

| 段階 | やること | 担当 |
|---|---|---|
| 候補 | 人が毎回見ている判断を洗い出す | エージェント |
| 定義 | 質問文と判断基準を書く。境界の例（「同じツールの新しい版は重複ではない」）も書く | エージェントが書き、人が確認 |
| shadow | 2〜4 週間、記録だけ取る。バッチの動きは変えない | エージェントが組み込む |
| ラベル | ログから層化抽出し、確率を伏せた CSV に人が正解を付ける | 人 |
| 評価 | 前回の記事の手順で指標を計算し、台帳に評価記録を書く | エージェントが計算、別のモデルの検証役が確認 |
| enforce | 閾値を決めて `mode: enforce` にする | 人 |
| 監視 | 抜き取った分に人がラベルを付け続け、正答率が落ちたら shadow に戻す | 人とエージェント |

ラベル付けの CSV は、ログから作ります。確率は CSV に載せず、別ファイルに分けておきます。

```python
# judgments/export_labels.py
import csv
import json
import random


def export(judgment_id: str, version: int, per_bin: int = 20) -> None:
    with open("judgments/decisions.jsonl") as f:
        rows = [json.loads(line) for line in f]
    rows = [r for r in rows
            if r["judgment"] == judgment_id and r["version"] == version
            and r["p"] is not None]

    # 監視の抜き取り分は全件。それ以外から、確率帯ごとに同じ件数ずつ取る（層化抽出）
    picked = [r for r in rows if r["audit"]]
    rest = [r for r in rows if not r["audit"]]   # 同じ判断を二重に拾わない
    for b in range(10):
        in_bin = [r for r in rest if b / 10 <= r["p"] < (b + 1) / 10
                  or (b == 9 and r["p"] == 1.0)]
        picked += random.sample(in_bin, min(per_bin, len(in_bin)))

    with open("labels/todo.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["ts", "new_source", "candidates", "label"])   # p は載せない
        for r in picked:
            w.writerow([r["ts"], json.dumps(r["state"]["new_source"], ensure_ascii=False),
                        json.dumps(r["state"]["candidates"], ensure_ascii=False), ""])
```

層化抽出で取ったデータは、確率帯（0.0〜0.1 など）ごとの件数がそろうように集めたものです。信頼性図や確率帯ごとの正答率はこのまま測れます。一方、全体の ECE や、確率帯の境目と一致しない閾値での正答率を出すときは、ログ全体での各確率帯の件数の比で重み付けし直します。

評価のスクリプトは、ラベルとログを `ts` で突き合わせ、前回の記事の指標を計算して、台帳の `evaluation` に書き込みます。計算の中身は前回の記事と同じなので、ここでは省略します。このスクリプトは `mode` を書き換えません。`enforce` にするかどうかは人が決めます。

## 人がやること

[前回の記事](/blogs/posts/2026/12/jev-calibration-evaluation/) の「コーディングエージェントにどこまで任せるか」を台帳の運用に当てはめると、定義の確認を除けば、人の仕事は次の 3 つに絞られます。

- **ラベルを付ける**（週に数十件。1 回 15 分ほど）
- **閾値を決めて `enforce` にする**
- **監視の結果を見る**（落ちていれば `shadow` に戻す）

台帳の作成、`shadow` の組み込み、ラベル用 CSV の作成、指標の計算はエージェントに任せられます。ただし、次の 2 点は守ります。

- エージェントに `mode` を書き換えさせない
- 評価結果は検証役（計算したのとは別のモデル）に確かめさせる

## つまずきやすい点

- **質問文をこっそり直す**: 版を上げずに直すと、評価記録が別の問いのものになります。質問文の変更は、版の変更とセットでレビューします。「`instructions` が変わったのに `version` が同じ」差分を、CI で止めるのも手です
- **件数が溜まらない判断**: 1 日に数回しか起きない判断は、評価に要る数百件が溜まるまでに何か月もかかります。そうした判断は判定モデルの候補から外し、ルールか人に残すほうが現実的です
- **ログに残らない判断**: 人がハーネスを通さずに決めた分は、評価データに入りません。人が判断した結果も同じログに残す作りにします
- **候補の絞り込みの漏れ**: 重複判定では、`candidates` に本当の重複記事が入っていなければ、判定モデルは「重複でない」としか答えられません。候補を絞るルール側の取りこぼしは、判定モデルの評価とは別に確かめます

## まとめ

- ハーネスは判定モデルを直接呼ばず、**判断の台帳** を通して呼ぶ
- 評価記録の版・モデルが今の設定と一致しない判断は、`enforce` と書いてあっても `shadow` で動く。前回の記事の評価が、自動化への関門になる
- 実行時は、ルール → 台帳 → 判定モデル → モードと閾値 → ログの順に処理し、人が決めた分も同じログに残す
- 誤りの重さが向きで違う判断は、重い誤りにつながる側を高い閾値でだけ自動化し、迷ったら軽い側（これまでの動作）に倒す
- 人が持つのは、ラベル付け、`enforce` への切り替え、監視の 3 つ

## 関連記事

- [「主観的判断の終焉」— エージェントの yes/no 判断を判定モデル Jev に任せる 3 つのフック](/blogs/posts/2026/12/end-of-judgment-call-jev-hooks/)
- [判定モデルの確率は信用できるか — 自分の問いで Jev のキャリブレーションを評価する手順](/blogs/posts/2026/12/jev-calibration-evaluation/)
- [Jev とは何か — 文章を書かず「判断だけ」を返す System One モデル](/blogs/posts/2026/10/jev-system-one-model/)
