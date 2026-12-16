#!/usr/bin/env zsh

# zsh-specific configuration
# NOTE: I do not use oh-my-zsh! This uses antidote instead. Much faster.

source ~/.shellrc

# History -- zsh ignores the bash HIST* vars in .shellrc, so set its own.
# Without SAVEHIST/HISTFILE, macOS's /etc/zshrc caps persistence at 1000 lines
# and a bare Linux box persists nothing.
HISTFILE="$HOME/.zsh_history"
HISTSIZE=50000
SAVEHIST=50000
setopt SHARE_HISTORY      # Share history across sessions
setopt HIST_IGNORE_SPACE  # Don't record commands starting with a space
setopt HIST_VERIFY        # Expand ! history into the prompt, don't run blind

# Basic zsh settings
setopt AUTO_CD            # Just type directory name to cd
setopt EXTENDED_GLOB      # Use extended globbing
setopt NO_CASE_GLOB       # Case insensitive globbing
setopt NUMERIC_GLOB_SORT  # Sort filenames numerically
setopt EXTENDED_HISTORY   # Write timestamps to history
setopt HIST_IGNORE_DUPS   # Don't store duplicates
setopt HIST_FIND_NO_DUPS  # Ignore duplicates in search
setopt HIST_REDUCE_BLANKS # Remove blank lines

# Load antidote plugin manager
# Homebrew where available; otherwise a manual install under ~/.local/share or
# /usr/local.
_antidote_dir=""
if [[ -n "$HOMEBREW_PREFIX" ]]; then # set by brew shellenv in .shellrc
  _antidote_dir="$HOMEBREW_PREFIX/opt/antidote/share/antidote"
elif [[ -d "$HOME/.local/share/antidote" ]]; then
  _antidote_dir="$HOME/.local/share/antidote"
elif [[ -d /usr/local/share/antidote ]]; then
  _antidote_dir="/usr/local/share/antidote"
fi
if [[ -n "$_antidote_dir" ]] && [[ -f "$_antidote_dir/antidote.zsh" ]]; then
  source "$_antidote_dir/antidote.zsh"
  antidote load ${ZDOTDIR:-$HOME}/.zsh_plugins.txt
fi
unset _antidote_dir

# Initialize completions. Must run AFTER antidote so plugin fpath additions
# (zsh-completions) actually register. -C skips the compaudit; do the full
# (slow) rebuild at most once a day.
autoload -Uz compinit
if [[ -n ${ZDOTDIR:-$HOME}/.zcompdump(#qN.mh-24) ]]; then
  compinit -C
else
  compinit
  # compinit leaves an unchanged dump's mtime alone, so every later shell would
  # take this slow path too.
  touch "${ZDOTDIR:-$HOME}/.zcompdump"
fi

# TILed completion -- cached and regenerated when the installed binary changes.
if command -v til >/dev/null 2>&1; then
  _til_completion="$HOME/.cache/til-completion.zsh"
  _til_binary="$(command -v til)"
  if [[ ! -s "$_til_completion" || "$_til_binary" -nt "$_til_completion" ]]; then
    mkdir -p "$HOME/.cache"
    til completion zsh >| "$_til_completion"
  fi
  source "$_til_completion"
  unset _til_completion _til_binary
fi

# just completion that also completes rowspace recipe arguments (deploy targets,
# customers, ...); other justfiles get just's own completion.
if command -v just >/dev/null 2>&1 && [[ -f "$HOME/code/rowspace/tools/just_completion/just-completion.zsh" ]]; then
  source "$HOME/code/rowspace/tools/just_completion/just-completion.zsh"
fi

# Better completion styles
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' # Case insensitive
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}     # Colored completion

# Key bindings (after antidote so history-substring-search widgets exist)
bindkey '^[[A' history-substring-search-up
bindkey '^[[B' history-substring-search-down
bindkey '^[[H' beginning-of-line
bindkey '^[[F' end-of-line
bindkey '^[[3~' delete-char
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word

# fzf keybindings: CTRL-R history, CTRL-T files, ALT-C cd
command -v fzf >/dev/null 2>&1 && eval "$(fzf --zsh)"

# pnpm (macOS install location)
if [[ -d "$HOME/Library/pnpm" ]]; then
  export PNPM_HOME="$HOME/Library/pnpm"
  export PATH="$PNPM_HOME/bin:$PNPM_HOME:$PATH"
fi

# rv (ruby version manager)
# if-block, not `&&`: as the last line, a failed test would leave $? = 1 at
# the first prompt.
if command -v rv >/dev/null 2>&1; then
  eval "$(rv shell init zsh)"
fi
