---
name: opus-review
description: >-
  Run an independent cross-model code review with Claude Opus 5.5 in a separate
  session. Use after completing code changes or when the user asks for an
  independent Opus 5.5 review against git diff.
---

# Opus 5.5 Cross-Model Review

実装セッションの会話履歴を引き継がず、**変更の意図サマリ＋`git diff`** のみを別セッションの Claude Opus 5.5 に渡して独立レビューを行います。

## モード A: 実装セッションから自動で Opus 5.5 レビューを実行する

1. 変更差分があり、対象リポジトリの検証コマンド（型チェック・Lint・テスト等）が通っていることを確認する。
2. 変更の目的と確認観点を **2〜5 行** に要約する（会話履歴全文は渡さない）。
3. [run-opus-review.sh](./scripts/run-opus-review.sh) を実行する（詳細オプションは `--help` 参照）：

```bash
bash ~/.gemini/config/plugins/dev-workflow/skills/opus-review/scripts/run-opus-review.sh \
  --context "変更の目的と確認観点（2〜5行）"
```

- `agy` 実行がサンドボックスでブロックされた場合は、サンドボックス外での実行許可を求める。
- `agy` が利用できない場合はエラー内容を伝え、モード B 用の要点サマリを提示する。

4. 指摘を重要度順（`Blocker` / `Major` / `Minor` / `Nit`）でユーザーに共有し、妥当な `Blocker` / `Major` を修正して再検証する。設計トレードオフや疑問のある指摘はユーザーに判断を仰ぐ。再レビューは最大 2 ラウンドまで。

## モード B: 手動で開いた Opus 5.5 セッションでレビューする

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
