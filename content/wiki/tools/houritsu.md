---
title: "houritsu"
description: "日本の全法令を git の履歴にしたデータリポジトリ。法令 1 本が 1 ファイル、改正法 1 本の施行が 1 コミットで、git log が改正履歴、git show が改正の差分になる"
date: 2026-12-16
lastmod: 2026-12-16
aliases: ["houritsu", "houritsu-builder", "法令の git 化", "日本の全法令を git の履歴に", "Kohei-Wada/houritsu"]
related_posts:
  - "/posts/2026/12/houritsu-japanese-laws-git-history/"
tags: ["Git", "法令", "オープンデータ", "リーガルテック", "e-Gov", "Jujutsu"]
---

## 概要

houritsu は、e-Gov 法令検索のデータから日本の法令を Markdown にし、改正の施行ごとにコミットした git リポジトリ（[Kohei-Wada/houritsu](https://github.com/Kohei-Wada/houritsu)）。生成は Rust 製の houritsu-builder（MIT）が毎日行う。日本の改正法は「第三条中『A』を『B』に改める」という置き換えの指示文で書かれ、改正後の条文は頭の中で適用しないと分からないが、施行を「コミット」とみなせば変化が差分として読める。

先行例にはドイツ連邦法を git で管理する bundestag/gesetze や、e-Gov の法令 XML をスナップショットする kissge/elaws-history がある。houritsu は Markdown 化と改正法単位のコミットで「改正履歴として読める」形にした点が違う。

## 詳細

### 法令と git の対応

| 法令の世界 | git |
|---|---|
| 法令 1 本 | `laws/<種別>/<法令IDの先頭3文字>/<e-Gov法令ID>.md`。種別は `act`・`cabinet-order`・`ministerial-ordinance`・`constitution`・`imperial-order`・`rule` の 6 種、先頭 3 文字は公布の元号と年（`415` = 平成 15 年）。メタデータは YAML frontmatter |
| 改正法 1 本の施行 | 1 コミット。複数法令をまとめて改正する場合は同じコミットで一斉に変わる |
| 施行日 | コミット日時（0:00 JST） |
| 施行済み / 公布済み未施行 | `main` / `upcoming` ブランチ |
| 改正法番号・国会の議案 | trailer（`Amendment-Law-Id`・`Enforced`・`Bill`・`Bill-Submitter`・`Bill-Url`） |

ファイル名を題名ではなく法令 ID にしているので、題名が変わってもパスが安定した参照キーになる。

### 読み方

| やりたいこと | コマンド |
|---|---|
| ある法令の改正履歴 | `git log --format='%ad %s' --date=short -- laws/act/415/415AC0000000057.md` |
| 1 つの改正で変わった全法令の差分 | `git show <commit>` |
| 題名から法令ファイルを探す | `git grep -l '^title: "個人情報の保護に関する法律"' -- laws` |
| 特定の条だけの変遷 | `git log -L '/^##*  *第十六条/,/^##*  *第十七条/:<file>'`（見出しの `#` の数を問わない正規表現） |

`git log` で見ると、個人情報保護法が一見無関係な法律（日本学術会議法など）の改正に巻き込まれて書き換わっていることが一目で分かる。

### 1970 年より前の施行日

git はコミット時刻を Unix 時刻で持ち、1970 年より前を扱えない（JST の 1970-01-01 0:00 も UTC では 1969 年なので拒否される）。houritsu では明治期など 1970 年より前の施行日を **1970-01-02** で記録し、本当の日付は `Enforced` trailer と frontmatter に残す。Release で配布される [Jujutsu（jj）](https://jj-vcs.github.io/jj/) 版のリポジトリは本当の日付を持つので、`jj log -r 'author_date(before:"1900-01-01")'` のように日付で絞り込める。

### 使う前に知っておくべき限界

- **履歴は 2015 年頃から**: e-Gov の改正データの収録範囲に依存し、それ以前の改正は入っていない
- **`git blame` は文言が書かれた時期を示さない**: 収録開始前からある行はすべて最初のコミットに帰属する
- **コミット SHA は安定しない**: 毎回全履歴を再構築して force-push する。参照には SHA ではなくファイルパス（法令 ID）・施行日・改正法の番号を使う
- **正本ではない**: 正本は官報で、法的助言でもない。根拠にするなら e-Gov や官報で確認する

条文は著作権法第 13 条により著作権の対象外で、出典は e-Gov 法令検索（PDL1.0）、議案対応には衆議院議案データ（MIT）を使う。作者が権利を持つ部分は CC BY 4.0。

## 関連ページ

- [Git](/blogs/wiki/tools/git/) — houritsu が転用している `git log -L` や trailer、1970 年の制約

## ソース記事

- [日本の全法令を git の履歴にした houritsu — git log で法改正を読む](/blogs/posts/2026/12/houritsu-japanese-laws-git-history/) — 2026-12-15
