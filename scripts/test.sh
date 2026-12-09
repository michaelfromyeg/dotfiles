#!/usr/bin/env bash

# Sanity check: are the tools the other scripts install on PATH, and do the
# deployed configs still match this repo? Exits non-zero if anything is off,
# with a hint for which script to rerun.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

repo_root="${script_dir:-$(cd "$(dirname "$0")/.." && pwd)}"
failures=0

fail() {
  log "FAIL: $*"
  failures=$((failures + 1))
}

# Grouped by the script that installs them, so a failure says what to rerun.
check_tools() {
  local script=$1
  shift
  for tool in "$@"; do
    check_cmd "$tool" >/dev/null || fail "$tool not found (rerun: dotfiles $script)"
  done
}

check_tools ui git gh jq fzf rg fd bat eza zoxide lazygit delta oh-my-posh
check_tools languages mise node pnpm go gopls cargo uv bun omp
check_tools neovim nvim

if ! gh extension list 2>/dev/null | grep -q 'github/gh-stack'; then
  fail "gh-stack not installed (rerun: dotfiles ui)"
fi

# env.sh copies these; a difference means the repo changed since the last sync
# (or the deployed copy was edited by hand).
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
check_synced() {
  local src=$1 dest=$2
  if ! cmp -s "$repo_root/$src" "$dest"; then
    fail "$dest differs from $src (rerun: dotfiles env)"
  fi
}

check_synced dotfiles/.shellrc "$HOME/.shellrc"
check_synced dotfiles/.zshrc "$HOME/.zshrc"
check_synced dotfiles/.gitconfig "$HOME/.gitconfig"
check_synced agents/AGENTS.md "$HOME/.claude/CLAUDE.md"
check_synced agents/AGENTS.md "$HOME/.codex/AGENTS.md"
check_synced agents/AGENTS.md "$HOME/.pi/agent/AGENTS.md"
check_synced agents/AGENTS.md "$HOME/.omp/agent/AGENTS.md"
check_synced agents/AGENTS.md "$HOME/.gemini/GEMINI.md"

# env.sh merges settings.json rather than copying it, so the live file may
# carry extra keys; it's in sync when merging the repo's copy changes nothing.
claude_settings="$HOME/.claude/settings.json"
if ! jq -e --slurpfile repo "$repo_root/claude/settings.json" '. == (. * $repo[0])' "$claude_settings" >/dev/null 2>&1; then
  fail "$claude_settings is missing settings from claude/settings.json (rerun: dotfiles env)"
fi
check_synced config/mise/config.toml "$config_home/mise/config.toml"

# Agents run commands in non-interactive zsh (zsh -c / -lc) but write bash;
# .agentrc, via .zshenv, makes zsh split words, pass unmatched globs through
# and index arrays from 0 when it detects one.
if command -v zsh >/dev/null 2>&1; then
  bash_like='[[ -o sh_word_split && ! -o nomatch && -o ksh_arrays ]]'
  for agent_var in CLAUDECODE=1 CODEX_THREAD_ID=test AI_AGENT=test; do
    if ! env -u DOTFILES_AGENT_SHELL "$agent_var" zsh -c "$bash_like" </dev/null >/dev/null 2>&1; then
      fail "zsh doesn't act like bash for agents ($agent_var; check .agentrc and .zshenv; rerun: dotfiles env)"
    fi
  done
  if env -u CLAUDECODE -u AI_AGENT -u CODEX_THREAD_ID -u PI_CODING_AGENT -u GEMINI_CLI -u DOTFILES_AGENT_SHELL \
    zsh -c "$bash_like" </dev/null >/dev/null 2>&1; then
    fail "zsh acts like bash outside agents too (check .agentrc)"
  fi
  zsh_script=$(mktemp)
  printf '%s\n' "$bash_like" >"$zsh_script"
  if CLAUDECODE=1 zsh "$zsh_script" </dev/null >/dev/null 2>&1; then
    fail "zsh scripts act like bash for agents; they need zsh semantics (check .agentrc)"
  fi
  rm -f "$zsh_script"
  if CLAUDECODE=1 zsh -i -c '[[ -o ksh_arrays ]]' </dev/null >/dev/null 2>&1; then
    fail "interactive zsh has ksh_arrays for agents; startup plugins need 1-based arrays (check .agentrc)"
  fi
fi

if [[ "$(uname -s)" == "Darwin" ]]; then
  check_synced config/ghostty/config "$config_home/ghostty/config"

  if ! brew bundle check --file="$repo_root/Brewfile" &>/dev/null; then
    fail "Brewfile not satisfied (rerun: dotfiles ui)"
  fi

  if ! launchctl print "gui/$(id -u)/com.michaelfromyeg.dotfiles-update" &>/dev/null; then
    fail "daily update job not loaded (rerun: dotfiles daily-update)"
  fi

  # The font can be installed yet unregistered with macOS, and then Ghostty
  # silently falls back to its default font.
  # Ghostty only puts its CLI on PATH in its own terminals, so fall back to
  # the app bundle (e.g. when running under Rex).
  ghostty_bin=$(command -v ghostty || echo /Applications/Ghostty.app/Contents/MacOS/ghostty)
  font=$(sed -n 's/^font-family *= *//p' "$repo_root/config/ghostty/config")
  if [[ ! -x "$ghostty_bin" ]]; then
    fail "Ghostty not installed (rerun: dotfiles ui)"
  elif [[ -n "$font" ]] && ! "$ghostty_bin" +list-fonts --family="$font" 2>/dev/null | grep -q .; then
    fail "Ghostty can't find the font '$font' (is it installed and registered with macOS?)"
  fi
fi

if [[ $failures -gt 0 ]]; then
  log "$failures check(s) failed"
  exit 1
fi

log "All checks passed"
