---
title: "LLM のサプライチェーンリスクとは？ OWASP LLM04:2026 Supply Chain の手口と対策"
date: 2026-12-29
lastmod: 2026-12-29
slug: "owasp-llm04-2026-supply-chain"
draft: false
description: "LLMのサプライチェーンリスクを、OWASP LLM04:2026をもとにわかりやすく解説。Hugging Faceのモデル名の乗っ取り、スロップスクワッティング、量子化で現れる悪意ある動作、署名や検査の限界、コミットハッシュでの固定などの対策を紹介します。"
categories: ["セキュリティ"]
tags: ["owasp", "security", "llm", "サプライチェーン攻撃", "huggingface"]
---

## はじめに

公開モデルを使った社内 AI を、1 年前から動かしているとします。プログラムには、モデルの名前を「作者名/モデル名」の形で書いてあります。ある日、作者が共有サイトのアカウントを削除しました。しばらくして、まったくの他人が同じ作者名を登録し、同じモデル名で細工したモデルを公開します。次にサーバーを作り直したとき、社内 AI が読み込むのは他人のモデルです。プログラムは 1 文字も変わっていません。

このように、外部から取り入れるモデル、データ、部品、サービスを通じて問題が入り込むリスクを、OWASP は **Supply Chain（サプライチェーン）** と呼んでいます。OWASP はソフトウェアの安全性向上に取り組む非営利団体で、LLM アプリの重大なリスクを 10 項目にまとめています。LLM04:2026 は、その 2026 年版の 4 番目です。

本記事では、OWASP の [LLM04:2026 Supply Chain](https://genai.owasp.org/llm2026/llm042026-supply-chain/) をもとに、どこから問題が入り、なぜ検査だけでは足りず、何から始めればよいのかを解説します。

先に、本文で使う用語をまとめておきます。

| 用語 | 意味 |
|---|---|
| Hugging Face | モデルやデータセットを公開・共有するサイト |
| PyPI | Python のパッケージを配布する公式サイト |
| 重み | 学習の結果としてモデルに保存された数値。モデルの本体 |
| LoRA アダプタ | モデルに後付けする、小さな追加学習の結果 |
| 量子化 | 重みの数値を粗くして、モデルを軽くすること |
| pickle | Python のデータ保存形式の 1 つ。読み込むだけでコードが実行されることがある |
| safetensors | 重みだけを保存する形式。読み込むだけでコードが動く危険を避けられる |
| バックドア | 特定の合図（トリガー）があるときだけ現れる、隠された動作 |
| 依存パッケージ | プログラムが動くために必要とする、外部の部品 |
| ハッシュ | ファイルの内容から計算する、指紋のような値。内容が変われば値も変わる |
| コミットハッシュ | 保存した時点の内容を指す、固有の英数字の並び |
| 来歴（provenance） | いつ、誰が、何から作ったかという記録 |

## LLM のサプライチェーンリスクとは

サプライチェーンは、もともと「原材料の調達から、商品が消費者に届くまでの流れ」を指す言葉です。ソフトウェアでは、部品（ライブラリ）や配布サイト、ビルドの仕組みがこれにあたります。

OWASP の説明を要約すると、次のようになります。

> 学習データ、モデル、アダプタ、変換の工程、配備する基盤などが改ざんや欠陥で信頼できなくなり、偏った出力、セキュリティ侵害、システム障害につながること。コードの欠陥だけでなく、外部のモデルやデータの改ざん・汚染・すり替えも対象になる

### 料理店の仕入れにたとえると

料理店にたとえてみます（OWASP の資料にはない、筆者によるたとえです）。

自分の厨房がどれだけ清潔でも、仕入れた食材が傷んでいれば、お客さんは体調を崩します。仕入れ先の看板が同じでも、経営者が入れ替わっているかもしれません。途中の加工業者で、異物が混ざることもあります。

従来のソフトウェアなら、食材の多くは「原材料表示」を読めました。ソースコードがあれば、中で何をしているのかを調べられるからです。ところがモデルの本体は膨大な数値の集まりで、眺めても安全かどうかはわかりません。OWASP も、**ファイルを調べるだけでは、モデルの動作が安全だとは確かめられない**としています。

### 近い項目との違い

| 項目 | 対象 |
|---|---|
| LLM04 Supply Chain | 外部から取り入れるものを**信用してしまう**こと。入手、変換、配備の経路 |
| [LLM05 Data and Model Poisoning](/blogs/posts/2026/12/owasp-llm05-2026-data-model-poisoning/) | データやモデルに毒が入り、**動作が変わったままになる**こと |
| ASI04 Agentic Supply Chain Vulnerabilities | MCP（AI と外部のツールをつなぐ共通規格）のサーバーなど、**エージェント特有**の部品 |

LLM04 と LLM05 は重なります。冒頭の例なら、他人のモデルを取り込んでしまう経路の問題が LLM04、取り込んだモデルに仕込まれた動作の問題が LLM05 です。ASI04 は、エージェント向けの別リスト「[OWASP Top 10 for Agentic Applications](https://genai.owasp.org/resource/owasp-top-10-for-agentic-applications-for-2026/)」の項目です。

## LLM のサプライチェーンに問題が入り込む 4 つの段階

OWASP は 7 種類のリスクを挙げています。ここでは、そのうち攻撃に関わるものを、モデルや部品が公開されてから自社で動くまでの 4 段階に、筆者が整理しました。

![モデルや部品が公開されてから動くまでの4つの段階を示した図。公開・配布、変換・合成、自社のビルド、配備・実行の順に進み、各段階に攻撃の手口と対策が対応している](/blogs/images/owasp-llm04-2026-supply-chain-stages.png)

API 経由でモデルを使うだけなら、モデルのファイルを扱う工程は、主に提供元の担当です。それでも、プログラムに組み込むパッケージの問題と、後で説明する規約の確認は関係します。

### 段階 1：公開・配布 ── 名前の乗っ取りと偽物

**消えた名前を取り直す。** 冒頭の例は、Palo Alto Networks の調査チーム Unit 42 が [Model Namespace Reuse](https://unit42.paloaltonetworks.com/model-namespace-reuse/) として報告した手口です。Hugging Face では、削除されたアカウントの名前を報告の時点では他人が登録できました。

Unit 42 は、Google の Vertex AI と Microsoft の Azure AI Foundry（どちらもクラウドの AI 開発サービス）のモデル一覧に、作者のアカウントが消えたモデルが残っているのを見つけました。そこで、消えた名前を自分たちで登録し、一覧からそのモデルを配備しました。その結果、モデルを動かす環境に侵入できることを実証しています。報告を受けた Google は、作者が消えたモデルを毎日調べ、配備できないようにしたとのことです。

**よく似た名前で公開する。** [PoisonGPT](https://blog.mithrilsecurity.io/poisongpt-how-we-hid-a-lobotomized-llm-on-hugging-face-to-spread-fake-news/) という実証では、特定の事実だけを誤って答えるよう書き換えたモデルが、`EleutherAI` から 1 文字抜いた `EleuterAI` の名前で公開されました。有害な文章に関する評価（ToxiGen）で元のモデルと比べても、正答率の差はわずか 0.1% でした。少なくともこの評価の点数からは、偽物と見分けられません。

**AI が作り出した名前で待ち伏せする。** LLM にコードを書かせると、実在しないパッケージ名を挙げることがあります。攻撃者がその名前を先に登録しておけば、AI の提案どおりにインストールした人に悪意のあるコードが届きます。これを**スロップスクワッティング**（slopsquatting）と呼びます。[Spracklen らの研究](https://arxiv.org/abs/2406.10279)では、16 のモデルに Python と JavaScript のコードを計 57 万 6,000 件書かせました。挙げられたパッケージのうち実在しないものの割合は、オープンソースのモデルで平均 21.7%、商用モデルでも平均で少なくとも 5.2% でした。

### 段階 2：変換・合成 ── 途中で変わる

公開モデルは、そのまま使われるとは限りません。別の形式に変換し、複数のモデルを混ぜ（マージ）、アダプタを足し、量子化で軽くします。OWASP の 2026 年版は、こうした工程自体を攻撃の対象と位置づけています。

**安全にするための変換が狙われる。** Hugging Face には、危険な pickle 形式のモデルを、安全な safetensors 形式に直す変換サービスがあります。セキュリティ企業 HiddenLayer は、2024 年にこのサービスを乗っ取れることを[示しました](https://hiddenlayer.com/innovation-hub/silent-sabotage/)。変換するには、いったん元のファイルを読み込む必要があり、そこに仕込まれたコードが動いてしまうためです。乗っ取ると、サービスの公式ボットになりすまし、ほかのモデルへ変更を提案できる状態でした。

**軽くすると本性を現す。** [Egashira らの研究](https://arxiv.org/abs/2505.23786)は、量子化する前は無害に見え、GGUF 形式（llama.cpp や Ollama で使われる形式）に量子化すると悪意のある動作をするモデルを作れることを示しました。つまり、量子化する前のモデルを検査して合格しても、実際に動かす量子化後のモデルが安全とは言えません。

**後付けの部品に仕込む。** OWASP は、供給元に入り込んだ攻撃者が LoRA アダプタを細工する例も挙げています。元のモデルが正しくても、悪意のあるアダプタを合成すれば、できあがったモデルに攻撃者の入口が残ります。

### 段階 3：自社のビルド ── 正規の工程に割り込む

ビルドとは、部品を集めて、動かせる形に組み立てる作業です。

**依存パッケージをすり替える。** 2022 年 12 月、PyTorch（AI 開発で広く使われるライブラリ）の開発版を、pip（Python のパッケージを入れるコマンド）で入れた Linux 利用者に、[偽の `torchtriton` が届きました](https://pytorch.org/blog/compromised-nightly-dependency/)。PyTorch が自前の配布サイトで提供していた部品と同じ名前のものを、攻撃者が PyPI に登録したためです。pip は PyPI 側を優先し、偽物を入れました。偽物には、ホームフォルダの一部のファイルや SSH の鍵を外部に送るプログラムが入っていました。ただし、動くのは `triton` というパッケージを読み込んだときで、PyTorch の既定の動作では読み込まれません。

**ビルドの途中に混ぜる。** 2024 年 12 月には、画像認識ライブラリの [Ultralytics が被害に遭いました](https://blog.pypi.org/posts/2024-12-11-ultralytics-attack-analysis/)。攻撃者は GitHub Actions（ビルドや公開を自動化する仕組み）のキャッシュ（作業を速くするための一時保存）を汚し、正規の公開作業の中で悪意のあるコードを混ぜ込みました。その後、残っていた PyPI の認証情報（API トークン）を使い、2 回目の悪意のある版も公開しています。

1 回目の版は、正規の工程で作られています。そのため、「公式の工程で作られたか」を調べる検査だけでは見抜けません。

### 段階 4：配備・実行 ── 動かす場所が古い

モデルが正しくても、動かすソフトウェアに穴があれば攻撃されます。OWASP は次の例を挙げています。

- **Ollama**（手元で LLM を動かすソフトウェア）：細工したモデルの情報を取り込むと、攻撃者のコードを実行される脆弱性（CVE-2024-37032）
- **Ray**（AI の処理を分散させる基盤）：認証なしで公開された管理画面を悪用する ShadowRay 攻撃（CVE-2023-48022。脆弱性とみなすかどうかは、見解が分かれている）
- **llama.cpp**：細工した GGUF ファイルを読み込むと、メモリが壊される脆弱性（CVE-2024-23496）

スマートフォンなどの端末で LLM を動かす場合は、アプリを改造してモデルを差し替え、再配布する手口も加わります。

### 攻撃以外のリスク：ライセンスと規約

LLM04 には、攻撃者がいなくても起きるリスクも含まれます。たとえば、モデルやデータのライセンスが商用利用を認めていないことがあります。サービスの規約があいまいで、送ったデータが学習に使われることもあります。技術の検査では見つからないので、契約や法務の確認とあわせて扱います。

## 「検査したから安全」と言い切れない理由

2026 年版の特徴は、対策そのものの限界をはっきり書いたことです。よく頼られる 4 つの対策について、わかることと、わからないことを並べます。どれか 1 つに頼らず、重ねて使う（多層防御）のが OWASP の考え方です。1 つが破られても、次の層で気づけるようにします。

| 対策 | わかること | わからないこと |
|---|---|---|
| 安全な形式（safetensors、ONNX など） | pickle のように、読み込むだけでコードが動く危険を減らせる | モデルの動作に仕込まれたバックドアは残りうる |
| 検査ツール、制限付きの読み込み | 既知の危険な命令を見つけ、止められる | 回避する手口が繰り返し見つかっている |
| 署名 | 誰が署名したか、署名の後に変わっていないか | 署名した人やその工程が信頼できるか |
| 性能評価 | 測った範囲での性能 | 特定の合図や話題だけで現れる異常 |

### 検査ツールは回避されうる

ReversingLabs が Hugging Face で見つけた [nullifAI](https://www.reversinglabs.com/blog/rl-identifies-malware-ml-model-hosted-on-hugging-face) は、途中で壊れた pickle ファイルを使っていました。検査ツールの Picklescan は、壊れた箇所でエラーになり、危険な命令を報告できませんでした。一方、pickle の読み込みは先頭から順に命令を実行します。壊れた箇所に着く前に、先頭の悪意のあるコードが動いてしまいます（Picklescan はその後、壊れたファイルの脅威も見つけられるよう改良されました）。

PyTorch の安全な読み込み方とされる `torch.load` の `weights_only=True` にも、コードを実行される脆弱性（[CVE-2025-32434](https://github.com/advisories/GHSA-53q9-r3pm-6pq6)）が見つかり、2.6.0 で修正されました。

### 署名は「安全」の証明ではない

OWASP は、**正しく署名されたモデルにも、バックドアがありうる**と注意しています。供給元が乗っ取られていたり、供給元自身に悪意があったりすれば、署名は正しくても中身は危険です。

## LLM のサプライチェーンリスクへの 6 つの対策

OWASP の主な対策を、取り組む順に筆者が並べ直し、具体例を補いました。

| 順番 | 対策 | 具体例 |
|---|---|---|
| 1. 把握する | 使っているものの一覧を作る | モデル、アダプタ、データセットまで含めた部品表（AIBOM、ML-BOM）に、版とライセンスを残す |
| 2. 選ぶ | 供給元を確かめる | 規約とプライバシーポリシーも読む。自分の用途を想定した攻撃を試し、危険な動作をしないか確かめる |
| 3. 固定する | 名前ではなく中身で指定する | コミットハッシュやファイルのハッシュで固定し、`latest`（常に最新版を指す名前）を避ける |
| 4. 確かめる | 署名と来歴を検証する | OpenSSF（オープンソースの安全性に取り組む団体）の Model Signing などを使い、合格したものだけを本番に出す |
| 5. 工程を守る | 変換やビルドを監視する | 変換後と量子化後のファイルも、変換前と同じように検査する。使っていない公開用の認証情報を無効にする |
| 6. 更新を続ける | 脆弱性に対応する | 推論サーバー（モデルを動かすソフトウェア）や読み込み用のライブラリも、更新の対象に含める |

4 の Model Signing は、モデルに署名し、検証するための[ツール](https://github.com/sigstore/model-transparency)です。供給元が署名を公開していなければ、供給元の確認には使えません。その場合も、自社で検査を終えたモデルに署名し、本番で検証する使い方はできます。

### すぐに試せる対策：Hugging Face のモデルをコミットハッシュで固定する

冒頭のような乗っ取りへの対策として、Unit 42 は、モデルを特定のコミットに固定することを勧めています。Hugging Face のライブラリでは `revision` を指定します。

```python
from transformers import AutoModel

# 名前だけの指定。その時点の最新版が読み込まれる
AutoModel.from_pretrained("example-org/model")

# コミットハッシュで固定（値は例）
AutoModel.from_pretrained(
    "example-org/model",
    revision="0123456789abcdef0123456789abcdef01234567",
)
```

`revision` にはブランチ名やタグ名も書けますが、`main` のような名前は、後から別の中身を指すことがあります。固定するには、40 文字のコミットハッシュを省略せずに書きます。

次のスクリプトは、Python のソースコードから、固定していない読み込みを探します（Python 3.10 以降）。コードを読み飛ばす場合は、実行結果の後の説明へ進んでください。

```python
import ast
import re
import sys
from pathlib import Path

TARGETS = {"from_pretrained", "snapshot_download", "hf_hub_download"}
COMMIT = re.compile(r"[0-9a-f]{40}")


def judge(call: ast.Call) -> str | None:
    """問題があれば理由を返す。コミットに固定されていれば None"""
    for kw in call.keywords:
        if kw.arg == "revision":
            if not isinstance(kw.value, ast.Constant):
                return "要確認: revision が変数や式"
            if COMMIT.fullmatch(str(kw.value.value)):
                return None
            return f"NG: 動きうる指定 {kw.value.value!r}"
    if any(kw.arg is None for kw in call.keywords):
        return "要確認: 引数が ** で渡されている"
    return "NG: revision の指定がない"


def main() -> int:
    if len(sys.argv) != 2 or not Path(sys.argv[1]).is_dir():
        print("使い方: check_revision.py <ソースのフォルダ>")
        return 2
    found = problems = 0
    for path in sorted(Path(sys.argv[1]).rglob("*.py")):
        tree = ast.parse(path.read_bytes(), filename=str(path))
        for node in ast.walk(tree):
            if not isinstance(node, ast.Call):
                continue
            name = getattr(node.func, "attr", getattr(node.func, "id", None))
            if name not in TARGETS:
                continue
            found += 1
            if reason := judge(node):
                problems += 1
                print(f"{path}:{node.lineno}: {name}: {reason}")
    print(f"対象の呼び出し {found} 件、うち要対応 {problems} 件")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
```

`check_revision.py` として保存し、ソースコードのフォルダを指定して実行します。

```bash
python3 check_revision.py app
```

固定していない呼び出しがあると、場所と理由を表示し、終了コード 1 を返します。

```text
app/load.py:6: from_pretrained: NG: revision の指定がない
app/load.py:7: from_pretrained: NG: 動きうる指定 'main'
app/load.py:8: snapshot_download: 要確認: revision が変数や式
対象の呼び出し 4 件、うち要対応 3 件
```

残りの 1 件は、コミットハッシュで固定されているため表示されません。

このスクリプトは簡易的なものです。手元のフォルダを読む `from_pretrained` も「NG」と表示します。`pipeline()` など対象以外の関数、設定ファイルに書いたモデル名、ノートブック（`.ipynb`）、Python 以外のコードは調べません。構文エラーのあるファイルがあると、途中で止まります。「要対応 0 件」でも、すべて固定できているとは限らない点に注意してください。

また、固定でわかるのは「**選んだ時点から変わっていないこと**」だけです。最初に選んだモデルが安全かどうかは、別に確かめる必要があります。重要なシステムなら、検査を終えたモデルを自社の保管場所にコピーし、そこから読み込む方法もあります。元のモデルが消えても影響を受けません。コピーしたファイルが変わっていないかを確かめるスクリプトは、[LLM05 の記事](/blogs/posts/2026/12/owasp-llm05-2026-data-model-poisoning/)で紹介しています。

### スロップスクワッティング対策：AI が提案したパッケージを確かめる

AI にコードを書かせるときは、提案されたパッケージをインストールする前に確かめます。

1. 公式サイトやドキュメントから配布ページをたどり、正しい名前かを確かめる
2. 公開日、更新履歴、開発元を見る。**実在するだけでは安心できない**（攻撃者が登録済みかもしれないため）
3. 依存パッケージをハッシュで固定する。pip なら `--require-hashes` を付けると、記録したハッシュと違うファイルを拒否する

エージェントが自分でパッケージを入れる環境では、人の確認が抜けやすくなります。インストールの経路に検査を挟む方法もあります（例：[Takumi Guard](/blogs/wiki/tools/takumi-guard/)）。

## 2025 年版（LLM03:2025）からの変更点

この項目は、2025 年版では [LLM03:2025](https://genai.owasp.org/llmrisk/llm032025-supply-chain/) でした。順位は 3 位から 4 位に下がりましたが、内容は具体的になっています。両方の原文を比べると、主な違いは次のとおりです。

| 観点 | 2025 年版 | 2026 年版 |
|---|---|---|
| AI が挙げる架空のパッケージ | この項目には記載なし（別項目の LLM09:2025 に攻撃例あり） | スロップスクワッティングとして追加 |
| 変換・マージ | 共同開発の場の悪用として記載 | 加えて、量子化で動作が変わる危険を明記 |
| モデルの指定方法 | ハッシュによる確認を推奨 | 加えて、`latest` のような動く指定の危険と、名前の再登録を明記 |
| 署名 | 使うことを推奨 | 加えて、署名は安全の証明ではないと明記 |
| 検査ツール | ファイルの検査では安全を保証しにくいと記載。検査ツールが回避された事例はなし | 回避された事例を挙げ、多層防御の 1 つと位置づけ |
| 自社のビルド工程 | 独立した攻撃例はなし | 正規の工程が乗っ取られる例を追加 |
| エージェントの部品 | 記載なし | ASI04 が扱うと明記 |

全体として、「信頼できる供給元を選ぶ」から、「**信頼できる供給元や対策も破られる前提で、確かめ続ける**」へ重心が移ったと筆者は読んでいます。

## 導入前に確認したいチェックリスト

自分のシステムに当てはまる項目から確認してください。

- [ ] 使っているモデル、アダプタ、データセットの一覧があるか
- [ ] モデルを名前だけでなく、コミットハッシュで固定しているか
- [ ] 作者のアカウントが消えても、動き続けられるか
- [ ] 量子化や変換をした**後**のモデルも検査しているか
- [ ] AI が提案したパッケージを、入れる前に確かめているか
- [ ] 推論サーバーや読み込み用のライブラリを更新しているか
- [ ] 使っていない公開用の認証情報を無効にしているか
- [ ] モデルとデータのライセンス、サービスの規約を確認したか

## まとめ

- LLM のサプライチェーンリスクとは、外部のモデル、データ、部品、サービスを通じて問題が入り込むこと
- 入り込む段階は、公開・配布、変換・合成、自社のビルド、配備・実行の 4 つ
- 安全な形式、検査ツール、署名は、どれも有効だが単独では足りない。重ねて使う
- まず使っているものの一覧を作り、次に、名前ではなくコミットハッシュで固定する

取り込んだモデルに毒が入っていた場合に何が起きるかは、[Data and Model Poisoning（データポイズニング）の記事](/blogs/posts/2026/12/owasp-llm05-2026-data-model-poisoning/)で解説しています。

## 参考リンク

- [LLM04:2026 Supply Chain（OWASP GenAI Security Project）](https://genai.owasp.org/llm2026/llm042026-supply-chain/)（CC BY-SA 4.0。本記事の要約・翻訳は筆者によるもの）
- [LLM03:2025 Supply Chain（同・2025 年版）](https://genai.owasp.org/llmrisk/llm032025-supply-chain/)
- [Model Namespace Reuse（Unit 42）](https://unit42.paloaltonetworks.com/model-namespace-reuse/)
- [We Have a Package for You!（パッケージ名の幻覚の研究）](https://arxiv.org/abs/2406.10279)
- [Mind the Gap: A Practical Attack on GGUF Quantization](https://arxiv.org/abs/2505.23786)
- [Silent Sabotage（HiddenLayer）](https://hiddenlayer.com/innovation-hub/silent-sabotage/)
- [Supply-chain attack analysis: Ultralytics（PyPI）](https://blog.pypi.org/posts/2024-12-11-ultralytics-attack-analysis/)
- [Model Signing v1.0 の公開（OpenSSF）](https://openssf.org/blog/2025/04/04/launch-of-model-signing-v1-0-openssf-ai-ml-working-group-secures-the-machine-learning-supply-chain/)
- [ファイルのダウンロードと revision の指定（Hugging Face）](https://huggingface.co/docs/huggingface_hub/guides/download)
- 関連記事：[OWASP GenAI Security Project とは？](/blogs/posts/2026/12/owasp-genai-security-project-overview/)、[telnyx のサプライチェーン攻撃](/blogs/posts/2026/03/telnyx-pypi-supply-chain-attack/)
- 関連 Wiki：[OWASP LLM Top 10](/blogs/wiki/concepts/owasp-llm-top-10/)、[データとモデルの汚染](/blogs/wiki/concepts/data-model-poisoning/)、[ハルシネーション](/blogs/wiki/concepts/hallucination/)
