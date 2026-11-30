# shellcheck shell=bash
# ~/.bashrc: executed by bash(1) for non-login shells.
# see /usr/share/doc/bash/examples/startup-files (in the package bash-doc)
# for examples

# If not running interactively, don't do anything
case $- in
*i*) ;;
*) return ;;
esac

# NOTE: History settings and histappend/globstar live in home.nix (programs.bash),
# which home-manager applies after sourcing this file

# check the window size after each command and, if necessary,
# update the values of LINES and COLUMNS.
shopt -s checkwinsize

# make less more friendly for non-text input files, see lesspipe(1)
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

__prompt_reset="$(tput sgr0)"
__prompt_blue="$(tput setaf 4)"
__prompt_magenta="$(tput setaf 5)"
__prompt_red="$(tput setaf 1)"

function __prompt_command {
  local EXIT=$?

  local color_prompt
  case "$TERM" in
  *-256color) color_prompt= ;;
  esac

  if [ -n "${force_color_prompt:-}" ]; then
    if [ -x /usr/bin/tput ] && tput setaf 1 >&/dev/null; then
      # We have color support; assume it's compliant with Ecma-48
      # (ISO/IEC-6429). (Lack of such support is extremely rare, and such
      # a case would tend to support setf rather than setaf.)
      color_prompt=
    fi
  fi

  local reset="$__prompt_reset"
  local blue="$__prompt_blue"
  local magenta="$__prompt_magenta"
  local red="$__prompt_red"

  local exitcode_prompt
  if [ $EXIT -gt 0 ]; then
    exitcode_prompt=" ${color_prompt+$red} $EXIT${color_prompt+$reset}"
  fi

  local venv_prompt
  if [ -n "$VIRTUAL_ENV" ]; then
    local venv_name
    venv_name=$(basename "$VIRTUAL_ENV")
    venv_prompt=" ${color_prompt+$magenta} ${venv_name}${color_prompt+$reset}"
  fi

  local dir_prompt="${color_prompt+$blue}\w${color_prompt+$reset}"

  PS1="$dir_prompt"
  PS1+="$venv_prompt"
  PS1+="$exitcode_prompt"
  PS1+="\nλ "
}

PROMPT_COMMAND=__prompt_command

# enable color support of ls and also add handy aliases
if [ -x /usr/bin/dircolors ]; then
  if [ -r ~/.dircolors ]; then
    eval "$(dircolors -b ~/.dircolors)"
  else
    eval "$(dircolors -b)"
  fi
  alias ls='ls --color=auto'
  alias dir='dir --color=auto'
  alias vdir='vdir --color=auto'
  alias grep='grep --color=auto'
  alias fgrep='fgrep --color=auto'
  alias egrep='egrep --color=auto'
fi

# Alias definitions.
# You may want to put all your additions into a separate file like
# ~/.bash_aliases, instead of adding them here directly.
# See /usr/share/doc/bash-doc/examples in the bash-doc package.

if [ -f ~/.bash_aliases ]; then
  # shellcheck source=/dev/null
  . ~/.bash_aliases
fi

####
# me
####

# home.sessionVariables (non-login shells do not read ~/.profile themselves)
if [ -f ~/.profile ]; then
  # shellcheck source=/dev/null
  . ~/.profile
fi

# Nix and Home-Manager
if ! [[ "$PATH" == *"$HOME/.nix-profile/bin"* ]]; then
  export PATH="$HOME/.nix-profile/bin:$PATH"
fi
# Dotfiles
if ! [[ "$PATH" == *"$HOME/bin"* ]]; then
  export PATH="$HOME/bin:$PATH"
fi
# Krew
if ! [[ "$PATH" == *"${KREW_ROOT:-$HOME/.krew}/bin"* ]]; then
  export PATH="$PATH:${KREW_ROOT:-$HOME/.krew}/bin"
fi
# Homebrew
if ! [[ "$PATH" == *"/opt/homebrew/bin"* ]]; then
  export PATH="$PATH:/opt/homebrew/bin"
fi
# Go
if ! [[ "$PATH" == *"$HOME/go/bin"* ]]; then
  export PATH="$PATH:$HOME/go/bin"
fi

# Ensure the nix-provided bash is used if available
_SHELL=$(which bash)
if [ -n "$_SHELL" ]; then
  SHELL="$_SHELL"
fi

# Place completions here for lazy loading
# - note that filename must match command name
COMPLETION_PATH=~/.local/share/bash-completion/completions
mkdir -p "$COMPLETION_PATH"
function _add_completion() {
  # TODO: Figure out how to clear when completion is updated
  if ! [ -s "$COMPLETION_PATH/$1" ]; then
    eval "$2" >"$COMPLETION_PATH/$1"
  fi
}

# Homebrew completions
# - symlink into completions directory for lazy loading
if [ -d /opt/homebrew/etc/bash_completion.d ]; then
  for f in /opt/homebrew/etc/bash_completion.d/*; do
    name="$(basename "$f")"
    if [ "$name" == "lpass_bash_completion" ]; then
      name="lpass"
    fi
    ln -sf "$f" "$COMPLETION_PATH/$name"
  done
fi

# [kubeswitch](https://github.com/danielfoehrKn/kubeswitch)
if [ "$(command -v switcher)" ]; then
  # shellcheck source=/dev/null
  source <(switcher init bash)
  alias s=switch
fi

if [ "$(command -v kubectl)" ]; then
  _add_completion kubectl "kubectl completion bash"
  alias k=kubectl
  if ! [ -s "$COMPLETION_PATH/k" ]; then
    cat <<-EOF >"$COMPLETION_PATH/k"
			if declare -F _comp_load >/dev/null 2>&1; then
			  _comp_load kubectl
			elif declare -F _completion_loader >/dev/null 2>&1; then
			  _completion_loader kubectl
			fi
			complete -o default -F __start_kubectl k
EOF
  fi
fi

# [bash-preexec](https://github.com/rcaloras/bash-preexec) from home.packages
# WARN: Also needed for recall
if [ -f ~/.nix-profile/share/bash/bash-preexec.sh ]; then
  # shellcheck source=/dev/null
  source ~/.nix-profile/share/bash/bash-preexec.sh

  # bash-preexec removes ignorespace from HISTCONTROL so it sees every command;
  # drop space-prefixed commands from bash history again, so they don't reach ~/.bash_history
  __drop_space_history() {
    local entry_re='^ *[0-9]+[* ]  '
    [[ $(HISTTIMEFORMAT='' builtin history 1) =~ $entry_re ]] && builtin history -d -1
    return 0
  }
  precmd_functions+=(__drop_space_history)
fi

__notify_start() {
  CMD_START_TIME=$SECONDS
}

__notify_end() {
  if [ -n "$CMD_START_TIME" ]; then
    local elapsed=$((SECONDS - CMD_START_TIME))
    [ $elapsed -ge 10 ] && tput bel
    unset CMD_START_TIME
  fi
}

preexec_functions+=("__notify_start")
precmd_functions+=("__notify_end")

# `delta` also uses this
export BAT_THEME=base16

# recall: history + snippets finder on ctrl-r (tools/recall)
if [ "$(command -v recall)" ]; then
  eval "$(recall init bash)"
fi

# detect WSL
if [[ "$(uname -r)" =~ -WSL2$ ]]; then
  # [wslu](https://github.com/wslutilities/wslu)
  export BROWSER=explorer.exe
fi

# [dagger](https://github.com/dagger/dagger)
if [ "$(command -v dagger)" ]; then
  _add_completion dagger "dagger completion bash --silent"
fi

if [ "$(command -v nvim)" ]; then
  export EDITOR=nvim
  export MANPAGER='nvim +Man!'
elif [ "$(command -v vim)" ]; then
  export EDITOR=vim
elif [ "$(command -v vi)" ]; then
  export EDITOR=vi
fi

# [zoxide](https://github.com/ajeetdsouza/zoxide)
if [ "$(command -v zoxide)" ]; then
  eval "$(zoxide init bash)"
fi

# [fzf](https://github.com/junegunn/fzf)
if [ "$(command -v fzf)" ]; then
  _add_completion fzf "fzf --bash"
  export FZF_DEFAULT_OPTS="--ansi --border=bottom --cycle --header-first --bind=\"ctrl-d:preview-page-down,ctrl-u:preview-page-up\""
fi

# [bws](https://bitwarden.com/products/secrets-manager/)
if [ "$(command -v bws)" ]; then
  _add_completion bws "bws completions bash"
fi

# [ic](https://github.com/containdk/ic)
if [ "$(command -v ic)" ]; then
  _add_completion ic "ic completion bash"

  # shellcheck disable=SC2329
  function _generate_ic_picker_completions {
    cat <<'EOF'
__ic_picker_completions() {
    local cur cache_file
    COMPREPLY=()
    cur="${COMP_WORDS[COMP_CWORD]}"

    # Logic: Use /run/user if it exists (Linux), otherwise use macOS $TMPDIR,
    # and fallback to /tmp if all else fails.
    if [[ -d "/run/user/$(id -u)" ]]; then
        cache_file="/run/user/$(id -u)/ic_clusters_cache"
    else
        cache_file="${TMPDIR:-/tmp}/ic_clusters_cache"
    fi

    # Refresh cache if older than 1 hour (3600s)
    if [[ ! -f "$cache_file" ]] || [[ $(($(date +%s) - $(date -r "$cache_file" +%s))) -gt 3600 ]]; then
        ic get clusters -o json 2>/dev/null | jq -r '.clusters[].id' > "$cache_file" 2>/dev/null
    fi

    local clusters=$(cat "$cache_file" 2>/dev/null)
    COMPREPLY=( $(compgen -W "${clusters}" -- "$cur") )
}

complete -F __ic_picker_completions ic-picker
EOF
  }

  _add_completion ic-picker "_generate_ic_picker_completions"
fi

# [docker-credential-magic](https://github.com/docker-credential-magic/docker-credential-magic)
if [ "$(command -v docker-credential-magic)" ]; then
  DOCKER_CONFIG="$(docker-credential-magic home)"
  export DOCKER_CONFIG
  if ! [ -d "$DOCKER_CONFIG" ]; then
    docker-credential-magic init
  fi
  if [ "$(command -v docker-credential-ghcr-login)" ]; then
    cat <<EOF >"$DOCKER_CONFIG/etc/ghcr.yml"
helper: ghcr-login
domains:
  - ghcr.io
EOF
  fi
fi

# Load additional profiles
# - These are not supposed to be source-controlled
for f in ~/.bash_profile_*; do
  # shellcheck source=/dev/null
  [ -e "$f" ] && source "$f"
done

# Clear function only needed for init
unset -f _add_completion
unset -f _generate_ic_picker_completions

if [ -n "$SSH_CLIENT" ] || [ -n "$SSH_TTY" ]; then
  if command -v tmux &>/dev/null; then
    export BROWSER='tmux display-message -d 0'
  fi
fi

if command -v tmux &>/dev/null; then
  # Actions to do only when inside tmux
  if [ -n "$TMUX" ]; then
    # Automatically clean up child processes on exit/SIGHUP to prevent dangling processes in tmux
    trap 'pkill -P $$ || true' EXIT SIGHUP

    # Create kubeconfig file per tmux session
    if [ -z "$KUBECONFIG" ]; then
      SESSION_ID="$(tmux display-message -p '#{session_id}')"
      SESSION_NUM="${SESSION_ID#\$}"
      export KUBECONFIG="$HOME/.kube/config-tmux-$SESSION_NUM"
    fi
  fi

  # WARN: Keep this at the bottom
  if [ -n "$PS1" ] && [[ ! "$TERM" =~ screen ]] && [[ ! "$TERM" =~ tmux ]] && [ -z "$TMUX" ] && [ -z "$VELVET" ]; then
    if [[ $(tmux list-clients -F '#{session_attached}') -gt 0 ]]; then
      echo "$(tput bold)Another client is already attached to an existing tmux session - choose an option:$(tput sgr0)"
      echo "  [a]ttach to existing session (will detach other client)"
      echo "  [c]reate a new session"
      echo "  [s]hell without tmux session"
      echo "  [*] any other key will exit"
      read -r -n1 TMUX_OPTION
      case $TMUX_OPTION in
      a | A)
        exec tmux attach-session -d
        ;;
      c | C)
        exec tmux new-session
        ;;
      s)
        clear
        ;;
      *)
        exit 0
        ;;
      esac
    else
      # No clients attached, just attach to existing or create new
      exec tmux new-session -A -D -X
    fi
  fi
fi
