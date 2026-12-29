---
title: "claude -p によるヘッドレス実行"
description: "Claude Code の非対話モード claude -p を、構造化出力を返す関数としてスクリプトやジョブから呼ぶための手順と注意点。--bare による入力トークン削減、Celery からの呼び出し"
date: 2026-10-30
lastmod: 2026-12-16
aliases: ["claude -p", "headless", "ヘッドレスモード", "--bare", "--json-schema", "apiKeyHelper", "usage limit", "週次上限", "--continue", "PROGRESS.md", "--tools", "--allowedTools", "dontAsk", "CLAUDE_CODE_OAUTH_TOKEN"]
related_posts:
  - "/posts/2026/10/claude-p-input-tokens-bare/"
  - "/posts/2026/10/celery-claude-recursive-orchestration/"
  - "/posts/2026/11/agents-talking-to-agents/"
  - "/posts/2026/12/claude-code-usage-limit-auto-resume/"
  - "/posts/2026/12/claude-code-headless-cloud-vs-aws/"
  - "/posts/2026/12/claude-vulnerability-impact-triage/"
tags: ["claude-code", "claude -p", "トークン最適化", "prompt-caching", "celery", "レート制限"]
---

## 概要

`claude -p` は Claude Code の非対話（ヘッドレス）モードで、`--output-format json` と `--json-schema` を組み合わせると「スキーマどおりの JSON を返す 1 回の関数呼び出し」として使える。ただし中身は Claude Code そのものなので、プロンプトを短くしても既定では Claude Code のシステムプロンプトや設定由来の情報が毎回送られる。小さな判断を大量に呼ぶ自動化では、この **固定分** を `--bare` で削り、キャッシュに乗せる設計が要る。

## 詳細

### 構造化出力を返す関数として使う

| オプション | 役割 |
|---|---|
| `--output-format json` | 結果を 1 つの JSON で返す（`session_id`・`total_cost_usd`・`usage` を含む） |
| `--json-schema '<schema>'` | 出力を JSON Schema で検証。検証済みの値は `structured_output` に入る |
| `--tools ""` | 組み込みツールをすべて無効化（判断だけさせる） |
| `--max-budget-usd` | 1 回の費用上限（推定値で判定するので僅かに超えうる） |
| `--no-session-persistence` | セッションをディスクに保存しない |

- 構造化出力が得られずに終わると `structured_output` が欠ける。**欠けたら失敗として扱いリトライ**する
- `--json-schema` 付きの呼び出しは 2 ターンかかった例があり、`--max-turns 1` に絞ると返せない可能性がある

### ツールの制限と無人実行の権限

- **使えるツールを絞るのは `--tools`**。よく似た `--allowedTools` は「確認なしで実行してよいツール」の指定で、使えるツールの制限ではない。`permissions.allow` や permission mode 次第では書き込み系も動きうるので、読み取り専用にしたいなら `--tools "Read,Grep,Glob"` のようにツール自体を絞る
- `--permission-mode dontAsk` は確認が必要な操作を聞かずに拒否する。無人実行では `--allowedTools "Read,Grep,Bash(aws logs *)"` のような許可ルールと組み合わせる
- `--bare` を付けないと、`-p` はリポジトリの `.claude/settings.json` の hooks や `.mcp.json` の MCP サーバーを**信頼の確認なしに**読み込む。外部から渡されたリポジトリを扱うなら `--bare` が安全
- `--json-schema` の結果は `jq -e '.structured_output'` で取り出すと、欠けた日に非 0 で終わるので「判定が失敗した日」をそのまま検知できる

適用例として、osv-scanner で照合した脆弱性候補について「本番で使っているか」「脆弱な機能を呼んでいるか」だけを読み取り専用で判定させる構成がある（[Claude Code でセキュリティ監査をする](/blogs/wiki/guides/security-audit-with-claude-code/)）。

### 入力トークンの実測（固定分）

数百トークンの計画プロンプトを Sonnet で呼んだときの入力（`cache_creation_input_tokens` + `cache_read_input_tokens`）:

| 呼び出し方 | 入力トークン |
|---|---|
| 既定（リポジトリ内） | 約 13,400 |
| 既定（空のディレクトリ） | 約 8,600 |
| `--system-prompt` で差し替え | 約 14,400（減らない） |
| `--setting-sources ""` | 約 6,500 |
| 上記＋`--strict-mcp-config`＋`--system-prompt` | 約 4,100 |
| `--bare` | 約 700 |

読み取れること:

- 自分のプロンプトより固定分のほうがはるかに大きい
- **実行ディレクトリ**（CLAUDE.md の有無）で約 4,900 トークン変わる。作業ディレクトリも設計の一部
- システムプロンプトの差し替えだけでは効かず、効くのは設定ファイルの読み込み停止、最も効くのは hooks・プラグイン・MCP・CLAUDE.md の自動読み込みをまとめて省く `--bare`
- プロンプトキャッシュも大きい。既定の 2 回目は推定約 0.055 → 0.003 ドル。固定部分を毎回同じに保つ

数値は環境依存なので、`jq '.usage.cache_creation_input_tokens + .usage.cache_read_input_tokens' out.json` で自分の環境を測ってから決める。

### `--bare` の認証と課金

- 認証は `ANTHROPIC_API_KEY` か `--settings` で渡す `apiKeyHelper` のみ。サブスクリプションの OAuth は使われず、**Claude Console の組織の API 利用として課金**される（Team / Max の月次 API クレジットを充てられる）
- 環境変数だけでは「Not logged in」になった例があり、キーを標準出力に返すスクリプトを `apiKeyHelper` に指定すると動いた
- キーのファイルは権限 600、本番ではシークレットマネージャーや Workload Identity Federation を検討する
- 長期トークンという手段もある。`claude setup-token` で発行したトークンを `CLAUDE_CODE_OAUTH_TOKEN` で渡すと、`--bare` なしの `claude -p` はサブスクリプションで動く（`--bare` はこれも読まない）。Bedrock で動かす場合は `CLAUDE_CODE_USE_BEDROCK=1` と AWS の認証情報（タスクロールなど）が使われる。置き場所ごとの比較は [Claude Code をクラウドで動かす](/blogs/wiki/guides/claude-code-cloud-execution/)

### 使い分け

- リポジトリを読ませながら考える判断 → 既定の `claude -p`（ツール有効でさらに固定分が増える）
- プロンプトに含めた情報だけで決まる判断（計画・分類） → `claude -p --bare` か Messages API の直接呼び出し

### Celery から計画役として呼ぶ

[Celery](/blogs/wiki/tools/celery/) のタスクから `claude -p --tools "" --json-schema ...` を呼び、**LLM には次の子タスクを JSON で提案させるだけ**にする構成。許可リスト・重複・分岐数の検査と投入はコード、並列実行と待ち合わせは Celery の `chord`、再帰もコールバックで起こす。歯止めとして深さ・`root_id` ごとの呼び出し回数（Redis の `INCR`）・1 回の費用上限・リトライ上限を重ねる。子タスクの結果は `<task-results>` で囲んでデータとして渡すが、最終防御は許可リスト検査の側に置く。

計画役は入力・出力・失敗（`ValueError` / `SubprocessError`）の約束さえ守れば Codex CLI（`codex exec --output-schema --sandbox read-only`）などに差し替えられる。費用上限オプションがない計画役では、呼び出し回数の上限がほぼ唯一の費用の歯止めになる。設計の背景は [オーケストレーター／コーダー分業と承認ゲート](/blogs/wiki/concepts/orchestrator-coder-split/) を参照。

### 他のエージェントとのやり取り

- `claude -p`（Agent SDK を含む）の非対話セッションでは Agent Teams のチームメイトは起動しない
- セッション間メッセージは、ドキュメント上は `claude -p` のセッションも受け取れる（bare モードを除く）。ただし非対話のセッションは承認ダイアログを出せないので、受信側の `crossSessionInbound` を `accept` にしておかないと、保留されたメッセージは期限切れで落ちる
- 親ループから `claude -p` の子を回す構成では、メッセージではなく台帳ファイルなどで状態を引き継ぐのが確実（[マルチエージェント調整パターン](/blogs/wiki/concepts/multi-agent-coordination-patterns/)）

### 使用量制限で止まった無人ループを再開する

サブスクリプションで `claude -p` を回すと、いずれ `usage limit reached` などで止まる。「30 分おきに起動して止まっていたら再開」のポーリングは堅牢だが、最大 30 分の停止が出て、**週次上限**を区別しないと再開できない状態でリトライし続ける。

| 終了理由 | 判定の目安 | 次の動作 |
|---|---|---|
| 正常終了 | 終了コード 0（本文の "limit" は見ない） | 終了。次のタスクは外側の cron が拾う |
| 5 時間枠 | `usage limit` / `limit reached` / `session limit` など | リセット時刻＋1〜3 分待って `--continue`。時刻が取れなければ固定待機、再開回数に上限 |
| 週次上限 | `weekly.*limit`（5 時間枠より先に判定） | 通知して停止。予備の API キーがあれば 1 回だけ切り替えて続行 |
| API キーでの上限 | 切り替え後の limit 系エラー（支出上限・429） | 5 時間枠と取り違えず即停止 |
| 認証エラー | `authentication` / `invalid api key` / `/login` | リトライせず通知 |

- リセット時刻は `Claude AI usage limit reached|1751234400` のような Unix 時刻付きの形が観測されている一方、新しい版では `resets 5am (Asia/Tokyo)` のような人間向けの文言もある。**生出力を毎回ログに残し、自分の環境の文言に合わせて正規表現を書く**
- 再開は同じディレクトリの直近会話を続ける `--continue` が手軽。複数ループが同居するなら `--resume <session-id>`
- セッション継続だけに頼らず、`PROGRESS.md`（完了・次の手順・ブロッカー）を「作業前に読み、1 タスクごとに更新して commit する」とプロンプトに書く。`--continue` が効かなくても新しいセッションで復旧できる
- API キーへの切り替えは、予備のキーを `FALLBACK_API_KEY` のような別名で持ち、週次上限の分岐でだけ `ANTHROPIC_API_KEY` に入れる。会話履歴はローカルなので認証方法が変わっても `--continue` で続く。支出上限は Claude Console の組織側で決める。他人のサブスクリプションに切り替えるのはアカウント共有にあたる
- 終了コードを理由ごとに分けておくと（完了・再開回数超過・週次上限・認証・想定外・API 上限）、外側のスケジューラが次の起動を判断できる
- そもそも当たりにくくするには、Issue 単位で区切って 1 タスクごとに commit し、定型作業は `--model sonnet` など軽いモデルに寄せる

429 / 529 への指数バックオフやサーキットブレーカーは [外部境界の耐障害性とサーキットブレーカー](/blogs/wiki/concepts/circuit-breaker/) を参照。

## 関連ページ

- [自律改善システムの設計と盲点](/blogs/wiki/concepts/autonomous-system-design/) — 止まった理由を分類して止まり方を設計する
- [Claude Code](/blogs/wiki/tools/claude-code/) — エージェント同士の会話経路
- [マルチエージェント調整パターン](/blogs/wiki/concepts/multi-agent-coordination-patterns/)
- [Celery](/blogs/wiki/tools/celery/) — `claude -p` を呼ぶタスクキュー
- [オーケストレーター／コーダー分業と承認ゲート](/blogs/wiki/concepts/orchestrator-coder-split/) — LLM は提案、コードが検査して投入
- [Claude Code Remote Control](/blogs/wiki/guides/claude-code-remote-control/) — 対話セッションを外から操作する別ルート
- [Claude Code をクラウドで動かす](/blogs/wiki/guides/claude-code-cloud-execution/) — on the web・self-hosted・AWS の置き場所
- [Claude Code でセキュリティ監査をする](/blogs/wiki/guides/security-audit-with-claude-code/) — 脆弱性の影響判定に使う例
- [AI エージェント時代のシークレット管理](/blogs/wiki/guides/ai-agent-secret-management/) — API キーの置き場所
- [Jev](/blogs/wiki/tools/jev/) — cron から判断モデルに問い合わせ、必要なときだけ `claude -p` を起動する例

## ソース記事

- [claude -p の入力トークンを実測 — Claude Code の既定 1 万前後を --bare で約 700 に減らす](/blogs/posts/2026/10/claude-p-input-tokens-bare/) — 2026-10-30
- [Celery と claude -p で組む再帰的なエージェントオーケストレーション](/blogs/posts/2026/10/celery-claude-recursive-orchestration/) — 2026-10-30
- [エージェント同士に会話させる — Claude Code の 3 つの経路と A2A の使い分け](/blogs/posts/2026/11/agents-talking-to-agents/) — 2026-11-15
- [Claude Code の使用量制限で止まった無人ループを自動再開する — 5 時間枠と週次上限の判別](/blogs/posts/2026/12/claude-code-usage-limit-auto-resume/) — 2026-12-04
- [Claude Code をヘッドレスで動かす 3 つの置き場所 — on the web の仕組みと AWS 上の構成](/blogs/posts/2026/12/claude-code-headless-cloud-vs-aws/) — 2026-12-14
- [脆弱性の「うちは影響ある？」を毎朝 Claude に下書きさせる — 照合は機械、判定は AI、決めるのは人](/blogs/posts/2026/12/claude-vulnerability-impact-triage/) — 2026-12-15
