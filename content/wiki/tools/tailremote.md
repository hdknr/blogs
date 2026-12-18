---
title: "TailRemote"
description: "Tailscale（または LAN）越しにブラウザから操作できる約 0.5MB のオープンソースのリモートデスクトップ。中継サーバーを持たず、モニターなしの Mac mini など AI エージェント用マシンの遠隔管理に向く"
date: 2026-12-16
lastmod: 2026-12-16
aliases: ["TailRemote", "tailremote", "TailRTC", "Tailscale リモートデスクトップ", "tailnet", "DERP"]
related_posts:
  - "/posts/2026/12/tailremote-tailscale-remote-desktop/"
tags: ["Tailscale", "リモートデスクトップ", "WebRTC", "AIエージェント", "macOS"]
---

## 概要

TailRemote は macOS・Windows・Omarchy（Arch Linux + Hyprland）向けのリモートデスクトップのホストで、AGPL-3.0 のオープンソース。操作される側に約 0.5MB のホストを入れるだけで、操作する側は**専用アプリなしでブラウザから**画面を操作できる。通信は Tailscale の tailnet（WireGuard のトンネル）か LAN 上の P2P で、ベンダーの中継サーバーもアカウント登録もない。普段は SSH で足りても、macOS の権限ダイアログやブラウザのログインのように「画面を見てクリックしないと進まない」場面が出る、AI エージェント用のヘッドレスマシンの管理に合う。

## 詳細

### 前提になる Tailscale の用語

| 用語 | 意味 |
|---|---|
| Tailscale | WireGuard ベースのメッシュ VPN |
| tailnet | Tailscale でつながった端末のネットワーク。`<マシン名>.<tailnet名>.ts.net` で互いに届く |
| DERP | 端末同士が直接つながれないときだけ使われる Tailscale の中継サーバー |

### 仕組み

| 系統 | プロトコル | 役割 |
|---|---|---|
| Web UI・シグナリング | HTTPS（`tcp:7443`） | 最初に開くページと WebRTC の接続交渉 |
| メディア | WebRTC（`udp`、ポートは都度） | 映像・音声・キーボード／マウス入力・ファイル転送 |

- ホストは Electron も Qt も使わず各 OS のネイティブ API で書かれ、`libwebrtc` の代わりに C11 の独自 WebRTC スタック **TailRTC**、HTTP も自前の TailHTTP を使う。これが 0.5MB の理由
- 映像は HEVC でハードウェアエンコードし、最近のブラウザが WebRTC 経由の HEVC をハードウェアでデコードできることを前提にしている
- モニターなしの Mac に HiDPI の仮想ディスプレイを作れる（Windows は署名済み仮想ディスプレイドライバー、Hyprland は `--headless`）
- ロック画面や UAC ダイアログにも遠隔で応答できる（Remote Unlock を有効にすると補助プロセスが動く）
- README の遅延ベンチマークや Parsec・RustDesk などとの比較は**作者自身の計測**なので、自分の回線と端末で確かめる

### 導入（Tailscale を使う場合）

1. ホストを入れる。macOS（13 以降、Apple Silicon）は `.app` を入れて「画面収録」と「アクセシビリティ」を許可、Windows はインストーラー（ファイアウォールのルールも作られる）、Omarchy は `pacman -U` でパッケージを入れて `systemctl --user enable --now tailremote-host.service`
2. Tailscale の管理コンソールの DNS 設定で **HTTPS 証明書を有効**にする
3. 操作する側も同じ tailnet に参加させ、`https://<マシン名>.<tailnet名>.ts.net:7443` を開くか QR コードを読む。iPhone や iPad の Safari でそのまま使える

Tailscale の ACL（grants）やファイアウォールを絞っていると「ページは開くのに映像が出ない」（ICE が `checking` で止まる）状態になる。ビューアからホストへ **`tcp:7443` と `udp:*` の両方**を許可する。Tailscale を使わない場合は LAN / VPN モード（Direct Network）に切り替え、Headscale・NetBird・ZeroTier・自前の WireGuard の上でも動く。

### CLI とエージェントからの操作

`tailremote` CLI は人にもエージェントにも読みやすい `Key: Value` 形式で返す。`start` / `status`（URL・ディスプレイ・権限・ピア）/ `wake`（Wake-on-LAN）/ `display add --width 1920 --height 1080 --hidpi` / `stop`。モニターなしの Mac では `status` の `Displays` が 0 なら `display add` で仮想ディスプレイを作る。

同梱の `SKILL.md` はエージェント向けの手順書で、既存 VPN の確認 → SHA256 チェックサムと OS のコード署名の検証（失敗したら即中止）→ インストール → `tailremote status` での確認、つながらないときは `tailscale netcheck` などで DERP 経由になっていないかを調べる、という流れと、ファイアウォール変更前に利用者へ確認するといった安全側のルールが書かれている。

### エージェントに外部の SKILL.md を読ませる前に

「`https://tailremote.com/SKILL.md` を読んでインストールして」とエージェントに頼む導入は、外部のシェルスクリプトを確認せずに実行するのと同じ構図で、しかも入れるのは画面とキーボードを遠隔から握るソフト。

- サイト側の `SKILL.md` はいつでも書き換えられる。リポジトリ内の版を自分で読んでおく
- エージェントの権限設定で `sudo` やファイアウォール変更が承認なしに通らないようにする
- チェックサムと署名の検証を本当に実行したかをログで確かめる

### 向かない用途

- HDR・4:4:4・ゲームパッドは非対応（デスクトップ作業向けの 4:2:0 SDR）。ゲーム配信なら Moonlight + Sunshine や Parsec
- ビューアもネットワークに参加している必要があり、TeamViewer のようにその場で他人の PC につなぐ用途には使えない
- macOS は Apple Silicon のみ、Linux は Omarchy のみ
- 外部からのプルリクエストは受け付けない（貢献は Issue でのバグ報告）
- 2026 年 12 月公開の若いプロジェクト

## 関連ページ

- [WireGuard](/blogs/wiki/tools/wireguard/) — Tailscale の土台になる VPN と、自前の WireGuard 構成
- [ProxyJump による多段 SSH](/blogs/wiki/guides/ssh-proxyjump/) — 画面が要らない場面の遠隔接続
- [Claude Code Remote Control](/blogs/wiki/guides/claude-code-remote-control/) — エージェントのセッションを手元から操作する別ルート
- [Meta Muse](/blogs/wiki/tools/meta-muse/) — Tailscale でつないだ常時起動の Mac に実作業を委譲する併用例

## ソース記事

- [TailRemote — Tailscale 越しにブラウザで操作する 0.5MB のリモートデスクトップ、AI エージェント用マシンの遠隔管理に](/blogs/posts/2026/12/tailremote-tailscale-remote-desktop/) — 2026-12-15
