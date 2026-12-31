#!/usr/bin/env bash
set -euo pipefail

DEFAULT_MODEL="gemini-4-neon-high"
MODEL_CONFIG_FILE="${XDG_CONFIG_HOME:-${HOME}/.config}/cross-review/model"
CLI_MODEL=""
MODEL=""
MODEL_SOURCE=""
ACTION=""
SET_MODEL=""
HAS_REVIEW_OPT=false
TIMEOUT="${CROSS_REVIEW_TIMEOUT:-10m}"
BASE_REF=""
STAGED_ONLY=false
CONTEXT=""
MAX_DIFF_LINES=1500
MAX_DIFF_BYTES=60000

usage() {
  cat <<EOF
Usage: run-review.sh [options]

Run an independent code review in a separate Antigravity CLI (\`agy\`) session.

Model resolution priority:
  1. --model <model-id>
  2. CROSS_REVIEW_MODEL environment variable
  3. Local config file (${MODEL_CONFIG_FILE})
  4. Default (${DEFAULT_MODEL})

Options:
  --base <ref>            Review committed diff against <ref> (<ref>...HEAD)
  --staged                Review staged changes only (git diff --cached)
  --model <model-id>      Override model ID for this run (see \`agy models\`)
  --set-model <model-id>  Save persistent model ID to local config file and exit
  --unset-model           Remove local model config file (revert to default) and exit
  --show-model            Print currently effective model ID and its source and exit
  --timeout <duration>    Print mode timeout (default: 10m)
  --context <text>        Brief 2-5 line summary of intent / focus
  --max-diff-lines <n>    Max inline diff lines (default: 1500)
  --max-diff-bytes <n>    Max inline diff bytes, cut at line boundary (default: 60000)
  -h, --help              Show this help
EOF
}

set_action() {
  if [[ -n "$ACTION" ]]; then
    echo "Error: --set-model, --unset-model, and --show-model cannot be used together." >&2
    exit 2
  fi
  ACTION="$1"
}

validate_model_id() {
  local value="$1"
  local label="$2"
  if [[ -z "$value" || "$value" == *[[:space:]]* || "$value" == -* || "$value" == \#* ]]; then
    echo "Error: invalid model ID in ${label}: '${value}'" >&2
    return 1
  fi
}

read_config_model() {
  local file="$1"
  local line=""
  if [[ ! -e "$file" && ! -L "$file" ]]; then
    return 0
  fi
  if [[ ! -f "$file" || ! -r "$file" ]]; then
    echo "Error: cannot read model config file: ${file}" >&2
    return 1
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    printf '%s' "$line"
    return 0
  done < "$file"
}

resolve_model() {
  if [[ -n "$CLI_MODEL" ]]; then
    validate_model_id "$CLI_MODEL" "--model" || exit 2
    MODEL="$CLI_MODEL"
    MODEL_SOURCE="--model"
  elif [[ -n "${CROSS_REVIEW_MODEL:-}" ]]; then
    validate_model_id "$CROSS_REVIEW_MODEL" "CROSS_REVIEW_MODEL" || exit 2
    MODEL="$CROSS_REVIEW_MODEL"
    MODEL_SOURCE="CROSS_REVIEW_MODEL"
  else
    local file_model
    file_model="$(read_config_model "$MODEL_CONFIG_FILE")" || exit 1
    if [[ -n "$file_model" ]]; then
      validate_model_id "$file_model" "$MODEL_CONFIG_FILE" || exit 1
      MODEL="$file_model"
      MODEL_SOURCE="$MODEL_CONFIG_FILE"
    else
      MODEL="$DEFAULT_MODEL"
      MODEL_SOURCE="default"
    fi
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base) BASE_REF="${2:?--base requires a git ref}"; HAS_REVIEW_OPT=true; shift 2 ;;
    --staged) STAGED_ONLY=true; HAS_REVIEW_OPT=true; shift ;;
    --model) CLI_MODEL="${2:?--model requires a model ID}"; shift 2 ;;
    --set-model) set_action "set-model"; SET_MODEL="${2:?--set-model requires a model ID}"; shift 2 ;;
    --unset-model) set_action "unset-model"; shift ;;
    --show-model) set_action "show-model"; shift ;;
    --timeout) TIMEOUT="${2:?--timeout requires a duration}"; HAS_REVIEW_OPT=true; shift 2 ;;
    --context) CONTEXT="${2:?--context requires text}"; HAS_REVIEW_OPT=true; shift 2 ;;
    --max-diff-lines) MAX_DIFF_LINES="${2:?--max-diff-lines requires an integer}"; HAS_REVIEW_OPT=true; shift 2 ;;
    --max-diff-bytes) MAX_DIFF_BYTES="${2:?--max-diff-bytes requires an integer}"; HAS_REVIEW_OPT=true; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

case "$ACTION" in
  set-model)
    if [[ "$HAS_REVIEW_OPT" == true || -n "$CLI_MODEL" ]]; then
      echo "Error: --set-model cannot be combined with review options." >&2
      exit 2
    fi
    validate_model_id "$SET_MODEL" "--set-model" || exit 2
    if [[ -d "$MODEL_CONFIG_FILE" && ! -L "$MODEL_CONFIG_FILE" ]]; then
      echo "Error: model config path is a directory: ${MODEL_CONFIG_FILE}" >&2
      exit 1
    fi
    mkdir -p "$(dirname "$MODEL_CONFIG_FILE")"
    printf '%s\n' "$SET_MODEL" > "$MODEL_CONFIG_FILE"
    echo "Saved cross-review model: ${SET_MODEL} (${MODEL_CONFIG_FILE})"
    if [[ -n "${CROSS_REVIEW_MODEL:-}" ]]; then
      echo "Note: CROSS_REVIEW_MODEL is set in this environment and takes precedence over ${MODEL_CONFIG_FILE}." >&2
    fi
    exit 0
    ;;
  unset-model)
    if [[ "$HAS_REVIEW_OPT" == true || -n "$CLI_MODEL" ]]; then
      echo "Error: --unset-model cannot be combined with review options." >&2
      exit 2
    fi
    if [[ -d "$MODEL_CONFIG_FILE" && ! -L "$MODEL_CONFIG_FILE" ]]; then
      echo "Error: model config path is a directory: ${MODEL_CONFIG_FILE}" >&2
      exit 1
    fi
    if [[ -e "$MODEL_CONFIG_FILE" || -L "$MODEL_CONFIG_FILE" ]]; then
      rm -f "$MODEL_CONFIG_FILE"
      echo "Removed ${MODEL_CONFIG_FILE} (default: ${DEFAULT_MODEL})"
    else
      echo "No local model config found at ${MODEL_CONFIG_FILE} (default: ${DEFAULT_MODEL})"
    fi
    if [[ -n "${CROSS_REVIEW_MODEL:-}" ]]; then
      echo "Note: CROSS_REVIEW_MODEL is set in this environment and takes precedence over the default." >&2
    fi
    exit 0
    ;;
  show-model)
    if [[ "$HAS_REVIEW_OPT" == true ]]; then
      echo "Error: --show-model cannot be combined with review options." >&2
      exit 2
    fi
    resolve_model
    echo "${MODEL} (${MODEL_SOURCE})"
    exit 0
    ;;
esac

if [[ -n "${CROSS_REVIEW_ACTIVE:-}" ]]; then
  echo "Skipping nested cross-review invocation (CROSS_REVIEW_ACTIVE is set)." >&2
  exit 0
fi

resolve_model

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

echo "Running independent review with ${MODEL} (source: ${MODEL_SOURCE}, ${DIFF_LABEL}, ${TOTAL_LINES} lines)..." >&2
(
  cd "$REPO_ROOT" &&
    CROSS_REVIEW_ACTIVE=1 "$AGY_BIN" \
      --model "$MODEL" \
      --print-timeout "$TIMEOUT" \
      --disable-slash-commands \
      --settings "$REVIEW_SETTINGS" \
      -p "$PROMPT"
)
