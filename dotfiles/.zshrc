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

# Completions for tools that can print their own but don't install a file for
# zsh. To add one, append it to the list in the daily rebuild below.
_completion_dir="$HOME/.cache/zsh-completions"
fpath=("$_completion_dir" $fpath)

# _cache_completion NAME COMMAND...: save COMMAND's output as NAME's completion.
_cache_completion() {
  local file="$_completion_dir/_$1" output last
  if (( ! $+commands[$1] )); then
    rm -f "$file"
    return
  fi
  output=$("${@:2}" 2>/dev/null </dev/null)
  # Some scripts end by registering their function without calling it, so the
  # first Tab in each shell would do nothing. Call it too.
  last=${output##*$'\n'}
  if [[ $last == "compdef "* && $output != *funcstack* ]]; then
    output+=$'\n'"${${(z)last}[2]} \"\$@\""
  fi
  # Keep the last good file if the tool fails. The dot hides the partial file
  # from another shell's compinit.
  if [[ $output == "#compdef "* ]]; then
    print -r -- "$output" >| "$_completion_dir/.$1.$$" && mv -f "$_completion_dir/.$1.$$" "$file"
  fi
}

# Initialize completions. Must run AFTER antidote so plugin fpath additions
# (zsh-completions) actually register. -C skips the compaudit; do the full
# (slow) rebuild at most once a day.
autoload -Uz compinit
if [[ -n ${ZDOTDIR:-$HOME}/.zcompdump(#qN.mh-24) ]]; then
  compinit -C
else
  mkdir -p "$_completion_dir"
  # In a subshell, so the background jobs don't print job notices.
  (
    for _tool in docker esc kubectl kubelogin pnpm rex tailscale til; do
      _cache_completion $_tool $_tool completion zsh &
    done
    _cache_completion bun env SHELL=zsh bun completions &
    _cache_completion cargo rustup completions zsh cargo &
    _cache_completion linear linear completions zsh &
    _cache_completion rustup rustup completions zsh &
    _cache_completion uv uv generate-shell-completion zsh &
    _cache_completion uvx uvx --generate-shell-completion zsh &
    wait
  )
  # compinit only rebuilds its dump when the number of completion files
  # changes, so it misses one tool replacing another. Start over instead.
  rm -f "${ZDOTDIR:-$HOME}/.zcompdump"
  compinit
fi
unset _completion_dir
unfunction _cache_completion

# dotfiles: script names and run.sh's flags.
_dotfiles() {
  local -a scripts=(~/code/dotfiles/scripts/*.sh(N*:t:r))
  _arguments "1:script:($scripts)" \
    '--dry[list the scripts that would run]' \
    '--drier[run the scripts without changing anything]' \
    '(-v --verbose)'{-v,--verbose}'[also print what was already up to date]'
}
compdef _dotfiles dotfiles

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
