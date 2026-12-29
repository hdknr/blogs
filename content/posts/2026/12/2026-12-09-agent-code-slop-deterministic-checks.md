---
title: "AI が書くコードを「スロップ」にしない — 決定論的な制約と検証をコードベースに組み込む"
date: 2026-12-09
lastmod: 2026-12-09
slug: "agent-code-slop-deterministic-checks"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/897#issuecomment-7542272561"
categories: ["AI/LLM"]
tags: ["AIエージェント", "ハーネスエンジニアリング", "ESLint", "静的解析", "コードレビュー"]
---

## はじめに

AI エージェントが何百ものプルリクエストを出すようになると、人がすべてのコードを読んでレビューすることはできません。品質を保つには何に投資すればよいのでしょうか。答えは、ルールファイルに文章を書き足すことではなく、lint・型・検証といった**決定論的なチェックをコードベースに組み込む**ことです。

この答えは、WOLF（[@FXWOLF2](https://x.com/FXWOLF2/status/2129887029534286015)）さんの投稿で紹介されていました。YouTube チャンネル「AI Engineer」の講演動画 2 本を Claude Code に見せたところ、自分の環境で直すべき点が 6 か所見つかった、という投稿です。そのうち 1 本目の講演の要点は、次のようにまとめられていました。

> 厳格なアーキテクチャ設計や Lint ルールなどの決定論的制約と、実行時検証・形式検証を組み合わせた検証基盤を、コードベース自体に組み込むべき

その 1 本目が、Lauren Tan（[@poteto](https://x.com/poteto)）さんの講演「[All Code Is Slop (Except Mine)](https://www.youtube.com/watch?v=O_zcc6Xl12g)」です。2 本目の Lydia Hallie さん（Anthropic）の講演「[Rethinking Claude Code Best Practices](https://www.youtube.com/watch?v=vlfCjWuv4es)」は、この記事では扱いません。

この記事では、まず講演の内容を整理します。そのうえで、講演の考え方を手元のリポジトリに当てはめる例として、3 つのルールを実際に動かして確かめます。講演の内容は、公開されている動画と、有志が公開している文字起こし（機械による書き起こしで、聞き取りの誤りを含みます）をもとにまとめています。

記事の構成は次のとおりです。

1. 講演の背景と数字
2. コードベースはエージェントの「記憶」になる
3. 信頼の逆ピラミッド — どの層に投資するか
4. コメントを禁止し、正したことを決定論的なチェックに変える
5. コードではなく検証の証拠をレビューする
6. 悪いループを自動化しない
7. 自分のリポジトリで試す — ESLint と dependency-cruiser で 3 つのルールを作る

## 登場する用語

| 用語 | 意味 |
|---|---|
| スロップ（slop） | 質の低い、量だけ多い生成物。ここでは AI が書いた雑なコードのこと |
| 決定論的なチェック | 同じ入力なら毎回同じ結果になる検査。lint・型検査・テストなど。LLM の判断と違い、結果がぶれない |
| 実行時検証 | エージェント自身にアプリを動かさせて、動作を確かめさせること |
| 形式検証 | 仕様を数学的に書き、機械に網羅的に確かめさせる手法。TLA+ のモデル検査や Lean の証明など |
| 性質ベーステスト | 「どんな入力でもこの性質が成り立つ」という形でテストを書き、入力を自動生成して反例を探すテスト |
| Skill | Claude Code や Cursor などのエージェントに読ませる、作業手順や知識をまとめたファイル |
| ファジング | ランダムな入力や操作を大量に与えて、クラッシュや異常を探すテスト |
| ソフトウェア工場 | エージェントがコードを書き、検証し、マージするまでを自動で回す仕組みの比喩 |
| 内側のループ・外側のループ | 内側は「エージェントが 1 つの変更を書いて検証する」繰り返し。外側はそれを大量に起動して回す仕組み |

## 講演の背景 — 月 3,000 件の PR でも差し戻しは 0.5%

Lauren Tan さんは「Potato」の愛称でも知られ、React のコアチームや Cursor を経ています。講演時点では SpaceXSI（xAI）で、Grok Bot というデスクトップアプリ（Electron 製）を開発しています。講演は 2026 年 11 月に AI Engineer のカンファレンスで行われました。

講演で挙げられた数字は次のとおりです。

- Tan さん自身が、講演の前月に約 3,000 件のプルリクエストを本番に出した
- 以前は同僚からのレビュー依頼が 3 件ほどだったのが、今は 300 件ほどになった
- チーム全体では 11,000 件のプルリクエストを本番に出し、安定版をほぼ毎日リリースしている
- 10 月には約 227 人が、少なくとも 1 件のプルリクエストを出した
- それでも差し戻し（revert）されたプルリクエストの割合は約 0.5% で安定している
- アプリの起動・入力・チャットの切り替えは、リリース当初より速くなった

ここに至るまでには 6 か月かかったそうです。量が爆発しても品質が落ちず、むしろ上がっている、というのが講演の出発点です。Tan さんは、エンジニアの仕事は「生産性を大きく上げながら、コードの品質を保つか、さらに上げること」になったと言います。鍵は「信頼」です。ただし盲目的に信頼するのではありません。エージェントが正しいことをすると信頼できるように、**エージェントの環境に投資する**、というのが Tan さんの主張です。

## コードベースは AI エージェントの「記憶」になる

エージェントは入力をもとに出力を作ります。そして、エージェントにとって最大の入力はコードベースそのものです。

そのため、コードベースにある回避策・アンチパターン・非推奨のコード・技術的負債は、次のエージェントにそのまま真似されます。それが「このコードベースで確立されたやり方」に見えるからです。Tan さんはこれを庭にたとえ、雑草や害虫は気づいたときにはもう庭じゅうに広がっている、と表現しています。

だから、エージェントがいつも正しいものを真似するように、**コードベースをできるだけきれいに保つ**ことが大切です。制約やガードレールは、エージェントが書く新しいコードがその周りに育つ「土台」になります。Tan さんはこれを「有機的なアーキテクチャ（organic architecture）」と呼んでいます。

### 例 1: 誤用しやすい API は禁止する

Grok Bot のために作ったクライアントフレームワーク Dune（Tan さんいわく「Electron アプリ版の Next.js」のようなもの）には、デスクトップアプリ開発で学んだ教訓が制約として組み込まれています。

その 1 つが「**正しく使うのに微妙な判断が要るものは、使えなくする**」という方針です。代表例が React の `useEffect` です。正しい使いどころはあるものの誤用されやすく、エージェントもうまく扱えません。そこで、`useEffect` はフレームワークの一部の API の中でしか使えないようにしました。こうすると、この問題はコードレビューで見つけるものではなく、そもそも起きないものになります（後半で ESLint を使って再現します）。

### 例 2: ディレクトリ構成で文脈を伝える

Cursor（これも Electron アプリ）では、レンダラー（画面側）のコードがメインプロセスのコードを import してしまい、処理の詰まりや画面のカクつきを起こすことがよくあったそうです。

そこで新しいアプリでは、メインプロセスとレンダラーのコードを 2 つのトップレベルのディレクトリに分けました。そして、その間の import を依存関係グラフの解析ツールで禁止しています。設定は簡単ですが、レビューで気にすることが 1 つ減ります（後半で dependency-cruiser を使って再現します）。

## 信頼の逆ピラミッド — どの層に投資するか

Tan さんは、エージェントの環境のどこに時間をかけるかを、逆さまのピラミッドで説明しています。上の層ほど厚く投資し、下の層は薄く保ちます。

![エージェントの環境に投資する順番を示した逆ピラミッドの図。上から、コードそのもの（API 設計とアーキテクチャ）、lint・型・テスト、実行時と形式の検証、ルールや Skill などの文章の 4 層で、上の 2 層が決定論的な制約。エージェントを正したら上の層へ移すことを矢印で示している](/blogs/images/agent-code-slop-trust-pyramid.png)

| 層 | 中身 | 役割 |
|---|---|---|
| 1. コードそのもの | API 設計、アーキテクチャ、リファクタリング | 誤用できない形にして、問題をなくす |
| 2. lint・型・コンパイラ・テスト | lint、型システム、コンパイラ、各種テスト | 違反を機械で止める |
| 3. 検証（実行時・形式） | 実行時検証、形式検証 | バグを探し、守りたい性質や不変条件を確かめる。エージェントが意図を理解したかも確かめる |
| 4. 文章 | ルール、Skill、AGENTS.md など | 判断が要るものだけを書く |

上の 2 層は決定論的です。この 2 つを組み合わせると、エージェントが取れる行動の幅を狭め、特に指示しなくても正しいことをするように仕向けられます。

ポイントは、**エージェントを正すときに、ルールファイルに 1 行足すのではなく、決定論的なチェックにできないかを考える**ことです。コードになっていれば、毎回同じように再現でき、そのぶん信頼できます。

同じ層を「1 回あたりの検証コスト」の順に並べ直し、ファジングやプロパティベーステストの例を加えた続編が [AI エージェント時代は検証がボトルネック — 型・lint・ファジング・形式検証で「Verification at scale」を組む](/blogs/posts/2026/12/verification-at-scale-layers/) です。

## コメントを禁止し、エージェントへの修正を lint ルールに変える

講演で意外だったのは、エージェントが書く文章（ドキュメント、コードコメント、ルール、Skill）の扱いです。結論から言うと、Tan さんのチームはコードコメントの 99% を禁止しています。

エージェントは、何かを**しない**ことを正当化するためにコメントを書きます。また、小さな修正を受けたときに、それを二度と破れない絶対のルールとして書き残しがちです。

Cursor での例が紹介されています。エージェントは `setTimeout`・`requestAnimationFrame`・`requestIdleCallback` といったタイマーを好んで使いました。VS Code の命令的なスタイルと React の宣言的なスタイルの衝突を、その場しのぎで埋めるためです。そして「なぜこの回避策で問題ないか」を説明するコメントをたくさん書きました。気づけばタイマーがあちこちに広がり、タイマーの生成と破棄が増えてガベージコレクションが頻発し、アプリが重くなったそうです。

そこで Grok Bot では、**コメントの 99% を禁止**しました。理由は次のとおりです。

- コメントはすぐに古くなる
- 人はそもそもあまりコメントを読まない
- エージェントに「正しいことをしなくてよい言い訳」を与えてしまう
- そして何より、**コメントは強制できない**。次のエージェントに何かを禁じるつもりで書いても、信頼できる仕組みにはならない

代わりに、lint ルールを作り、分かりやすいエラーメッセージで「その場しのぎではなく根本原因を直すように」エージェントに伝えます。チームの原則は次のとおりです。

> エージェントを正すたびに、それを決定論的なチェックに変える。あるいは、より良い API 設計やアーキテクチャで、その問題をコードから根こそぎなくせないかを考える。

これを繰り返すと、レビューで気をつけることが減っていきます。やがてレビューで見るものがほとんどなくなり、プルリクエストの大半をエージェントにマージさせられるようになる、というのが Tan さんの経験です。

## コードではなく検証の証拠をレビューする

コードを読む代わりに使われるのが検証です。Tan さんのチームのコードレビューは、**検証の証拠（動画やスクリーンショットなど）を見ること**にまで縮んだといいます。

### 実行時検証

いちばん基本は、エージェントに自分でコードを動かさせることです。Chrome DevTools Protocol のような、人の開発者と同じデバッグ用の道具を使わせます。

その際に使うのが「フィーチャーマップ」です。アプリにある機能を、ユーザーから見た形で一覧にしたスナップショットで、「左のサイドバーのあれ」と言ってもエージェントが推測せずに済む、共通の語彙になります。また、エージェントが毎回使い回せる専用の CLI と、アプリを操作するためのドライバーを用意しています。これでトークンの消費を減らし、CLI そのものもテストできるようにしています。

### 形式検証と性質ベーステスト

最近は形式検証も試しています。

- **TLA+** で、複数の端末・プラットフォームにまたがる通知のような、主要なユーザーフローをモデル検査する
- **Lean** で、自前で書いたリストの仮想化ライブラリについて、ちらつきやガタつきが起きないことを証明する
- UI に対して**性質ベーステスト**を行う。オープンソースのツール [Bombadil](https://github.com/antithesishq/bombadil)（Antithesis 社）で、アプリを探索しながら規則の破れを探す

形式検証ですでにいくつもバグが見つかっていますが、Tan さんは「銀の弾丸ではない」とし、エージェントの環境の 1 つの層として扱っています。

また、Tan さんの Skill 集 [pstack](https://github.com/cursor/plugins/tree/main/pstack) には、状態遷移図をユーザーの視点で描く `statechart` という Skill があります。動画やスクリーンショットと並べて見ると、レビューしやすいそうです。pstack については「[PStack と TLA+ で始める AI 時代の形式検証](/blogs/posts/2026/12/pstack-tla-plus-formal-verification-intro/)」と「[形式検証 Skill を作る前に状態遷移をモデルにする](/blogs/posts/2026/11/statechart-before-formal-verification/)」で紹介しています。

### トークンの大半は検証に使う

Tan さんは、ある開発者の投稿を紹介しています。半年前は、気づきにくいバグがマージされてしまうのでエージェントを信頼できないと言っていた人が、今では「1 日のトークンの 70% を検証に使っている」というものです。Tan さんも、自分の経験と一致すると話しています。

ここで挙げた手法は、どれも新しいものではありません。昔からある良いソフトウェア工学の道具です。ただ、理解するのも保守するのも大変で、これまではコストに見合わないことが多かったものです。エージェントがそのコストを大きく下げたので、以前なら割に合わなかった深さまでテストできるようになりました。Tan さんはこれを「ソフトウェアテストの黄金時代」と呼んでいます。

## 悪いループを自動化しない — ソフトウェア工場の前に土台を固める

講演の結論は、ソフトウェア工場を作る前にやるべきことの話です。

1. エージェントを正すときは、まずコードベースを改善して、同じアンチパターンが新しく生まれないようにする
2. 古いパターンも片付ける
3. 検証の仕組みをしっかりさせる

> 内側のコーディングループがスロップを生むなら、そのループを自動化しても、スロップが増えるだけだ。

そうなると、問題にどんどんトークンをつぎ込むことになり、高くつきます。逆に、コードベース・静的解析・実行時検証・形式検証に投資しておけば、その土台の上に自動化（外側のループ）を簡単に組み立てられます。

Grok Bot のチームでは、新しいリリースを切るたびにエージェントが起動し、実際のユーザーのようにアプリを使ってビルド全体をファジングします。見つかったバグごとに修正のプルリクエストを開き、それを自動でマージします。そんなことができるのは、コードベースが十分に整っていて、プルリクエストが何もしなくても良いものになりやすいからだ、と Tan さんは説明しています。

## 自分のリポジトリで試す — ESLint と dependency-cruiser で 3 つのルールを作る

ここから先は講演の内容ではなく、筆者の試行です。講演の考え方を手元で試すため、講演に出てきた 3 つの制約を、一般的な道具で書いてみます。

1. `useEffect` はフレームワークのディレクトリの中でしか使えない（ESLint の `no-restricted-imports`）
2. コードコメントを禁止する（ESLint の自作ルール）
3. メインプロセスとレンダラーの間の import を禁止する（dependency-cruiser）

以下は、ESLint 10.16.0 と dependency-cruiser 18.9.1 で実際に動かした結果です。`package.json` に `"type": "module"` を指定したプロジェクトで、2 つの道具を開発用に入れています。

```bash
npm install -D eslint dependency-cruiser
```

### ディレクトリ構成

```text
src/
  framework/useQuery.js          # useEffect を使ってよい唯一の場所
  features/chat/ChatList.js      # 違反: useEffect を直接使い、コメントで言い訳している
  features/chat/ChatListOk.js    # OK: framework の useQuery を使う
  electron-main/window.js
  electron-renderer/app.js       # 違反: electron-main を直接 import
  electron-renderer/settings.js  # OK: IPC（プロセス間通信）経由で呼ぶ
  electron-renderer/ipc.js
```

違反の例として用意した `ChatList.js` は次のとおりです。エージェントが書きがちな、`useEffect` を直接使い、`setTimeout` の回避策をコメントで正当化するコードです。

```js
import { useEffect, useState } from "react";

export function useChats(api) {
  const [chats, setChats] = useState([]);
  // 初回だけ読む。setTimeout で描画を待たないとちらつくので回避策
  useEffect(() => {
    setTimeout(() => api.list().then(setChats), 0);
  }, [api]);
  return chats;
}
```

### ESLint の設定（eslint.config.js）

```js
const noComments = {
  meta: {
    type: "suggestion",
    messages: {
      noComment:
        "コメントは書かないでください。理由を残したいなら名前・型・テストで表し、守らせたい決まりは lint ルールにしてください。",
    },
  },
  create(context) {
    return {
      Program() {
        for (const comment of context.sourceCode.getAllComments()) {
          if (/^\s*(eslint|@ts-)/.test(comment.value)) continue;
          context.report({ loc: comment.loc, messageId: "noComment" });
        }
      },
    };
  },
};

export default [
  {
    files: ["src/**/*.js"],
    plugins: { local: { rules: { "no-comments": noComments } } },
    rules: {
      "local/no-comments": "error",
    },
  },
  {
    files: ["src/**/*.js"],
    ignores: ["src/framework/**"],
    rules: {
      "no-restricted-imports": [
        "error",
        {
          paths: [
            {
              name: "react",
              importNames: ["useEffect", "useLayoutEffect"],
              message:
                "useEffect は使えません。データ取得は framework の useQuery、購読は useSubscription を使ってください。",
            },
          ],
        },
      ],
    },
  },
];
```

設計のポイントは 2 つです。

- **エラーメッセージに直し方を書く**: 「禁止」だけでなく「代わりに何を使うか」を書きます。エージェントはこのメッセージを読んで直すので、メッセージがそのまま指示になります
- **例外はディレクトリで決める**: `ignores: ["src/framework/**"]` で、`useEffect` を使ってよい場所を 1 か所に絞っています。「使ってよい場所」がコードの構造として見えるので、判断の余地が残りません

`useLayoutEffect` も同じ理由であわせて禁止しています。メッセージの `useQuery`・`useSubscription` は、フレームワーク側に用意する代わりの API の例です（`useSubscription` はこのデモには含めていません）。

コメント禁止のルールでは、`eslint-disable` や `@ts-expect-error` のような、道具への指示だけを例外にしています。実際のプロジェクトでは、ライセンス表記なども例外に加えることになるでしょう。

### dependency-cruiser の設定（.dependency-cruiser.cjs）

```js
module.exports = {
  forbidden: [
    {
      name: "no-main-from-renderer",
      severity: "error",
      comment:
        "レンダラーからメインプロセスのコードを import しない。IPC を通す（src/electron-renderer/ipc.js）",
      from: { path: "^src/electron-renderer/" },
      to: { path: "^src/electron-main/" },
    },
    {
      name: "no-renderer-from-main",
      severity: "error",
      comment: "メインプロセスからレンダラーのコードを import しない",
      from: { path: "^src/electron-main/" },
      to: { path: "^src/electron-renderer/" },
    },
  ],
  options: {
    doNotFollow: { path: "node_modules" },
  },
};
```

### 実行結果

違反を含むファイルだけがエラーになり、許可した書き方（`framework/useQuery.js` の `useEffect`、`ChatListOk.js`、`settings.js`）は通りました。

```text
$ npx eslint src

src/features/chat/ChatList.js
  1:10  error  'useEffect' import from 'react' is restricted. useEffect は使えません。データ取得は framework の useQuery、購読は useSubscription を使ってください。  no-restricted-imports
  5:3   error  コメントは書かないでください。理由を残したいなら名前・型・テストで表し、守らせたい決まりは lint ルールにしてください。                                                             local/no-comments

✖ 2 problems (2 errors, 0 warnings)
```

```text
$ npx depcruise src --config .dependency-cruiser.cjs

  error no-main-from-renderer: src/electron-renderer/app.js → src/electron-main/window.js

x 1 dependency violations (1 errors, 0 warnings). 8 modules, 5 dependencies cruised.
```

どちらもエラーがあると終了コード 1 で終わるので、CI や、エージェントが変更のたびに走らせるコマンドにそのまま組み込めます。

### 「正したらチェックにする」を習慣にする

ルールを最初から完璧に揃える必要はありません。講演の原則どおり、エージェントの出力を直すたびに次のように考えます。

1. この誤りは、API やディレクトリ構成を変えれば**起きなくできる**か（第 1 層）
2. できないなら、lint・型・テストで**機械的に止められる**か（第 2 層）
3. それも難しいなら、実行時検証や形式検証で**見つけられる**か（第 3 層）
4. どれも無理なときだけ、ルールファイルに**文章で書く**（第 4 層）

WOLF さんは講演動画を Claude Code に見せて、自分の環境の改善点を洗い出しました。同じように、この 4 つの問いでエージェントに既存のルールファイルを見直させるのも手です。ルールファイルの各行について「これは lint や型にできないか」と問わせれば、文章のまま残すべきものと、チェックに移すべきものを仕分けられます。

## まとめ

- エージェントを正したら、ルールファイルに書き足すのではなく、lint などの決定論的なチェックに変える。コメントは強制できないので禁止し、lint のエラーメッセージで直し方を伝える
- エージェントにとってコードベースは最大の入力であり「記憶」になる。悪いパターンは真似されて広がるので、きれいに保つ
- 投資は逆ピラミッドの順で行う。コードそのもの → lint・型・コンパイラ・テスト → 検証（実行時・形式） → 文章（薄く）
- lint ルールは、エラーメッセージに直し方を書き、例外はディレクトリで決める。ESLint の `no-restricted-imports` や dependency-cruiser で、すぐに始められる
- レビューはコードではなく検証の証拠を見るものになる。検証のコストはエージェントが下げてくれる
- 悪いループを自動化してもスロップが増えるだけ。土台を固めてから、外側のループを自動化する

## 参考

- [All Code Is Slop (Except Mine) — Lauren Tan, SpaceXSI（YouTube）](https://www.youtube.com/watch?v=O_zcc6Xl12g)
- [講演ページ（AI Engineer）](https://ai.engineer/talks/O_zcc6Xl12g-all-code-is-slop-except-mine)
- [WOLF さんの投稿（X）](https://x.com/FXWOLF2/status/2129887029534286015)
- [pstack（cursor/plugins）](https://github.com/cursor/plugins/tree/main/pstack)
- [Bombadil（antithesishq/bombadil）](https://github.com/antithesishq/bombadil)
- [ESLint: no-restricted-imports](https://eslint.org/docs/latest/rules/no-restricted-imports)
- [dependency-cruiser](https://github.com/sverweij/dependency-cruiser)
