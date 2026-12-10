#!/usr/bin/env bash

# Applies weft.yaml (global instructions, skills, sub-agents, MCP servers,
# hooks and settings) to every coding agent's own user-level files with
# `weft apply`: Claude Code, Codex, Cursor, OpenCode, pi, omp, Antigravity and
# Claude Desktop. Anything weft
# placed that weft.yaml no longer declares is removed; see docs/apply.md in
# github.com/michaelfromyeg/weft. env.sh runs this after syncing configs (so
# mise's config is in place); a full run.sh pass also runs it on its own.
# Both are fine: a second apply changes nothing.
#
# Agents not installed yet still get their files, so they're configured on
# first launch.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

repo_root="${script_dir:-$(cd "$(dirname "$0")/.." && pwd)}"

# weft comes from mise (config/mise/config.toml), at the version pinned there.
# Going through `mise exec` installs it on a fresh machine, where env.sh runs
# before languages.sh; a dry run only uses it if it's already installed.
weft_tool="github:michaelfromyeg/weft"
if command -v mise >/dev/null 2>&1 && { [[ $dry == "0" ]] || mise where "$weft_tool" >/dev/null 2>&1; }; then
  weft=(mise exec "$weft_tool" -- weft)
elif ! command -v mise >/dev/null 2>&1 && command -v weft >/dev/null 2>&1; then
  weft=(weft)
else
  log "WARNING: weft isn't installed (it comes from mise); skipping agent config. Run \`dotfiles languages\`, then \`dotfiles agents\`."
  exit 0
fi

# One-time migration: env.sh used to add the agent-env SessionStart hook to
# ~/.codex/hooks.json with $HOME expanded. weft now places a portable one, so
# drop the old entry rather than run the hook twice. Safe to delete once every
# machine has run this.
codex_hooks="$HOME/.codex/hooks.json"
old_hook="$HOME/bin/agent-env"
if [[ $dry == "0" ]] && jq -e --arg cmd "$old_hook" 'any(.hooks.SessionStart[]?.hooks[]?; .command == $cmd)' "$codex_hooks" >/dev/null 2>&1; then
  log "Removing the old agent-env hook from $codex_hooks"
  tmp="$codex_hooks.tmp.$$"
  if jq --arg cmd "$old_hook" '.hooks.SessionStart |= map(select(all(.hooks[]; .command != $cmd)))' "$codex_hooks" >"$tmp"; then
    mv "$tmp" "$codex_hooks"
  else
    rm -f "$tmp"
    log "WARNING: couldn't rewrite $codex_hooks; the old agent-env hook is still there"
  fi
fi

args=(apply "$repo_root")
if [[ $dry != "0" ]]; then
  args+=(--dry-run)
fi
"${weft[@]}" "${args[@]}"
