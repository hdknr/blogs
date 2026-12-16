---
title: "GitHub で今週スターが急増した AI リポジトリ 10 選 — エージェントの「指揮」「スマホ操作」「引き算」が並んだ週"
date: 2026-12-16
lastmod: 2026-12-16
slug: "github-trending-ai-repos-weekly-top10"
draft: false
description: "2026年12月第3週に GitHub でスターが急増した AI リポジトリ 10 件。Orca、Microsoft FreeHand、Ponytail、Sculta、HyperFrames などを README で確かめ、エージェントを「束ねる・見直す・広げる」の 3 つの流れに整理しました。"
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7754493992"
categories: ["AI/LLM"]
tags: ["AIエージェント", "claude-code", "github", "ハーネスエンジニアリング", "mcp"]
---

## はじめに

2026 年 12 月第 3 週に GitHub でスターが急増した AI リポジトリ 10 件を、それぞれの README で確かめて 3 つの流れに整理しました。

元になったのは、X で流れてきた「今週 GitHub でスターの増加数が多かった AI 関連リポジトリ」を 10 件並べた投稿です（[何笠同学 氏の投稿](https://x.com/HeLi8866/status/2132825960663925102)、2026 年 12 月 15 日）。並べてみると、今週の注目は大きく 3 つに分かれていました。

- **エージェントを束ねる**: 複数のコーディングエージェントを 1 か所から、スマホや Slack からでも動かす（Orca、dsh-Go）
- **ハーネスを見直す**: 道具やコードを減らし、ルールで整えてエージェントを賢く保つ（FreeHand、Ponytail、ECC）
- **できることを広げる**: スキルや MCP で専門分野に踏み込む（Sculta、Claude-BugHunter、REA、Game-Anything、HyperFrames）

## 用語

この記事に何度も出てくる言葉を先にまとめておきます。

| 用語 | 意味 |
|---|---|
| コーディングエージェント | Claude Code や Codex のように、コードを読み書きしコマンドを実行して開発作業を進める AI |
| ハーネス | モデルにツール・指示・コンテキストを与えて動かす、外側の仕組み。Claude Code や Codex もハーネスの一種 |
| スキル | エージェントに特定の作業のやり方を教える、指示とスクリプトのまとまり |
| MCP | Model Context Protocol。エージェントが外部のツールやデータを呼び出すための共通の規格 |
| ヘッドレス | GUI を持たず、プログラムやコマンドから操作するソフトウェアの動かし方 |

## 今週の急上昇 AI リポジトリ一覧

「週間の増加」は元の投稿に書かれていた数字です。「累計スター」は 2026 年 12 月 16 日に GitHub API で取得した値です。

| 順位 | リポジトリ | 週間の増加 | 累計スター | 言語 | ライセンス |
|---|---|---:|---:|---|---|
| 1 | [stablyai/orca](https://github.com/stablyai/orca) | +19,479 | 186,649 | TypeScript | MIT |
| 2 | [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) | +12,530 | 57,313 | Dart | AGPL-3.0 |
| 3 | [wrong-nebula/sculta](https://github.com/wrong-nebula/sculta) | +11,142 | 28,665 | Rust | GPL-3.0 |
| 4 | [elementalsouls/Claude-BugHunter](https://github.com/elementalsouls/Claude-BugHunter) | +9,864 | 38,771 | Python | MIT |
| 5 | [microsoft/FreeHand](https://github.com/microsoft/FreeHand) | +7,602 | 12,346 | Python | MIT |
| 6 | [morluto/rea](https://github.com/morluto/rea) | +6,996 | 500,805 | TypeScript | MIT |
| 7 | [DietrichGebert/ponytail](https://github.com/DietrichGebert/ponytail) | +6,229 | 214,077 | JavaScript | MIT |
| 8 | [HKUDS/Game-Anything](https://github.com/HKUDS/Game-Anything) | +6,104 | 7,848 | JavaScript | MIT |
| 9 | [heygen-com/hyperframes](https://github.com/heygen-com/hyperframes) | +5,454 | 107,122 | TypeScript | Apache-2.0 |
| 10 | [affaan-m/ECC](https://github.com/affaan-m/ECC) | +4,713 | 323,584 | JavaScript | MIT |

週間の増加と累計を見比べると、性格の違いがわかります。

- **公開直後の新顔**: Sculta（12 月 2 日作成）と Game-Anything（12 月 6 日作成）は、公開から 2 週間ほどでランクインしました。
- **急に火がついたもの**: FreeHand（11 月 17 日作成）は、累計 12,346 のうち 7,602 がこの 1 週間に付いています。
- **伸び続ける定番**: REA や ECC は 2026 年前半から人気のあるリポジトリで、今週も伸び続けています。

## エージェントを束ねる

### Orca（1 位）— エージェント IDE の中で動くボット

[Orca](https://github.com/stablyai/orca) は「Bots inside your agent IDE」をうたうオープンソースのツールです。手元の Claude Code や Codex などを、デスクトップ・モバイル・リモートのどこからでも動かせます。

README に並んでいる主な機能は次のとおりです。

- **Orca Bots**: Slack・Linear・GitHub からボットにバグ修正を頼むと、テスト済みの Pull Request が返ってくる。ボットは自分の Claude Code や Codex の上で動く
- **Chat or Terminal**: エージェントをチャット UI でも生の CLI でも動かせて、会話を失わずに行き来できる
- **Orchestrate Agents**: 大きなタスクを分割し、それぞれの作業場所でワーカーエージェントを動かして結果をまとめる

新しいサブスクリプションを契約させるのではなく、すでに契約しているエージェントを束ねる形をとっているのが特徴です。

### dsh-Go（2 位）— DeepSeek Harness をスマホに

[dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) は、DeepSeek が公開したエージェント実行基盤 [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) のモバイルクライアントです。説明文には「DeepSeek Harness 装进口袋：手机本机运行，也能遥控你的电脑」（DeepSeek Harness をポケットに。スマホ単体でも動き、PC の遠隔操作もできる）とあります。

Android・iOS・HarmonyOS（鸿蒙）の 3 つに対応しています。iOS と HarmonyOS 版は署名なしのパッケージとして配布されていて、自分で署名してインストールします。README は中国語が中心で、中国語圏の開発者のあいだで伸びているリポジトリです。

## ハーネスを見直す

### FreeHand（5 位）— 道具を減らしてモデルに任せる

[FreeHand](https://github.com/microsoft/FreeHand) は Microsoft が公開したハーネスです。考え方は説明文に書かれています。決まった手順を組み込んだワークフローは、弱いモデルには助けになります。しかし最先端のモデルには、かえって足かせになるという考え方です。

そのため FreeHand がモデルに渡すのは次のものだけです。

- 約 200 語の実行時の説明
- `bash` ツール 1 つ
- モデル自身が管理するコンテキスト
- コンテキスト・コスト・時間のメーター

README では、Codex、Claude Code、Gemini CLI、OpenCode などのハーネスと 5 つのベンチマークで比べています。試したすべての設定で、スコアは最も高く、コストは最も低かったそうです。一方で、弱いモデルでは従来のハーネスのほうが成績がよいとも書かれています。

**注意点**として、FreeHand には**サンドボックスがありません**。モデルが実行するコマンドは自分の権限でそのまま動き、事前の確認もありません。README は、信頼できないコードを扱うときはコンテナや VM の中で動かすよう勧めています。

インストールは PyPI（`freehand-ai`、Python 3.10 以上）かインストールスクリプトで行います。スクリプトを使う場合は、中身を確認してから実行してください。

```bash
pip install freehand-ai
```

```bash
curl -LsSf https://raw.githubusercontent.com/microsoft/FreeHand/main/install.sh | sh
```

### Ponytail（7 位）— 書かないコードが最良のコード

[Ponytail](https://github.com/DietrichGebert/ponytail) は、エージェントを「部屋で一番怠け者のシニア開発者」のように考えさせるスキルです。過剰な設計を避け、既存のコードを使い回して、書くコードを減らします。

README には、Claude Code で同じエージェントをスキルの有無で比べた結果が載っています（39 タスク、Opus 5.5、各 5 回）。

- コード量 53% 減、所要時間 41% 減、コスト 26% 減、トークン 45% 減
- リスクのあるロジックにテストが付いた割合は、スキルなしの 68% に対してスキルありで 98%

### ECC（10 位）— ルールとメモリでハーネスを整える

[ECC](https://github.com/affaan-m/ECC) は、Claude Code・Codex・OpenCode・Cursor などに向けた強化セットです。説明文では「agent harness performance optimization system」と名乗っています。スキル、instincts（行動ルール）、メモリ、セキュリティ、調査から入る開発の流れ（research-first development）をひとまとめにしています。

FreeHand や Ponytail が「減らす」方向なのに対して、ECC はルールと記憶を足してエージェントの振る舞いを揃える方向です。向きは逆ですが、モデルそのものではなくハーネスの側を見直して成果を上げようとする点は共通しています。

## できることを広げる

### Sculta（3 位）— AI エージェント向けの 3D モデリングエンジン

[Sculta](https://github.com/wrong-nebula/sculta) は Rust だけで書かれたヘッドレスの 3D モデリングエンジンで、CLI・WASM（ブラウザや Node.js で動くバイナリ形式）・MCP サーバーとして使えます。ねらいは、AI エージェントが使うヘッドレス Blender の置き換えです。

README の比較では、ヘッドレス Blender（`bpy`）と比べて次のような差があるとしています。

| 項目 | ヘッドレス Blender | Sculta |
|---|---|---|
| インストールサイズ | 953 MB | 約 1.7〜1.8 MB |
| 起動して評価し GLB を書き出すまで | 1,306.8 ms | 15.3 ms |
| ピーク時のメモリ | 223 MB | 約 6〜14 MB |

Sculta のサイズはネイティブ版の値で、WASM 版は約 0.8 MB です。なお、GitHub の説明文は「1.2 MB」、元の投稿と README は「約 1.7 MB」と書いていて、数字が揃っていません。

頂点の番号でモデルを操作する代わりに、`box | bevel | shell | cut` のようにパイプでつなぐ宣言型の言語（Sculta-Pipe）を使います。`top_rim` や `sides` のように意味で辺や面を選べるので、エージェントが書くスクリプトが壊れにくくなります。npm から WASM 版をすぐ試せます。

```bash
npx -y sculta-3d eval --strict --out flange.glb --render flange.png --draw flange.svg <<'EOF'
flange = box(4, 2, 0.4)
  | cut(cyl(0.5, 1))
EOF
```

実行すると、カレントディレクトリに 3D モデル（`flange.glb`、GLB は glTF のバイナリ形式）、レンダリング画像（`flange.png`）、寸法入りの図面（`flange.svg`）ができます。

### Claude-BugHunter（4 位）— 許可を得た診断向けのセキュリティスキル集

[Claude-BugHunter](https://github.com/elementalsouls/Claude-BugHunter) は、バグバウンティや外部からのレッドチーム演習に向けた Claude Code のスキル集です。2026 年 12 月 16 日時点の説明文によると、収録内容は次のとおりです。

- スキル 87 個（元の投稿では 85 個）
- スラッシュコマンド 17 個（元の投稿では 16 個）
- 24 の主要な脆弱性クラスにわたる、公開済みレポート 681 件のパターン

攻撃手法を扱うため、**対象の所有者から許可を得た診断やバグバウンティの範囲内でだけ**使ってください。

### REA（6 位）— 何でもリバースエンジニアリング

[REA](https://github.com/morluto/rea) は、コーディングエージェントにリバースエンジニアリングの力を足すツールです。説明文には「Reverse engineer anything, Reimagine everything」とあり、アプリの振る舞いからネイティブバイナリまでを解析の対象にしています。累計スターは約 50 万と、10 件の中で最多です。

### Game-Anything（8 位）— 学びたいことをゲームにする

[Game-Anything](https://github.com/HKUDS/Game-Anything) は、香港大学の研究室 HKUDS（Data Intelligence Lab@HKU）が公開したプロジェクトで、学びたい内容を AI でインタラクティブなゲームに変えます。README には例として次のようなゲームが載っています。

- **Big-O Warehouse**: ソート方法を選んで、アルゴリズムの計算量の違いを体験する
- **Objection!**: 法廷を舞台に、伝聞証拠や誘導尋問を見分ける

公開ゲームを集めた GameHub には、すでに 21 のブラウザゲームが並んでいます。

### HyperFrames（9 位）— HTML を書いて MP4 にする

[HyperFrames](https://github.com/heygen-com/hyperframes) は、HeyGen が公開したオープンソースの AI 動画エディタです。Claude Code や Codex に HTML を書かせて、それを MP4 にレンダリングします。手持ちの映像の編集にも、新しい動画の作成や作り直しにも使えます。無料の Studio アプリもあります。

## 今週の傾向 — エージェントを束ねる・見直す・広げる

10 件を並べると、次の 3 つの流れが見えます。

1. **エージェントを束ねる**。Orca も dsh-Go も、自前のモデルを売るのではありません。Claude Code・Codex・DeepSeek Harness といった既存のエージェントを、スマホや Slack から動かせるようにしています。関心が「どのエージェントを使うか」から「どう束ねるか」へ移っています。
2. **ハーネスを見直す**。FreeHand は道具を `bash` 1 つに絞り、Ponytail はコードを書かないことを勧め、ECC はルールと記憶で振る舞いを揃えます。モデルの能力が上がると、作り込んだワークフローより任せる範囲を広げたほうが成果が出る。そうした考え方が広がっています。
3. **できることを広げる**。3D モデリング（Sculta）、セキュリティ診断（Claude-BugHunter）、リバースエンジニアリング（REA）、学習教材（Game-Anything）、動画（HyperFrames）と、エージェントの活躍する分野がスキルや MCP サーバーの形で増えています。

## 試すときの注意

スター数はあくまで注目の度合いで、品質や安全性を保証するものではありません。FreeHand のようにサンドボックスを持たないものや、Claude-BugHunter のように扱いに注意が要るものもあります。試すときは README のセキュリティの項目を先に読み、コンテナなど隔離した環境で動かしてください。

## 参考リンク

- [元の投稿（何笠同学 氏）](https://x.com/HeLi8866/status/2132825960663925102)
- [stablyai/orca](https://github.com/stablyai/orca)
- [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go)
- [wrong-nebula/sculta](https://github.com/wrong-nebula/sculta)
- [elementalsouls/Claude-BugHunter](https://github.com/elementalsouls/Claude-BugHunter)
- [microsoft/FreeHand](https://github.com/microsoft/FreeHand)
- [morluto/rea](https://github.com/morluto/rea)
- [DietrichGebert/ponytail](https://github.com/DietrichGebert/ponytail)
- [HKUDS/Game-Anything](https://github.com/HKUDS/Game-Anything)
- [heygen-com/hyperframes](https://github.com/heygen-com/hyperframes)
- [affaan-m/ECC](https://github.com/affaan-m/ECC)

累計スターなどの数字は、次のコマンドで確認しました（`gh auth login` 済みが前提です）。

```bash
for r in stablyai/orca ccch1mneyyy/dsh-Go wrong-nebula/sculta elementalsouls/Claude-BugHunter microsoft/FreeHand morluto/rea DietrichGebert/ponytail HKUDS/Game-Anything heygen-com/hyperframes affaan-m/ECC; do
  gh api "repos/$r" --jq '[.full_name, .stargazers_count, .language, .license.spdx_id, .created_at] | @tsv'
done
```
