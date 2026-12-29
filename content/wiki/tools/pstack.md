---
title: "PStack"
description: "Lauren Tan（@poteto）が公開する AI エージェント向けの Skill 集。形式検証の Skill（create / maintain-formal-verification-skill、statechart）で、モデル検査や証明をプロジェクト専用の再検査手順として開発フローに組み込む"
date: 2026-12-09
lastmod: 2026-12-09
aliases: ["pstack", "create-formal-verification-skill", "maintain-formal-verification-skill", "/statechart", "cursor/plugins"]
related_posts:
  - "/posts/2026/12/pstack-tla-plus-formal-verification-intro/"
  - "/posts/2026/11/statechart-before-formal-verification/"
tags: ["pstack", "形式手法", "モデル検査", "TLA+", "Agent Skills"]
---

## 概要

**PStack** は Lauren Tan（[@poteto](https://x.com/poteto)）が公開している AI エージェント向けの Skill 集。Cursor のプラグイン（[cursor/plugins](https://github.com/cursor/plugins/tree/main/pstack)）として配布され、Claude Code にもプラグインとして入れられる。中でも形式検証の Skill 群は、「モデルを書く負担」という形式手法の従来の壁を AI に肩代わりさせ、検証をコード変更のたびに回せる手順にする。

## 詳細

### 形式検証の 3 つの Skill

どれも `disable-model-invocation: true` で、ユーザーが明示的に呼んだときだけ動く。

| Skill | 役割 |
|---|---|
| `/create-formal-verification-skill` | 対象コードと守る性質を選び、適した検証器で 1 つ検証し、以後の変更で再検査できる**プロジェクト専用の検証 Skill** を生成する |
| `/statechart` | TLA+ のモデルから状態遷移図と、違反状態に至る最短経路を可視化する |
| `/maintain-formal-verification-skill` | コードが変わった後、検証がまだコードを表しているかを見直し、モデル・ハーネス・性質を更新して再検査する |

PStack は TLA+ 専用ではない。`create-formal-verification-skill` は「問いが道具を選ぶ」として、操作の順番が問題ならモデル検査器（既定は TLA+）、全入力での振る舞いなら実コード上の検証器、サイズによらず成り立つべき性質なら証明、と使い分ける（[形式手法](/blogs/wiki/concepts/formal-methods/)の道具選びと同じ軸）。

### SKILL.md に書かれた約束事

- **失敗できること**：一度も失敗したことのない検査は何も証明しない。性質を壊した版で検査が落ちることを見せる（[陽性対照](/blogs/wiki/concepts/positive-control/)）
- **発見は発見のまま**：コードが性質を破るなら、反例をコードの言葉で報告する。通すために性質やモデルを弱めない
- **範囲に正直**：何をどの範囲・前提で検証し、何を外したかを書く。成功が保証するのはモデルの範囲だけ
- **コードと歩調を合わせる**：各検査の対象ファイル・関数と、最後に照合したコミットを記録する

最後の点を受け持つのが `maintain-formal-verification-skill`。コードが変わったのに検証が変わらないと、**もう存在しないコードを表したモデルが通り続け、それが証明に見えてしまう**。各検査を「in sync」「updated」「bug」「blocked」に判定し、失敗時は反例を実コードで再生して、検証のずれ（drift）かコードのバグかを見分ける。

### 人・AI・PStack・検査器の分担

| 担当 | 役割 |
|---|---|
| 人 | 業務ルール・モデルの前提・実装との整合性を確認する |
| AI | 実装を読んでモデル案を書き、反例を実コードで試すテストを作る |
| PStack | 検証器を選び、検証・反例・変更時の見直しの手順を揃える |
| TLC など | 状態を探索する |

ワークフローは 4 ステップ：①ルールと範囲の決定 → ②モデル作成と探索 → ③反例を実コードで再現してテストにする（再現できなければモデルの前提を見直す）→ ④修正後にモデルと実装を照合し再検査。導入は全機能ではなく、予約・決済・承認のような**壊れると影響が大きく条件が絡む処理の 1 ルール**から始める。

### インストール（Claude Code）

Claude Code のプロンプトで実行する。

```text
/plugin marketplace add cursor/plugins
/plugin install pstack@cursor-plugins
```

プラグインのコマンドには接頭辞が付くので、`/pstack:create-formal-verification-skill` のように呼ぶ。

## 関連ページ

- [TLA+ と TLC](/blogs/wiki/tools/tla-plus/) — 既定のモデル検査器
- [状態遷移モデル（statechart）](/blogs/wiki/concepts/statechart/) — `/statechart` で検証前に状態遷移を図にする
- [形式手法（Formal Methods）](/blogs/wiki/concepts/formal-methods/) — 道具の選び方と LLM との役割分担
- [陽性対照（ポジティブコントロール）](/blogs/wiki/concepts/positive-control/) — 「失敗できること」の考え方
- [エージェントスキルの設計原則](/blogs/wiki/concepts/agent-skill-design/) — User-invoked にしておく理由
- [Specular](/blogs/wiki/tools/specular/) — コードから TLA+ モデルを起こし、バグを探して再現するツール

## ソース記事

- [PStack と TLA+ で始める AI 時代の形式検証 — 会議室予約の「二重予約」を TLC で見つけるまで](/blogs/posts/2026/12/pstack-tla-plus-formal-verification-intro/) — 2026-12-09
- [形式検証 Skill を作る前に状態遷移をモデルにする — 図は描かせずレンダリングする（pstack /statechart・TLA+・SCXML）](/blogs/posts/2026/11/statechart-before-formal-verification/) — 2026-11-17
