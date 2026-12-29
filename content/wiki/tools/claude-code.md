---
title: "Claude Code"
description: "Anthropic 公式の CLI ベース AI コーディングエージェント"
date: 2026-04-06
lastmod: 2026-12-29
aliases: ["claude-code"]
related_posts:
  - "/posts/2026/04/claude-code-context-compression/"
  - "/posts/2026/04/claude-code-silent-degradation/"
  - "/posts/2026/04/karpathy-llm-wiki/"
  - "/posts/2026/04/claude-thinking-nerfed/"
  - "/posts/2026/04/claude-code-routines/"
  - "/posts/2026/04/claude-code-routines-desktop-update/"
  - "/posts/2026/04/claude-code-team-onboarding/"
  - "/posts/2026/04/claude-caveman-token-reduction/"
  - "/posts/2026/04/claude-code-context-rot-session-management/"
  - "/posts/2026/04/video-use-claude-code-video-editing/"
  - "/posts/2026/04/apm-agent-package-manager/"
  - "/posts/2026/04/claude-code-45-tasks-automation-student/"
  - "/posts/2026/04/claude-code-auto-memory-skills/"
  - "/posts/2026/04/claude-code-level5/"
  - "/posts/2026/04/claude-code-zero-handwritten-code-49-features/"
  - "/posts/2026/04/claude-code-local-llm-vllm/"
  - "/posts/2026/04/claude-code-obsidian-second-brain/"
  - "/posts/2026/04/claude-code-plan-mode-cost-reduction/"
  - "/posts/2026/04/claude-code-sns-automation-affiliate/"
  - "/posts/2026/04/exa-for-claude-mcp-plugin/"
  - "/posts/2026/04/claude-code-creator-setup/"
  - "/posts/2026/04/claude-code-kabukicho-ai-simulation/"
  - "/posts/2026/04/claude-code-stock-trading-automation/"
  - "/posts/2026/04/claude-code-world-ai-simulator/"
  - "/posts/2026/04/pytest-chaos-engineering/"
  - "/posts/2026/03/claude-code-auto-mode/"
  - "/posts/2026/03/claude-code-commands/"
  - "/posts/2026/05/claude-code-obsidian-vault-project-config/"
  - "/posts/2026/05/claude-code-obsidian-vault-writeback/"
  - "/posts/2026/05/claude-code-vault-writeback-automation/"
  - "/posts/2026/05/self-hosted-runner-vault-writeback/"
  - "/posts/2026/05/anthropic-claude-code-html-over-markdown/"
  - "/posts/2026/05/nikkei225-micro-monte-carlo-claude/"
  - "/posts/2026/05/claude-btc-trading-montecarlo/"
  - "/posts/2026/07/claude-code-loop-design-guide/"
  - "/posts/2026/07/graph-engineering-14-step-roadmap/"
  - "/posts/2026/07/codex-build-orchestrator-coder-split/"
  - "/posts/2026/07/ai-agent-rate-limit-circuit-breaker/"
  - "/posts/2026/07/claude-code-restaurant-automation/"
  - "/posts/2026/08/claude-code-correction-os/"
  - "/posts/2026/08/claude-code-16-commands-ai-employee/"
  - "/posts/2026/09/claude-code-jsonl-log-verified/"
  - "/posts/2026/09/fact-checker-maker-checker/"
  - "/posts/2026/10/claude-code-remote-control-iphone/"
  - "/posts/2026/10/claude-code-routines-proactive-agent-workshop/"
  - "/posts/2026/10/claude-p-input-tokens-bare/"
  - "/posts/2026/11/agents-talking-to-agents/"
  - "/posts/2026/11/modern-web-guidance-ai-frontend/"
  - "/posts/2026/11/claude-code-code-mode/"
  - "/posts/2026/11/claude-code-autocompact-window/"
  - "/posts/2026/11/claude-code-team-verification/"
  - "/posts/2026/12/claude-code-usage-limit-auto-resume/"
  - "/posts/2026/12/claude-code-loop-stop-conditions/"
tags: ["claude-code", "claude", "anthropic", "AIエージェント", "hooks", "mcp"]
---

## 概要

Anthropic が開発する CLI ベースの AI コーディングエージェント。ターミナル上で対話しながらコードの読み書き、ファイル操作、git 操作、テスト実行などを行える。

## 主な特徴

- **CLI ネイティブ**: ターミナルで直接対話（IDE 拡張版も提供）
- **ツール統合**: ファイル読み書き、Bash 実行、Grep/Glob 検索、Web 検索等
- **CLAUDE.md**: プロジェクトごとのルール・設定ファイル（圧縮後も再読み込みされる）
- **サブエージェント**: 複雑なタスクを並列エージェントに委任可能
- **スキル/フック**: カスタムワークフローの定義と自動化

## コンテキスト管理

5段階の圧縮カスケード（Microcompact → Context Collapse → Session Memory → Full Compact → PTL Truncation）でコンテキストウィンドウを管理する。1M ウィンドウのモデル（Opus 5.5・Fable 5.2 など）は既定で約 967K トークンまで自動圧縮しない。`/autocompact 400k`（v2.1.288 以降はモデルごとに保存）や `settings.json` の `autoCompactWindow` で圧縮を早められ、毎ターンの入力コストと Context Rot を抑える代わりに要約での欠落が増える。長いセッションでは Continue / Rewind / `/clear` / `/compact` / Subagent の 5 択を使い分ける。

詳細: [コンテキスト圧縮](/blogs/wiki/concepts/context-compression/) / [Context Rot](/blogs/wiki/concepts/context-rot/)

## LLM Wiki との関連

Karpathy は Claude Code を LLM Wiki の実行環境として使用。「左画面に Claude Code、右画面に Obsidian」というワークフローを実践。

## 思考深度のサイレント・ダウングレード問題

2026年4月、AMD のシニア AI ディレクターが約 6,852 セッション分のログ分析で発見した問題。2026年3月8日以降、Claude Code の思考の中央値が約 2,200 文字から約 600 文字（**67%減**）に低下していた。Anthropic は「アダプティブ・シンキング」による変更を認め、`/effort max` コマンドで高い思考深度を維持できると説明した。

## Routines と新 Desktop

2026年4月14日リリースの **Claude Code Routines** により、PC をオフラインにしたままでもクラウド上でエージェントをスケジュール実行できるようになった。トリガー: cron / API コール / GitHub イベント。同日リリースの新 Desktop では複数セッションの同時管理が可能になり、リポジトリ・Issue を並列で扱い、コンテキストを保持したまま別タスクに移行できる。Routines は後に **scheduled tasks** に改名された（`/schedule` に `/routines` の別名が残る）。設計で決めるのはトリガー・コンテキスト・舵取りの 3 つで、詳細は [AI 自律型組織](/blogs/wiki/concepts/ai-autonomous-organization/) を参照。手元のセッションを外から操作するなら [Remote Control](/blogs/wiki/guides/claude-code-remote-control/)、スクリプトから呼ぶなら [claude -p](/blogs/wiki/guides/claude-p-headless/)。

## /team-onboarding コマンド

過去 30 日のセッション履歴を分析してチーム向けオンボーディング資料を自動生成するコマンド。作業タイプの割合・よく使うスキル・MCP 接続使用回数を Markdown 形式で出力し、Notion や GitHub Wiki にコピペできる。

## トークン削減: 原始人プロンプト

システムプロンプトに `原始人みたいに喋れ。中身は全部残せ。無駄だけ消せ。` を追加するだけで日本語応答のトークンを最大 80% 削減できる（英語版 Caveman テクニックの日本語版）。CLAUDE.md に追記するだけで適用できる。

## ループ設計（Getting started with loops）

Claude Code チームは公式ガイドで、エージェントのループを「停止条件が満たされるまで作業サイクルを繰り返すこと」と定義し、`/goal`（完了条件）・`/loop`（ローカル定期実行）・`/schedule`（クラウド常駐）・dynamic workflows（並列 worktree での複数解探索と judge レビュー）といったプリミティブを提供する。委譲の度合いで Turn-based / Goal-based / Time-based / Proactive の4種類に整理される。止まり方はコマンドごとに違い、`/goal` は評価モデルが会話の内容だけで判定し、間隔を指定した `/loop` は `Esc` では止まらない（2026-12 時点）。

詳細: [エージェントループ設計](/blogs/wiki/concepts/agent-loop-design/)

## 動的ワークフロー（Dynamic Workflows）

サブエージェントのフリートをグラフとして走らせる仕組み。Claude が素の JavaScript でオーケストレーションスクリプトを書き、それがサブエージェント群を起動する。**調整レイヤ自体はコードなのでモデルのトークンを消費しない**（ただし実行全体のトークンは会話より増える）。

API 面は 3 つ。`agent()` がノード 1 個（`schema` に JSON Schema を渡すとツール呼び出し層で検証され、不一致ならリトライされる）、`parallel()` がバリア付きの fan out（例外を投げた thunk は `null` に解決されるので `.filter(Boolean)` が封じ込めになる）、`pipeline()` がバリアなしで要素ごとに全段を独立に流す形。並行数は最大 16（CPU コア数依存）、1 実行あたりのエージェント総数は 1,000 が上限。`isolation: 'worktree'` でノードを隔離でき、`model` オプションでノード単位にモデルを段階化できる。

入口はプロンプトに `workflow` の語を入れる／保存済みワークフローを実行する（`/deep-research` は同梱の実在グラフ）／`/effort ultracode` でセッション全体をワークフロー計画モードにする、の 3 つ。うまくいったものは `.claude/workflows/` に保存するとスラッシュコマンドとして再利用できる。

詳細: [グラフエンジニアリング](/blogs/wiki/concepts/graph-engineering/)

## Code Mode（実験的機能）

ツールを 1 回ずつ呼ぶ代わりに、Claude が複数のツール呼び出しを **JavaScript で書いて 1 ステップで実行**する機能（Cloudflare が MCP 向けに提案した Code Mode と同じ発想）。v2.1.323 以降で `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE=1` を**ユーザー設定かシェル**から渡す（プロジェクト・ローカル設定では無視される）。有効時に Claude が直接呼べるのは `REPL` と `Poll` だけになり、Bash・Read・Edit はコード内の関数になる。

- 並列化できる処理や、大量の中間出力を絞り込む処理で効く（1,422 ファイルのリンク検査が 1 回の実行で済み、文脈に返ったのは 29 件だけ）。判断を挟みながら進める逐次作業には向かない
- コード内の各呼び出しも通常のツール名で権限ルール・`PreToolUse` フックを通る。auto モードでは分類器がコード全体を実行前に審査する。コード自体の検査は `REPL` にマッチするフックで `tool_input.code` を読む
- ツール呼び出しを検査するプラグイン・API キーヘルパー・OpenTelemetry・サードパーティのプロバイダーなどと競合して起動しないことがある。理由は `/status` で確かめ、`--setting-sources project,local` でユーザー設定を外すと切り分けやすい
- 対話的なターミナルセッション専用（`-p`・Agent SDK・VS Code では不可）。再開時も変数が要る

## Obsidian Vault との統合

`~/.claude/settings.json` や `<proj>/.claude/settings.local.json` に MCP filesystem サーバを登録することで、個人 Obsidian Vault を AI Agent の文脈として常時参照させられる。読み取り用 (`vault-readonly`) と書き込み用 (`vault-inbox`) を別サーバとして分離するのが基本パターン。`PostToolUse` / `Stop` フックや GitHub Actions self-hosted runner と組み合わせると、PR マージや日次のタイミングで自動的に書き戻しを発火させ、Vault が時間とともに自己強化されるループを実装できる。

詳細: [Claude Code × Obsidian Vault 統合ガイド](/blogs/wiki/guides/claude-code-obsidian-integration/) / [Obsidian Vault Writeback Loop](/blogs/wiki/concepts/obsidian-vault-writeback-loop/) / [Claude Code Hooks](/blogs/wiki/concepts/claude-code-hooks/)

## セッションログとサブエージェントの落とし穴

- **セッションログ（JSONL）** — 全履歴は `~/.claude/projects/<encoded-project-path>/<session-uuid>.jsonl` に追記される（`~/.claude/sessions/` は実在するが会話ログではない）。全行にあるキーは `type` だけで 17 種類あり、`type: "user"` の 9 割超はツール実行結果。他 CLI 向けのパーサは 0 件のまま正常終了する。詳細: [Claude Code の JSONL ログを読む](/blogs/wiki/guides/claude-code-jsonl-logs/)
- **サブエージェントは定義しただけでは動かない** — `.claude/agents/` に定義があっても、どのスキルからも呼ばれていなければ存在しないのと同じ（`grep -rn "<agent-name>" .claude/` で確かめる）。既定で親と同じモデルを継承するので、検証役には `model` を明示してティアを跨がせる。詳細: [作る役と確かめる役の分離（maker-checker）](/blogs/wiki/concepts/maker-checker/)

## エージェント同士の会話経路

| 経路 | 要点 |
|---|---|
| サブエージェント | Agent ツールで起動し、最終報告だけが親に返る。完了後も `SendMessage` で続きを頼める（履歴は保たれる） |
| Agent Teams | 実験的機能（`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`）。チームメイト同士がメールボックスで直接話し、共有タスクリストを取り合う。権限モードはリーダーと同じ、`claude -p` では起動しない、1 セッション 1 チーム、まず 3〜5 人から |
| セッション間メッセージ | v2.1.224 以降は設定不要。`ListAgents` で相手を探し `SendMessage` で送る（`/list-agents`・`/peers` で確認）。同じマシンはローカルソケット、別マシンは Remote Control 経由。受信は `crossSessionInbound`（`accept` / `hold` / `refuse`）、`notify_when_idle` で相手の待機を一度だけ通知 |

別セッションからのメッセージは**承認の代わりにならず**、本文の `/compact` も実行されない。渡るのはテキストだけで会話履歴やファイルは渡らない。送信自体を禁じるなら `SendMessage` と `ListAgents` を deny に入れる（サブエージェントへの送信も止まる）。社外エージェントとは [A2A](/blogs/wiki/concepts/a2a-protocol/)、設計上の注意は [マルチエージェント調整パターン](/blogs/wiki/concepts/multi-agent-coordination-patterns/)。

フロントエンドを書かせるなら、Chrome チームの [Modern Web Guidance](/blogs/wiki/concepts/modern-web-guidance/) をプラグインとして入れ、`CLAUDE.md` に Baseline ターゲットを書いておくと古い実装に寄りにくい。

## 非エンジニア業務での活用

コードを書かない業務自動化でも使える。ローカルの CSV・PDF を直接読み、計算し、ファイルとして書き出せる点が「ブラウザで会話する AI」との決定的な差になる。個人経営の飲食店で原価計算（3時間→12分）・レジ締め（毎晩40分→ゼロ）・シフト作成（2時間→15分）を自動化した事例がある。

繰り返す作業は `.claude/skills/<名前>/SKILL.md` として保存すると、次回から `/<名前>` で呼び出せる。**個人・プロジェクトのスキルではコマンド名はディレクトリ名から決まり**、フロントマターの `name` は一覧表示用のラベルとして働く。

## 上達の正体は「訂正の回数」

開発者 Boris Cherny の使い方を追うと、上達は設定を足すことではなく **訂正の回数** で決まる。次の 4 つを 1 本のループとして回す。

1. **Plan モードで計画を突き返す** — 実装前に方向を正す
2. **CLAUDE.md へ書き戻す** — その場の訂正を恒久化する
3. **hooks へ昇格させる** — 毎回言うことをハーネス側に移す
4. **`/doctor` で削減する** — 増えた設定を点検して減らす

設定を増やすことは目的ではない。訂正の回数を増やし、その結果を恒久化した副産物として設定が残る。

## Claude Code チームの検証の考え方

チームではコードの約 9 割を Claude が書きレビューする。任せられる量を決めるのは**検証ループの強さ**で、検証がなければ同時に走らせられる Claude は 1〜2 個が限界になる。

- 1 種類だけ選ぶなら **E2E テスト**（ごまかしにくい）。補強にプロパティテストと差分テスト
- アプリの起動・操作・確認を **`verify` スキル**にまとめ、コミット前に実際に動かす。3 回直して失敗が残ったら人間を呼ぶ
- 差分から発動条件を読む信頼性チェックリスト（39 項目、毎回 3〜10 個だけ適用）。レビュアーは積み増さず `REVIEW.md` で 1 人を調整する。`REVIEW.md` はベースブランチから読まれ、PR が自分を裁くルールを書き換えられない
- 新しいコミットゲートは off / observe / enforce の observe から始める。レビュアー自身も過去の障害から作った評価セットで採点する

詳細: [必須コードレビューの代替](/blogs/wiki/concepts/code-review-alternatives/) / [ハーネスエンジニアリング](/blogs/wiki/concepts/harness-engineering/)

## 「基本16コマンド」という区切りは公式に存在しない

組み込みコマンドは執筆時点で **70 件前後**あり、「基本16コマンド」という公式の区切りはない。解説記事で見かける `/add`・`/drop`・`/ls` は **Aider のコマンドで Claude Code には存在しない**。

コマンドより効くのは、CLAUDE.md・hooks・サブエージェントといった **常設物** のほう。

## 使用量制限と無人運用

サブスクリプション（Pro / Max）の利用枠は **5 時間ごとにリセットされる枠と週次上限の二層**で、週次上限を使い切ると 5 時間枠が戻っても再開できない。無人ループでは、止まった理由をラッパーで分類して「5 時間枠ならリセット時刻まで待って `claude -p --continue`、週次上限・認証エラーなら通知して止まる」と分岐させ、進捗を `PROGRESS.md` に書かせておく。`ANTHROPIC_API_KEY` が設定されているとサブスクリプションより API キーの認証が優先されるので、週次上限の後だけ従量課金に切り替えることもできる（常時設定すると最初から従量課金になる）。詳細: [claude -p ヘッドレス実行](/blogs/wiki/guides/claude-p-headless/)

## 関連ページ

- [エージェントスキルの設計原則](/blogs/wiki/concepts/agent-skill-design/) — SKILL.md を予測可能に書くための 6 つの概念
- [コンテキスト圧縮](/blogs/wiki/concepts/context-compression/) — Claude Code のコンテキスト管理戦略
- [Context Rot](/blogs/wiki/concepts/context-rot/) — コンテキスト劣化現象と 5 つの対処法
- [LLM Wiki パターン](/blogs/wiki/concepts/llm-wiki-pattern/) — Claude Code を活用した知識管理パターン
- [AutoAgent](/blogs/wiki/tools/autoagent/) — Claude Code をメタエージェントとして活用可能
- [dmux](/blogs/wiki/tools/dmux/) — Claude Code の並列実行環境を安全に管理するツール
- [Claude Managed Agents](/blogs/wiki/tools/claude-managed-agents/) — Anthropic のマネージドエージェント基盤
- [Video Use](/blogs/wiki/tools/video-use/) — Claude Code スキルとして動作する動画編集自動化ツール
- [Claude Harness](/blogs/wiki/tools/claude-harness/) — Claude Code の拡張機構をワンパッケージで提供する外装プラグイン
- [Obsidian](/blogs/wiki/tools/obsidian/) — 個人ナレッジ層として連携する PKM ツール
- [Claude Code Hooks](/blogs/wiki/concepts/claude-code-hooks/) — ライフサイクルイベントへのフック仕組み
- [Trellis](/blogs/wiki/tools/trellis/) — `.trellis/` にプロジェクトの文脈を永続化する AI コーディングフレームワーク
- [Obsidian Vault Writeback Loop](/blogs/wiki/concepts/obsidian-vault-writeback-loop/) — Vault との循環設計パターン
- [グラフエンジニアリング](/blogs/wiki/concepts/graph-engineering/) — 動的ワークフローでグラフを組む
- [AIエージェント設計の5レイヤー](/blogs/wiki/concepts/ai-agent-design-layers/) — Claude Code が担うレイヤーの位置づけ
- [オーケストレーター／コーダー分業と承認ゲート](/blogs/wiki/concepts/orchestrator-coder-split/) — Skills による分業実装
- [Claude Cowork](/blogs/wiki/tools/claude-cowork/) — 同じ Agent Skills 形式を扱うデスクトップ製品
- [サーキットブレーカーと指数バックオフ](/blogs/wiki/concepts/circuit-breaker/) — CLI 大量呼び出し時のレート制限対策
- [Claude Code × Obsidian Vault 統合ガイド](/blogs/wiki/guides/claude-code-obsidian-integration/) — 5 段階の実装手順
- [エージェントループ設計](/blogs/wiki/concepts/agent-loop-design/) — 4種類のループとプリミティブ、停止条件の一覧
- [ECC (Everything Claude Code)](/blogs/wiki/tools/ecc/) — エージェント・スキル・フックの総合エコシステム
- [claude-seo](/blogs/wiki/tools/claude-seo/) — SEO 分析スキル
- [Claude Design](/blogs/wiki/tools/claude-design/) — デザイン生成ツール（Claude Code でブランド連携）
- [デザイントークン（W3C DTCG）](/blogs/wiki/concepts/design-tokens/) — UI を書かせるときにデザインの意図を渡す
- [必須コードレビューの代替](/blogs/wiki/concepts/code-review-alternatives/) — Claude Code チームの `REVIEW.md` と検証ループ
- [Claude Tag](/blogs/wiki/tools/claude-tag/) — Slack 上のプロアクティブなエージェント
- [CodeGraph](/blogs/wiki/tools/codegraph/) — コード知識グラフで探索のツール呼び出しを削減
- [Ponytail](/blogs/wiki/tools/ponytail/) — 過剰実装を抑える YAGNI プラグイン
- [Claude Opus 5.5](/blogs/wiki/tools/claude-opus-5-5/) — CLAUDE.md から「よく考えて」を消す
- [AI に書かせる文書の「書かないこと」指定](/blogs/wiki/concepts/ai-doc-writing-guidelines/) — Skill で文書の分量を抑える
- [A2A プロトコル](/blogs/wiki/concepts/a2a-protocol/) / [マルチエージェント調整パターン](/blogs/wiki/concepts/multi-agent-coordination-patterns/) — エージェント同士の会話経路と設計
- [Modern Web Guidance](/blogs/wiki/concepts/modern-web-guidance/) — フロントエンド向け Agent Skills
- [Remote Control ガイド](/blogs/wiki/guides/claude-code-remote-control/) / [claude -p ヘッドレス実行](/blogs/wiki/guides/claude-p-headless/) — iPhone からの遠隔操作と非対話実行
- [Claude Code をクラウドで動かす](/blogs/wiki/guides/claude-code-cloud-execution/) — on the web・self-hosted environment・AWS（Bedrock / AgentCore）の置き場所
- [APM（Agent Package Manager）](/blogs/wiki/tools/apm/) — スキル・プロンプト・MCP サーバーを apm.yml で宣言的に管理する
- [Supabase](/blogs/wiki/tools/supabase/) — Claude Code 向けの agent-skills を提供する PostgreSQL ベースの BaaS
- [Claude Code でセキュリティ監査をする](/blogs/wiki/guides/security-audit-with-claude-code/) — スキャナに検出を任せ、Claude はトリアージ
- [fast-anything](/blogs/wiki/tools/fast-anything/) — 重い関数だけを Claude Code に Rust へ移植させるプラグイン
- [agency-agents](/blogs/wiki/tools/agency-agents/) — サブエージェントのペルソナ集
- [AI エージェントのブラウザ操作](/blogs/wiki/guides/ai-agent-browser-automation/) — Playwright MCP・CLI・Claude in Chrome の使い分けと権限設定
- [AEL](/blogs/wiki/tools/ael/) — 仕様とコードのずれを検査し、hook で組み込める

## ソース記事

- [Claude Code のコンテキスト圧縮戦略](/blogs/posts/2026/04/claude-code-context-compression/) — 2026-04-02
- [Claude Code のサイレントな性能劣化を見逃すな](/blogs/posts/2026/04/claude-code-silent-degradation/) — 2026-04-03
- [Karpathy の LLM Wiki](/blogs/posts/2026/04/karpathy-llm-wiki/) — 2026-04-05
- [Claude の思考深度が 67% 低下？サイレント・ダウングレード問題](/blogs/posts/2026/04/claude-thinking-nerfed/) — 2026-04-13
- [Claude Code Routines リリース — 常駐しないエージェントという新しい設計思想](/blogs/posts/2026/04/claude-code-routines/) — 2026-04-15
- [Claude Code、1日でアプデ3連発 — Routines・新 Desktop・ストリーム安定性](/blogs/posts/2026/04/claude-code-routines-desktop-update/) — 2026-04-15
- [Claude Code の /team-onboarding コマンド](/blogs/posts/2026/04/claude-code-team-onboarding/) — 2026-04-16
- [Claude を「原始人」口調にするとトークンが 80% 減る話](/blogs/posts/2026/04/claude-caveman-token-reduction/) — 2026-04-17
- [Claude Code のコンテキスト管理術 — Context Rot を防ぐ 5 つの選択肢](/blogs/posts/2026/04/claude-code-context-rot-session-management/) — 2026-04-17
- [Video Use — Claude Code で動画編集を完全自動化するオープンソーススキル](/blogs/posts/2026/04/video-use-claude-code-video-editing/) — 2026-04-17
- [個人経営の飲食店 × Claude Code：原価計算・レジ締め・シフト・廃棄ロスを丸ごと自動化する](/blogs/posts/2026/07/claude-code-restaurant-automation/) — 2026-07-06
- [「計画するAI」と「書くAI」を分ける開発手法 — codex-build に学ぶ承認ゲート設計](/blogs/posts/2026/07/codex-build-orchestrator-coder-split/) — 2026-07-23
- [Claude Code の動的ワークフローで組むグラフエンジニアリング 14 ステップ](/blogs/posts/2026/07/graph-engineering-14-step-roadmap/) — 2026-07-27
- [AI エージェントのレートリミット対策 — 指数バックオフとサーキットブレーカー](/blogs/posts/2026/07/ai-agent-rate-limit-circuit-breaker/) — 2026-07-28
- [Boris Cherny に学ぶ Claude Code の使い方 — 設定を足すより「訂正の回数」を増やす](/blogs/posts/2026/08/claude-code-correction-os/) — 2026-08-09
- [「Claude Code の基本16コマンドで AI 社員化」を数え直す](/blogs/posts/2026/08/claude-code-16-commands-ai-employee/) — 2026-08-16
- [Claude Code の JSONL ログを 29,043 行で検証 — 解説記事の前提が自分の環境で成り立たなかった 6 点](/blogs/posts/2026/09/claude-code-jsonl-log-verified/) — 2026-09-04
- [Claude Code のサブエージェントは定義しただけでは動かない — ファクトチェックを繋ぎ直した 3 つの穴](/blogs/posts/2026/09/fact-checker-maker-checker/) — 2026-09-07
- [エージェント同士に会話させる — Claude Code の 3 つの経路と A2A の使い分け](/blogs/posts/2026/11/agents-talking-to-agents/) — 2026-11-15
- [AI が書くフロントエンドが「2019年」で止まる問題と、Chrome チームの Modern Web Guidance](/blogs/posts/2026/11/modern-web-guidance-ai-frontend/) — 2026-11-15
- [Claude Code の Code Mode を試す — ツール呼び出しを JavaScript で束ねる実験的機能の使いどころと起動のコツ](/blogs/posts/2026/11/claude-code-code-mode/) — 2026-11-17
- [Claude Code の /autocompact 設定 — 1M コンテキストの自動圧縮を 400K に早めるコストと品質の得失](/blogs/posts/2026/11/claude-code-autocompact-window/) — 2026-11-17
- [Claude Code チームは「検証」をどう考えているか — テストの選び方からレビューのレビューまで](/blogs/posts/2026/11/claude-code-team-verification/) — 2026-11-17
- [Claude Code の使用量制限で止まった無人ループを自動再開する — 5 時間枠と週次上限の判別](/blogs/posts/2026/12/claude-code-usage-limit-auto-resume/) — 2026-12-04
- [Claude Code の /goal と /loop はいつ止まるのか — 公式ドキュメントで確かめる停止条件](/blogs/posts/2026/12/claude-code-loop-stop-conditions/) — 2026-12-22
