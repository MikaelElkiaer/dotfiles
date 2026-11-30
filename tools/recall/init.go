package main

// bashInit records history in pure bash (no process per prompt) and binds ctrl-r to the finder.
// Requires bash >= 5 (EPOCHREALTIME) and bash-preexec sourced beforehand.
const bashInit = `# recall: history recording + ctrl-r finder
if [[ -z ${EPOCHREALTIME-} ]]; then
  echo "recall: needs bash >= 5, this is $BASH $BASH_VERSION; history is not recorded" >&2
elif ! declare -F __bp_install >/dev/null; then
  echo "recall: bash-preexec must be sourced before 'recall init bash'" >&2
else
  RECALL_SESSION="$$-$EPOCHSECONDS-$RANDOM"
  export RECALL_SESSION
  __recall_file="${RECALL_HISTORY:-${XDG_DATA_HOME:-$HOME/.local/share}/recall/history}"
  mkdir -p "${__recall_file%/*}"

  __recall_preexec() {
    __recall_cmd=$1
    __recall_cwd=$PWD
    __recall_start=$EPOCHREALTIME
  }

  __recall_precmd() {
    local exit=$? now=$EPOCHREALTIME
    [[ -n ${__recall_start-} ]] || return 0
    # EPOCHREALTIME is seconds with 6 decimals; strip the separator to get microseconds
    local ms=$(( (10#${now/[.,]/} - 10#${__recall_start/[.,]/}) / 1000 ))
    if [[ -n ${__recall_cmd//[[:space:]]/} && $__recall_cmd != [[:space:]]* ]]; then
      printf '%s\t%s\t%s\t%s\t%s\t%s\0' "${__recall_start%[.,]*}" "$ms" "$exit" \
        "$__recall_cwd" "$RECALL_SESSION" "$__recall_cmd" >>"$__recall_file"
    fi
    unset __recall_start
  }

  preexec_functions+=(__recall_preexec)
  precmd_functions+=(__recall_precmd)

  # bind -x can't accept-line itself, so ctrl-r is a macro: run the widget, then \C-x\C-j,
  # which the widget rebinds to accept-line (run) or a no-op (edit / cancel).
  __recall_widget() {
    local out
    bind '"\C-x\C-j": redraw-current-line'
    out=$(recall pick -line "$READLINE_LINE" -point "$READLINE_POINT") || return 0
    local action=${out%%$'\n'*} rest=${out#*$'\n'}
    READLINE_LINE=${rest#*$'\n'}
    READLINE_POINT=${rest%%$'\n'*}
    [[ $action == run ]] && bind '"\C-x\C-j": accept-line'
    return 0
  }
  bind -x '"\C-x\C-g": __recall_widget'
  bind '"\C-r": "\C-x\C-g\C-x\C-j"'
fi
`
