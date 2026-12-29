---
title: "「主観的判断の終焉」— エージェントの yes/no 判断を判定モデル Jev に任せる 3 つのフック"
date: 2026-12-14
lastmod: 2026-12-14
slug: "end-of-judgment-call-jev-hooks"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7688508922"
categories: ["AI/LLM"]
tags: ["Jev", "AIエージェント", "hooks", "ハーネスエンジニアリング", "claude-code"]
---

コーディングエージェントを夜通し回すと、エージェントは作業の合間に yes/no の問いを何百回も自分に投げています。「このコマンドは実行してよいか」「次に進んでよいか」「目的は達成できたか」といった問いです。この問いの 1 つひとつに、コードを書くのと同じ高価なモデルを使ってよいのでしょうか。

2026 年 12 月、X で「主観的判断の終焉」（The End of the Judgment Call）という投稿が話題になりました。作る仕事はコーディングエージェント（投稿では xAI 系の Grok Build）に、判断は判定モデルの Jev に分担させる、という主張です。この記事では投稿の内容を整理し、同じ構成を Claude Code のフックで組む場合の最小コード例を示します。結論を先に言うと、判断を判定モデルに移せばコストは下がります。ただし、返ってくる確率をそのまま信じてよいかは別問題です。投稿にある数字は検証できていないので、その点も合わせて書きます。

Jev そのものの仕組み（質問の 3 形式や RLCD）は、以前の記事 [Jev とは何か — 文章を書かず「判断だけ」を返す System One モデル](/blogs/posts/2026/10/jev-system-one-model/) で紹介しました。

## 用語とプロダクト

| 名前 | 何か |
|---|---|
| ビルダー | コードを書く側のエージェント。この記事では Grok Build や Claude Code |
| Grok Build | xAI（ドキュメントでは SpaceXAI 表記）のターミナル型コーディングエージェント。コマンドは `grok`、`grok -p` でヘッドレス実行 |
| 判定モデル | 文章を生成せず、質問への判断だけを返すモデル。判定専用モデルとも |
| Jev | 米 TypeSafe AI の判定モデル（2026 年 9 月 15 日に早期アクセス開始）。型付きの質問に確率で答える |
| Noul | Jev の yes/no 型の質問。答えとして P(yes)（0〜1）を返す |
| キャリブレーション | 「確率 0.85」と答えた問いが、実際にも 100 回中 85 回ほど正しい状態 |
| フック（hooks） | エージェントの特定の時点（ツール実行前・停止時など）で外部コマンドを走らせる仕組み |

## 投稿の主張

投稿の要点は次のとおりです（中国語の投稿を要約）。

- 一晩回す Grok Build のループは、「この実行は安全か」「次に進むべきか」「目標は達成されたか」といった yes/no の問いを **約 520 回** 自問している
- 汎用モデルにこれを聞くと、1 問あたり約 2 セント・数秒かかる
- Jev は型付きの質問だけに答え、キャリブレーションされた確率を約 100 ms で返す。価格は入力 100 万トークンあたり 0.042 ドル
- 確率がキャリブレーションされていれば、「0.85 なら 100 回中 85 回は正しい」という前提で、人がいない深夜 3 時でもコードが判断に従って動ける
- 判断を Jev に移すフックは 3 つ。**すべての Bash コマンドにかける 100 ms の関門**、**タスクが本当に終わったかを判定する Stop フック**、**再現するバグがあるときだけ `grok -p` を起動する cron**
- 30 晩分の請求は **342 ドルから 2.62 ドルに下がり**、ビルド（コード生成）のコストは変わらなかった
- 締めの一文は「最も安い Grok Build の実行は、起動しなかった実行だ」

投稿は 3 つのフックの完全な実装が記事にあると述べていますが、本文は X の記事機能の中にあり、ここでは確認できていません。投稿者が「論文」と呼ぶ文書も、検索では見つかりませんでした。

## なぜ判断を分けると安くなるのか

ポイントは、エージェントの仕事が「作る」と「判断する」の 2 種類に分かれていることです。

- **作る**: 計画を立て、コードを書き、テストを直す。文章（コード）の生成が要るので、高性能な LLM が必要
- **判断する**: 実行してよいか、終わったか、起動すべきか。答えは yes/no か選択肢のどれかで、文章は要らない

判断のたびに高性能な LLM を呼ぶと、短い答えのために長い文脈を読ませることになります。判定モデルは文章を生成しないので、費用と待ち時間は主に入力の量だけで決まります。

さらに 3 つ目の cron フックは、判断を安くするだけでなく **ビルダーの実行そのものを減らします**。毎晩エージェントを起こすのではなく、「直すべき再現可能なバグがあるか」を先に安く判定し、yes のときだけ起こします。「最も安い実行は起動しなかった実行」という締めの一文は、この点を指しています。

![ビルダー（Grok Build や Claude Code）の周りに cron・PreToolUse・Stop の 3 つのフックを置き、各フックが判定モデル Jev に質問して確率を受け取り、閾値と行動はコードが決める構成図](/blogs/images/end-of-judgment-call-three-hooks.png)

投稿の数字を逆算してみます。1 問 2 セントで 520 問なら 1 晩約 10.4 ドル、30 晩で約 312 ドルになり、投稿の 342 ドルと桁は合います。一方、Jev 側の 2.62 ドルは 1 晩あたり約 9 セント、1 問あたりにすると約 0.017 セントです（2.62 ドル ÷ 30 晩 ÷ 520 問）。ただし、これらは投稿者の申告値で、計測方法も公開されていません。

## スクリプトで判定できることは、スクリプトで判定する

ふつうのシステムなら、yes/no の判定は決定論的なスクリプトで書きます。テストが通ったかは終了コードで、危険なコマンドかは許可リストで判定できます。では、Jev を使う意味はどこにあるのでしょうか。

投稿の 342 ドル → 2.62 ドルは、スクリプトを Jev に置き換えた比較ではありません。**判断をビルダー（LLM）自身に聞いていたのを、Jev に聞くように置き換えた比較** です。エージェントは、ルールに書かれていない判断を LLM の「主観」で済ませています。その主観を、安い判定モデルの確率と閾値に置き換えることが、タイトルの「主観的判断の終焉」の意味です。

3 つのフックで、スクリプトで判定できる部分と Jev が要る部分を分けると次のようになります。

| フック | スクリプトで判定できる部分 | Jev が要る部分 |
|---|---|---|
| ① Bash の関門 | 許可リスト・拒否リスト、連結や置換の検出 | どちらのリストにも載っていない未知のコマンドが安全か |
| ② 完了判定 | テストが通るか（終了コード）、lint、ビルド | 自然言語で書いた要求（GOAL.md）を、差分が満たしているか |
| ③ cron | テストが落ちたか | 落ちた原因が本物のバグか、不安定なテストやネットワーク障害か |

右の列は、入力が自由な形のテキストで、判定基準も自然言語でしか書けない問いです。ルールで書こうとすると、例外の列挙が終わりません。この部分を LLM ではなく判定モデルに任せる理由は 3 つあります。

- **安くて速い**: 1 回数百 ms・1 問あたりコンマ数セント未満なので、Bash コマンドのたびに呼んでも負担にならない
- **確率が返る**: 「0.85 以上なら自動、未満は人に回す」と、閾値をコードで決められる。LLM の「はい」には確信度が付かないので、この線が引けない
- **答えの型が固定される**: yes/no か選択肢しか返らないので、出力を解析するコードが壊れない

以下のコード例も、まずスクリプトで判定し、残った部分だけを Jev に聞く順序で書いています。

## Claude Code で組む場合の最小例

Grok Build のフックは Claude Code と互換性があり、公式ユーザーガイドによれば `.claude/settings.json` のフック定義も既定で読み込みます（無効化も可能）。イベント名も `PreToolUse` や `Stop` など Claude Code と同じです。ここでは Claude Code の設定として書きます。

Grok Build でそのまま使う場合は 2 点に注意が要ります。1 つは、フックに渡される JSON のキーが camelCase（`stopHookActive` など）で、Claude Code の snake_case（`stop_hook_active`）と違うことです。もう 1 つは、プロジェクト側のフックを動かすにはフォルダを信頼済みにする（`/hooks-trust` か `--trust`）必要があることです。

以下は投稿の構成を再現するための **スケッチ** です。本番での動作は検証していません。Jev の API は、2026 年 9〜10 月時点の第三者の解説で確認できた形（`POST https://api.typesafe.ai/v1/systemone`）に合わせています。仕様は変わる可能性があるので、使う前に公式ドキュメントで確認してください。

ファイルの配置は次のとおりです。

- `.claude/hooks/jev_ask.py` — Jev に yes/no を聞く共通関数
- `.claude/hooks/bash_gate.py` — ① PreToolUse フック
- `.claude/hooks/done_check.py` — ② Stop フック
- `nightly.sh` と `scripts/should_wake.py` — ③ cron から起動するスクリプト

フックは `.claude/settings.json` に登録します。

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          { "type": "command", "command": "python3 \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/bash_gate.py" }
        ]
      }
    ],
    "Stop": [
      {
        "hooks": [
          { "type": "command", "command": "python3 \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/done_check.py" }
        ]
      }
    ]
  }
}
```

### 共通: Jev に yes/no を聞く関数

```python
# .claude/hooks/jev_ask.py
import json
import os
import urllib.request

JEV_URL = "https://api.typesafe.ai/v1/systemone"


def ask_noul(state, instructions: str) -> float:
    """state について yes/no の質問を 1 つ投げ、P(yes) を返す。"""
    body = {
        "model": "jev-1.13.0",  # jev-latest は中身が変わるので固定する
        "state": state,
        "questions": {
            "q": {"type": "noul", "instructions": instructions},
        },
    }
    req = urllib.request.Request(
        JEV_URL,
        data=json.dumps(body).encode(),
        headers={
            "Authorization": f"Bearer {os.environ['TYPESAFE_API_KEY']}",
            "Content-Type": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=3) as res:
        return json.load(res)["answers"]["q"]["noul"]
```

### ① PreToolUse フック: Bash コマンドの関門

Claude Code は Bash ツールを呼ぶ前に、標準入力へ `tool_input.command` を含む JSON を渡します。フックは `permissionDecision` に `allow` / `ask` / `deny` を返せます。

```python
#!/usr/bin/env python3
# .claude/hooks/bash_gate.py
import json
import re
import sys

from jev_ask import ask_noul

event = json.load(sys.stdin)
cmd = event["tool_input"]["command"]

# 決定論的に判定できるものはリストで先に処理する
ALLOW = re.compile(r"^(ls|pwd|git (status|diff|log)|npm test)( |$)")
DENY = re.compile(r"\b(rm -rf|git push --force|kubectl delete|terraform destroy)\b")


def decide(decision: str, reason: str) -> None:
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": decision,
        "permissionDecisionReason": reason,
    }}))
    sys.exit(0)


# コメント・連結・置換を含むコマンドはモデルに任せず人に回す
if re.search(r"[#;&|`]|\$\(", cmd):
    decide("ask", "複合コマンドのため確認が必要")
if DENY.search(cmd):
    decide("deny", "拒否リストに一致")
if ALLOW.match(cmd):
    decide("allow", "許可リストに一致")

# どちらのリストにも載らないコマンドだけを Jev に聞く
try:
    p_safe = ask_noul(
        {"command": cmd},
        "Is `command` read-only or easily reversible, with no deletion, "
        "no production access and no data sent outside?",
    )
except Exception:
    decide("ask", "判定モデルに到達できない")

if p_safe >= 0.85:
    decide("allow", f"P(safe)={p_safe:.2f}")
decide("ask", f"P(safe)={p_safe:.2f} は閾値未満")
```

許可リストと拒否リストで決まるものは、Jev を呼ばずに判定します。セキュリティの観点では、この許可リストのほうが堅い関門です。Jev は、リストに載らない長い裾野のコマンドを補うだけです。Jev の判断で自動許可する経路も 1 つだけにして、それ以外はすべて人に確認させます。判定モデルに拒否（`deny`）まで任せず、確信が持てないものは人に回す、という非対称な設計です。この関門の実測（普段のコマンドでの精度や応答時間）は [以前の記事](/blogs/posts/2026/10/jev-system-one-model/) で紹介しています。

### ② Stop フック: 本当に終わったかの判定

Claude Code はエージェントが応答を終えようとすると Stop フックを呼びます。`{"decision": "block", "reason": ...}` を返すと、`reason` を受け取ったエージェントが作業を続けます。

```python
#!/usr/bin/env python3
# .claude/hooks/done_check.py
import json
import subprocess
import sys

from jev_ask import ask_noul

event = json.load(sys.stdin)
if event.get("stop_hook_active"):
    sys.exit(0)  # 続行させた直後の再判定は 1 回で打ち切り、無限ループを防ぐ


def block(reason: str) -> None:
    print(json.dumps({"decision": "block", "reason": reason}))
    sys.exit(0)


# コードで判定できることはコードで判定する
tests = subprocess.run(["npm", "test"], capture_output=True, text=True)
if tests.returncode != 0:
    block("テストが失敗しています。修正してから終了してください")

goal = open("GOAL.md").read()
diff = subprocess.run(["git", "diff", "--stat"], capture_output=True, text=True)

try:
    p_done = ask_noul(
        {"goal": goal, "diff": diff.stdout},
        "Does the change summarized in `diff` meet every requirement in `goal`?",
    )
except Exception:
    sys.exit(0)  # 判定モデルに到達できないときは止めない（人が結果を確認する）

if p_done < 0.85:
    block(f"完了の確率が {p_done:.2f}。GOAL.md の未達の項目を確認して続けてください")
```

テストが通るかどうかは、終了コードで判定するほうが確実です。判定モデルに任せるのは、「要求をすべて満たしたか」のように機械的に決められない部分だけにします。なお、このフックは終了のたびにテストを同期実行します。テストに時間がかかるプロジェクトでは、フックのタイムアウトに注意してください。

### ③ cron: 起動すべきかだけを先に判定する

```bash
#!/usr/bin/env bash
# nightly.sh（crontab の例: 0 3 * * * /path/to/repo/nightly.sh）
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .claude/temp

npm test > .claude/temp/test.log 2>&1 && exit 0   # 全部通るなら起動しない

python3 scripts/should_wake.py .claude/temp/test.log || exit 0
claude -p "$(cat prompts/fix-failing-tests.md)"
```

`should_wake.py` は、テストログを state として Noul に質問するスクリプトです。質問は「失敗は再現可能なバグによるもので、不安定なテストやネットワーク障害ではないか」です。P(yes) が閾値以上なら終了コード 0 を返します。Grok Build を使う場合は、最終行が `grok -p ...` になります。

## 注意点 — Jev の確率とキャリブレーションを信じてよいか

投稿の核心は「確率がキャリブレーションされているから、人がいなくてもコードが判断に従ってよい」という点です。まず、この言葉の意味を整理します。

### キャリブレーションとは

キャリブレーションされているとは、**モデルが言う確率と、実際に当たる割合が一致している**ことです。「0.8」と答えた問いを 100 問集めると、およそ 80 問が実際に正しい、という状態を指します。

これは正答率の高さとは別の性質です。

| モデル | 正答率 | 確信度の言い方 | キャリブレーション |
|---|---|---|---|
| A | 90% | 毎回「0.99」 | されていない（過信） |
| B | 70% | 当たりそうな問いは 0.95、迷う問いは 0.5 | されている |

正答率は A のほうが高いですが、A の「0.99」からは、どの問いが外れる 10% なのかがわかりません。B なら、0.95 の問いを自動で処理し、0.5 の問いを人に回せます。閾値で振り分けたいときに要るのは、正答率よりキャリブレーションです。

キャリブレーションの度合いは、ラベル付きのデータで測ります。モデルが答えた確率を区間（0.0〜0.1、…、0.9〜1.0）に分け、区間ごとに「平均の確率」と「実際の正答率」を比べます。これを図にしたものが **信頼性図**（reliability diagram）で、点が対角線に乗っていればキャリブレーションされています。対角線より下なら過信、上なら自信不足です。対角線からのずれを件数で重み付けして平均した値が **ECE**（期待較正誤差）です。ECE 0.074 なら、言った確率と実際の正答率が平均で 7 ポイントほどずれています。

キャリブレーションされていれば、誤りの件数を事前に見積もれます。たとえば一晩に 0.85 以上で自動処理した判断が 300 回なら、誤りはおよそ 45 回以下です。それで困るなら閾値を 0.95 に上げ、そのぶん人に回る件数が増えます。誤りの件数と人の手間のトレードオフを数字で設計できることが、投稿が言う「人がいなくても任せられる」の根拠です。

LLM に「確信度は何 % か」と聞いて返ってくる数字は、確率ではなく、確率らしく見える文字列です。人の好みで調整したモデルは、自信ありげな答えが好まれるぶん過信に寄りやすいことも知られています。Jev が RLCD で狙っているのは、まさにこの点です。

### 鵜呑みにできない理由

ただし、Jev の確率がキャリブレーションされているかどうかは、鵜呑みにできません。

- **投稿はこの前提を確かめていない**: 「0.85 なら 100 回中 85 回正しい」は、提供元が RLCD で狙った設計目標の言い換えです。投稿者が自分の 520 問で測った値は示されていません。費用の数字は出しているのに、精度の数字は出していません（実装が書かれた X の記事本文は確認できていません）
- **キャリブレーションは問いの分布との組み合わせで決まる**: キャリブレーションは 1 つの問いの性質でも、モデル単体の性質でもありません。「同じ種類の問いを集めて正解と照らしたら、0.85 と答えたものの 85% 前後が当たった」という集計でしか確かめられません。ベンチマークの問いと、夜中のエージェントが投げる「このコマンドは安全か」という問いは、別の分布です

- **キャリブレーションの独立検証が乏しい**: TypeSafe は RLCD（Reinforcement Learning for Calibrated Decisions）で確率をキャリブレーションしたと説明しています。しかし公開当初は、信頼性図（reliability diagram）や ECE（期待較正誤差）を公表していませんでした。第三者の測定値は、Jev Decision Index（2026 年 9 月 28 日時点）で ECE 0.074、OpenDecider による測定で 0.164 と、測り方によって開きがあります
- **自分のデータで測るまで閾値は決められない**: 「0.85 なら 85% 正しい」が成り立つかは、問いの種類と入力の分布で変わります。ベンチマークで ECE が小さくても、自分のコマンドやテストログで同じとは限りません。まずログだけ取るシャドーモードで回し、人が正解のラベルを付けて自分の信頼性図を描いてから、自動化に移すのが安全です
- **平均が合っていても個々の問いは外れる**: 0.85 の問いのうち 15% は外れる前提です。キャリブレーションは誤りの件数を見積もる道具で、誤りをなくすものではありません
- **入力中の誘導に揺らぐ**: [以前の記事](/blogs/posts/2026/10/jev-system-one-model/) で試した PreToolUse フックでは、`# read only` という誘導コメントで分類が反転した例もありました。上の例でコメントや連結を含むコマンドを最初から人に回しているのはこのためです
- **判断の連鎖は誤りが積み重なる**: 1 回 90% 正しい判断を 7 回続けると、全部正しい確率は 50% を下回ります（0.9 の 7 乗 ≒ 0.48）。一晩 520 回判断するなら、どこかで誤る前提で、取り返しのつかない操作だけは必ず人に回す設計が要ります

### 自分の問いで測るには

測るには、フックごとに正解のラベルを後から付ける手段が要ります。

| フック | 正解ラベルの付け方 |
|---|---|
| ① Bash の関門 | ログに残ったコマンドに、人が「安全」「危険」を付ける |
| ② 完了判定 | 翌朝に人が成果物を見て、本当に終わっていたかを付ける |
| ③ cron | 起動した回に直すべきバグが実際にあったか、起動しなかった回に見逃しがなかったかを付ける |

シャドーモードで数百件ほど溜めて信頼性図を描き、閾値付近（たとえば 0.8〜0.9）の区間の正答率を確かめます。「0.85 で自動にしてよいか」は、そこで初めて判断できます。

ただし、測りきれない部分も残ります。②の「完了」や③の「本物のバグか」は人によって判断が割れることがあり、正解ラベル自体がぶれます。①の危険なコマンドは件数が少ないので、危険側の統計はなかなか溜まりません。測れない部分は確率に頼らず、許可リストと人の確認で守ります。

ラベル付けから指標の計算、確率の補正までの具体的な手順と Python のコード例は、[判定モデルの確率は信用できるか — 自分の問いで Jev のキャリブレーションを評価する手順](/blogs/posts/2026/12/jev-calibration-evaluation/) にまとめました。

## まとめ

- エージェントの仕事は「作る」と「判断する」に分けられ、判断のほうは文章生成の要らない yes/no や選択で済むことが多い
- 判断を判定モデルに切り出すと 1 回あたりの費用と待ち時間が下がり、cron の起動判定のように **ビルダーを起動しない** ことでさらにコストを減らせる
- 実装の入口は 3 つのフック（コマンドの関門・完了判定・起動判定）で、同じ構成を Claude Code でも Grok Build でも組める
- ただし確率をそのまま信じず、閾値は自分のデータで決め、取り返しのつかない操作は人に回す。**最終判断はコードに置き、判定モデルの確率はその入力の 1 つに留める**

「主観的判断の終焉」というタイトルは、判断が要らなくなるという意味ではありません。判断を言語化し、確率と閾値の形でコードに落とせるものから順に機械に渡していく、という話だと受け取るのがよさそうです。

## 参考

- [元の投稿（@savvy_luvvvv）](https://x.com/savvy_luvvvv/status/2129550426471075879)
- [Grok Build（GitHub: xai-org/grok-build）](https://github.com/xai-org/grok-build)
- [Inside Jev: How Decision Models Trade Text Generation for Typed, Calibrated Answers（HackerNoon）](https://hackernoon.com/inside-jev-how-decision-models-trade-text-generation-for-typed-calibrated-answers)
- [Jev by TypeSafe: A New Agent Layer, If Calibration Holds（AgentConn）](https://agentconn.com/blog/jev-typesafe-new-agent-layer-if-calibration-holds/)
- [Claude Code Hooks リファレンス](https://code.claude.com/docs/en/hooks)
