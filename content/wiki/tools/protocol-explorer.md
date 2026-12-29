---
title: "Protocol Explorer"
description: "URL を入力してから画面が表示されるまでの通信など、39 のプロトコルをネットワーク図上のアニメーションと 1 バイト単位のパケット解読で学べるブラウザ上の学習ツール。日本語対応、HTTP/HTTPS は無料、全プロトコルは 5 ドルの買い切り"
date: 2026-12-06
lastmod: 2026-12-06
aliases: ["Protocol Explorer", "protocolexplorer.org", "プロトコルエクスプローラー"]
related_posts:
  - "/posts/2026/11/protocol-explorer/"
tags: ["ネットワーク", "Protocol Explorer", "DNS", "SSL/TLS", "パケット"]
---

## 概要

**Protocol Explorer**（protocolexplorer.org）は、プロトコルの通信をアニメーションで見せるブラウザ上の学習ツール。インストール不要で、ノート PC・ルーター・ISP・サーバーを並べたネットワーク図の上をパケットが流れ、各パケットの中身を Wireshark のように 1 バイト単位で解読して見せる。「DNS で引いて、TCP でつないで、HTTP で取る」と言葉で説明できても、どのパケットがどの順にどの機器の間を流れるかまでは思い描きにくい——その隙間を埋める道具である。

## 詳細

### 何が見えるか

ページを 1 つ読み込むだけで、次の流れがタイムスタンプ付きで一覧になる。

1. **DNS 名前解決**：フルリゾルバからルート → TLD → 権威サーバーへと段階的に問い合わせる様子が図に出る
2. **TCP 3 ウェイハンドシェイク**：SYN → SYN-ACK → ACK
3. **TLS ハンドシェイク**：暗号化の準備
4. **HTTP リクエストとレスポンス**：データの取得と表示

### 主な機能

| 機能 | 内容 |
|---|---|
| パケット解読 | デコードツリーと連動した 16 進ダンプ。ヘッダーのどのバイトが何を意味するかを行き来しながら確認できる |
| 再生操作 | 再生・一時停止・ステップ実行・スクラブ、速度 0.5〜2 倍。気になる 1 パケットで止めて読める |
| シーケンス図 | やり取り全体を時系列に俯瞰するビュー |
| 多言語 | 日本語を含む 8 言語。切り替えても進み具合は引き継がれる |
| 試験モード | 39 プロトコル・204 シナリオ。メッセージのシーケンスとネットワーク構成を自分で描いて回答し、抜けた接続や順序の誤りが解説され、模範解答をアニメーションで再生できる |

### 収録プロトコル（39）

公式サイトの OSI レイヤー表記に基づく分類。

| レイヤー | プロトコル |
|---|---|
| L7 | HTTP, HTTPS, WebSocket, WebRTC, SIP, RTSP, RTMP, DNS, DNS over HTTPS, DNSSEC, DHCP, NTP, SMTP, POP3, IMAP, FTP, SMB, SSH, HTTP Proxy, Reverse Proxy, Captive Portal, Modbus, BGP |
| L5〜L6 | TLS/SSL, SOCKS5 |
| L4 | QUIC, TCP, UDP |
| L3 | IP, IPv6, ICMP, IGMP, WireGuard, IPsec |
| L2 | Ethernet, PPPoE, Wi-Fi, WPA3, RADIUS (802.1X) |

Web 開発で日常的に触れる HTTP・DNS・TLS に加え、VPN（[WireGuard](/blogs/wiki/tools/wireguard/)・IPsec）、経路制御の BGP、産業機器の Modbus まで含む。プロトコルは随時追加されている。

### 料金

- **無料**：HTTP と HTTPS のレッスンと試験
- **有料**：5 ドルの買い切り（サブスクリプションではない）で 39 プロトコルすべて。購入には Google アカウントでのサインインが要る

まず無料の HTTP / HTTPS で「URL を入力してから画面が出るまで」を通して見るのが入口になる。

### 向いている人と使いどころ

AI にコードを書かせればアプリは動くが（[バイブコーディング](/blogs/wiki/concepts/vibe-coding/)）、次の場面では通信の仕組みの理解が効く。

- **「つながらない」の切り分け**：名前解決・TCP 接続・TLS 証明書のどこで止まっているかを見分ける
- **パフォーマンスの説明**：初回アクセスが遅い理由（DNS の問い合わせや各種ハンドシェイクの往復）
- **セキュリティ設定の判断**：HTTPS・DNSSEC・WireGuard が何を守っているかをパケットの中身から理解する

ネットワークの学び直しや、新人研修の教材にも向く。

## 関連ページ

- [WireGuard](/blogs/wiki/tools/wireguard/) — 収録プロトコルの 1 つである VPN
- [CloudFront → ALB → Django の HTTPS 判定](/blogs/wiki/guides/cloudfront-alb-https/) — TLS 終端の位置で HTTPS 判定が変わる例
- [Vibe Coding](/blogs/wiki/concepts/vibe-coding/) — AI 任せの開発ほど基礎の理解が効く
- [macOS の fseventsd によるメモリ肥大とスワップへの対処](/blogs/wiki/guides/macos-fseventsd-swap/) — 「遅い・重い」を通信ではなくローカル OS の側で切り分ける例

## ソース記事

- [Protocol Explorer：URL を打ってから画面が出るまでの通信をアニメーションで学ぶ](/blogs/posts/2026/11/protocol-explorer/) — 2026-11-29
