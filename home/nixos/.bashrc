# shellcheck shell=bash
# ~/.bashrc: executed by bash(1) for non-login shells.
# - Portable: needs only bash and the tools on PATH
# - Nix specifics (PATH, session variables, completions) live in nix/home/home.nix,
#   which sources this file as ~/.bashrc_extra
# - Without nix, also link .bash_profile_nixless as ~/.bash_profile_nixless

#######
# Guard
#######

# If not running interactively, don't do anything
case $- in
*i*) ;;
*) return ;;
esac

######
# PATH
######

# Dotfiles
# - also when after /bin: macOS path_helper moves system dirs first in nested login shells (e.g. tmux)
if [[ ":$PATH:" != *":$HOME/bin:"* || ":$PATH:" == *":/bin:"*"$HOME/bin:"* ]]; then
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

#############
# Environment
#############

if [ "$(command -v nvim)" ]; then
  export EDITOR=nvim
  export MANPAGER='nvim +Man!'
elif [ "$(command -v vim)" ]; then
  export EDITOR=vim
elif [ "$(command -v vi)" ]; then
  export EDITOR=vi
fi

# make less more friendly for non-text input files, see lesspipe(1)
[ "$(command -v lesspipe)" ] && eval "$(SHELL=/bin/sh lesspipe)"

# `delta` also uses this
export BAT_THEME=base16

# [fzf](https://github.com/junegunn/fzf)
if [ "$(command -v fzf)" ]; then
  export FZF_DEFAULT_OPTS="--ansi --border=bottom --cycle --header-first --bind=\"ctrl-d:preview-page-down,ctrl-u:preview-page-up\""
fi

# detect WSL
if [[ "$(uname -r)" =~ -WSL2$ ]]; then
  # [wslu](https://github.com/wslutilities/wslu)
  export BROWSER=explorer.exe
fi

if [ -n "$SSH_CLIENT" ] || [ -n "$SSH_TTY" ]; then
  if command -v tmux &>/dev/null; then
    export BROWSER='tmux display-message -d 0'
  fi
fi

########
# Prompt
########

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
    if [ "$(command -v tput)" ] && tput setaf 1 >&/dev/null; then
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
    exitcode_prompt=" ${color_prompt+$red} $EXIT${color_prompt+$reset}"
  fi

  local venv_prompt
  if [ -n "$VIRTUAL_ENV" ]; then
    local venv_name
    venv_name=$(basename "$VIRTUAL_ENV")
    venv_prompt=" ${color_prompt+$magenta} ${venv_name}${color_prompt+$reset}"
  fi

  local dir_prompt="${color_prompt+$blue}\w${color_prompt+$reset}"

  PS1="$dir_prompt"
  PS1+="$venv_prompt"
  PS1+="$exitcode_prompt"
  PS1+="\nλ "
}

PROMPT_COMMAND=__prompt_command

#########
# Aliases
#########

# enable color support of ls and also add handy aliases
if [ "$(command -v dircolors)" ]; then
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

if [ "$(command -v kubectl)" ]; then
  # completion: ~/.local/share/bash-completion/completions/k
  alias k=kubectl
fi

if [ -f ~/.bash_aliases ]; then
  # shellcheck source=/dev/null
  . ~/.bash_aliases
fi

#############
# Completions
#############

# Place completions here for lazy loading
# - note that filename must match command name
# - tool completions come from nix packages, or from ~/.bash_profile_nixless without nix
COMPLETION_PATH=~/.local/share/bash-completion/completions
mkdir -p "$COMPLETION_PATH"

# Homebrew completions
# - symlink into completions directory for lazy loading
if [ -d /opt/homebrew/etc/bash_completion.d ]; then
  for f in /opt/homebrew/etc/bash_completion.d/*; do
    name="${f##*/}"
    if [ "$name" == "lpass_bash_completion" ]; then
      name="lpass"
    fi
    [ -L "$COMPLETION_PATH/$name" ] || ln -sf "$f" "$COMPLETION_PATH/$name"
  done
fi

############
# Tool init
############

# [bash-preexec](https://github.com/rcaloras/bash-preexec)
# WARN: Also needed for recall
for f in ~/.nix-profile/share/bash/bash-preexec.sh \
  /opt/homebrew/etc/profile.d/bash-preexec.sh \
  /usr/share/bash-preexec/bash-preexec.sh; do
  if [ -f "$f" ]; then
    # shellcheck source=/dev/null
    source "$f"

    # bash-preexec removes ignorespace from HISTCONTROL so it sees every command;
    # drop space-prefixed commands from bash history again, so they don't reach ~/.bash_history
    __drop_space_history() {
      local entry_re='^ *[0-9]+[* ]  '
      [[ $(HISTTIMEFORMAT='' builtin history 1) =~ $entry_re ]] && builtin history -d -1
      return 0
    }
    precmd_functions+=(__drop_space_history)
    break
  fi
done

# Bell when a command took 10s or more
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

# recall: history + snippets finder on ctrl-r (tools/recall)
if [ "$(command -v recall)" ]; then
  eval "$(recall init bash)"
fi

# [zoxide](https://github.com/ajeetdsouza/zoxide)
if [ "$(command -v zoxide)" ]; then
  eval "$(zoxide init bash)"
fi

##############
# tmux session
##############

# Actions to do only when inside tmux
if [ -n "$TMUX" ] && command -v tmux &>/dev/null; then
  # Automatically clean up child processes on exit/SIGHUP to prevent dangling processes in tmux
  trap 'pkill -P $$ || true' EXIT SIGHUP

  # Create kubeconfig file per tmux session
  if [ -z "$KUBECONFIG" ]; then
    SESSION_ID="$(tmux display-message -p '#{session_id}')"
    SESSION_NUM="${SESSION_ID#\$}"
    export KUBECONFIG="$HOME/.kube/config-tmux-$SESSION_NUM"
  fi
fi

################
# Local profiles
################

# Load additional profiles
# - These are not supposed to be source-controlled
for f in ~/.bash_profile_*; do
  # shellcheck source=/dev/null
  [ -e "$f" ] && source "$f"
done

###################
# tmux auto-attach
###################

# WARN: Keep this at the bottom
if command -v tmux &>/dev/null && [ -n "$PS1" ] && [[ ! "$TERM" =~ screen ]] && [[ ! "$TERM" =~ tmux ]] && [ -z "$TMUX" ] && [ -z "$VELVET" ]; then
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
