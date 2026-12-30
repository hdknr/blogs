---
title: "Zensical とは — Material for MkDocs の後継を、既存の mkdocs.yml でビルドして確かめた"
date: 2026-12-25
lastmod: 2026-12-25
slug: "zensical-mkdocs-successor"
draft: false
description: "Material for MkDocs の後継 Zensical 0.1.8 を検証。既存の mkdocs.yml のままビルドできるか、hooks や未対応プラグインの扱い、500 ページでのビルド時間、移行の進め方をまとめました。"
categories: ["ツール/開発環境"]
tags: ["Zensical", "MkDocs", "Markdown", "rust", "OSS"]
---

## はじめに

MkDocs でドキュメントサイトを作っている人の多くは、テーマに Material for MkDocs を使っているはずです。その Material for MkDocs は、**2027 年 5 月 5 日に保守が終わります**。開発チームが後継として作っているのが **Zensical** です。

Zensical は 2026 年 11 月 5 日に 0.1.0 が出て、アルファ版からベータ版に進みました。以前[要求仕様書作成ループの記事](/blogs/posts/2026/10/requirements-spec-loop/)で、CSV の表を埋め込む `table-reader` プラグインも含めて移れる見込みだとしたうえで、「アルファ版を抜けた時点で、実際にビルドして移行を判断する」と書きました。この記事で実際に試します。

先に結論を書きます。

- 既存の `mkdocs.yml` は、小さな検証用サイトでは書き換えずにビルドできた
- 500 ページのサイトで、全体のビルド時間は MkDocs の約半分だった。1 ページだけ直したときの再ビルドは、毎回全体を作り直す MkDocs の約 10 分の 1 で済んだ
- **`hooks` と未対応プラグインは、警告なしに無視される。** ビルドが成功しても、移行できたとは限らない

## 登場するプロダクトと用語

| 名前 | 何か |
| --- | --- |
| MkDocs | Markdown からドキュメントサイトを作る Python 製の静的サイトジェネレーター。設定は `mkdocs.yml` |
| Material for MkDocs | MkDocs の定番テーマ。検索やタグなどのプラグインも含む |
| Zensical | Material for MkDocs の開発チームによる新しい静的サイトジェネレーター。Rust と Python で書かれ、MIT ライセンス |
| ZRX | Zensical の土台になっている差分ビルドのエンジン。変更の影響を受ける部分だけを作り直す |
| Zensical Studio | VS Code などで使う執筆支援ツール。本体とは別の製品で、無料版と有料版がある（ソースは非公開） |
| Zensical Spark | 組織向けの有料メンバーシップ。移行の相談やサポートを受けられる |

| 用語 | 意味 |
| --- | --- |
| 静的サイトジェネレーター | Markdown などの元ファイルから、配信するだけで動く HTML 一式を作るツール |
| フック（`hooks`） | MkDocs のビルド途中に、自作の Python 関数を割り込ませる仕組み |
| strict モード | 警告が 1 つでもあればビルドを失敗させる設定。CI でリンク切れを止めるのに使う |

## なぜ Material for MkDocs の後継が必要になったのか

きっかけは 2 つあります。

**1 つ目は、MkDocs 1.x の開発が止まっていることです。** 開発チームは [Zensical の発表記事](https://squidfunk.github.io/mkdocs-material/blog/2025/11/05/zensical/)で、MkDocs は 2024 年 8 月から保守されていないと説明しています。限界が設計そのものに根ざしていて、乗り越えられなかったとも述べています。

**2 つ目は、MkDocs 2.0 に Material が載らないことです。** Material の開発チームの[解説](https://squidfunk.github.io/mkdocs-material/blog/2026/02/18/mkdocs-2.0/)によると、プレリリース中の MkDocs 2.0 は次の点で 1.x と互換性がありません。

- プラグインの仕組みがない
- 設定が YAML から TOML に変わる
- 既存プロジェクトの移行手段が用意されていない

これは Zensical を作っている側の説明なので、その立場は割り引いて読む必要があります。

Material for MkDocs の今後は次のとおりです。

| 時期 | 出来事 |
| --- | --- |
| 2025 年 11 月 5 日 | Zensical を発表 |
| 2026 年 11 月 5 日 | Zensical 0.1.0 を公開。Material の保守は当初この日までの予定だった |
| 2027 年 5 月 5 日 | 延長後の保守終了日。重大なバグとセキュリティの修正もここまで |

発表記事によると、保守が終わっても、インストール済みの Material や公開済みのサイトは引き続き使えます。止まるのは修正の提供です。

## Zensical の成熟度：0.1 系はベータ版

[0.1.0 のリリースノート](https://github.com/zensical/zensical/releases/tag/v0.1.0)には、**3 か月のベータ期間に入り、順調なら安定版に移る**とあります。本番でも安定して動く見込みだとも書かれています。

その後もほぼ毎週リリースがあり、2026 年 12 月 24 日時点の最新は 0.1.8 です。0.x のあいだは公開 API が変わる可能性があるので、CI ではバージョンを固定しておくのが安全です。

## Zensical のインストールと新規サイトの作成

Python の仮想環境に入れます。

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install zensical
```

雛形を作り、プレビューし、ビルドします。

```bash
zensical new .      # 雛形を作る
zensical serve      # http://localhost:8000 でプレビュー
zensical build      # site/ に出力
```

`zensical new` は `zensical.toml`、`docs/` の見本 2 ページ、GitHub Pages に公開する GitHub Actions のワークフローを作ります。必須の設定は `site_name` だけです。

```toml
[project]
site_name = "My site"
site_url = "https://example.com/"

[project.theme]
language = "ja"
```

`site_url` は必須ではありませんが、ページ遷移の高速化（instant navigation）などの前提になるので、入れておくことが勧められています。

## 既存の MkDocs プロジェクトをビルドする

Zensical は `mkdocs.yml` をそのまま読みます。`zensical.toml` への書き換えは必須ではありません。MkDocs を入れている仮想環境で実行します。

```bash
pip install zensical
zensical build --clean
```

見た目は `modern` と `classic` の 2 種類から選べます。Material の見た目を保ちたいときは `classic` を指定します。

```yaml
theme:
  name: material
  variant: classic
```

### 検証：何が動き、何が黙って消えるか

検証用に、CSV の表、Mermaid の図、自作フック、未対応プラグイン、リンク切れを 1 つずつ入れた小さなサイトを作り、Zensical 0.1.8 でビルドしました。

| 入れたもの | 結果 |
| --- | --- |
| `table-reader` で CSV を表にする | HTML の表として出力された |
| Mermaid の図 | 図の要素が HTML に出力された（ブラウザでの描画は未確認） |
| 存在しないページへのリンク | 行と列の位置つきで警告が出た |
| `hooks` に書いた自作の Python | **警告なしに無視された** |
| `open-in-new-tab` プラグイン（未対応） | **警告なしに無視された** |

注意したいのは下の 2 つです。検証に使ったフックは、文字列を置き換えるだけのものです。MkDocs 1.6.1 では実行されましたが、Zensical では置き換え前の文字列がそのまま公開用の HTML に残りました。それでもビルドは終了コード 0 で成功します。

`--strict` を付けると、リンク切れの警告でビルドは失敗しました。ただし、フックやプラグインが無視されたことは警告として出ないので、`--strict` でも見つけられません。[公式ドキュメント](https://zensical.org/docs/compatibility/mkdocs/plugins/)にも、未対応プラグインの設定は黙って無視すると明記されています。

### Zensical が対応している MkDocs プラグイン

Zensical は MkDocs のプラグインを読み込んで動かすのではなく、**よく使われるものを自前で作り直して**います。[対応表](https://zensical.org/docs/compatibility/mkdocs/plugins/)から主なものを抜き出します。

| 状況 | プラグイン |
| --- | --- |
| 対応 | `search`、`blog`、`tags`、`social`、`privacy`、`redirects`、`mkdocstrings`、`macros`、`table-reader`、`include-markdown`、`awesome-nav`、`literate-nav`、`mike`、`minify`、`rss` |
| 未対応（予定あり） | `git-committers` |
| 未対応 | `gen-files`、`open-in-new-tab`、公式の対応表に載っていないもの全般 |

`autorefs` や `glightbox` など、ここに挙げていない対応済みプラグインも多くあります。未対応の 2 つには、公式が代わりの方法を示しています。`gen-files` は `autoapi` や `api-autonav`、またはビルドとは別に走らせるスクリプト、`open-in-new-tab` は同じ JavaScript を `extra_javascript` に足す方法です。

対応済みでも、挙動が違うことがあります。たとえば `macros` は変数などの状態をページごとに初期化するので、ページをまたいで数えるカウンターは動きません。使っているプラグインの「Differences」の欄は、移行前に読んでおくと安全です。

### コマンドとテンプレートの違い

`build` と `serve` は同じ名前で使えますが、次のものはありません。

| MkDocs | Zensical での代わり |
| --- | --- |
| `mkdocs gh-deploy` | GitHub Actions などで公開する |
| `mkdocs build --site-dir` | 設定ファイルの `site_dir` |
| `mkdocs build --theme` | 設定ファイルの `theme.variant` |
| `mkdocs get-deps` | `pyproject.toml` に依存を書く |

テンプレートを上書きしている場合は、テンプレートエンジンが Jinja から MiniJinja に変わる点も確認が必要です。大部分は互換ですが、テンプレートから任意の Python 関数は呼べません。

## MkDocs と Zensical のビルド時間を比較する

見出し・コード・表を含む 500 ページのサイトを機械的に作り、3 回ずつ測った中央値です（Apple M4、Python 3.14.3、MkDocs 1.6.1 + Material 9.8.3、Zensical 0.1.8）。

| 操作 | 時間 |
| --- | --- |
| MkDocs で全体をビルド | 4.92 秒 |
| Zensical で全体をビルド（`--clean`） | 2.38 秒 |
| Zensical で 1 ページだけ直して再ビルド | 0.45 秒 |

1 ページだけ直したときの差に効いているのは、差分ビルドです。MkDocs の `build` は、既定では 1 ページの修正でも全体を作り直しますが、Zensical はキャッシュを使って変わった分だけを処理します。

この数字は、同じ形のページを並べた、プラグインの少ないサイトのものです。実際の比率はサイトによって変わります。また、公式は CI でのキャッシュ利用をまだ勧めておらず、雛形のワークフローも `zensical build --clean` を使います。**差分ビルドの恩恵を受けるのは、主に手元での執筆中**です。バージョンを上げた後などに出力がおかしいときは、`--clean` を付けて作り直します。

## MkDocs から Zensical への移行手順

MkDocs と Zensical は同じ `mkdocs.yml` を読めるので、並べて比べられます。私なら次の順で進めます。

1. 本番の MkDocs は変えずに、`mkdocs` と `mkdocs-material`、プラグインのバージョンを固定する
2. `mkdocs.yml` の `plugins` と `hooks` を書き出し、対応表と 1 つずつ照らし合わせる。**ビルドの成否では判断しない**
3. `hooks` があれば、変数やマクロで済むものは `macros` に、それ以外はビルドの前後に走らせるスクリプトに出す
4. 両方でビルドし、代表的なページ、ナビゲーション、検索、上書きしたテンプレートを見比べる
5. 問題がなければ、手元と CI のコマンドを `zensical` に替える
6. `zensical.toml` への書き換えは急がない。`mkdocs.yml` のままなら、いつでも MkDocs に戻せる

## いま Zensical に移行すべきか

| 状況 | 勧めること |
| --- | --- |
| 新しくサイトを作る | Zensical で始める。保守終了が決まっている Material を新規に選ぶ理由は少ない |
| 既存サイトで、プラグインがすべて対応済み | いま並行ビルドを始め、差がなければ切り替える |
| `hooks` や未対応プラグインに頼っている | 代わりの手段を先に決める。期限の目安は 2027 年 5 月 5 日 |
| 安定版でないと採用できない | 安定版を待つ。待つあいだに、プラグインの棚卸しと並行ビルドまでは済ませられる |

以前の記事で気にしていた `table-reader` による CSV の埋め込みは、今回の検証で問題なく動きました。残る確認は、実際のサイトで使っているプラグインと検索の使い勝手です。日本語の検索精度は今回試していないので、移行前に自分のサイトの言葉で検索してみてください。

## まとめ

- Material for MkDocs の保守は 2027 年 5 月 5 日で終わり、同じチームの後継が Zensical
- 0.1.0 でベータ版に入り、既存の `mkdocs.yml` をそのまま読める
- 執筆中の再ビルドが速い。今回の 500 ページのサイトでは 1 ページ直した後の `zensical build` が 0.45 秒で終わった
- `hooks` と未対応プラグインは黙って無視されるので、移行の判断は対応表との照合と、出力の見比べで行う

## 参考

- [Zensical 公式ドキュメント](https://zensical.org/docs/)
- [Migrate from MkDocs](https://zensical.org/docs/compatibility/mkdocs/migration/)
- [MkDocs plugins（対応表）](https://zensical.org/docs/compatibility/mkdocs/plugins/)
- [Zensical の近況（2026 年 11 月更新）](https://zensical.org/upcoming-changes/)
- [Material for MkDocs の保守終了の告知](https://github.com/squidfunk/mkdocs-material/issues/8523)
- [zensical/zensical（GitHub）](https://github.com/zensical/zensical)
