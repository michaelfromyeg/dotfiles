#!/usr/bin/env bash

# Sets up a Claude Code cloud session: my agent instructions, the git settings
# they rely on, and the tools my skills need. `dotfiles env` is for my own
# machines. Skills come from the dotfiles plugin (plugins/dotfiles) instead.
#
# Setup script for a cloud environment (it then runs from main):
#
#   #!/bin/bash
#   curl -fsSL https://raw.githubusercontent.com/michaelfromyeg/dotfiles/main/cloud/setup.sh | bash || true
#
# It downloads single files because a cloud session can't clone or download an
# archive of a repo that isn't attached to it, which is also why it doesn't use
# the helpers in scripts/lib.sh. A step that fails is reported and skipped: a
# setup script that exits non-zero stops the session.
#
# shellcheck disable=SC2329 # the install functions run through `step`

raw="${DOTFILES_RAW:-https://raw.githubusercontent.com/michaelfromyeg/dotfiles/main}"

# Settings to copy from dotfiles/.gitconfig. The rest of it (identity, pager,
# credential helper) would break git here.
git_settings=(
  core.hooksPath
  pull.rebase
  push.default
  fetch.prune
  rebase.autoStash
  merge.conflictstyle
  diff.algorithm
  rerere.enabled
)

say() { echo "[cloud] $*"; }

fetch() { curl -fsSL --retry 2 "$raw/$1" -o "$2"; }

# My rules without the lines marked <!-- local -->, which only make sense on my
# own machines, after what's different here.
install_instructions() {
  fetch cloud/instructions.md "$tmp/cloud.md" &&
    fetch agents/AGENTS.md "$tmp/agents.md" &&
    mkdir -p "$HOME/.claude" &&
    {
      cat "$tmp/cloud.md"
      echo
      grep -v '<!-- local -->$' "$tmp/agents.md"
    } >"$HOME/.claude/CLAUDE.md"
}

install_git_settings() {
  local key value hooks="$HOME/.config/git/hooks"
  mkdir -p "$hooks" &&
    fetch config/git/hooks/pre-commit "$hooks/pre-commit" &&
    chmod +x "$hooks/pre-commit" &&
    fetch dotfiles/.gitconfig "$tmp/gitconfig" || return 1
  for key in "${git_settings[@]}"; do
    value=$(git config -f "$tmp/gitconfig" "$key") || return 1
    git config --global "$key" "$value" || return 1
  done
}

install_agent_browser() { command -v agent-browser || npm install -g agent-browser; }
install_pre_commit() { command -v pre-commit || uv tool install pre-commit; }
# Cloud sessions run setup scripts as root, so no sudo.
install_ffmpeg() { command -v ffmpeg || { apt-get update && apt-get install -y ffmpeg; }; }

step() {
  local name=$1
  shift
  if "$@" >"$tmp/log" 2>&1; then
    say "$name: done"
  else
    say "$name: failed, skipping it"
    tail -n 5 "$tmp/log"
  fi
}

# In a function so that a download cut short runs nothing.
main() {
  if [[ -e $HOME/.mochila ]]; then
    say "mochila manages this machine's agent config; run \`dotfiles env\` instead"
    return 0
  fi
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  step "instructions" install_instructions
  step "git settings" install_git_settings
  step "agent-browser" install_agent_browser
  step "pre-commit" install_pre_commit
  step "ffmpeg" install_ffmpeg
}

main
exit 0
