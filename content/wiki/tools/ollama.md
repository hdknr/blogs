---
title: "Ollama"
description: "ローカル環境で LLM を実行するためのフレームワーク。無料でオフライン推論が可能"
date: 2026-04-06
lastmod: 2026-12-06
aliases: ["ollama"]
related_posts:
  - "/posts/2026/03/claude-code-ollama-local-free/"
  - "/posts/2026/03/kali-ollama-mcp-pentesting/"
  - "/posts/2026/11/small-local-llm-future/"
tags: ["llm", "ローカル実行", "オープンソース"]
---

## 概要

llama.cpp ベースで Mac/Linux/Windows で LLM をローカル実行。モデル管理・メモリ最適化を簡潔に実現。Ollama + Claude Code で無料 AI エージェント環境を構築可能。Kali Linux + MCP との統合でローカルペンテスト環境も構築可能。

## 詳細

### アプリから呼ぶための 2 つの機能

- **OpenAI 互換 API**: `http://localhost:11434/v1` を OpenAI の SDK の `base_url` に指定すれば、そのまま呼べる（`api_key` は任意の文字列）。クラウドのモデルと同じコードでローカルとクラウドを切り替えられる
- **構造化出力**: `/api/chat` の `format` に JSON スキーマを渡すと、出力をスキーマに沿わせられる。抽出系のタスクでは、これが小型モデルの出力を機械的に検証する土台になる

### 小型モデルの目安

`ollama pull llama3.2:3b` のような 3B〜4B クラスの 4bit 量子化モデルは 2GB 前後で、メモリ 8GB 程度のマシンでも動く。日本語の品質を重視するなら Qwen 系・Gemma 系の小型モデルも候補で、どれを使うかは正解付きの評価セットで比べて決める。

分類・抽出・整形など答えの形が決まった仕事を Ollama に回し、検証に落ちたときだけフロンティアモデルへ回す構成は [LLM ルーティングとカスケード](/blogs/wiki/concepts/llm-routing/) にまとめた。

## 関連ページ

- [Claude Code](/blogs/wiki/tools/claude-code/) — Ollama と組み合わせて無料環境構築
- [MCP](/blogs/wiki/concepts/mcp/) — Ollama を MCP 経由で利用
- [LLM ルーティングとカスケード](/blogs/wiki/concepts/llm-routing/) — ローカル優先でフロンティアモデルへエスカレーションする構成
- [ローカル LLM 比較](/blogs/wiki/concepts/local-llm-comparison/) — Ollama で動かすモデルの選び方

## ソース記事

- [Claude Code + Ollama ローカル無料環境](/blogs/posts/2026/03/claude-code-ollama-local-free/) — 2026-03
- [Kali × Ollama × MCP](/blogs/posts/2026/03/kali-ollama-mcp-pentesting/) — 2026-03
- [1000回の呼び出しのうち賢いモデルが要ったのは何回か — ローカルLLMとフロンティアモデルの振り分け方](/blogs/posts/2026/11/small-local-llm-future/) — 2026-11-22
