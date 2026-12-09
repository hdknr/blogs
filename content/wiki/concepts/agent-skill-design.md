---
title: "エージェントスキルの設計原則"
description: "Claude Code の SKILL.md や Agent Skills を書くときの設計指針。User/Model-invoked の選び方、Leading Word、No-op Test、Premature Completion、Deep Module、Information Hierarchy の 6 概念と、それを貫く「予測可能性」の原則"
date: 2026-12-09
lastmod: 2026-12-09
aliases: ["スキル設計", "SKILL.md の書き方", "writing-great-skills", "writing-for-agents", "Leading Word", "No-op Test", "Premature Completion", "Progressive Disclosure", "disable-model-invocation", "Router Skill"]
related_posts:
  - "/posts/2026/12/matt-pocock-writing-great-skills/"
tags: ["Agent Skills", "SKILL.md", "claude-code", "プロンプトエンジニアリング", "Matt Pocock"]
---

## 概要

スキルは AI に渡す永続的な仕事のマニュアルで、1 回限りのプロンプトと違い継続的なルールとして働く。Matt Pocock のスキル集（mattpocock/skills）v1.0.0 に入ったメタスキル `writing-great-skills`（後に `writing-for-agents` に改名）は、スキルの書き方を 6 つの概念に整理している。すべては「**いつ発火し、何が起きるかを予測できるか（Predictability）**」という 1 つの原則に集約される。

## 詳細

### 6 つの概念

| 概念 | 要点 | 予測可能にするもの |
|---|---|---|
| User / Model-invoked | `disable-model-invocation: true` で `description` を AI から隠し、人が呼んだときだけ動かす。Model-invoked は Context Load（常時トークン消費・発火精度の低下）、User-invoked は Cognitive Load（人が覚える負担）を払う | いつ発火するか |
| Leading Word | 事前学習にある 1 語（例：`relentlessly`）で複数の指示を圧縮する。本文で繰り返せば挙動がぶれにくく、`description` に入れればユーザーの言葉と結びつく | 挙動の方向性 |
| No-op Test | 「その行を削除して出力が変わるか」を実際に比べる。変わらない指示は消すか強い Leading Word に置き換える。モデル更新ごとに再検証 | 書いた指示が効くか |
| Premature Completion | 後の工程が見えると今の工程を浅く切り上げる。まず機械的に判定できる完了基準を書き、それで駄目なら工程を別スキルに分ける | 各ステップの深さ |
| Deep Module | 小さな窓口（例：1 行の `grill-with-docs`）の裏で共通部品のスキルを組み合わせる。消しても複雑さが隣に移るだけなら Shallow | 呼べば何が起きるか |
| Information Hierarchy | 手順・参考・外部ファイルの 3 段に分け、下の段へ移す（Progressive Disclosure）。外部ファイルへのポインターには「いつ読むか」を書く | 何をいつ読むか |

### 判断の目安

- **Model-invoked にするか**は「AI が自分の判断でこのスキルを使う必要があるか」で決める。全部に `description` を付けると Context Load が膨らみ、発火の精度が落ちる。User-invoked が増えすぎたら受付役の **Router Skill** を 1 つ置く
- **工程を隠す分割が効くのは、コンテキストが本当に切れる境界だけ**。人が次のスキルを呼ぶ受け渡しやサブエージェントへの委譲なら隠れるが、同じコンテキストで Model-invoked スキルを呼んでも後工程は見えたまま
- **ポインターは条件付きで書く**。「詳細は X を参照」より「太字の用語は X に定義がある。意味が曖昧なときは必ず参照しろ」のほうが行動を変える

### 6 つの失敗パターン

| 失敗パターン | 症状 | 対処 |
|---|---|---|
| Premature Completion | 次の工程が見えて今の工程を端折る | 完了基準の明確化 → スキル分割の順 |
| Duplication | 同じ意味を 2 か所に書く | 1 つの意味は 1 か所（Single Source of Truth） |
| Sediment | 古い指示が溜まる | 定期的な剪定 |
| Sprawl | 全部有効だが長すぎて注意が薄まる | Progressive Disclosure |
| No-op | 効かない指示 | 削除、または強い Leading Word に置換 |
| 全部 Model-invoked | Context Load が膨らむ | 「AI が自律的に判断する必要があるか」を毎回問う |

### 実例

- 形式検証の Skill 集 [PStack](/blogs/wiki/tools/pstack/) は、検証 Skill をすべて `disable-model-invocation: true` にして、ユーザーが明示的に呼んだときだけ動かしている
- このブログの `/blog`・`/wiki-ingest` のような手順の長いスキルも、後工程の誤った先取りを避けるには完了基準を工程ごとに書くのが先

## 関連ページ

- [Claude Code](/blogs/wiki/tools/claude-code/) — スキル（SKILL.md）を読み込むエージェント
- [ハーネスエンジニアリング](/blogs/wiki/concepts/harness-engineering/) — スキルを含むエージェントの外側の設計
- [AI に書かせる文書の「書かないこと」指定](/blogs/wiki/concepts/ai-doc-writing-guidelines/) — No-op を避ける指示の書き方と通じる
- [PStack](/blogs/wiki/tools/pstack/) — User-invoked にした Skill 集の例

## ソース記事

- [Claude Code スキルの書き方 — Matt Pocock の writing-great-skills に学ぶ 6 つの設計原則](/blogs/posts/2026/12/matt-pocock-writing-great-skills/) — 2026-12-07
