#!/usr/bin/env bash

# Registers the user-scoped MCP servers declared in agents/mcp-servers.json
# with every coding agent that's installed: Claude Code, Codex, pi and omp.
#
# Additive only: a server an agent already has is skipped (not updated), and
# servers removed from mcp-servers.json stay registered. To change a server's
# config, remove it from each agent and rerun.
#
# Claude Code and Codex keep MCP servers in files they also write their own
# state to (~/.claude.json, ~/.codex/config.toml), so their CLIs edit those in
# place. pi and omp read a plain mcp.json, which is merged here directly.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

servers="${script_dir:-$(cd "$(dirname "$0")/.." && pwd)}/agents/mcp-servers.json"

if ! command -v jq >/dev/null 2>&1; then
  log "jq not found; skipping MCP setup"
  exit 0
fi

failures=0

register_with_claude() {
  local claude_json="$HOME/.claude.json"
  while IFS=$'\t' read -r name config; do
    if [ -f "$claude_json" ] && jq -e --arg n "$name" '.mcpServers // {} | has($n)' "$claude_json" >/dev/null 2>&1; then
      continue
    fi
    if ! run_cmd claude mcp add-json --scope user "$name" "$config"; then
      log "failed to add MCP server to Claude Code: $name"
      failures=$((failures + 1))
    fi
  done < <(jq -r 'to_entries[] | "\(.key)\t\(.value | tojson)"' "$servers")
}

register_with_codex() {
  local registered
  registered=$(codex mcp list --json 2>/dev/null || echo '[]')
  while IFS=$'\t' read -r name config; do
    if jq -e --arg n "$name" 'any(.[]; .name == $n)' <<<"$registered" >/dev/null; then
      continue
    fi
    local args=()
    if jq -e 'has("url")' <<<"$config" >/dev/null; then
      args=(--url "$(jq -r '.url' <<<"$config")")
    else
      while IFS= read -r env_pair; do
        args+=(--env "$env_pair")
      done < <(jq -r '.env // {} | to_entries[] | "\(.key)=\(.value)"' <<<"$config")
      args+=(--)
      while IFS= read -r word; do
        args+=("$word")
      done < <(jq -r '.command, (.args // [])[]' <<<"$config")
    fi
    if ! run_cmd codex mcp add "$name" "${args[@]}"; then
      log "failed to add MCP server to Codex: $name"
      failures=$((failures + 1))
    fi
  done < <(jq -r 'to_entries[] | "\(.key)\t\(.value | tojson)"' "$servers")
}

# pi and omp share one format: {"mcpServers": {name: config}}. Servers already
# in the file win, matching the add-only behavior above.
merge_into_mcp_json() {
  local mcp_json=$1
  local existing='{}'
  [ -f "$mcp_json" ] && existing=$(cat "$mcp_json")
  local merged
  merged=$(jq --slurpfile declared "$servers" '.mcpServers = ($declared[0] + (.mcpServers // {}))' <<<"$existing")
  if [ "$merged" != "$existing" ]; then
    run_cmd mkdir -p "$(dirname "$mcp_json")"
    if [[ $dry != "1" ]] && [[ $dry != "2" ]]; then
      printf '%s\n' "$merged" >"$mcp_json"
    fi
    log "updated $mcp_json"
  fi
}

# Files are written even before pi/omp are installed, like their AGENTS.md
# (see env.sh), so they're configured on first launch.
command -v claude >/dev/null 2>&1 && register_with_claude
command -v codex >/dev/null 2>&1 && register_with_codex
merge_into_mcp_json "$HOME/.pi/agent/mcp.json"
merge_into_mcp_json "$HOME/.omp/agent/mcp.json"

if [[ $failures -gt 0 ]]; then
  log "$failures server(s) failed"
  exit 1
fi

log "up to date"
