#!/usr/bin/env bash
set -euo pipefail

if [[ -n "${CROSS_REVIEW_ACTIVE:-}" ]]; then
  echo "Skipping nested cross-review invocation (CROSS_REVIEW_ACTIVE is set)." >&2
  exit 0
fi

MODEL="${CROSS_REVIEW_MODEL:-claude-opus-5-5-high}"
TIMEOUT="${CROSS_REVIEW_TIMEOUT:-10m}"
BASE_REF=""
STAGED_ONLY=false
CONTEXT=""
MAX_DIFF_LINES=1500
MAX_DIFF_BYTES=60000

usage() {
  cat <<'EOF'
Usage: run-review.sh [options]

Run an independent code review in a separate Antigravity CLI (`agy`) session.

Options:
  --base <ref>            Review committed diff against <ref> (<ref>...HEAD)
  --staged                Review staged changes only (git diff --cached)
  --model <model-id>      Model slug (default: claude-opus-5-5-high; see `agy models`)
  --timeout <duration>    Print mode timeout (default: 10m)
  --context <text>        Brief 2-5 line summary of intent / focus
  --max-diff-lines <n>    Max inline diff lines (default: 1500)
  --max-diff-bytes <n>    Max inline diff bytes, cut at line boundary (default: 60000)
  -h, --help              Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base) BASE_REF="${2:?--base requires a git ref}"; shift 2 ;;
    --staged) STAGED_ONLY=true; shift ;;
    --model) MODEL="${2:?--model requires a model ID}"; shift 2 ;;
    --timeout) TIMEOUT="${2:?--timeout requires a duration}"; shift 2 ;;
    --context) CONTEXT="${2:?--context requires text}"; shift 2 ;;
    --max-diff-lines) MAX_DIFF_LINES="${2:?--max-diff-lines requires an integer}"; shift 2 ;;
    --max-diff-bytes) MAX_DIFF_BYTES="${2:?--max-diff-bytes requires an integer}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

[[ "$MAX_DIFF_LINES" =~ ^[1-9][0-9]*$ ]] || { echo "Error: --max-diff-lines must be a positive integer." >&2; exit 2; }
[[ "$MAX_DIFF_BYTES" =~ ^[1-9][0-9]*$ ]] || { echo "Error: --max-diff-bytes must be a positive integer." >&2; exit 2; }
[[ "$STAGED_ONLY" == true && -n "$BASE_REF" ]] && { echo "Error: --staged and --base cannot be used together." >&2; exit 2; }
AGY_BIN="$(command -v agy 2>/dev/null || true)"
if [[ -z "$AGY_BIN" && -x "${HOME}/.local/bin/agy" ]]; then
  AGY_BIN="${HOME}/.local/bin/agy"
fi
[[ -n "$AGY_BIN" ]] || { echo "Error: 'agy' CLI not found in PATH or ~/.local/bin/agy." >&2; exit 127; }
REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "Error: not inside a git repository." >&2; exit 1; }

EXCLUDES=(
  ':(exclude,glob)**/bun.lock' ':(exclude,glob)**/bun.lockb'
  ':(exclude,glob)**/package-lock.json' ':(exclude,glob)**/pnpm-lock.yaml'
  ':(exclude,glob)**/yarn.lock' ':(exclude,glob)**/flake.lock'
  ':(exclude,glob)**/Cargo.lock' ':(exclude,glob)**/uv.lock' ':(exclude,glob)**/go.sum'
)

DIFF_BODY=""
DIFF_STAT=""
EXTRA_META=""

if [[ "$STAGED_ONLY" == true ]]; then
  DIFF_LABEL="git diff --cached"
  DIFF_STAT="$(git -C "$REPO_ROOT" diff --cached --stat -- . "${EXCLUDES[@]}")"
  DIFF_BODY="$(git -C "$REPO_ROOT" diff --cached -- . "${EXCLUDES[@]}")"
elif [[ -n "$BASE_REF" ]]; then
  DIFF_LABEL="git diff ${BASE_REF}...HEAD"
  DIFF_STAT="$(git -C "$REPO_ROOT" diff --stat "${BASE_REF}...HEAD" -- . "${EXCLUDES[@]}")"
  DIFF_BODY="$(git -C "$REPO_ROOT" diff "${BASE_REF}...HEAD" -- . "${EXCLUDES[@]}")"
else
  DIFF_LABEL="working tree diff"
  EXTRA_META="- git status:"$'\n'"$(git -C "$REPO_ROOT" status --short)"$'\n'
  if git -C "$REPO_ROOT" rev-parse --verify HEAD >/dev/null 2>&1; then
    DIFF_STAT="$(git -C "$REPO_ROOT" diff --stat HEAD -- . "${EXCLUDES[@]}")"
    DIFF_BODY="$(git -C "$REPO_ROOT" diff HEAD -- . "${EXCLUDES[@]}")"
  else
    DIFF_STAT="$(git -C "$REPO_ROOT" diff --cached --stat -- . "${EXCLUDES[@]}")"
    DIFF_BODY="$(git -C "$REPO_ROOT" diff --cached -- . "${EXCLUDES[@]}")"
  fi
  while IFS= read -r -d '' file; do
    file_diff="$(git -C "$REPO_ROOT" diff --no-index -- /dev/null "$file" 2>/dev/null || true)"
    DIFF_BODY+=$'\n'"${file_diff}"
  done < <(git -C "$REPO_ROOT" ls-files -z --others --exclude-standard -- . "${EXCLUDES[@]}")
fi

if ! grep -q '[^[:space:]]' <<< "$DIFF_BODY"; then
  echo "No diff found to review (${DIFF_LABEL})." >&2
  exit 0
fi

TOTAL_LINES="$(printf '%s\n' "$DIFF_BODY" | wc -l | tr -d ' ')"
TOTAL_BYTES="$(printf '%s\n' "$DIFF_BODY" | LC_ALL=C wc -c | tr -d ' ')"
TRUNCATED_NOTE=""
if (( TOTAL_LINES > MAX_DIFF_LINES || TOTAL_BYTES > MAX_DIFF_BYTES )); then
  # Consume all stdin to avoid SIGPIPE under pipefail, cutting safely at line boundaries.
  DIFF_BODY="$(LC_ALL=C awk -v maxl="$MAX_DIFF_LINES" -v maxb="$MAX_DIFF_BYTES" '
    {
      b += length($0) + 1
      if (NR <= maxl && b <= maxb) { print }
    }
  ' <<< "$DIFF_BODY")"
  TRUNCATED_NOTE="(Diff truncated at max ${MAX_DIFF_LINES} lines / ${MAX_DIFF_BYTES} bytes; original: ${TOTAL_LINES} lines / ${TOTAL_BYTES} bytes. Inspect remaining changed files read-only if needed.)"
fi

PROMPT="あなたは独立したコードレビュアーです。別モデルで実装された以下の変更を厳密にレビューしてください。
制約:
- ファイル編集・シェルコマンド実行は禁止（headless 環境で拒否されるため）。
- 提示された差分（必要ならファイル読み取りのみ）を根拠にレビューし、推測で指摘しないこと。
- 重大な問題がなければ無理に指摘を作らず LGTM と回答すること。

## 変更の意図・前提
${CONTEXT:-（指定なし）}

## 対象
- Diff target: ${DIFF_LABEL}
${EXTRA_META}- diff stat:
${DIFF_STAT}

## 出力形式（日本語）
- 総合判定: LGTM / 要修正 / 要確認 + 1〜3文の総評
- 指摘事項: [Blocker] / [Major] / [Minor] / [Nit] ごとに「箇所 (path:line)」「問題」「改善案」

## 差分
${TRUNCATED_NOTE}
<diff>
${DIFF_BODY}
</diff>"

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

REPO_ROOT_JSON="$(json_escape "$REPO_ROOT")"
REVIEW_SETTINGS="$(
  printf '{"agentMode":"","permissions":{"allow":["read_file(%s)"],"deny":["write_file(*)","command(*)","read_file(**/.env)","read_file(**/.env.*)","read_file(**/.envrc)","read_file(**/.netrc)","read_file(**/.npmrc)","read_file(**/id_rsa*)","read_file(**/id_ed25519*)","read_file(**/*.pem)","read_file(**/*.key)","read_file(**/*.p12)"]}}' \
    "$REPO_ROOT_JSON"
)"

echo "Running independent review with ${MODEL} (${DIFF_LABEL}, ${TOTAL_LINES} lines)..." >&2
(
  cd "$REPO_ROOT" &&
    CROSS_REVIEW_ACTIVE=1 "$AGY_BIN" \
      --model "$MODEL" \
      --print-timeout "$TIMEOUT" \
      --disable-slash-commands \
      --settings "$REVIEW_SETTINGS" \
      -p "$PROMPT"
)
