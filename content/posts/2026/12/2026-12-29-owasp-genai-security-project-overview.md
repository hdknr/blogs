---
title: "OWASP GenAI Security Project とは？ LLM Top 10 だけではない 8 つの活動をわかりやすく解説"
date: 2026-12-29
lastmod: 2026-12-29
slug: "owasp-genai-security-project-overview"
draft: false
categories: ["セキュリティ"]
tags: ["owasp", "セキュリティ", "生成AI", "llm", "AIエージェント", "プロンプトインジェクション"]
description: "OWASP GenAI Security Project（genai.owasp.org）の活動を解説。LLM Top 10 2026 とエージェント版 Top 10、8 つのイニシアチブ、ブラウザで試せる FinBot CTF などのツール、立場別の読み始め方と参加方法をまとめます。"
---

生成 AI のセキュリティを調べると、必ずと言っていいほど「OWASP Top 10 for LLM」に行き当たります。しかし、これを作っている [OWASP GenAI Security Project](https://genai.owasp.org/) の活動は、Top 10 だけではありません。AI エージェントの保護、レッドチーム（攻撃者の視点で弱点を探す検証）、データ保護、インシデント対応、さらには実際に攻撃を試せる演習環境まで手がけています。

ただ、資料が多く、サイトを開いてもどこから読めばよいか迷いがちです。そこでこの記事では、「何をしている団体で、自分は何を使えばよいのか」を整理します。急ぐ方は「[立場別：どこから始めるか](#立場別どこから始めるか)」へどうぞ。内容は 2026 年 12 月 29 日時点の公式サイトと公式 GitHub に基づきます。

## OWASP GenAI Security Project とは

OWASP は、ソフトウェアのセキュリティ向上に取り組む非営利財団です。Web アプリの脆弱性をまとめた「OWASP Top 10」で知られています。

その生成 AI 版にあたるのが GenAI Security Project です。生成 AI のセキュリティと安全性に関する手引きを、世界中の専門家のコミュニティが作り、無償で公開しています。

- **作っている人**: セキュリティや AI の専門家のボランティア
- **成果物**: リスク一覧、対策ガイド、チェックリスト、ツール、演習環境
- **費用**: 資料は無償で公開。サイトのコンテンツは、特に断りがなければ CC BY-SA 4.0
- **規模**: 2026 年 9 月の発表では、プロジェクトの LinkedIn のメンバーが 3 万人を突破

## Top 10 から総合プロジェクトへ

出発点は、2023 年 5 月に始まった LLM アプリ向けの Top 10 です。その後、リスクを並べるだけでは足りないとして範囲を広げてきました。

| 時期 | 主な出来事 |
|---|---|
| 2023 年 5 月 | OWASP Top 10 for LLM のプロジェクトが発足 |
| 2024 年 4 月 | CISO（最高情報セキュリティ責任者）向けのチェックリストを公開 |
| 2024 年 9 月 | ディープフェイク対応ガイドを公開 |
| 2024 年 11 月 | LLM Top 10 の 2025 年版を公開 |
| 2024 年 12 月 | AI エージェントのセキュリティを扱う取り組みを開始 |
| 2025 年 1 月 | GenAI Red Teaming Guide を公開 |
| 2025 年 12 月 | エージェント版 Top 10（2026 年版）を公開 |
| 2026 年 8 月 | LLM Top 10 の 2026 年版を公開 |
| 2026 年 9 月 | エージェントの操作を実行前に確認する仕様「Agent Control Standard」の寄贈を発表 |

## プロジェクトの 8 つのイニシアチブ

現在の活動は、8 つの「イニシアチブ」（テーマ別の作業グループ）に分かれています。下の図は、それぞれが答えようとしている問いで分類したものです。4 つの分類はこの記事での整理で、公式の区分ではありません。

![OWASP GenAI Security Project の 8 つのイニシアチブを 4 つの問いで分類した図。「何が危ないのか」に Top 10 と脅威インテリジェンス、「どう守るのか」にエージェント保護・データ保護・AI 部品表、「どう確かめるのか」にレッドチーム、「組織でどう回すのか」にガバナンスとソリューションが入る](/blogs/images/owasp-genai-security-project-initiatives.png)

| イニシアチブ | やっていること | 代表的な成果物 |
|---|---|---|
| Top 10 for LLM and GenAI | 重大リスクの特定と啓発 | [LLM Top 10 2026](https://genai.owasp.org/resource/owasp-genai-llm-top-10-2026/) |
| AI Threat Intelligence and Response | 攻撃での AI 悪用の調査、現場向けの対応指針 | [GenAI Incident Response Guide](https://genai.owasp.org/resource/genai-incident-response-guide-1-0/)、[ディープフェイク対応ガイド](https://genai.owasp.org/resource/guide-for-preparing-and-responding-to-deepfake-events/) |
| Agentic App Security | 自律的に動くエージェントの保護 | [エージェント版 Top 10](https://genai.owasp.org/resource/owasp-top-10-for-agentic-applications-for-2026/)、[安全な MCP サーバー開発ガイド](https://genai.owasp.org/resource/a-practical-guide-for-secure-mcp-server-development/) |
| AI Data Security | 学習データや検索対象データの漏えい・改ざん対策 | [GenAI Data Security Best Practices v2.0](https://genai.owasp.org/resource/genai-data-security-best-practices-v2-part1/)（全 12 部を順次公開中。12 月時点で第 4 部まで） |
| AI Bill of Materials | AI の部品表（AIBOM）によるサプライチェーンの可視化 | [AIBOM Generator](https://genai.owasp.org/resource/owasp-aibom-generator/) |
| AI Red Teaming & Evaluation | 攻撃者の視点で検証する手法の整備 | [GenAI Red Teaming Manual v1.0](https://genai.owasp.org/resource/genai-red-teaming-manual-version-1-0/) |
| AI Security Governance & Adoption | 組織が安全に AI を導入するための枠組み | [ガバナンスチェックリスト](https://genai.owasp.org/resource/llm-applications-cybersecurity-and-governance-checklist-english/)、[Threat Defense COMPASS](https://genai.owasp.org/resource/owasp-genai-security-project-threat-defense-compass-1-0/)（脅威と対策をまとめて管理するダッシュボード） |
| AI Security Solutions | 対策製品やツールの整理 | [Solutions Landscape](https://genai.owasp.org/resource/al-security-solutions-landscape-for-llm-and-gen-al-apps-q2-2026/)（開発の各段階と対策製品の対応表）、[製品ディレクトリ](https://genai.owasp.org/ai-security-solutions-landscape/) |

## 中心になる 2 つの Top 10（LLM 版とエージェント版）

### LLM Top 10 2026：LLM を組み込んだアプリ向け

[2026 年版](https://genai.owasp.org/resource/owasp-genai-llm-top-10-2026/)の 10 項目は次のとおりです。説明は、筆者がかみ砕いたものです。

| ID | 項目 | ざっくり言うと |
|---|---|---|
| LLM01 | [Prompt Injection](/blogs/posts/2026/12/owasp-llm01-2026-prompt-injection/) | 入力に紛れた指示で AI が操られる |
| LLM02 | [Sensitive Information Disclosure](/blogs/posts/2026/12/owasp-llm02-2026-sensitive-information-disclosure/) | 機密情報や個人情報が漏れる |
| LLM03 | [Excessive Agency](/blogs/posts/2026/12/owasp-llm03-2026-excessive-agency/) | AI に権限や自律性を与えすぎる |
| LLM04 | [Supply Chain](/blogs/posts/2026/12/owasp-llm04-2026-supply-chain/) | 外部のモデルや部品に問題がある |
| LLM05 | [Data and Model Poisoning](/blogs/posts/2026/12/owasp-llm05-2026-data-model-poisoning/) | データやモデルに毒を仕込まれる |
| LLM06 | [Unbounded Consumption](/blogs/posts/2026/12/owasp-llm06-2026-unbounded-consumption/) | 使われすぎて費用や資源が尽きる |
| LLM07 | [Misinformation](/blogs/posts/2026/12/owasp-llm07-2026-misinformation/) | もっともらしい誤りを信じてしまう |
| LLM08 | [Hidden Context Exposure](/blogs/posts/2026/12/owasp-llm08-2026-hidden-context-exposure/) | システムプロンプトなど裏側の文脈が見える |
| LLM09 | Vector and Embedding Weaknesses | RAG（外部文書を検索して回答に使う仕組み）などのベクトル検索まわりの弱点 |
| LLM10 | [Improper Output Handling](/blogs/posts/2026/12/owasp-llm10-2026-improper-output-handling/) | AI の出力を検証せずに後続処理へ渡す |

2025 年版と比べて目立つのは、[Excessive Agency（過剰な代理権）](/blogs/posts/2026/12/owasp-llm03-2026-excessive-agency/)が 6 位から 3 位に上がったことです。公式発表によると、2026 年版は専門家の判断に加え、数千件の実際のインシデントを調べた結果も反映しています。AI が「文章を返すもの」から「操作を実行するもの」に変わってきたことが、順位にも表れたと考えられます。

なお、公式サイトの [/llm-top-10/](https://genai.owasp.org/llm-top-10/) は、確認時点でまだ 2025 年版を表示していました。同じ「LLM03」でも、2025 年版では Supply Chain、2026 年版では Excessive Agency を指します。社内資料などで引用するときは、`LLM03:2026` のように年まで書くと取り違えを防げます。

### エージェント版 Top 10：自分で動く AI 向け

[OWASP Top 10 for Agentic Applications for 2026](https://genai.owasp.org/resource/owasp-top-10-for-agentic-applications-for-2026/) は、ツールを使い、複数の手順を自分で進める AI エージェントに絞ったリストです。

| ID | 項目 | ざっくり言うと |
|---|---|---|
| ASI01 | Agent Goal Hijack | 目的そのものをすり替えられる |
| ASI02 | Tool Misuse and Exploitation | 正規のツールを危険な形で使わされる |
| ASI03 | Identity and Privilege Abuse | ID や権限を悪用される |
| ASI04 | Agentic Supply Chain Vulnerabilities | 連携先のツールやエージェントに問題がある |
| ASI05 | Unexpected Code Execution (RCE) | 想定外のコードを実行される |
| ASI06 | Memory & Context Poisoning | 記憶や文脈を汚染される |
| ASI07 | Insecure Inter-Agent Communication | エージェント間の通信が守られていない |
| ASI08 | Cascading Failures | 1 か所の失敗が連鎖して広がる |
| ASI09 | Human-Agent Trust Exploitation | 人が AI を信頼しすぎる点を突かれる |
| ASI10 | Rogue Agents | エージェントが本来の役割を外れて動く |

チャットボットや要約機能なら LLM 版から、MCP（AI と外部ツールをつなぐ共通規格）などを使ってメール送信やコード実行まで任せるならエージェント版も合わせて読む、という使い分けがわかりやすいでしょう。

## 無料で使えるツール・演習環境・仕様

このプロジェクトは読み物だけでなく、演習環境やツール、仕様、規格との対応表も [GitHub](https://github.com/GenAI-Security-Project) で公開しています。

### FinBot CTF：AI エージェントを攻撃してみる

[FinBot CTF](https://github.com/GenAI-Security-Project/finbot-ctf) は、わざと脆弱に作られた架空の金融会社のシステムです。取引先の登録や支払いを担う AI エージェントに、プロンプトインジェクションやツールの汚染などを仕掛けて学びます。[ブラウザ版](https://owasp-finbot-ctf.org)なら環境構築は不要です。課題は、確認時点で LLM Top 10 の 2025 年版に対応づけられているので、番号の読み違いに注意してください。

### AIBOM Generator：AI モデルの部品表を作る

[AIBOM Generator](https://github.com/GenAI-Security-Project/aibom-generator) は、Hugging Face で公開されているモデルの情報を集め、CycloneDX 1.6（部品表の標準形式）の JSON で部品表を作ります。情報がどれだけ揃っているかの採点も付きます。[Web 版](https://owasp-genai-aibom.org)のほか、リポジトリを取得すればコマンドでも使えます。依存ライブラリの都合で、Python 3.12 以上が必要です。

```bash
git clone https://github.com/GenAI-Security-Project/aibom-generator
cd aibom-generator
python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install -r requirements.txt
python3 -m src.cli google-bert/bert-base-uncased
```

### Agent Control Standard：危険な操作を実行前に止める

[Agent Control Standard（ACS）](https://github.com/GenAI-Security-Project/agent-control-standard) は、エージェントの操作を別の「Guardian Agent」が実行前に確認し、許可・拒否・変更するための通信仕様です。参照実装には Claude Code と OpenCode をつなぐ部品も含まれています。

ただし、この参照実装は、確認役が判断を返せなかったときに操作をそのまま通す設定が既定です。止める側に倒したい場合は、環境変数 `ACS_ON_DECISION_FAILURE=deny` を指定します。

### Crosswalk：既存の規格と対応づける

[GenAI Security Crosswalk](https://genai-security-project.github.io/crosswalk/) は、OWASP が挙げる生成 AI のリスクを、NIST や ISO、EU AI Act などの管理策に対応づけた資料です。すでに社内で使っている規格から、AI 向けに何が足りないかを探せます。サイトには、担当者が署名するまで対応づけは未レビューだと明記されているので、監査などに使う前に原典を確認してください。

## 立場別：どこから始めるか

| 立場 | 最初に見るもの | 次に見るもの |
|---|---|---|
| LLM アプリの開発者 | [LLM Top 10 2026](https://genai.owasp.org/resource/owasp-genai-llm-top-10-2026/) | [GenAI Data Security Best Practices v2.0](https://genai.owasp.org/resource/genai-data-security-best-practices-v2-part1/) |
| AI エージェントの開発者 | [エージェント版 Top 10](https://genai.owasp.org/resource/owasp-top-10-for-agentic-applications-for-2026/) | [FinBot CTF](https://owasp-finbot-ctf.org)、[安全な MCP サーバー開発ガイド](https://genai.owasp.org/resource/a-practical-guide-for-secure-mcp-server-development/) |
| セキュリティ担当者 | [GenAI Red Teaming Manual v1.0](https://genai.owasp.org/resource/genai-red-teaming-manual-version-1-0/) | [GenAI Incident Response Guide](https://genai.owasp.org/resource/genai-incident-response-guide-1-0/)、[Exploit Roundup](https://genai.owasp.org/2026/10/08/genai-and-agentic-ai-exploit-roundup-q3-2026/)（四半期ごとの事例まとめ） |
| 管理職・CISO | [ガバナンスチェックリスト](https://genai.owasp.org/resource/llm-applications-cybersecurity-and-governance-checklist-english/) | [CoE（専門組織）ガイド](https://genai.owasp.org/resource/llm-and-generative-ai-security-center-of-excellence-guide/)、[Crosswalk](https://genai-security-project.github.io/crosswalk/) |

英語が負担なら、日本語版のある資料から入る方法もあります。[公式のリソース一覧](https://genai.owasp.org/resources/)では、LLM Top 10 の 2025 年版と、[ガバナンスチェックリスト 1.1](https://genai.owasp.org/resource/llm-applications-cybersecurity-and-governance-checklist-japanese/)の日本語版が公開されています。2026 年版の日本語訳は、確認した範囲では見つかりませんでした。

## プロジェクトに参加するには

貢献するのに OWASP の会員である必要はありません。主な入口は次の 3 つです。

- **Slack**: [OWASP の Slack](https://owasp.org/slack/invite) に入り、関心のあるイニシアチブのチャンネルに参加する（LLM Top 10 なら `#team-genai-top-10-llm`）
- **会議**: 非会員も参加できる全体のオープン会議に出る（日程は[ミーティングのページ](https://genai.owasp.org/meetings/)に掲載）
- **GitHub**: 誤りの報告や改善の提案を送る

専門知識に自信がなくても、翻訳や事例の提供という形で関われます。プロジェクトの憲章も、各国語へのローカライズの支援を参加方法の一つに挙げています。

## 利用するときの注意点

- **Top 10 は網羅的なチェックリストではない**: 重大なリスクを知るための啓発文書です。10 項目に対応しても、安全が保証されるわけではありません
- **版を確認する**: 更新が速く、サイト内にも旧版のページが残っています
- **製品ディレクトリは推薦リストではない**: プロジェクトには多くのセキュリティ企業がスポンサーとして参加しています。製品選びでは候補を探す地図として使い、評価は自分で行うのが安全です

## まとめ

OWASP GenAI Security Project は、LLM Top 10 を起点に、「何が危ないか」から「どう守り、確かめ、組織で回すか」までを扱うプロジェクトに広がりました。

最初の一歩としては、作っているものに合う Top 10 を 1 つ読み、自分のシステムに当てはまる項目に印を付けるのがおすすめです。手を動かして理解したい人は、FinBot CTF から入ってもよいでしょう。

## 参考リンク

- [OWASP GenAI Security Project 公式サイト](https://genai.owasp.org/)
- [プロジェクトの憲章](https://genai.owasp.org/project-mission-and-charter/)
- [OWASP 本体のプロジェクトページ](https://owasp.org/projects/genai-security)
- [イニシアチブ一覧](https://genai.owasp.org/initiatives/)
- [2026 年 9 月の公式発表](https://genai.owasp.org/2026/09/01/owasp-genai-security-project-unveils-2026-top-10-for-llm-applications-new-agent-control-standard-and-sponsors-as-community-tops-30000-members/)
- [LLM Top 10 の公式リポジトリ](https://github.com/GenAI-Security-Project/GenAI-LLM-Top10)
