#!/usr/bin/env bash
set -euo pipefail

MODEL="${OPUS_REVIEW_MODEL:-claude-opus-5-5-medium}"
BASE_REF=""
STAGED_ONLY=false
CONTEXT=""
MAX_DIFF_BYTES=60000

usage() {
  cat <<'EOF'
Usage: run-opus-review.sh [options]

Run an independent code review in a separate Antigravity CLI (`agy`) session
using Claude Opus 5.5 in read-only plan mode.

Options:
  --base <ref>            Review committed branch diff against <ref> (<ref>...HEAD)
  --staged                Review staged changes only (git diff --cached)
  --model <model-id>      Model ID for agy (default: claude-opus-5-5-medium)
                          Levels: claude-opus-5-5-{low,medium,high,max}
  --context <text>        Brief 2-5 line summary of intent / acceptance criteria
  --max-diff-bytes <n>    Max inline diff size in bytes (default: 60000)
  -h, --help              Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base)
      BASE_REF="${2:?--base requires a git ref}"
      shift 2
      ;;
    --staged)
      STAGED_ONLY=true
      shift
      ;;
    --model)
      MODEL="${2:?--model requires a model ID}"
      shift 2
      ;;
    --context)
      CONTEXT="${2:?--context requires text}"
      shift 2
      ;;
    --max-diff-bytes)
      MAX_DIFF_BYTES="${2:?--max-diff-bytes requires a number}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if ! command -v agy >/dev/null 2>&1; then
  echo "Error: 'agy' CLI not found in PATH." >&2
  echo "Install/enable Antigravity CLI or open a new IDE session switched to Claude Opus 5.5." >&2
  exit 127
fi

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Error: current directory is not inside a git repository." >&2
  exit 1
fi

if [[ "$STAGED_ONLY" == true && -n "$BASE_REF" ]]; then
  echo "Error: --staged and --base cannot be used together." >&2
  exit 2
fi

LOCKFILE_EXCLUDES=(
  ':(exclude)bun.lock'
  ':(exclude)bun.lockb'
  ':(exclude)package-lock.json'
  ':(exclude)pnpm-lock.yaml'
  ':(exclude)yarn.lock'
  ':(exclude)flake.lock'
  ':(exclude)Cargo.lock'
  ':(exclude)uv.lock'
  ':(exclude)go.sum'
)

STATUS_OUT="$(git status --short)"
UNTRACKED_DIFF=""

if [[ "$STAGED_ONLY" == true ]]; then
  DIFF_LABEL="git diff --cached"
  DIFF_STAT="$(git diff --cached --stat -- . "${LOCKFILE_EXCLUDES[@]}")"
  DIFF_BODY="$(git diff --cached -- . "${LOCKFILE_EXCLUDES[@]}")"
elif [[ -n "$BASE_REF" ]]; then
  DIFF_LABEL="git diff ${BASE_REF}...HEAD"
  DIFF_STAT="$(git diff --stat "${BASE_REF}...HEAD" -- . "${LOCKFILE_EXCLUDES[@]}")"
  DIFF_BODY="$(git diff "${BASE_REF}...HEAD" -- . "${LOCKFILE_EXCLUDES[@]}")"
else
  DIFF_LABEL="git diff HEAD (+ untracked files)"
  DIFF_STAT="$(git diff --stat HEAD -- . "${LOCKFILE_EXCLUDES[@]}")"
  DIFF_BODY="$(git diff HEAD -- . "${LOCKFILE_EXCLUDES[@]}")"

  while IFS= read -r file; do
    [[ -z "$file" ]] && continue
    # git diff --no-index returns 1 when differences exist
    file_diff="$(git diff --no-index -- /dev/null "$file" 2>/dev/null || true)"
    UNTRACKED_DIFF+="${file_diff}"$'\n'
  done < <(git ls-files --others --exclude-standard)
fi

COMBINED_DIFF="${DIFF_BODY}"
if [[ -n "$UNTRACKED_DIFF" ]]; then
  COMBINED_DIFF+=$'\n'"${UNTRACKED_DIFF}"
fi

if [[ -z "${COMBINED_DIFF//[[:space:]]/}" ]]; then
  echo "No diff found to review (${DIFF_LABEL})." >&2
  exit 0
fi

TRUNCATED_NOTE=""
DIFF_BYTES="$(printf '%s' "$COMBINED_DIFF" | wc -c | tr -d ' ')"
if (( DIFF_BYTES > MAX_DIFF_BYTES )); then
  COMBINED_DIFF="$(printf '%s' "$COMBINED_DIFF" | head -c "$MAX_DIFF_BYTES")"
  TRUNCATED_NOTE="(Note: Diff exceeded ${MAX_DIFF_BYTES} bytes and was truncated. Inspect remaining changed files directly in read-only mode if needed.)"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECKLIST_FILE="${SCRIPT_DIR}/../references/review-checklist.md"
CHECKLIST=""
if [[ -f "$CHECKLIST_FILE" ]]; then
  CHECKLIST="$(cat "$CHECKLIST_FILE")"
fi

FENCE='```'
CONTEXT_BLOCK="${CONTEXT:-（指定なし。差分から意図を推測しつつ不自然な点や仕様漏れがないか確認してください）}"

PROMPT="あなたは独立したコードレビュアーです。実装は別モデル（Gemini Neon）が行いました。
ファイルは一切編集せず、以下の差分を厳密にコードレビューしてください。

## 変更の意図・前提
${CONTEXT_BLOCK}

## 対象
- Diff target: ${DIFF_LABEL}
- git status:
${FENCE}
${STATUS_OUT}
${FENCE}
- diff stat:
${FENCE}
${DIFF_STAT}
${FENCE}

## レビュー基準・出力形式
${CHECKLIST}

## 差分
${TRUNCATED_NOTE}
${FENCE}diff
${COMBINED_DIFF}
${FENCE}"

echo "Running independent review with ${MODEL} (${DIFF_LABEL}, ${DIFF_BYTES} bytes)..." >&2
agy --model "$MODEL" --mode plan -p "$PROMPT"
