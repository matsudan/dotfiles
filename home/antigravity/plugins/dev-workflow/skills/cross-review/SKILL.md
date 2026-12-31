---
name: cross-review
description: >-
  Run an independent cross-model code review in a separate session.
  Use after completing code changes or when the user asks for an independent
  review against git diff.
---

# Cross-Model Code Review

実装セッションの会話履歴を引き継がず、**変更の意図サマリ＋`git diff`** のみを別セッションのレビューモデルに渡して独立レビューを行います。

## モード A: 実装セッションから自動で別セッションレビューを実行する

1. 変更差分があり、対象リポジトリの検証コマンド（型チェック・Lint・テスト等）が通っていることを確認する。
2. 変更の目的と確認観点を **2〜5 行** に要約する（会話履歴全文は渡さない）。
3. [run-review.sh](./scripts/run-review.sh) を実行する（オプション詳細は `--help` 参照）：

```bash
bash ~/.gemini/config/plugins/dev-workflow/skills/cross-review/scripts/run-review.sh \
  --context "変更の目的と確認観点（2〜5行）"
```

- モデルの解決順: `--model` > `CROSS_REVIEW_MODEL` > `${XDG_CONFIG_HOME:-~/.config}/cross-review/model` > 既定 (`gemini-4-neon-high`)
- 今回だけ特定モデルを使いたい場合は `--model <model-id>` を渡す（利用可能な ID は `agy models` で確認）。
- 永続的にレビューモデルを確認・変更・リセットする場合（dotfiles 管理外のローカル設定ファイルに保存）：
  - 確認: `bash ~/.gemini/config/plugins/dev-workflow/skills/cross-review/scripts/run-review.sh --show-model`
  - 変更: `bash ~/.gemini/config/plugins/dev-workflow/skills/cross-review/scripts/run-review.sh --set-model <model-id>`
  - リセット: `bash ~/.gemini/config/plugins/dev-workflow/skills/cross-review/scripts/run-review.sh --unset-model`
- `agy` 実行がサンドボックスでブロックされた場合は、サンドボックス外での実行許可を求める。
- `agy` が利用できない場合はエラー内容を伝え、モード B 用の要点サマリを提示する。

4. 指摘を重要度順（`Blocker` / `Major` / `Minor` / `Nit`）でユーザーに共有し、妥当な `Blocker` / `Major` を修正して再検証する。設計トレードオフや疑問のある指摘はユーザーに判断を仰ぐ。再レビューは最大 2 ラウンドまで。

## モード B: 手動で開いた別セッションでレビューする

ファイルは編集せず、`git diff` と必要な周辺コードを確認し、以下の出力形式で回答する。

## レビュー出力形式

- ファイルは編集しない。根拠のない推測は避け、必要なら対象ファイルを確認する。
- 重大な問題がなければ無理に指摘を作らず `LGTM` とする。

```markdown
## 総合判定
- 判定: `LGTM` / `要修正` / `要確認`
- 総評: 1〜3文

## 指摘事項
### [Blocker|Major|Minor|Nit] タイトル
- 箇所: `path/to/file:123`
- 問題: 発生条件と影響
- 改善案: 具体的な修正方針
```
