#!/usr/bin/env bash

# Applies weft.yaml (global instructions, skills, sub-agents, MCP servers and
# hooks) to every coding agent's own user-level files with `weft apply`:
# Claude Code, Codex, pi, omp, Antigravity and Claude Desktop. Anything weft
# placed that weft.yaml no longer declares is removed; see docs/apply.md in
# github.com/michaelfromyeg/weft. env.sh runs this after syncing configs.
#
# Agents not installed yet still get their files, so they're configured on
# first launch.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

repo_root="${script_dir:-$(cd "$(dirname "$0")/.." && pwd)}"

if ! command -v weft >/dev/null 2>&1; then
  log "weft not found (installed by mise: run \`mise install\`); skipping agent config"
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
  updated=$(jq --arg cmd "$old_hook" '.hooks.SessionStart |= map(select(all(.hooks[]; .command != $cmd)))' "$codex_hooks")
  printf '%s\n' "$updated" >"$codex_hooks"
fi

args=(apply "$repo_root")
if [[ $dry != "0" ]]; then
  args+=(--dry-run)
fi
weft "${args[@]}"
