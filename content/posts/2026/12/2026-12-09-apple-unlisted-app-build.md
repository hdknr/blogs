---
title: "Apple の非表示 App（Unlisted App）はビルド方式が変わる？ — 証明書・プロファイルは通常公開と同じ"
date: 2026-12-09
lastmod: 2026-12-09
slug: "apple-unlisted-app-build"
draft: false
source_url: "https://github.com/hdknr/blogs/issues/694#issuecomment-7541674464"
categories: ["モバイル"]
tags: ["ios", "App Store Connect", "Unlisted App", "Xcode", "アプリ配信"]
---

## はじめに

Apple の **非表示 App（Unlisted App）** は、App Store の検索・カテゴリ・おすすめ・ランキングには載らず、**ダイレクトリンクを知っている人だけ**がダウンロードできる配信形態です。社内イベント用アプリ、特定の取引先向けツール、会員限定アプリなどで使われます。一般公開はしたくないが、TestFlight のような期限付きのベータ配信や MDM（モバイルデバイス管理）による配布でもない、というケースでよく検討されます。

このとき開発側がまず気にするのが、「非表示 App にするなら、ビルドの方式（証明書やプロビジョニングプロファイル、Xcode の操作）を変える必要があるのか？」という点です。

結論から言うと、**ビルドの方式は通常の App Store 公開アプリとまったく同じ**です。Apple の案内にも、非表示 App 専用のビルド設定や署名の要件は書かれていません。

## 用語の整理

| 用語 | 意味 |
|---|---|
| 非表示 App（Unlisted App） | App Store 上には存在するが、検索・ブラウズでは見つからず、リンク経由でのみ入手できるアプリ |
| Apple Distribution 証明書 | App Store / TestFlight へ配布するビルドに署名するための証明書 |
| App Store 用プロビジョニングプロファイル | App Store 配布向けのプロファイル（Distribution 種別の「App Store」） |
| App Store Connect | ビルドのアップロード先であり、メタデータ・価格・配信方法・審査提出を管理する Web サービス |
| TestFlight | 審査前のベータ版をテスター向けに配る仕組み。ビルドには有効期限がある |

## 非表示 App と通常公開の違いは「申請」だけ

違いは**ビルドやアップロードの工程ではなく、Apple への非表示 App の申請と承認だけ**です。App Store Connect 上の作業も、アプリの登録から審査提出までは通常のアプリと同じです。

ビルドから配布までの全体の流れを、作業する場所（開発者・App Store Connect・Apple）ごとに並べると次のようになります。

![非表示 App のビルドから配布までの流れを、開発者・App Store Connect・Apple の3つのレーンで示したフロー図。前半の緑の工程（Apple Distribution 証明書と App Store 用プロファイルでの Archive、app-store-connect でのアップロード、配信方法 Public のままのアプリ登録とビルド紐付け、審査メモに意図を書いての審査提出、通常の App Review）は通常の App Store 公開と同じ。後半のオレンジの工程（審査提出済みまたは公開済みになってからの Unlisted App Distribution 申請、Apple による承認、配信方法の Unlisted への切り替え、ダイレクトリンクの配布）だけが非表示 App 固有の手順](/blogs/images/apple-unlisted-app-build-flow.png)

緑の①（手順 1〜5）は通常公開とまったく同じで、ビルドのパイプラインもここに含まれます。非表示 App のために増えるのはオレンジの②（手順 6〜9）だけです。どれも申請と設定の手順で、ビルドをやり直す工程はありません。①の中で非表示 App を意識するのは、手順 3 で配信方法を Public のままにしておくことと、手順 4 の審査メモに非表示配信の意図を書いておくことの2点だけです。どちらも②の申請に備えるための入力で、ビルドには影響しません。

### 1. 証明書・プロファイル・アップロードは通常と同じ

- **証明書**: 通常どおり「Apple Distribution」証明書を使います。
- **プロビジョニングプロファイル**: 通常どおり「App Store」用プロファイルを使います。
- **アップロード**: Xcode の Organizer（Archive → Distribute App）や Transporter から、通常どおり App Store Connect にアップロードします。

CI でビルドしている場合も、`xcodebuild` のエクスポート設定は通常公開と同じものを使えます。`ExportOptions.plist` の `method` は App Store 配布を表す `app-store-connect` のままで構いません（Xcode 15.3 より前の旧値は `app-store`）。手動署名で `provisioningProfiles` を指定している場合も、その指定をそのまま使えます。

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>app-store-connect</string>
    <key>signingStyle</key>
    <string>automatic</string>
</dict>
</plist>
```

アーカイブ済みの `.xcarchive` から書き出す例です。

```bash
xcodebuild -exportArchive \
  -archivePath build/MyApp.xcarchive \
  -exportOptionsPlist ExportOptions.plist \
  -exportPath build/export
```

### 2. Unlisted App Distribution の申請と承認（ここだけ異なる）

非表示 App は、App Store Connect の画面で選べる項目ではありません。Apple に申請し、承認されると配信方法が切り替わります。流れは次のとおりです。

1. App Store Connect でアプリを登録し、ビルドを紐付けます（通常と同じ）。配信方法は **Public（一般公開）のまま**にしておきます。
2. 審査メモ（Review Notes）に、非表示 App として配信したい旨を書いておきます。
3. アプリを**最終版として審査に提出**します（または公開済みであること）。ベータ版やリリース前版のアプリは申請が却下されます。
4. [Unlisted App Distribution](https://developer.apple.com/support/unlisted-app-distribution/) のページにあるリクエストフォームから申請します。申請できるのは Account Holder・Admin・App Manager のロールです。
5. Apple が承認すると、App Store Connect の「価格および配信状況」で配信方法が Unlisted に変わり、検索に載らないダイレクトリンク専用のアプリとして配信されます。

承認後も、バージョンアップは通常どおりビルドをアップロードして審査に出すだけです。今後のバージョンも非表示のまま配信されます。

## 公開済みアプリを非表示 App に切り替える場合

すでに App Store で一般公開しているアプリも、同じ申請で非表示 App に切り替えられます。App Store の配信リンクは切り替え後も変わりません。

Apple の案内では、切り替えは申請と承認で行うとされ、新しいビルドの提出は要件に挙がっていません。現在公開中のバイナリのまま、配信形態だけを非表示に切り替えられると考えてよいでしょう（「再アップロード不要」と明記されているわけではない点には注意してください）。

なお、Apple Business Manager / Apple School Manager 向けに**私的配信（カスタム App）しているアプリは、直接は非表示 App に変換できません**。新しいアプリレコードを作って Public で配信してから申請する必要があります。

## まとめ

- 非表示 App（Unlisted App）にしても、**証明書・プロビジョニングプロファイル・Xcode での手順は通常公開と同じ**
- 違うのは **Apple への非表示 App の申請と承認**だけ。審査提出（または公開）が先で、承認されると配信方法が Unlisted に変わる
- 公開済みアプリも申請で切り替えられ、新しいビルドの提出は要件になっていない

CI/CD のビルド設定を非表示 App 用に分岐させる必要はありません。既存のリリースパイプラインはそのまま使い、一般公開にするか非表示にするかは、配布対象や運用の要件で決めましょう。
