#!/usr/bin/env bash

# Tests for cloud/setup.sh, run against this checkout with fake installers.
# Usage: bash tests/cloud.sh

root="$(cd "$(dirname "$0")/.." && pwd)"
failures=0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

expect() {
  if [[ $2 != "$3" ]]; then
    echo "FAIL: $1: expected '$3', got '$2'"
    failures=$((failures + 1))
  fi
}

# Stand-ins for everything the script would install or install with.
mkdir "$tmp/bin"
for tool in npm uv apt-get agent-browser pre-commit ffmpeg; do
  printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/$tool"
  chmod +x "$tmp/bin/$tool"
done

# setup HOME [SOURCE]: run the script with files from SOURCE (this checkout).
setup() {
  mkdir -p "$1"
  env -u GIT_CONFIG_GLOBAL -u XDG_CONFIG_HOME HOME="$1" PATH="$tmp/bin:/usr/bin:/bin" \
    DOTFILES_RAW="file://${2:-$root}" bash "$root/cloud/setup.sh" 2>&1
}

installed="$tmp/home/.claude/CLAUDE.md"
output=$(setup "$tmp/home")
expect "a run with everything available exits zero" "$?" 0
expect "every step succeeds" "$(grep -c 'failed' <<<"$output")" 0
expect "the cloud section comes first" "$(head -n 1 "$installed")" "# Cloud session"
# shellcheck disable=SC2016 # literal backticks
expect "my branch naming rule is there" "$(grep -c '^- Name branches `michaelfromyeg--<descriptive-name>`' "$installed")" 1
expect "the last section is there" "$(grep -c '^# Testing principles$' "$installed")" 1

# A new rule about my machines has to be marked <!-- local --> in AGENTS.md.
# shellcheck disable=SC2016 # literal backticks
expect "no rule that needs my machines" \
  "$(grep -nE '<!-- local -->|Worktrunk|`wt |Rex([^a-z]|$)|Homebrew|Brewfile|agent-tag|agent-env|pr-feedback|dotfiles-private' "$installed")" ""

expect "git settings come from .gitconfig" "$(HOME="$tmp/home" git config --global pull.rebase)" true
expect "the pager stays unset" "$(HOME="$tmp/home" git config --global core.pager)" ""
expect "the global pre-commit hook is executable" \
  "$([[ -x $tmp/home/.config/git/hooks/pre-commit ]] && echo yes)" yes

# Hide the agent-browser stand-in, so it gets "installed" with an npm that fails.
rm "$tmp/bin/agent-browser"
printf '#!/bin/sh\necho "no network"\nexit 1\n' >"$tmp/bin/npm"
output=$(setup "$tmp/no-npm")
expect "a failed step still exits zero" "$?" 0
expect "a failed step is reported with its output" \
  "$(grep -A 1 '^\[cloud\] agent-browser' <<<"$output")" \
  "[cloud] agent-browser: failed, skipping it
no network"
expect "the steps after it still run" "$(grep -c '^\[cloud\] ffmpeg: done' <<<"$output")" 1

mkdir "$tmp/empty"
output=$(setup "$tmp/offline" "$tmp/empty")
expect "a failed download still exits zero" "$?" 0
expect "a failed download is reported" "$(grep -c '^\[cloud\] instructions: failed' <<<"$output")" 1
expect "a failed download writes no instructions" \
  "$([[ -e $tmp/offline/.claude/CLAUDE.md ]] && echo yes)" ""

mkdir -p "$tmp/mine/.weft"
setup "$tmp/mine" >/dev/null
expect "a machine weft manages is left alone" "$([[ -e $tmp/mine/.claude ]] && echo yes)" ""

if [[ $failures -gt 0 ]]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "All cloud tests passed"
