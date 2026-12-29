---
title: "macOS の fseventsd によるメモリ肥大とスワップへの対処"
description: "ファイル変更を記録する macOS の fseventsd が数十〜100 GB 超のメモリを抱えてスワップが多発したときの手順。強制終了でのリセット、外付けドライブ・クラウド同期・開発ツールの切り分け、fs_usage での原因特定、Spotlight インデックスの再構築"
date: 2026-12-06
lastmod: 2026-12-06
aliases: ["fseventsd", "FSEvents", ".fseventsd", "fs_usage", "mdutil", "vm.swapusage", "スワップ"]
related_posts:
  - "/posts/2026/11/macos-fseventsd-swap/"
tags: ["macOS", "fseventsd", "Spotlight", "パフォーマンス", "トラブルシューティング"]
---

## 概要

`fseventsd` は、ファイルの作成・変更・削除を記録する macOS のシステムプロセス。記録（FSEvents）は各ボリュームのルートの `.fseventsd` に保存され、Spotlight のインデックス作成や、バックアップ・クラウド同期アプリの変更検知に使われる。普段は数 MB〜数十 MB だが、まれに数十〜100 GB 超までメモリを抱え込み、スワップが大量に発生して Mac 全体が重くなる。

対処は 2 段階で、**まず強制終了してリセットし、再発するなら原因のドライブやアプリを切り分ける**。

## 詳細

### 原因の見当

| 原因 | 切り分け |
|---|---|
| 大量のファイル変更が一気に起き、処理が追いつかない | クラウド同期・開発ツールを一時停止する |
| `.fseventsd`（変更履歴のデータベース）が壊れ、メモリを解放できない | 外付けドライブを取り外す |

### 1. 強制終了してリセットする

`fseventsd` は launchd が常駐を保証する必須プロセスなので、止めてもすぐ自動で起動し直し、肥大したメモリは解放される。

- アクティビティモニタ：「表示」→「すべてのプロセス」で `fseventsd` を検索し、停止ボタン →「強制終了」
- ターミナル：root で動いているので `sudo killall fseventsd`。終わらなければ `sudo killall -KILL fseventsd`（SIGKILL）

効いたかの確認：

```bash
ps -o pid,rss,comm -p "$(pgrep -d, fseventsd)"   # RSS（KB）が数十 MB に戻るか
sysctl vm.swapusage                               # used が減っていくか
```

### 2. 再発するときの切り分け

1. **外付けドライブをすべて安全に取り外す**：外付け SSD・HDD・USB メモリの `.fseventsd` が壊れていると、接続した瞬間に暴走することがある
2. **クラウド同期・開発ツールを一時停止する**：iCloud Drive・Dropbox・Google Drive・OneDrive、Docker、`npm install` による `node_modules` の大量生成、バックアップソフト
3. **書き換えているプロセスを直接見る**：`sudo fs_usage -w -f filesys` で各行末尾のプロセス名を見て、延々と流れ続けるものが張本人
4. **Spotlight のインデックスを作り直す**：GUI では「システム設定」→「Spotlight」→「検索のプライバシー」（macOS 26。以前は「Siri と Spotlight」内）にボリュームを追加して数秒後に外す。ターミナルでは `sudo mdutil -E /`（外付けは `/Volumes/<名前>`）。これは Spotlight 側のインデックスの再構築で、`.fseventsd` の変更履歴そのものを直すものではない。再構築中は CPU とディスクの負荷が上がる

原因と思われるものを止めた状態で再度強制終了し、5〜10 分後にメモリが数百 MB 以内に収まっていれば特定完了。

### 開発環境で気を付けること

依存の大量インストールやコンテナのボリュームは、短時間に膨大なファイル変更を生む。開発用のディレクトリをクラウド同期の対象から外し、巨大な生成物は同期されない場所に置くと、`fseventsd` と同期アプリの両方の負荷を下げられる。

## 関連ページ

- [WSL2 への SSH 接続と sshd 自動起動](/blogs/wiki/guides/wsl2-ssh-setup/) — 別 OS の開発環境の設定
- [Windows の受信ブロックを WFP で切り分ける](/blogs/wiki/guides/windows-inbound-block-wfp/) — OS のシステム機能を使ったトラブル対応

## ソース記事

- [macOS の fseventsd がメモリを食い潰してスワップが大量発生したときの対処法](/blogs/posts/2026/11/macos-fseventsd-swap/) — 2026-11-23
