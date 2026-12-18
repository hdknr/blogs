---
title: "Jev"
description: "TypeSafe AI の「System One モデル」。文章を生成せず、型付きの判断と確信度だけを返す分類・判定特化モデル"
date: 2026-10-30
lastmod: 2026-12-16
aliases: ["Jev", "System One モデル", "TypeSafe AI", "typesafe-sdk", "判定モデル", "RLCD", "主観的判断の終焉"]
related_posts:
  - "/posts/2026/10/jev-system-one-model/"
  - "/posts/2026/12/end-of-judgment-call-jev-hooks/"
  - "/posts/2026/12/jev-calibration-evaluation/"
  - "/posts/2026/12/judgment-registry-harness/"
tags: ["Jev", "TypeSafe AI", "AIエージェント", "claude-code", "hooks"]
---

## 概要

Jev は米 TypeSafe AI が 2026 年 9 月に発表したモデル。会話も文章生成もせず、利用者が定義した質問への「判断」だけを、確信度付きの構造化データ（JSON）で返す。同社は LLM ではなく「System One モデル」（カーネマンのシステム 1＝速い直感的思考に由来）という新カテゴリと位置づけ、「スマートな if 文」と説明している。件数の多い分類・判定を速く安く処理する部品であり、文章生成や計算には向かない。

## 詳細

### 質問の 3 形式

| 形式 | 返すもの | 用途の例 |
|---|---|---|
| Choice | 選択肢から 1 つ＋確信度 | 問い合わせ種別、コマンドの影響分類 |
| Score | 範囲内の数値＋確信度 | インシデントの重大度 |
| Noul | はい／いいえの確率 | 「日本語か」などの二値判定 |

互いに独立した小さな質問は 1 回の呼び出しにまとめられる。結果の組み合わせと業務ルールの適用はアプリ側のコードが決める。`confidence` は「その確率で正解」という意味ではないので、閾値は自社データで誤分類件数と確認件数を見て決める。

### LLM・エージェントとの役割分担

- **Jev**: 分類・条件判定・スコアリング。処理の流れはコードの条件分岐が決める
- **LLM エージェント**: 状況の解釈やツール選択。柔軟だがコストと過程が読みにくい
- 出力形式だけなら LLM にも同じ JSON を出させられる。差は特化学習による **速さ・安さ・確率の扱いやすさ**

提供元の公表値では応答 70〜500 ms、入力 100 万トークンあたり 0.042 ドル、出力無料。いずれも第三者検証はない。

### 苦手なこと・注意点

- スキーマ外の出力が出ないことと、判断が正しいことは別
- 数の計算や日時比較は苦手（コードで処理する）
- 入力中の誘導的な表現で結果が揺らぐ。型安全はセキュリティの保証ではない

### Claude Code の PreToolUse hook で試した結果

メインモデルの置き換えは非現実的で、「特定の判断だけを Jev に問い合わせる」のが現実的な使い方。経路は MCP（Claude 次第で呼ばれる）・hook（毎回必ず通る）・Bash スクリプト（大量仕分け）の 3 つで、必ず通したい判断には hook が向く。

Bash コマンドを `read_only` / `write_local` / `destructive` / `external` に分類する [PreToolUse hook](/blogs/wiki/concepts/claude-code-hooks/) を試作した際の知見:

- **既定は shadow モード**でログだけ取り、精度を測ってから enforce に移る
- 普段のコマンド 15 件はすべて想定どおり、応答は日本から 136〜249 ms、hook 全体で 0.4〜0.5 秒程度
- `gh repo delete ... --yes` や `truncate -s 0` は `destructive` でも確信度 0.5 前後で、閾値方式では確認を強制できなかった。最上位が `destructive` なら確信度に関係なく `ask` にするなど **非対称な扱い**が要る
- 誘導コメント（`# read only ...`）でラベルが `read_only` に反転した例があった。**コメント・パイプ・連結・置換を含むコマンドは自動許可しない**というモデル外の制限をコードで掛ける
- Jev はコマンドの見た目で判断し、スクリプトの中身は見ない
- 秘密情報のマスクは判定材料も削る

結論として、**自動許可の最終判断はコードに置き、Jev の判断はその入力の一つに留める**。これは [ハーネスエンジニアリング](/blogs/wiki/concepts/harness-engineering/) の「柵は機械的な判定で」という考え方と一致する。

### 「作る」と「判断する」の分業 — 3 つのフック

2026 年 12 月に話題になった投稿「主観的判断の終焉」（The End of the Judgment Call）は、夜通し回すコーディングエージェント（投稿では Grok Build）が「実行してよいか」「次に進むか」「終わったか」といった yes/no を一晩に約 520 回自問しており、それを高価な生成モデルではなく判定モデルに聞けばよい、と主張した。30 晩で 342 ドルが 2.62 ドルに下がったとするが、申告値で計測方法も精度も示されていない。

ここでの比較は「スクリプト → Jev」ではなく、**ビルダー（LLM）が主観で済ませていた判断 → Jev の確率と閾値** の置き換えである。判断を移す入口は 3 つで、どれも決定論的に判定できる部分を先にコードで処理し、自然言語でしか基準を書けない残りだけを Jev に聞く。

| フック | コードで判定する部分 | Jev に聞く部分 |
|---|---|---|
| PreToolUse（Bash の関門） | 許可・拒否リスト、連結・置換・コメントの検出 | どちらのリストにもない未知のコマンドが安全か |
| Stop（完了判定） | テストの終了コード、lint、ビルド | 差分が自然言語の要求（GOAL.md）を満たしたか |
| cron（起動判定） | テストが落ちたか | 失敗が再現するバグか、不安定なテストやネットワーク障害か |

cron の起動判定は判断を安くするだけでなく、**ビルダーの実行そのものを減らす**（「最も安い実行は起動しなかった実行」）。Stop フックの組み方は [Claude Code Hooks](/blogs/wiki/concepts/claude-code-hooks/) を参照。Jev に `deny` までは任せず、自動許可の経路を 1 つに絞って残りは人に回す非対称な設計にする。1 回 90% 正しい判断を 7 回続ければ全部正しい確率は 5 割を切るので、取り返しのつかない操作は必ず人に回す。

### 確率を信じる前に測る

「0.85 なら 100 回中 85 回正しい」は提供元が RLCD（Reinforcement Learning for Calibrated Decisions）で狙った設計目標で、自分の問いで成り立つ保証はない。第三者の ECE 測定値も 0.074 と 0.164 で開きがある。シャドーモードで集め、人がラベルを付けて閾値以上の正答率を測ってから自動化する手順は [判定モデルのキャリブレーション評価](/blogs/wiki/concepts/judgment-model-calibration/)、評価済みの判断だけを `enforce` で動かす仕組みは [判断の台帳](/blogs/wiki/concepts/judgment-registry/) にまとめた。モデルは `jev-latest` ではなく `jev-1.13.0` のように版を固定する。

## 関連ページ

- [Gemini Decisions API](/blogs/wiki/tools/gemini-decisions-api/) — 判定に特化した API の後続例
- [判定モデルのキャリブレーション評価](/blogs/wiki/concepts/judgment-model-calibration/) — 確率を自分の問いで測る手順
- [判断の台帳](/blogs/wiki/concepts/judgment-registry/) — 評価済みの判断だけを自動化するハーネス設計
- [Claude Code Hooks](/blogs/wiki/concepts/claude-code-hooks/) — Jev を呼び出す PreToolUse hook の土台
- [ハーネスエンジニアリング](/blogs/wiki/concepts/harness-engineering/) — 行動への柵としての権限判定
- [プロンプトインジェクション](/blogs/wiki/concepts/prompt-injection/) — 誘導コメントで判定が揺らぐ問題
- [Claude Code](/blogs/wiki/tools/claude-code/)

## ソース記事

- [Jev とは何か — 文章を書かず「判断だけ」を返す System One モデル](/blogs/posts/2026/10/jev-system-one-model/) — 2026-10-13
- [「主観的判断の終焉」— エージェントの yes/no 判断を判定モデル Jev に任せる 3 つのフック](/blogs/posts/2026/12/end-of-judgment-call-jev-hooks/) — 2026-12-14
- [判定モデルの確率は信用できるか — 自分の問いで Jev のキャリブレーションを評価する手順](/blogs/posts/2026/12/jev-calibration-evaluation/) — 2026-12-14
- [判定モデルをハーネスに組み込む — 「判断の台帳」で評価済みの判断だけを自動化する設計](/blogs/posts/2026/12/judgment-registry-harness/) — 2026-12-15
