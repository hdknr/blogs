---
title: "日本の全法令を git の履歴にした houritsu — git log で法改正を読む"
date: 2026-12-15
lastmod: 2026-12-15
slug: "houritsu-japanese-laws-git-history"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/897#issuecomment-7724062293"
categories: ["ツール/開発環境"]
tags: ["Git", "法令", "オープンデータ", "リーガルテック", "e-Gov", "Jujutsu"]
---

## はじめに

「日本の全法令を git の履歴にした人、発想が完全にエンジニアで好き」という [X の投稿](https://x.com/koder_dev/status/2120094615017799959)が 78 万回以上表示され、話題になりました。元ネタは kohei さんの Zenn 記事「[日本の全法令を git の履歴にしてみた](https://zenn.dev/koheiwada/articles/houritsu-japanese-laws-as-git)」です。リポジトリは [Kohei-Wada/houritsu](https://github.com/Kohei-Wada/houritsu) として公開されています。

発想はシンプルで、**法令 1 本を 1 ファイル、改正法 1 本の施行を 1 コミット**にします。すると `git log` がそのまま改正履歴になり、`git show` で「その改正で条文のどこがどう変わったか」が差分として読めます。

この記事では、houritsu がどう作られているか、どんなコマンドで法令を読めるか、そして使うときに知っておくべき限界を整理します。

## 登場するプロダクトと用語

| 名前 | 何か |
|---|---|
| [houritsu](https://github.com/Kohei-Wada/houritsu) | 日本の法令を git の履歴にしたデータリポジトリ。`main` と `upcoming` の 2 ブランチ |
| [houritsu-builder](https://github.com/Kohei-Wada/houritsu-builder) | houritsu を生成する Rust 製のビルダー（MIT ライセンス） |
| [e-Gov 法令検索](https://laws.e-gov.go.jp/) | デジタル庁が運営する法令データベース。法令 API v2 で本文と改正履歴を取得できる |
| 公布日 / 施行日 | 法令が官報で公にされた日 / 実際に効力を持つ日。houritsu のコミット日時は**施行日** |
| 改正法 | 既存の法令を書き換えるための法律。1 本で多数の法令を同時に改正することがある |
| 官報 | 法令の正本が掲載される国の機関紙。houritsu は正本ではない |
| trailer | git のコミットメッセージ末尾に `Key: value` 形式で付けるメタデータ |

## なぜ git なのか

日本の法令の改正は「第三条中『A』を『B』に改める」のような**置き換えの指示文**として書かれます。改正法を読んでも、改正後の条文がどうなったのかは頭の中で適用しないとわかりません。

ソフトウェアの世界では、この問題は差分（diff）で解決済みです。改正を「パッチ」、施行を「コミット」とみなせば、条文の変化は差分として見えます。

同じ発想の先行例として、ドイツ連邦法を git で管理する [bundestag/gesetze](https://github.com/bundestag/gesetze) や、e-Gov の全法令 XML を定期的にスナップショットする [kissge/elaws-history](https://github.com/kissge/elaws-history) があります。後者は XML の生データなので、改正履歴として読む用途には向きません。houritsu はそこを、Markdown 化と改正法単位のコミットで埋めています。

## 法令の世界と git の対応

![e-Gov 法令 API v2 と衆議院議案データを houritsu-builder が毎日取り込んで houritsu リポジトリを生成する流れと、法令 1 本が Markdown ファイル 1 つ、改正法の施行がコミット 1 つ、施行日がコミット日時、公布済み未施行の改正が upcoming ブランチ、国会の議案が trailer に対応することを示した図](/blogs/images/houritsu-laws-as-git-mapping.png)

主な対応は次のとおりです。

- **ファイル**: `laws/<種別>/<法令IDの先頭3文字>/<e-Gov法令ID>.md`
  - 種別ディレクトリ: `act`（法律）、`cabinet-order`（政令）、`ministerial-ordinance`（省令）、`constitution`（憲法）、`imperial-order`（勅令）、`rule`（規則）の 6 種類
  - 先頭 3 文字: 公布の元号と年。`415` は平成 15 年を表します
  - メタデータ: YAML frontmatter に入ります
- **ファイル名は e-Gov の法令 ID**: 題名が変わっても ID は変わらないので、ファイルパスが安定した参照キーになります
- **コミット**: 改正法 1 本の施行 = 1 コミット。改正法が複数の法令をまとめて書き換える場合、それらは同じコミットで一斉に変更されます
- **コミット日時**: 施行日（0:00 JST）
- **ブランチ**: `main` は施行済み、`upcoming` は公布済みで未施行の改正
- **trailer**: `Amendment-Law-Id`、`Enforced` に加え、国会で成立した法律なら `Bill`（議案）、`Bill-Submitter`（提出者）、`Bill-Url`（衆議院サイトの議案本文）

コミットメッセージは、Zenn の記事では次のような形で紹介されています。

```text
日本学術会議法 施行

改正法令: 令和七年法律第七十号
公布日: 2025-06-18
施行日: 2026-10-01

変更された法令:
- 国家公務員法（昭和二十二年法律第百二十号）
- 日本学術会議法（昭和二十三年法律第百二十一号）（廃止）
...
Bill: 閣法 第217回国会 第36号
Bill-Url: https://www.shugiin.go.jp/internet/itdb_gian.nsf/html/gian/honbun/g21709036.htm
```

## git コマンドで法令を読む

### 改正履歴を一覧する（git log）

個人情報保護法（個人情報の保護に関する法律、平成 15 年法律第 57 号）の改正履歴は、ファイルに対する `git log` で取れます。全法令の履歴を含むので、clone には少し時間がかかります。

```bash
git clone https://github.com/Kohei-Wada/houritsu.git
cd houritsu
git log --format='%ad %s' --date=short -- laws/act/415/415AC0000000057.md
```

Zenn の記事に載っている出力の冒頭はこうです（記事執筆時点のもので、現在の `main` では先頭に 2026-11-02 施行の行が加わっています）。

```text
2026-10-01 日本学術会議法 施行
2026-07-17 防災庁設置法の施行に伴う関係法律の整備等に関する法律 施行
2026-07-17 個人情報の保護に関する法律等の一部を改正する法律 施行
2026-06-24 民法等の一部を改正する法律の施行に伴う関係法律の整備等に関する法律 施行
2026-05-21 民事訴訟法等の一部を改正する法律 施行
...
```

X の投稿で注目されたのはこの点です。個人情報保護法そのものを狙った改正だけでなく、**一見無関係な法律の改正に巻き込まれて書き換わっている**ことが一目でわかります。たとえば「日本学術会議法 施行」のコミットでは、日本学術会議が法人になったことに伴い、個人情報保護法の別表に日本学術会議の行が追加されています。

### 1 つの改正で何が変わったかを見る（git show）

コミットを指定して `git show` すれば、その改正法で変わったすべての法令の差分が出ます。

```bash
git show <commit>
```

Zenn の記事では、2026-07-17 施行の個人情報保護法の改正で、附則の見直し規定が「三年ごとに」から「三年を目途として」に変わった差分が紹介されています。改正法の「〜を〜に改める」を読むより、差分のほうが圧倒的にわかりやすい例です。

なお、後述のとおりコミット SHA は再構築のたびに変わるので、`<commit>` は手元の `git log` で確認してください。

### 法令を題名で探す（git grep）

ファイル名は法令 ID なので、題名から探すときは frontmatter を `git grep` します。

```bash
git grep -l '^title: "個人情報の保護に関する法律"' -- laws
```

### 特定の条だけを追う（git log -L）

`git log -L` で、ある条の範囲だけの変遷を追えます。見出しの深さは章立てによって変わるので、`##*  *`（`#` が 1 個以上、続いて空白が 1 個以上）という `#` の数を問わない正規表現にしています。

```bash
git log -L '/^##*  *第十六条/,/^##*  *第十七条/:laws/act/415/415AC0000000057.md'
```

## 1970 年問題：明治の法令をどうコミットするか

git はコミット時刻を Unix 時刻で持ち、1970 年より前の日付を扱えません。日本時間の 1970-01-01 0:00 は UTC ではまだ 1969 年なので、それすら拒否されます。

```text
$ GIT_AUTHOR_DATE='1969-12-31T12:00:00+0000' GIT_COMMITTER_DATE='1969-12-31T12:00:00+0000' \
    git commit --allow-empty -m test
fatal: invalid date format: 1969-12-31T12:00:00+0000
```

一方、日本の法令には明治期のものもあり、Zenn の記事によると、最古のコミットは e-Gov のデータ上 1872 年 11 月 9 日施行の「改暦ノ布告」です。houritsu では、1970 年より前の施行日の代わりに **1970-01-02** を記録し、本当の日付は `Enforced` trailer と frontmatter に残しています。

さらに README によると、[jj（Jujutsu）](https://jj-vcs.github.io/jj/) 版のリポジトリも Release で配布されており、こちらは 1970 年より前のコミットにも本当の施行日が入っています。Release から `houritsu-jj-<date>.tar.zst`（約 190 MB）を取得して展開すれば、明治期のコミットを日付で絞り込めます。

```bash
jj log -r 'author_date(before:"1900-01-01")'
```

## 使う前に知っておくべき限界

README には限界が丁寧に書かれています。特に重要なものを挙げます。

- **履歴は制定時からではなく、2015 年頃から**: e-Gov の改正データが揃うのが 2015 年頃からです。それ以前の改正は履歴に入っていません。コミット日付の時系列は、立法の動きだけでなく e-Gov の収録範囲も反映しています
- **`git blame` は文言が書かれた時期を示さない**: 収録開始前からあった行は、すべてその法令の最初のコミットに帰属します。「その時点ですでにあった」と読むべきです
- **コミット SHA は安定しない**: 毎回のビルドで履歴全体を再構築して force-push するため、e-Gov 側の修正や遅れて届いたデータで SHA が変わります。法令を参照するときは SHA ではなく、ファイルパス（法令 ID）・施行日・改正法の番号を使うよう案内されています
- **正本ではない**: 条文の文字は変えていないものの、正本は官報です。法的助言でもないので、根拠にするなら e-Gov や官報で確認が必要です

## ライセンス

- 条文は著作権法第 13 条により著作権の対象外で、その機械的な Markdown 化も同様とされています。作者が権利を持つ部分には CC BY 4.0 が適用されます
- 出典は e-Gov 法令検索（PDL1.0）。議案との対応には smartnews-smri の衆議院議案データ（MIT）を使っています
- ビルダーの houritsu-builder は MIT ライセンスです

## まとめ

houritsu がしたのは、「法令 = ファイル」「改正法の施行 = コミット」という対応を置いたことだけです。それだけで、`git log`・`git show`・`git log -L` といった開発者が毎日使う道具を、法令の読解にそのまま転用できることを示しました。改正法の「〜を〜に改める」という指示文を読み解く代わりに、差分を見ればよくなります。

一方で、SHA が安定しない・履歴は 2015 年頃から・正本ではない、といった性質を理解しておかないと誤読につながります。「改正の流れをつかむための便利な窓」として使い、確定的な判断は官報や e-Gov に当たる、という距離感がよさそうです。

## 参考

- [日本の全法令を git の履歴にしてみた（Zenn）](https://zenn.dev/koheiwada/articles/houritsu-japanese-laws-as-git)
- [Kohei-Wada/houritsu](https://github.com/Kohei-Wada/houritsu)
- [Kohei-Wada/houritsu-builder](https://github.com/Kohei-Wada/houritsu-builder)
- [e-Gov 法令検索](https://laws.e-gov.go.jp/)
- [bundestag/gesetze](https://github.com/bundestag/gesetze)
- [kissge/elaws-history](https://github.com/kissge/elaws-history)
