---
title: "MoE（Mixture of Experts）とは？総パラメータとアクティブパラメータの違い、必要メモリを解説"
date: 2026-12-28
lastmod: 2026-12-28
slug: "mixture-of-experts-moe-total-vs-active-parameters"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-8162670388"
description: "MoE（Mixture of Experts）の計算量はアクティブパラメータ、必要メモリは総パラメータで決まります。仕組みを NumPy で確かめ、メモリの見積もり方と llama.cpp で CPU に分担させる方法を解説します。"
categories: ["AI/LLM"]
tags: ["MoE", "llm", "ローカルLLM", "llama.cpp", "DeepSeek"]
---

「117B のモデルなのに、動くのは 5.1B 分だけ」。オープンモデルの説明でこうした表記をよく見かけます。これを可能にしているのが **MoE（Mixture of Experts、混合エキスパート）** です。

要点は 3 つです。

- **計算量**は、1 トークンごとに使う「アクティブパラメータ」で決まる
- **必要メモリ**は、使わない分も含めた「総パラメータ」で決まる
- ただし、使わない分を GPU の外（メインメモリ）に置く余地がある。これがローカル環境で MoE が好まれる理由になっている

この記事では、仕組みを小さなコードで確かめたうえで、モデルの選び方と手元で動かす方法までをまとめます。

## Dense と MoE の違い

従来の Dense（密）モデルは、どのトークンを処理するときも全パラメータを使います。MoE は、Transformer の各層にある FFN（フィードフォワードネットワーク。Attention の後で各トークンを個別に変換する部分）を複数の「エキスパート」に分け、トークンごとに一部だけを使います。Transformer と Attention の基本は「[Transformer 入門](/blogs/posts/2026/11/transformer-basics/)」で解説しています。

窓口にたとえると、Dense は担当者全員で 1 件を処理する方式、MoE は受付が 8 人の中から 2 人を選んで任せる方式です。

![MoE 層の処理の流れ。トークン 1 個に対してルーターが 8 個のエキスパートへスコアを付け、上位 2 個だけが計算し、その出力を重み付きで足し合わせて次の層へ渡す。残りの 6 個は計算しないがメモリには載せておく](/blogs/images/mixture-of-experts-moe-layer.png)

登場する部品は 2 つです。

- **エキスパート**: 並列に置かれた FFN。それぞれが別の重みを持つ
- **ルーター**: トークンごとに各エキスパートのスコアを計算し、上位 K 個（Top-K）を選ぶ小さなネットワーク

ルーターは層ごとにあり、選択は層ごと・トークンごとにやり直されます。質問 1 件につき担当者が 1 回決まるわけではありません。

## NumPy で MoE 層を書いてみる

仕組みは 30 行ほどで書けます。重みは乱数なので出力に意味はありませんが、処理の流れは実物と同じです。

```python
import numpy as np

rng = np.random.default_rng(0)
D, HIDDEN, N_EXPERTS, TOP_K = 16, 32, 8, 2

router = rng.normal(size=(D, N_EXPERTS))
experts = [
    (rng.normal(size=(D, HIDDEN)), rng.normal(size=(HIDDEN, D)))
    for _ in range(N_EXPERTS)
]


def moe_layer(x):
    """x: (トークン数, D) -> 出力と、エキスパートごとの担当トークン数"""
    logits = x @ router
    # 1. トークンごとに上位 K 個のエキスパートを選ぶ
    chosen = np.argsort(logits, axis=1)[:, -TOP_K:]
    # 2. 選ばれた K 個のスコアだけで softmax をとり、重みにする
    top = np.take_along_axis(logits, chosen, axis=1)
    weights = np.exp(top - top.max(axis=1, keepdims=True))
    weights /= weights.sum(axis=1, keepdims=True)

    out = np.zeros_like(x)
    load = np.zeros(N_EXPERTS, dtype=int)
    for e, (w_in, w_out) in enumerate(experts):
        rows, slot = np.where(chosen == e)
        load[e] = len(rows)
        if len(rows) == 0:
            continue  # 3. 誰にも選ばれなければ計算しない
        h = np.maximum(x[rows] @ w_in, 0) @ w_out
        out[rows] += weights[rows, slot, None] * h  # 4. 重み付きで合成
    return out, load


for n_tokens in (1, 4, 64):
    _, load = moe_layer(rng.normal(size=(n_tokens, D)))
    print(f"{n_tokens:>2} トークン: 担当数={load.tolist()} "
          f"稼働={np.count_nonzero(load)}/{N_EXPERTS} "
          f"1トークンあたり={load.sum() / n_tokens:.0f}")
```

実行結果です。

```text
 1 トークン: 担当数=[0, 0, 0, 1, 1, 0, 0, 0] 稼働=2/8 1トークンあたり=2
 4 トークン: 担当数=[0, 0, 1, 1, 1, 3, 2, 0] 稼働=5/8 1トークンあたり=2
64 トークン: 担当数=[28, 13, 9, 17, 13, 26, 11, 11] 稼働=8/8 1トークンあたり=2
```

この結果から 2 つのことが読み取れます。

1 つ目は、**まとめて処理すると全エキスパートが稼働する**ことです。「大きなバッチでは Dense と同じ計算量に戻る」と説明されることがありますが、1 トークンあたりの計算は 2 個分のままです。増えるのは 1 トークンあたりの計算量ではなく、バッチ全体で読み出すエキスパートの種類です。

2 つ目は、**担当数が偏る**ことです。64 トークンの例では、最多の 28 と最少の 9 で 3 倍の差があります。エキスパートを複数の GPU に分けていると、混んだ GPU の処理が終わるまで全体が待たされます。

## 必要メモリは総パラメータで決まる

次に、計算量とメモリの差を実際のモデルで計算します。公開されている `config.json` の値と総パラメータ数から、エキスパートが占める割合を求められます。

```python
def moe_size(name, total, hidden, ffn, experts, top_k, layers):
    # エキスパート 1 個 = 重み行列 3 枚（gate / up / down）
    expert_total = 3 * hidden * ffn * experts * layers
    rest = total - expert_total  # Attention・埋め込み・ルーターなど
    active = rest + expert_total * top_k / experts
    print(f"{name}: 総数 {total / 1e9:.1f}B / アクティブ {active / 1e9:.1f}B / "
          f"エキスパートの割合 {expert_total / total:.1%} / "
          f"それ以外 {rest / 1e9:.1f}B")


# 総数は Hugging Face の safetensors 情報、ほかは各モデルの config.json の値
moe_size("Mixtral 8x7B", 46_702_792_704, 4096, 14336, 8, 2, 32)
moe_size("gpt-oss-20b", 20_914_757_184, 2880, 2880, 32, 4, 24)
moe_size("gpt-oss-120b", 116_829_156_672, 2880, 2880, 128, 4, 36)
```

```text
Mixtral 8x7B: 総数 46.7B / アクティブ 12.9B / エキスパートの割合 96.6% / それ以外 1.6B
gpt-oss-20b: 総数 20.9B / アクティブ 4.2B / エキスパートの割合 91.4% / それ以外 1.8B
gpt-oss-120b: 総数 116.8B / アクティブ 5.8B / エキスパートの割合 98.1% / それ以外 2.2B
```

Mixtral 8x7B は、論文の「総数 47B、アクティブ 13B」と一致します。名前から 8 × 7B = 56B と思いがちですが、分割されるのは FFN だけで、Attention などは共有なので 47B に収まります。

gpt-oss の公称アクティブ数は 20b が 3.6B、120b が 5.1B で、上の計算より約 0.6B 少なくなっています。これは、公称値が入力側の埋め込み表（約 20 万語彙 × 2,880 次元 ≒ 0.58B）を数えていないためです。以降の表では公称値を使います。

注目したいのは、**重みの 9 割以上がエキスパート**だという点です。どれが選ばれるかはトークンが来るまで分からないため、全部をすぐ読める場所に置く必要があります。用途によって見るべき数字は次のように変わります。

| 知りたいこと | 見る数字 |
|---|---|
| 1 トークンの計算量（速度の目安） | アクティブパラメータ |
| 必要なメモリ（VRAM + RAM） | 総パラメータ × 量子化後のビット数 |

量子化は、重みを少ないビット数で表して小さくする手法です。たとえば Mixtral 8x7B の重みは、16 ビットで約 93GB、4 ビットでも単純計算で約 23GB です。「13B 並みに速い」ことと「13B 並みの GPU で動く」ことは別の話です。極端な例が [Kimi K3](/blogs/posts/2026/08/kimi-k3-memory-architecture/) で、1 トークンで使うのは 896 個中 16 個のエキスパートだけですが、メモリには全部を載せる必要があります。

実際の速度は、重みを置いたメモリの帯域にも左右されます。次の節で見積もります。

## llama.cpp でエキスパートを CPU に置いて動かす

重みの大半を占めるエキスパートは、1 トークンあたりでは少ししか読まれません。そこで、**Attention などは GPU に、エキスパートはメインメモリに置く**という分担が成り立ちます。

gpt-oss-120b で見積もってみます。llama.cpp 向けに ggml-org が配布している GGUF ファイルは約 63GB で、内訳はエキスパートが約 61GB、それ以外が約 2.3GB です。1 トークンで読むのは 128 個中 4 個なので、61GB × 4 / 128 ≒ 1.9GB です。

デュアルチャネルの DDR5-5600（理論値 89.6GB/s）に置いた場合、メモリ帯域から決まる上限は次のようになります。

- 61GB を毎回すべて読む場合（同じ大きさの Dense 相当）: 約 1.5 トークン/秒
- 1.9GB だけ読む場合（MoE）: 約 47 トークン/秒

これは帯域だけで割った理論上の上限で、実測はこれより下がります。それでも、対話に使える速度かどうかを分ける差です。

llama.cpp には、この配置のためのオプションが用意されています。初回は約 63GB のダウンロードが始まります。また、エキスパートを置くメインメモリが約 61GB 分必要なので、OS などの使用分も見込んでください。

```bash
# エキスパートをすべて CPU 側に置き、残りは GPU に載せる
llama-server -hf ggml-org/gpt-oss-120b-GGUF -ngl all --cpu-moe

# VRAM に余裕があれば、先頭 28 層分だけ CPU 側に置く
llama-server -hf ggml-org/gpt-oss-120b-GGUF -ngl all --n-cpu-moe 28
```

`--n-cpu-moe` の数字は、VRAM が溢れない範囲で小さくするほど GPU 側の担当が増えます。KV キャッシュ（処理済みトークンの Attention の計算結果を保持する領域）も VRAM を使うので、コンテキスト長を決めてから調整してください。

VRAM が余っているなら、CPU 側に置いたエキスパートの一部を GPU にキャッシュする `--moe-cache-mib` も選べます。2026 年 10 月に入った新しいオプションなので、使えるかどうかは `llama-server --help` で確認してください。

Apple Silicon の Mac は CPU と GPU がメモリを共有するため、この振り分け自体がほぼ不要です。大容量のユニファイドメモリと MoE の相性が良いのはこのためです。実例は、DeepSeek V4 Flash を Mac で動かす「[antirez の ds4](/blogs/posts/2026/05/antirez-ds4-deepseek-v4-flash/)」の記事で紹介しています。

## 主要 MoE モデルの総パラメータとアクティブパラメータ

公式のモデルカードと `config.json` から、構成をまとめました。

| モデル | 総数 | アクティブ | エキスパート数 | Top-K |
|---|---|---|---|---|
| [Mixtral 8x7B](https://huggingface.co/mistralai/Mixtral-8x7B-Instruct-v0.1) | 47B | 13B | 8 | 2 |
| [gpt-oss-20b](https://huggingface.co/openai/gpt-oss-20b) | 21B | 3.6B | 32 | 4 |
| [gpt-oss-120b](https://huggingface.co/openai/gpt-oss-120b) | 117B | 5.1B | 128 | 4 |
| [Gemma 4 26B A4B](https://huggingface.co/google/gemma-4-26B-A4B-it) | 25.2B | 3.8B | 128 + 共有 1 | 8 |
| [Qwen3.5-35B-A3B](https://huggingface.co/Qwen/Qwen3.5-35B-A3B) | 35B | 3B | 256 + 共有 1 | 8 |
| [DeepSeek-V3](https://huggingface.co/deepseek-ai/DeepSeek-V3) | 671B | 37B | 256 + 共有 1 | 8 |
| [DeepSeek-V4-Flash](https://huggingface.co/deepseek-ai/DeepSeek-V4-Flash) | 284B | 13B | 256 + 共有 1 | 6 |
| [DeepSeek-V4-Pro](https://huggingface.co/deepseek-ai/DeepSeek-V4-Pro) | 1.6T | 49B | 384 + 共有 1 | 6 |

`26B A4B` や `35B-A3B` の `A` は Active の意味で、「総数 26B、アクティブ約 4B」と読みます。Gemma 4 26B A4B を手元で動かす手順は「[Unsloth で Gemma 4 26B を量子化](/blogs/posts/2026/04/unsloth-gemma4-quantization/)」にまとめています。

2023 年末の Mixtral が「大きなエキスパートを 8 個」だったのに対し、その後は、より多くの小さなエキスパートに分ける設計が増えています。この方向を示したのが 2024 年 1 月の DeepSeekMoE 論文です。工夫は 2 つあります。

- **細分化**: 計算量を変えずにエキスパートを小さく多くし、組み合わせの数を増やす
- **共有エキスパート**: 全トークンが必ず通るエキスパートを置き、共通の知識を受け持たせる

## エキスパートは「数学担当」「コード担当」とは限らない

「エキスパート」という名前から、分野ごとの専門家を想像しがちです。しかし Mixtral の論文では、分野による割り当ての明確な偏りは見つかっていません。arXiv の論文、生物学、哲学の文書で、選ばれ方はほとんど同じでした。論文は、選択は分野よりも**構文**に沿っているように見えると述べています。

DeepSeekMoE のように専門化を強める設計もあり、傾向はモデルによって異なります。それでも、「コードしか使わないからコード担当だけ残す」といった単純な削減ができるとは考えないほうが安全です。

## 学習と運用の難しさ

MoE には、Dense にはない難しさもあります。

- **負荷の偏り**: 学習中に一部のエキスパートへトークンが集中すると、残りが育ちません。従来は補助損失（偏りに罰則を与える追加の学習目標）で均等化していましたが、強くしすぎるとモデルの性能を損ないます。DeepSeek-V3 は、混み具合に応じて選択用のスコアだけを補正する方式を主に使っています
- **GPU 間の通信**: エキスパートを複数の GPU に分けると、層ごとにトークンの受け渡しが発生します。DeepSeek-V3 は、混雑するエキスパートを複製して配置する運用も報告しています

大規模な MoE を自前で効率よく運用するのは簡単ではありません。数百 B 以上のモデルは API で使い、手元では 20B〜120B 級を動かす、という使い分けが現実的です。

## まとめ

- MoE は FFN を多数のエキスパートに分け、トークンごとに一部だけを計算する
- 速度はアクティブパラメータ、メモリは総パラメータで見積もる
- 重みの大半はエキスパートなので、CPU 側に置けば VRAM は小さくて済む。ただし、その分のメインメモリは必要
- エキスパートが、人間の考える「専門分野」ときれいに対応するとは限らない

モデル名に `A4B` のような表記があれば、まず総数で「載るか」を、次にアクティブ数で「速いか」を確認してみてください。

## 参考

- [LLM の「Mixture of Experts (MoE)」を完全に理解する：なぜ高速で高性能なのか？（Qiita）](https://qiita.com/fe2030/items/1e75a9fd173f6cde6a4f)
- [MoE（Mixture of Experts）とは？仕組みや主要モデル、選び方を徹底解説（AI総合研究所）](https://www.ai-souken.com/article/what-is-mixture-of-experts)
- [自宅PCでAIを動かす人が急増中。クラウドから「ローカルAI」へ移る5つの理由（YouTube）](https://www.youtube.com/watch?v=W6PJuj8hbfs)
- [Mixtral of Experts（arXiv:2401.04088）](https://arxiv.org/abs/2401.04088)
- [DeepSeekMoE（arXiv:2401.06066）](https://arxiv.org/abs/2401.06066)
- [DeepSeek-V3 Technical Report（arXiv:2412.19437）](https://arxiv.org/abs/2412.19437)
- [llama.cpp server README](https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md)
