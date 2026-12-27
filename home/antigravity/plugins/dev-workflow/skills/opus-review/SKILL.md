---
name: opus-review
description: >-
  Cross-model code review workflow where Gemini Neon handles implementation and
  Claude Opus 5.5 performs an independent code review in a separate session.
  Use this skill when the user asks to review implemented changes with Opus 5.5,
  run a cross-model review after implementation, or perform an independent review
  against git diff.
---

# Opus 5.5 Cross-Model Review

実装担当（Gemini Neon）とは独立したセッションで、Claude Opus 5.5 にコードレビューを行わせるためのワークフローです。
実装時の会話履歴を引き継がず、**要件サマリ＋`git diff`** のみを渡すことで確証バイアスとトークン消費を抑えます。

レビュー観点と出力フォーマットの詳細は [review-checklist.md](./references/review-checklist.md) を参照してください。

---

## モード A: Gemini Neon（実装セッション）から自動で Opus 5.5 レビューを呼ぶ

実装完了後、以下の手順で進めます。

### 1. 事前検証（トークン節約）
Opus 5.5 を呼ぶ前に、明らかな構文エラーやテスト失敗を実装側で潰しておきます。
- 変更差分があることを確認する（`git status --short`）
- 対象リポジトリの検証コマンド（型チェック・Lint・テスト等）を実行し、通っていることを確認する

### 2. 要件サマリの作成
会話履歴の全文は渡さず、以下を **2〜5 行** に要約します。
- この変更の目的（何を解決・追加するか）
- 特に確認してほしい観点や制約（仕様上の前提、意図的に見送った範囲など）

### 3. 別セッションの Opus 5.5 でレビュー実行
ヘルパースクリプト [run-opus-review.sh](./scripts/run-opus-review.sh) を実行します。

```bash
# 未コミットの変更（新規ファイル含む）をレビュー
bash ~/.gemini/config/plugins/dev-workflow/skills/opus-review/scripts/run-opus-review.sh \
  --context "変更の目的と確認してほしい観点（2〜5行）"

# ブランチ全体の差分をレビューする場合
bash ~/.gemini/config/plugins/dev-workflow/skills/opus-review/scripts/run-opus-review.sh \
  --base main \
  --context "変更の目的と確認してほしい観点"

# ステージ済み変更のみレビューする場合
bash ~/.gemini/config/plugins/dev-workflow/skills/opus-review/scripts/run-opus-review.sh --staged

# 思考レベルを変更する場合（low / medium / high / max、既定: claude-opus-5-5-medium）
bash ~/.gemini/config/plugins/dev-workflow/skills/opus-review/scripts/run-opus-review.sh \
  --model claude-opus-5-5-high \
  --context "..."
```

> **注意**: `agy` はネットワーク通信を伴うため、サンドボックス内で実行に失敗した場合はサンドボックス外での実行許可をユーザーに求めてください。`agy` CLI が未導入・モデル未有効化などで実行できない場合は、エラー内容を明示したうえで **モード B** 用のプロンプトをユーザーに提示して終了します。

### 4. 指摘のトリアージと修正ループ
1. Opus 5.5 のレビュー結果を重要度順（`Blocker` / `Major` / `Minor` / `Nit`）でユーザーに要約・共有する。
2. 妥当な **`Blocker` / `Major`** 指摘は実装セッション（Gemini Neon）で修正し、テスト・型チェックを再実行する。
3. 妥当性に疑問がある指摘や設計トレードオフが絡む指摘は、勝手に無視せず理由を添えてユーザーに判断を仰ぐ。
4. 大きな修正を入れた場合のみ再レビューを 1 回実行する（クレジット消費を抑えるため、ユーザーから追加指示がない限り **最大 2 ラウンド** まで）。

---

## モード B: 別セッション（手動で Opus 5.5 に切り替えた会話）でレビューする場合

ユーザー自身が新しい会話を開き、モデルを **Claude Opus 5.5** に切り替えてこの Skill を使う場合：

1. [review-checklist.md](./references/review-checklist.md) を読み込む。
2. ファイルは編集せず、`git status --short` と `git diff`（必要に応じて `git diff main...HEAD` や新規ファイル）を確認する。
3. 必要な周辺ファイルだけ最小限に読み込み、チェックリストのフォーマットに従ってレビュー結果を出力する。
