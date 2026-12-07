---
title: "Claude Code スキルの書き方 — Matt Pocock の writing-great-skills に学ぶ 6 つの設計原則"
date: 2026-12-07
lastmod: 2026-12-07
slug: "matt-pocock-writing-great-skills"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/556#issuecomment-7470519519"
description: "Matt Pocock Skills v1.0.0 に含まれるメタスキル writing-great-skills を読み解く。User/Model-invoked、Leading Word、No-op Test、Premature Completion、Deep Module、Information Hierarchy の 6 概念と、すべてを貫く「予測可能性」の原則を整理する。"
categories: ["AI/LLM"]
tags: ["claude-code", "Agent Skills", "SKILL.md", "Matt Pocock", "プロンプトエンジニアリング"]
---

## はじめに

Matt Pocock は TypeScript の講座「Total TypeScript」で知られる。そのスキル集 [mattpocock/skills](https://github.com/mattpocock/skills) が、2026 年 6 月に v1.0.0 として正式リリースされた。スキル集そのものはこれまでにも [公開直後の紹介](/blogs/posts/2026/04/matt-pocock-skills-for-real-engineers/) や [13 万スター到達時の解説](/blogs/posts/2026/06/mattpocock-skills/) で取り上げてきた。

今回注目したいのは、個々のスキルではなく **スキルの書き方そのものをスキルにした「writing-great-skills」** というメタスキルだ。Zenn の記事「[AIスキル設計の6つの罠](https://zenn.dev/417/articles/masakazu-matt-pocock-skills-design-20260618)」が、リポジトリを読み解いてこれを整理している。本記事はその内容とリポジトリの原文をもとに、Claude Code の `SKILL.md` や Agent Skills を書くときの設計指針としてまとめ直す。

> **バージョンに関する注意**: 本記事は v1.0.0 時点の内容を扱う。その後のリリースで `writing-great-skills` は **`writing-for-agents` に改名**され（CHANGELOG の Breaking change）、`GLOSSARY.md` も `SKILL.md` に統合された。現行版を導入するときは新しい名前で探してほしい。

結論を先に書くと、6 つの概念と失敗パターンはすべて **「予測可能性（Predictability）」** という 1 つの原則に集約される。

## 用語の整理

| 用語 | 意味 |
|---|---|
| スキル | AI に渡す永続的な仕事のマニュアル。1 回限りのプロンプトと違い、継続的なルールとして働く。Claude Code ではスラッシュコマンド（`/skill-name`）でも呼べる |
| メタスキル | スキルの書き方を定めたスキル。ここでは `writing-great-skills` |
| Model-invoked | `description` を AI が常に参照し、AI の判断で発火するスキル |
| User-invoked | 人間がスラッシュコマンドで呼んだときだけ動くスキル |
| Context Load | スキルの説明を常にコンテキストに載せておくコスト |
| Cognitive Load | 人間がスキルの存在と使い方を覚えておくコスト |

リポジトリには約 30 のスキルがあり、`engineering/`（TDD、バグ診断、PRD 生成など）、`productivity/`（壁打ち、ハンドオフなど）、`misc/`、`personal/`、`in-progress/`、`deprecated/` の 6 カテゴリに分かれている。

## 概念 1: User-invoked と Model-invoked

スキルには 2 種類の呼ばれ方がある。

- **Model-invoked**: `description` が常に AI のコンテキストにあり、AI が自律的に発火させる
- **User-invoked**: frontmatter に `disable-model-invocation: true` を書いて `description` を AI から隠し、人間が明示的に呼んだときだけ動かす

```yaml
---
name: my-skill
description: ...
disable-model-invocation: true
---
```

どちらを選んでもコストはゼロにならない。Model-invoked は **Context Load**（常時トークンを消費し、スキルが増えるほど発火の精度も落ちる）、User-invoked は **Cognitive Load**（人間が覚えておく負担）を払う。判断基準は「**AI が自分の判断でこのスキルを使う必要があるか**」だ。

User-invoked が増えすぎて覚えきれなくなったときは、**Router Skill** を置く。`ask-matt` のように 1 つのスキルを受付にして、そこから他の User-invoked スキルへ案内させる構成だ。

## 概念 2: Leading Word — 1 語で挙動を決める

AI の事前学習に既にある 1 語を「合言葉」として使い、複数の指示を 1 語に圧縮する技法。たとえば壁打ちインタビューを行う `grilling` スキルには **"relentlessly"**（容赦なく、徹底的に）という言葉が入っている。

効き目は 2 か所ある。

- **実行時**: 本文で繰り返し使うことで、挙動の方向性がぶれにくくなる
- **発火時**: `description` に入れておくと、ユーザーが同じ言葉を使ったときにスキルと結びつきやすくなる

造語も使えるが、事前学習にない言葉は定義を書くぶんトークンを消費する。既存の言葉なら定義はいらない。

## 概念 3: No-op Test — 言わなくてもやることは書かない

「丁寧に対応してください」「ユーザーの意図を理解してください」のように、**書いても書かなくても挙動が変わらない指示**を No-op と呼ぶ。判定の問いはひとつだけだ。

> その行を削除してスキルを動かした時、出力が変わるか？

ポイントは、人間の直感ではなく **実際に削除して出力を比べる** ことで判断する点にある。さらに No-op かどうかはモデルに依存するため、モデルを更新したら再検証が必要になる。

No-op はただ消すだけでなく、強い Leading Word に置き換えるとさらに効く。たとえば "be thorough" を "relentless" に替える、といった具合だ。

## 概念 4: Premature Completion — 次の工程が見えると手を抜く

手順の Step 1〜5 が全部見えていると、AI は Step 1 の調査中から Step 5 のレポートを意識し、調査を浅く切り上げてしまう。これが **Premature Completion（早すぎる完了）** だ。

対策は 2 段階で、**順番が大事** だ。

1. **完了基準（Completion Criterion）を明確にする**: 機械的に完了を判定できる粒度で書く。たとえば「調査する」ではなく「API のレスポンス形式を確認し、未文書化のフィールドがないことを検証する」と書く。安くて局所的な修正なので、まずこれを試す
2. **後の工程を隠す（スキルを分割する）**: Step 1 のスキルには Step 1 のことだけを書く。スキルの数が増えるので、1 で解決しないときだけ使う

注意したいのは、2 の「隠す」が効くのは **本当にコンテキストが切れる境界** をまたぐときだけ、という点だ。`GLOSSARY.md` は、人間が次のスキルを呼ぶ受け渡し（User-invoked のハンドオフ）やサブエージェントへの委譲なら後工程を隠せるが、同じコンテキストの中で Model-invoked スキルを呼んでも後の工程は見えたままで何も隠れない、と書いている。ファイルを分けただけでは隠したことにならない。

## 概念 5: Deep Module — 小さい窓口、大きい裏方

John Ousterhout の『A Philosophy of Software Design』の **Deep Module** をスキル設計に持ち込んだ概念。小さなインターフェースの裏に大量の処理を隠すのが Deep Module だ。逆に、インターフェースと実装の複雑さがほぼ同じで、処理を素通しするだけのものを Shallow Module と呼ぶ。

Matt Pocock のスキルでは、共通部品になるスキルを裏方に置き、窓口のスキルがそれを組み合わせる。典型が `grill-with-docs` で、v1.0.0 の本文は frontmatter を除けばこの 1 行だけだ。

```markdown
Run a `/grilling` session, using the `/domain-modeling` skill.
```

窓口は 1 行でも、裏では 2 つのスキルが仕事をしている。`grill-with-docs` の使い方は [Superpowers と組み合わせた記事](/blogs/posts/2026/07/superpowers-grill-with-docs-agent-workflow/) でも紹介した。

![grill-with-docs は grilling と domain-modeling を、improve-codebase-architecture は grilling・domain-modeling・codebase-design の 3 つを組み合わせて動く、スキルの合成構造を示した図](/blogs/images/matt-pocock-writing-great-skills-deep-module.png)

| 裏方のスキル | 役割 |
|---|---|
| `grilling` | インタビューループの共通エンジン |
| `domain-modeling` | ドメインモデルの構築・更新 |
| `codebase-design` | Deep Module の語彙の共通定義 |

Deep かどうかは **削除テスト** で確かめる。モジュールを消しても複雑さが隣に移るだけなら Shallow だ。複雑さそのものが消えるなら、そのモジュールは Deep で、存在する価値がある。No-op Test のモジュール版と言える。

## 概念 6: Information Hierarchy — どこまで見せて、どこから隠すか

情報を「AI がいつ必要とするか」で 3 段階に分ける。

1. **In-skill step**: `SKILL.md` 内の手順。常に見える
2. **In-skill reference**: `SKILL.md` 内の参考情報
3. **External reference**: 別ファイルの詳細。必要なときだけ読む

情報を下の段へ移すことを **Progressive Disclosure（段階的開示）** と呼ぶ。ここで効いてくるのが、別ファイルを指す **Context Pointer** の書き方だ。

```markdown
<!-- NG: 宛先だけ -->
詳細はGLOSSARY.mdを参照。

<!-- OK: いつ読むかの条件を明示 -->
**太字の用語**はすべてGLOSSARY.mdに定義がある。意味が曖昧な時は必ず参照しろ。
```

宛先が同じでも、**いつ読むかを書いたポインターだけが AI の行動を変える**。

## すべては「予測可能性」に帰結する

ここでいう予測可能性は「毎回同じ出力を出すこと」ではなく、**毎回同じプロセスで動くこと** だ。ブレインストーミングの出力は毎回違って当然だが、「10 個出す → 3 つに絞る → 深掘りする」という流れは毎回同じであってほしい。

6 つの概念は、それぞれ予測可能性の別の側面を受け持っている。

| 概念 | 予測可能にするもの |
|---|---|
| User / Model-invoked | いつ発火するか |
| Leading Word | 挙動の方向性 |
| No-op Test | 書いた指示が実際に効くかどうか |
| Premature Completion 対策 | 各ステップの深さ |
| Deep Module | 呼べば何が起きるか |
| Information Hierarchy | 何をいつ読むか |

## 6 つの失敗パターン

v1.0.0 の `GLOSSARY.md` で定義されている 5 つの失敗パターンに、Zenn 記事の筆者が 1 つ加えたものが次の 6 つだ。概念 3・4 で扱ったものも、症状と対処の形で並べ直している。

| 失敗パターン | 症状 | 対処 |
|---|---|---|
| Premature Completion（早すぎる完了） | 次の工程が見えて今の工程を端折る | 完了基準の明確化 → スキル分割の順で |
| Duplication（重複） | 同じ意味を 2 か所に書く | Single Source of Truth（1 つの意味は 1 か所） |
| Sediment（堆積） | 古い指示が消えずに溜まる | 定期的な剪定（プルーニング） |
| Sprawl（膨張） | 全部有効だが長すぎて注意が薄まる | Progressive Disclosure |
| No-op（空振り） | 効かない指示 | 削除、または強い Leading Word に置換 |
| 全部 Model-invoked 問題（Zenn 記事の筆者による追加） | 全スキルに `description` を付けて Context Load が膨らみ、精度が落ちる | 「AI が自律的に判断する必要があるか」を毎回問う |

## mattpocock/skills の導入方法

スキル集は次のコマンドで導入できる。対話形式でスキルとインストール先のコーディングエージェントを選ぶ。

```bash
npx skills@latest add mattpocock/skills
```

初回は `/setup-matt-pocock-skills` を実行し、Issue トラッカー（GitHub / GitLab / ローカルの Markdown / Linear や Jira などその他）、triage ラベル、ドキュメントの置き場所を設定する。

## まとめ

writing-great-skills の根底にあるのは「引き算」だ。スキルを書いたら、次の 3 つを問い直すとよい。

- この 1 行を消しても AI の挙動が変わらないなら、消す（No-op Test）
- この情報を今見せる必要がないなら、隠す（Progressive Disclosure）
- このスキルを常に見せる必要がないなら、見せない（User-invoked）

これらは Claude Code のスキルに限らず、システムプロンプトや GPTs、社内向け AI のルール作りにもそのまま使える原則だ。

## 参考

- [AIスキル設計の6つの罠 — Matt Pocock Skills v1.0.0 が体系化した「予測可能なAIマニュアル」の書き方（Zenn）](https://zenn.dev/417/articles/masakazu-matt-pocock-skills-design-20260618)
- [mattpocock/skills（GitHub）](https://github.com/mattpocock/skills)
- [Matt Pocock Skills v1.0.0 リリースノート](https://github.com/mattpocock/skills/releases/tag/mattpocock-skills%401.0.0)
