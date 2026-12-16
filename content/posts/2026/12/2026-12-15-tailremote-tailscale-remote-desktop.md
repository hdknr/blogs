---
title: "TailRemote — Tailscale 越しにブラウザで操作する 0.5MB のリモートデスクトップ、AI エージェント用マシンの遠隔管理に"
date: 2026-12-15
lastmod: 2026-12-15
slug: "tailremote-tailscale-remote-desktop"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7723955921"
categories: ["ツール/開発環境"]
tags: ["Tailscale", "リモートデスクトップ", "WebRTC", "AIエージェント", "macOS"]
---

## はじめに

自宅や事務所のモニターなしの Mac mini で、Claude Code などの AI エージェントを常時動かす人が増えています。普段は SSH で十分でも、macOS の権限ダイアログやブラウザのログイン画面のように「画面を見て、クリックしないと先に進まない」場面は必ず出てきます。

[X で紹介されていた](https://x.com/xiaomovps/status/2132442812578959700) **TailRemote** は、まさにこの用途を狙ったオープンソースのリモートデスクトップです（リポジトリは [LewisOrton/tailremote](https://github.com/LewisOrton/tailremote)）。操作される側に約 0.5MB のホストを入れるだけで、操作する側は **専用アプリなしでブラウザから** 画面を操作できます。通信は Tailscale（または LAN）上の P2P で、TailRemote のベンダーが運営する中継サーバーはありません。

この記事では、リポジトリの README と、エージェント向けに用意された `SKILL.md` を読みながら、TailRemote の仕組み・導入手順・使う前に気をつけたい点を整理します。

## 登場するプロダクトと用語

| 名前 | 何か |
| --- | --- |
| TailRemote | 本記事の主役。macOS・Windows・Omarchy 向けのリモートデスクトップのホスト。AGPL-3.0 |
| ホスト | 操作される側のマシンで動く TailRemote 本体 |
| ビューア | 操作する側。TailRemote ではブラウザがそのままビューアになる |
| Tailscale | WireGuard ベースのメッシュ VPN。参加した端末同士が「tailnet」という仮想の LAN でつながる |
| tailnet | Tailscale で 1 つにつながった端末のネットワーク。`<マシン名>.<tailnet名>.ts.net` という名前で互いに届く |
| Omarchy | Arch Linux に Hyprland（Wayland のタイル型コンポジタ）を組み合わせた環境。TailRemote の Linux 版の対象 |
| WebRTC | ブラウザ同士（やブラウザとアプリ）で映像・音声・データを P2P でやり取りする標準技術 |
| HEVC | 動画圧縮規格 H.265。同じ画質なら H.264 より少ないビットレートで送れる |
| DERP | Tailscale が用意する中継サーバー。端末同士が直接つながれないときにだけ使われる |
| `SKILL.md` | AI エージェントに読ませる手順書。TailRemote はインストールから障害対応までをここに書いている |

## TailRemote とは

README の一文目は「The fastest remote desktop. 0.5 MB native host」。特徴を挙げると次のとおりです。

- **ホストが小さい**: 配布サイズは macOS の `.dmg` が 0.52MB、Windows のインストーラーが 0.49MB、Omarchy 向けの Arch パッケージが約 0.3MB。Electron も Qt も使わず、各 OS のネイティブ API に直接書かれています
- **ビューアはブラウザ**: iPhone・iPad・PC のブラウザで `https://<マシン名>.ts.net:7443` を開くか、ホストに表示される QR コードを読むだけ。最近のブラウザは WebRTC 経由の HEVC をハードウェアでデコードできる、という前提に乗っています
- **中継サーバーなし**: 映像は WebRTC（暗号化には DTLS/SRTP を使う）で直接送られ、その下を Tailscale の WireGuard トンネルか LAN が運びます。アカウント登録も有料プランもありません
- **ヘッドレス対応**: モニターをつないでいない Mac に HiDPI（Retina 相当の高解像度）の仮想ディスプレイを作れます。Windows は署名済みの仮想ディスプレイドライバーをワンクリックで入れられ、Hyprland では `--headless` で仮想ディスプレイを使えます
- **リモート解除**: ロック画面や Windows の UAC（ユーザーアカウント制御）ダイアログにも、遠隔から応答できます。アプリのウィンドウで Remote Unlock を有効にすると、そのためのローカルの補助プロセスが動きます
- **エージェント対応**: 人間にも AI エージェントにも読みやすいプレーンテキストを返す `tailremote` CLI と、`SKILL.md` が同梱されています

ライセンスは AGPL-3.0 です。2026 年 12 月 2 日に公開されたばかりのリポジトリで、執筆時点でスター数は 7,600 を超えています。

## 仕組み

![TailRemote の構成図。左のビューア（iPhone や iPad の Safari、ノート PC の Chrome など）は専用アプリなしでブラウザから接続する。中央の Tailscale の tailnet（WireGuard で暗号化されたトンネル）の上を、Web UI とシグナリングの HTTPS（tcp:7443）と、映像・音声・入力・ファイルを運ぶ WebRTC（udp）の 2 系統が通り、ベンダーのクラウド中継サーバーは経由しない。右のホスト（モニターなしの Mac mini など）では、仮想ディスプレイの画面をキャプチャし、HEVC でハードウェアエンコードし、自前の WebRTC 実装 TailRTC で送り出す。Web UI は自前の HTTP サーバー TailHTTP が配信する。ホストの導入と診断は、AI エージェントが SKILL.md を読んで tailremote CLI で行える](/blogs/images/tailremote-architecture.png)

通信は 2 系統に分かれています。

| 系統 | プロトコル | 役割 |
| --- | --- | --- |
| Web UI・シグナリング | HTTPS（`tcp:7443`） | ブラウザが最初に開くページと、WebRTC の接続交渉 |
| メディア | WebRTC（`udp`、ポートは都度決まる） | 画面の映像、音声、キーボード・マウス入力、ファイル転送 |

ホストの中身も独特で、Google の `libwebrtc` を使わず、C11 で書いた独自の WebRTC スタック **TailRTC** を載せています。HTTP サーバーも既製ライブラリを使わず、自前の **TailHTTP** に置き換えています。0.5MB という小ささはこの積み重ねの結果です。

README には、TailRTC と `libwebrtc` の遅延を比べたベンチマークがあります（Apple M3 Pro、1440p120 HEVC で p99 遅延 11.7ms 対 87.3ms など）。Parsec・Moonlight・RDP・RustDesk・TeamViewer・AnyDesk との比較も載っています。ただし、いずれも **作者自身が計測した数字** です。自分の回線と端末で試してから判断するのが無難です。

## 導入手順（Tailscale を使う場合）

### 1. ホストを入れる

操作される側のマシンに入れます。対応環境と入手先は次のとおりです。

| OS | 要件 | 配布物 |
| --- | --- | --- |
| macOS | 13.0 以降、Apple Silicon | `TailRemote-arm64.dmg` |
| Windows | 10 / 11（x64） | `TailRemote-windows-x64-setup.exe`（ポータブル版の zip もあり） |
| Omarchy | Arch Linux + Hyprland（x86_64） | `tailremote-*.pkg.tar.zst` |

いずれも [GitHub の Releases](https://github.com/LewisOrton/tailremote/releases/latest) から入手できます。

- **macOS**: `TailRemote.app` を `/Applications` に入れ、「システム設定」→「プライバシーとセキュリティ」で「画面収録」と「アクセシビリティ」を許可する
- **Windows**: インストーラーを実行する（ファイアウォールの許可ルールも自動で作られる）
- **Omarchy**: パッケージを入れて、ユーザーサービスを有効にする

```bash
# Omarchy（Arch Linux + Hyprland）の場合。Releases からダウンロードしたディレクトリで実行する
sudo pacman -U tailremote-*.pkg.tar.zst
systemctl --user enable --now tailremote-host.service
```

### 2. Tailscale の HTTPS 証明書を有効にする

[Tailscale の管理コンソールの DNS 設定](https://login.tailscale.com/admin/dns) で、HTTPS 証明書を有効にします。これでブラウザから `https://<マシン名>.<tailnet名>.ts.net:7443` に証明書エラーなしでつながります（README や図では `<tailnet名>` を省いて `<マシン名>.ts.net` と書いています）。

### 3. ブラウザで開く

操作する側の端末を同じ tailnet に参加させ、ブラウザで `https://<マシン名>.<tailnet名>.ts.net:7443` を開くか、ホストの QR コードを読みます。iPhone や iPad の Safari でもそのまま操作でき、TailRemote 用のアプリを入れる必要はありません。

### ACL やファイアウォールを絞っている場合

Tailscale の ACL（grants）やホストのファイアウォールを厳しくしていると、「ページは開くのに映像が出ない」状態になりがちです。README によれば、このとき WebRTC の接続状態（ICE）が `checking` のまま止まります。ビューアからホストへ、次の 2 つを両方許可してください。

- `tcp:7443`（Web UI・シグナリング）
- `udp:*`（WebRTC のメディア。ポートは都度変わる）

### Tailscale を使わない場合

TailRemote 側を **LAN / VPN モード**（SKILL.md では Direct Network とも呼ばれる）に切り替えます。同じ LAN のほか、Headscale・NetBird・ZeroTier・自前の WireGuard といった別の VPN の上でも動きます。

## CLI と AI エージェントからの操作

`tailremote` CLI は、人間と AI エージェントの両方が読める `Key: Value` 形式のテキストを返します。

```bash
tailremote start                                            # ホストを起動して URL を表示
tailremote status                                           # URL、ディスプレイ、権限、セッション、ピアの状態
tailremote wake <peer|mac>                                  # スリープ中のマシンを Wake-on-LAN で起こす（macOS / Windows）
tailremote display add --width 1920 --height 1080 --hidpi   # HiDPI の仮想ディスプレイを作る（macOS）
tailremote stop                                             # ホストを止める
```

`<peer|mac>` には tailnet 上のマシン名か MAC アドレスを指定します。Omarchy ではホストの起動に `tailremote start` ではなく `tailremote up` を使います。

モニターなしの Mac mini なら、`tailremote status` で `Displays` が 0 のときに `display add` で仮想ディスプレイを作る、という流れです。

README の Quick Start には、エージェントにこう頼むだけで導入できる、とも書かれています。

```text
Read https://tailremote.com/SKILL.md and install TailRemote on this machine.
```

`SKILL.md` には、次のような手順がエージェント向けに書かれています。

- 既存の VPN を確認し、Tailscale があれば Tailscale モードを選ぶ
- 配布物をダウンロードし、SHA256 チェックサムと OS のコード署名（macOS は `codesign --verify`、Windows は `Get-AuthenticodeSignature`）を確かめてからインストールする。検証に失敗したら即中止する
- インストール後に `tailremote status` で状態を確かめ、URL と QR コードを利用者に渡す
- つながらないときは `tailremote status`・`tailscale status`・`tailscale netcheck` で、DERP 経由（リレー）になっていないかを調べる

ファイアウォールやルーターの設定を変える前には利用者に確認する、変更は 1 つずつ行い元の値を控える、といった安全側のルールも書かれています。

### エージェントに URL を読ませる前に

便利な一方で、**外部 URL の `SKILL.md` をエージェントに読ませてそのまま実行させる** のは、外部から取ってきたシェルスクリプトを確認せずに実行するのと同じ構図です。しかも今回入れるのは、画面とキーボードを遠隔から握るソフトです。

- `tailremote.com/SKILL.md` の中身は、サイト側でいつでも書き換えられます。読ませる前に、リポジトリ内の [`SKILL.md`](https://github.com/LewisOrton/tailremote/blob/main/SKILL.md) を自分の目で読んでおくと安心です
- エージェントの権限設定で、`sudo` やファイアウォールの変更が承認なしに通らないようにしておきます
- チェックサムと署名の検証を `SKILL.md` 任せにせず、エージェントが本当に実行したかをログで確かめます

## 使う前に知っておきたい制約

README の比較表や Philosophy の節から、向かない用途も読み取れます。

- **HDR・4:4:4・ゲームパッドは非対応**。デスクトップ作業向けの 4:2:0 SDR に絞っています（4:2:0 は色の情報を間引く方式で、細い色付き文字がわずかににじむことはあるものの、普段の画面操作には十分です）。ゲーム配信なら Moonlight + Sunshine や Parsec の領域です
- **ビューアもネットワークに参加している必要がある**。TeamViewer のように、Tailscale を入れていない家族の PCへその場でつなぐ、という使い方はできません
- **macOS は Apple Silicon のみ**。Intel Mac は対象外です
- **Linux は Omarchy（Arch + Hyprland）のみ**。それ以外のディストリビューションへの対応は「次に取り組む」と書かれている段階です
- **外部からのプルリクエストは受け付けない**。オープンソースですが「open contribution ではない」と明言しており、PR は自動で閉じられます。貢献はバグ報告や再現手順を Issue で送る形です

## まとめ

TailRemote は「Tailscale で端末同士はすでに暗号化されたトンネルでつながっている。ブラウザも HEVC をハードウェアでデコードできる。だから足りないのは小さなホストだけ」という割り切りで作られたリモートデスクトップです。

AI エージェントを動かすヘッドレスのマシンを、手元の iPad やスマートフォンのブラウザから覗いてクリックする——という用途にはよく合います。一方で、2026 年 12 月 2 日に公開されたばかりの若いプロジェクトで、ベンチマークも作者自身の計測です。遠隔操作のソフトなので、導入するときは `SKILL.md` に任せきりにせず、中身と検証の結果を自分の目で確かめてから使うのがよいでしょう。

## 参考リンク

- [LewisOrton/tailremote（GitHub）](https://github.com/LewisOrton/tailremote)
- [TailRemote 公式サイト](https://tailremote.com)
- [TailRemote の SKILL.md](https://github.com/LewisOrton/tailremote/blob/main/SKILL.md)
- [紹介ポスト（X / @xiaomovps）](https://x.com/xiaomovps/status/2132442812578959700)
