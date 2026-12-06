---
title: "Claude Code でセキュリティ監査をする"
description: "gitleaks・Trivy・Checkov・Prowler・ZAP などの決定的なスキャナに網羅的な検出を任せ、Claude Code には範囲設定とトリアージを担わせる監査の進め方。シークレットを AI の文脈に流さない工夫、スキャナ自身のサプライチェーンリスク、プライバシー監査、CI への定着まで"
date: 2026-12-06
lastmod: 2026-12-06
aliases: ["セキュリティ監査", "gitleaks", "Betterleaks", "Trivy", "Checkov", "Prowler", "Semgrep", "OSV-Scanner", "SAST", "DAST", "SCA", "CSPM", "プライバシー監査", "/security-review"]
related_posts:
  - "/posts/2026/11/claude-security-audit-tools/"
tags: ["claude-code", "セキュリティ", "Trivy", "gitleaks", "Checkov", "Prowler", "IaC", "DevSecOps"]
---

## 概要

Claude Code に「セキュリティ監査をして」と頼むと、LLM がコードを読むだけでなく gitleaks・Trivy・Checkov などのスキャナを起動して監査を進める。これは理にかなった分担で、**網羅的な検出は決定的なツール（同じ入力なら毎回同じ結果）に任せ、AI は範囲設定と結果のトリアージに専念する**のが効率がよい。スキャナは見落としが少ない代わりに誤検知が多く、「本当に危ないか」は判断しないからである。

## 詳細

### 道具の地図

| 道具 | 種類 | 調べる対象 | 主な使い方 |
|---|---|---|---|
| gitleaks | シークレットスキャナ | コードと **git の全履歴**に入った API キー・秘密鍵 | `gitleaks git --redact`（v8.19 以降。`detect` / `protect` は非推奨） |
| Betterleaks | 同上 | gitleaks の作者による後継。gitleaks 本体はセキュリティ修正のみの方針 | 新規導入の候補 |
| Trivy | 総合スキャナ | 依存の脆弱性・コンテナイメージ・IaC の設定ミス・シークレット・SBOM | `trivy fs --scanners vuln,secret,misconfig .` |
| Checkov | IaC スキャナ | Terraform（plan を含む）・CloudFormation・Kubernetes・Dockerfile・Actions | `checkov -d . --compact --quiet` |
| Prowler | CSPM | **稼働中の** AWS・Azure・GCP・M365・GitHub などの設定 | `prowler aws --profile audit --status FAIL` |
| ZAP | DAST | 動いている Web アプリに HTTP リクエストを送る | `zap-baseline.py`（パッシブのみ） |
| Semgrep | SAST | コードのパターンとして現れる脆弱性 | `semgrep scan --config p/owasp-top-ten --metrics=off` |
| OSV-Scanner | SCA | lock ファイルから依存の既知脆弱性 | `osv-scanner scan source -r .` |

言語ごとの `npm audit`・`pip-audit`・`govulncheck`・`cargo audit` も併用する。`govulncheck` は脆弱な関数を**実際に呼んでいるか**まで見るのでトリアージに効く。Semgrep の `--config auto` はルール取得のためにサーバーと通信する点に注意。

### 静的な検査と実環境の検査を分けて考える

Checkov や `trivy config` はリポジトリの IaC しか見ない。コンソールでの手作業の変更や IaC 管理外のリソースは、稼働中のアカウントに API で問い合わせる Prowler でしか拾えない。Prowler は CIS・PCI-DSS・ISO 27001・SOC 2 などの枠組みに沿ったレポートも出せる。

| | Checkov / Trivy config | Prowler |
|---|---|---|
| 対象 | IaC ファイル | 稼働中のクラウドアカウント |
| タイミング | デプロイ前 | デプロイ後（定期実行） |
| 必要なもの | ソースだけ | 読み取り専用の認証情報 |

Checkov と `trivy config` はルールが重なるが一致しないので、両方を回して突き合わせることが多い。片方なら IaC 中心は Checkov、コンテナ中心は Trivy。意図的な例外は `# checkov:skip=CKV_AWS_20:理由` のようにリソースの横に理由ごと残す。

### 実行対象に触れる道具は権限を絞る

- **Prowler**：AWS なら `SecurityAudit` と `ViewOnlyAccess` を付けた読み取り専用ロールを、AWS SSO などの短命な認証情報で使う。管理者プロファイルのある端末で頼むと、Claude が「修正」まで始めて本番が変わりうる
- **ZAP のアクティブスキャン**（`zap-full-scan.py`・`zap-api-scan.py`）は攻撃そのもの。許可を得たステージングだけに向け、本番には向けない。詳細は [OWASP ZAP](/blogs/wiki/tools/owasp-zap/)
- **Terraform plan の JSON** は機密値を平文で含むことがあるので、git 管理外に置き、使い終わったら消し、Claude にそのまま読ませない

### Claude に監査させるときの 7 つの tips

1. **依頼文で範囲と「やらないこと」を決める**：対象はこのリポジトリのみ、監査中は変更しない、生出力の保存先、シークレットの値は出さない、各指摘に根拠（ファイル:行・出力）・悪用の条件・重大度・推奨対応を付ける、誤検知も理由つきで別表に残す
2. **シークレットを AI の文脈に流さない**：出力に値が入ると会話ログ経由でモデルの提供元に送られる。gitleaks は `--redact`（Trivy は既定でマスク）、`.claude/settings.json` の `permissions.deny` で `Read(./.env)` や `Read(./**/*.pem)` を禁じる。管理方法は [AI エージェント時代のシークレット管理](/blogs/wiki/guides/ai-agent-secret-management/)
3. **生の出力はファイルへ、会話には集計だけ**：Trivy の JSON は数万行になる。`--format json --output` で保存し、`jq` で重大度ごとの件数を出してから HIGH 以上だけ読ませる
4. **トリアージこそ Claude に任せる**：到達可能性、悪用の条件（外部入力が届くか、認証の後ろか）、ダミーキーかどうか、スキャナ間の重複、Checkov の指摘が Prowler でも出ているか、パッチ版の有無。ただし「誤検知」と判断するには根拠を必須にする
5. **シークレットが見つかったら、まず失効**：Claude は `git filter-repo` での履歴書き換えをよく提案するが、push 済みなら取得済みの前提でキーをローテーションするのが先。force-push を伴う書き換えは人間が判断する
6. **Claude が入れるツールの取得元を確かめる**：`curl | sh` よりパッケージマネージャ、バージョンを報告させる、Docker はダイジェストで固定
7. **AI の監査結果も別の目で検証する**：重要な指摘ほど、文脈を共有しない別セッションや別モデルのサブエージェントに反証を探させる（[maker-checker](/blogs/wiki/concepts/maker-checker/)）

### スキャナ自身が攻撃面になる

2026 年 3 月、GitHub Actions の `aquasecurity/trivy-action` のバージョンタグ 77 個中 76 個が force-push で書き換えられ（CVE-2026-33634）、タグ参照のワークフローは CI のシークレットを抜かれる恐れがあった。続いて Docker Hub にも改ざんイメージが出た。コミット SHA で固定していた利用者はほぼ無事だった。直前には Trivy の VS Code 拡張が改ざんされ、ローカルの AI エージェントを悪用して認証情報を盗む事件もあった。スキャナは強い権限で動くので狙われやすい。Actions は SHA で固定し、渡す権限とシークレットを最小にする（[GitHub Actions スクリプトインジェクション対策](/blogs/wiki/guides/github-actions-security/)）。

### プライバシー監査

PII がどこから入り、どこに流れ、どこに残るかはアプリの意味を理解しないと追えず、定番ツールがほぼない。ここは Claude の読解力が活きる。

- 観点：ログへの出力、分析 SDK・エラー監視・LLM API への外部送信、平文保存と保存期間、データ最小化、プライバシーポリシーとの一致、削除・開示請求への対応手段
- 手順：スキーマから個人情報のフィールドを洗い出す → 入力 → 保存 → ログ → 外部送信の経路をコードで追う → 外部通信と SDK 初期化を列挙する。先に `logger.*(request|body|email|password)` や `fetch(`・`requests.post` などの機械的な検索で候補を絞ると精度が上がる
- 法令に照らした最終判断は法務が行う。Claude の役割はデータの流れを漏れなく可視化するところまで

### 一度きりで終わらせない

- pre-commit に gitleaks を入れてシークレットのコミットを止める
- CI で Trivy・Checkov を回し、SARIF を GitHub の Code Scanning に上げる
- Prowler を定期実行して IaC の外の変化を拾う。ZAP のベースラインはステージングへのデプロイ後に
- 差分ごとに Claude Code 組み込みの `/security-review` か GitHub Action の anthropics/claude-code-security-review を通す
- 依頼文・保存先・レポート形式をスキルとして保存し、次回も同じ品質で再実行する

## 関連ページ

- [Claude Code](/blogs/wiki/tools/claude-code/) — 監査を回すエージェント本体
- [OWASP ZAP](/blogs/wiki/tools/owasp-zap/) — 動いている Web アプリの動的スキャン
- [Protocol Explorer](/blogs/wiki/tools/protocol-explorer/) — DAST が送る HTTP・TLS のやり取りをパケット単位で学ぶ
- [GitHub Actions スクリプトインジェクション対策](/blogs/wiki/guides/github-actions-security/) — Actions の SHA 固定
- [AI エージェント時代のシークレット管理](/blogs/wiki/guides/ai-agent-secret-management/) — `.env` を読ませない仕組み
- [Terraform IaC ベストプラクティス](/blogs/wiki/guides/terraform-iac/) — Checkov が調べる対象
- [作る役と確かめる役の分離（maker-checker）](/blogs/wiki/concepts/maker-checker/) — AI の指摘を別の目で検証する
- [Vibe Coding](/blogs/wiki/concepts/vibe-coding/) — AI 任せの開発で起きたセキュリティ事故
- [セキュリティ体制（CTO 不在組織の 3 層構造）](/blogs/wiki/concepts/security-governance/) — 見つかった問題を誰が判断し誰が直すか

## ソース記事

- [Claude Code でセキュリティ監査 — gitleaks・Trivy・Checkov の使い方と AI に任せる tips](/blogs/posts/2026/11/claude-security-audit-tools/) — 2026-11-30
