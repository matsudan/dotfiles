if (( $+commands[op] )); then
    eval "$(op completion zsh)"; compdef _op op
fi

# cross-review で使うモデルをローカル設定ファイル経由で切り替える
function review-model {
    local script="$HOME/.gemini/config/plugins/dev-workflow/skills/cross-review/scripts/run-review.sh"
    if [[ ! -r $script ]]; then
        print -u2 -- "review-model: script not found: $script"
        return 1
    fi

    if (( $# > 1 )); then
        print -u2 -- "Usage: review-model [model-id | --pick | --unset]"
        return 2
    fi

    if (( $# == 0 )); then
        bash "$script" --show-model
        return
    fi

    case "$1" in
        --unset|-u)
            bash "$script" --unset-model
            ;;
        --pick|-p)
            local agy_bin="${commands[agy]:-}"
            if [[ -z $agy_bin && -x "$HOME/.local/bin/agy" ]]; then
                agy_bin="$HOME/.local/bin/agy"
            fi
            if [[ -z $agy_bin ]]; then
                print -u2 -- "review-model: 'agy' command not found"
                return 127
            fi
            if (( ! $+commands[fzf] )); then
                print -u2 -- "review-model: 'fzf' command not found"
                return 127
            fi
            local models selected model_id tab=$'\t'
            models="$("$agy_bin" models)" || {
                print -u2 -- "review-model: failed to fetch models from 'agy models'"
                return 1
            }
            if [[ -z $models ]]; then
                print -u2 -- "review-model: no models returned by 'agy models'"
                return 1
            fi
            selected="$(print -r -- "$models" | fzf --prompt='cross-review model> ' --delimiter="$tab" --with-nth=1,2)" || return $?
            model_id="${selected%%${tab}*}"
            [[ -n $model_id ]] || return 1
            bash "$script" --set-model "$model_id"
            ;;
        -h|--help)
            cat <<'EOF'
Usage: review-model [model-id | --pick | --unset]
  (no args)       Show currently effective cross-review model
  <model-id>      Set persistent cross-review model (see `agy models`)
  --pick, -p      Pick a model interactively from `agy models` via fzf
  --unset, -u     Remove local override and revert to default
EOF
            ;;
        *)
            bash "$script" --set-model "$1"
            ;;
    esac
}

# PROMPT は starship が描画する（home/starship.nix）
function command_not_found_handler {
    # Raw ANSI, not %F: print -P would treat the backtick in the face as
    # command substitution while prompt_subst is set
    local blue=$'\e[34m' red=$'\e[31m' reset=$'\e[0m'
    print -r -- "${blue}ξ*'-\`)ξ${reset} ${red}$0${reset} それは知らないですわぁ"
    return 127
}
