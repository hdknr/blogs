---
title: "GitHub Actions スクリプトインジェクション対策"
description: "GitHub Actions で ${{ }} テンプレート式の不適切な使用による攻撃を防ぐガイド"
date: 2026-04-06
lastmod: 2026-12-06
aliases: ["スクリプトインジェクション", "SHA ピン留め", "trivy-action", "actionlint", "zizmor"]
related_posts:
  - "/posts/2026/03/1e29bea3f9f5cdf4a2b11eec4a2ab536/"
  - "/posts/2026/03/5bbdc7bd98ff0dbdfde257d909d48d8c/"
  - "/posts/2026/03/2fb1416daa8c7baf370c69d0b1649625/"
  - "/posts/2026/11/claude-security-audit-tools/"
tags: ["GitHub Actions", "CI/CD", "セキュリティ"]
---

## 概要

`${{ }}` テンプレート式はシェル起動前に展開されるため、攻撃者制御のコンテキスト（PR タイトル・ブランチ名・Issue 本文）をそのまま `run` に埋め込むとコマンドインジェクション成立。

## 対策

- `env` で環境変数に渡して `${VAR}` で参照
- actionlint・zizmor で自動検出
- サードパーティ Actions はコミットハッシュでピン留め

## タグではなく SHA で固定する理由

タグは書き換えられる。2026 年 3 月には `aquasecurity/trivy-action` のバージョンタグ 77 個中 76 個が force-push で悪意あるコードに向け替えられ（CVE-2026-33634）、タグで参照していたワークフローは CI のシークレットを抜かれる恐れがあった。コミット SHA で固定していた利用者はほぼ影響を受けなかった（ただし 2025 年 4 月より前の古いコミットに固定していた場合は、内部で呼ぶ `setup-trivy` 経由で影響を受けた可能性がある）。セキュリティスキャナは強い権限で動くので標的になりやすく、渡す権限とシークレットも最小にする。

## 関連ページ

- [Claude Code でセキュリティ監査をする](/blogs/wiki/guides/security-audit-with-claude-code/) — Trivy・Checkov を CI に組み込む流れ

## ソース記事

- [Claude Code でセキュリティ監査 — gitleaks・Trivy・Checkov の使い方と AI に任せる tips](/blogs/posts/2026/11/claude-security-audit-tools/) — 2026-11-30
