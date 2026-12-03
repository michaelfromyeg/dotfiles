#!/usr/bin/env bash

# Registers the user-scoped MCP servers declared in agents/mcp-servers.json
# with every coding agent: Claude Code, Codex, pi, omp and Antigravity.
#
# A server with an "agents" list goes only to those agents (claude, codex, pi,
# omp, antigravity); without one it goes to all. Use it to skip agents that
# already have a first-party integration for the same service.
#
# Additive only: a server an agent already has is skipped (not updated), and
# servers removed from mcp-servers.json stay registered. To change a server's
# config, remove it from each agent and rerun.
#
# Claude Code and Codex keep MCP servers in files they also write their own
# state to (~/.claude.json, ~/.codex/config.toml), so their CLIs edit those in
# place. pi, omp and Antigravity read a plain JSON file, merged here directly.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

servers="${script_dir:-$(cd "$(dirname "$0")/.." && pwd)}/agents/mcp-servers.json"

if ! command -v jq >/dev/null 2>&1; then
  log "jq not found; skipping MCP setup"
  exit 0
fi

failures=0

# servers_for AGENT: the servers meant for AGENT, without the "agents" key
# (or the file's "$schema" reference, which isn't a server).
servers_for() {
  jq --arg agent "$1" 'del(."$schema") | with_entries(select(.value.agents == null or (.value.agents | index($agent)))) | map_values(del(.agents))' "$servers"
}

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
  done < <(servers_for claude | jq -r 'to_entries[] | "\(.key)\t\(.value | tojson)"')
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
  done < <(servers_for codex | jq -r 'to_entries[] | "\(.key)\t\(.value | tojson)"')
}

# merge_into_mcp_json AGENT FILE: these agents share one format,
# {"mcpServers": {name: config}}, except that Antigravity names an HTTP
# server's address serverUrl instead of url. Servers already in the file win,
# matching the add-only behavior above.
merge_into_mcp_json() {
  local agent=$1 mcp_json=$2
  local existing='{}'
  [ -f "$mcp_json" ] && existing=$(jq . "$mcp_json")
  local declared
  declared=$(servers_for "$agent")
  if [[ $agent == "antigravity" ]]; then
    declared=$(jq 'map_values(if has("url") then {serverUrl: .url} + del(.url, .type) else . end)' <<<"$declared")
  fi
  local merged
  merged=$(jq --argjson declared "$declared" '.mcpServers = ($declared + (.mcpServers // {}))' <<<"$existing")
  if [ "$merged" != "$existing" ]; then
    run_cmd mkdir -p "$(dirname "$mcp_json")"
    if [[ $dry != "1" ]] && [[ $dry != "2" ]]; then
      printf '%s\n' "$merged" >"$mcp_json"
    fi
    log "updated $mcp_json"
  fi
}

# Files are written even before their agent is installed, like its AGENTS.md
# (see env.sh), so it's configured on first launch.
command -v claude >/dev/null 2>&1 && register_with_claude
command -v codex >/dev/null 2>&1 && register_with_codex
merge_into_mcp_json pi "$HOME/.pi/agent/mcp.json"
merge_into_mcp_json omp "$HOME/.omp/agent/mcp.json"
merge_into_mcp_json antigravity "$HOME/.gemini/config/mcp_config.json"

if [[ $failures -gt 0 ]]; then
  log "$failures server(s) failed"
  exit 1
fi

log "up to date"
