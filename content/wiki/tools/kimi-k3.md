---
title: "Kimi K3"
description: "Moonshot AI の 2.8兆パラメータ / 100万トークンモデル。KDA と Gated MLA のハイブリッド構成で KV キャッシュを削る「忘れ方」の設計が特徴"
date: 2026-08-05
lastmod: 2026-08-05
aliases: ["Kimi", "Kimi K3", "Moonshot AI", "KDA", "Kimi Delta Attention", "Gated MLA"]
related_posts:
  - "/posts/2026/08/kimi-k3-memory-architecture/"
tags: ["Kimi", "llm", "ロングコンテキスト", "MoE", "オープンソース", "ローカルLLM"]
---

## 概要

Kimi K3 は Moonshot AI の大規模言語モデルで、**2.8兆パラメータ・100万トークンコンテキスト**を掲げる。ただしこのモデルで注目すべきはパラメータ数そのものではなく、**記憶（Attention）をどう作り替えたか**にある。GPT-2 比で約 22,580 倍という数字は賢さの倍率ではない。

## ハイブリッドな記憶設計

Kimi K3 は単一の Attention 方式に賭けず、2種類を層ごとに使い分ける。

- **KDA（Kimi Delta Attention）69層** — 線形 Attention 系。状態を圧縮して保持するため、長い系列でもメモリが膨らみにくい
- **Gated MLA 24層** — 全系列を参照できる方式。精度が要る箇所に配置する

この構成により **KV キャッシュを約 75％ 削減**している。ロングコンテキストの実用上のボトルネックは計算量より KV キャッシュのメモリなので、100万トークンを現実的なコストで扱うための中核がここにある。

## 「忘れ方」が設計対象になった

線形 Attention は本質的に「何を捨てるか」を決める仕組みである。全部を等しく覚えることを諦め、重要度に応じて状態を更新していく。K3 の設計は、この忘却の挙動をゲートで制御しつつ、忘れて困る箇所には従来型の Attention を残す、という折衷になっている。

記憶設計は学習コストの話でもあり、この構成は蒸留だけでは説明できないという見方がある。

## 実運用での位置づけ

- **ローカル実行は現実的でない**。2.8兆パラメータ級は個人の環境に載らない
- 評価はトークン単価とタスク適合で見る。Opus 5 などのフロンティアモデルとの比較では、ロングコンテキストのコスト効率が論点になる

## 新しいモデルを見るときの観点

パラメータ数・コンテキスト長という表面的な数字ではなく、**記憶方式（Attention の構成）／KV キャッシュのコスト／実際に払う単価**の3点で見ると、モデル間の差が比較可能になる。

## 関連ページ

- [ローカル LLM の比較](/blogs/wiki/concepts/local-llm-comparison/) — ローカル実行可能なモデル
- [サブクアドラティック Attention](/blogs/wiki/concepts/subquadratic-attention/) — 線形 Attention 系の系譜
- [コンテキスト圧縮](/blogs/wiki/concepts/context-compression/) — 長文脈を扱う別のアプローチ
- [MoE（Mixture of Experts）](/blogs/wiki/concepts/mixture-of-experts/) — 総パラメータとアクティブパラメータの違い

## ソース記事

- [Kimi K3 は2.8兆パラメータより「忘れ方」が新しい — KDA で読む記憶アーキテクチャと実運用コスト](/blogs/posts/2026/08/kimi-k3-memory-architecture/) — 2026-08-03
