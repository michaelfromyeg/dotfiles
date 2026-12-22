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

# weft comes from mise (config/mise/config.toml), at the version pinned there.
# Going through `mise exec` installs it on a fresh machine, where env.sh runs
# before languages.sh; a dry run only uses it if it's already installed.
weft_tool="github:michaelfromyeg/weft"
if command -v mise >/dev/null 2>&1 && { ! is_dry || mise where "$weft_tool" >/dev/null 2>&1; }; then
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
if ! is_dry && jq -e --arg cmd "$old_hook" 'any(.hooks.SessionStart[]?.hooks[]?; .command == $cmd)' "$codex_hooks" >/dev/null 2>&1; then
  log "Removing the old agent-env hook from $codex_hooks"
  tmp="$codex_hooks.tmp.$$"
  if jq --arg cmd "$old_hook" '.hooks.SessionStart |= map(select(all(.hooks[]; .command != $cmd)))' "$codex_hooks" >"$tmp"; then
    mv "$tmp" "$codex_hooks"
  else
    rm -f "$tmp"
    log "WARNING: couldn't rewrite $codex_hooks; the old agent-env hook is still there"
  fi
fi

dry_args=()
if is_dry; then
  dry_args+=(--dry-run)
fi
"${weft[@]}" apply "$repo_root" "${dry_args[@]}" || exit $?

# An optional second repo can add its own weft.yaml.
if [[ -f $private_root/weft.yaml ]]; then
  "${weft[@]}" apply "$private_root" "${dry_args[@]}" || exit $?
else
  log "No $private_root; skipping private skills"
fi

# set_skill_overrides FILE STATE SKILL...: set Claude Code's skillOverrides
# entry for each SKILL to STATE ("on" or "off") in the settings FILE, creating
# the file if needed and keeping its other keys.
set_skill_overrides() {
  local settings=$1 state=$2 tmp
  shift 2
  if is_dry; then
    log "Would set $* to $state in $settings"
    return
  fi
  [[ -f $settings ]] || echo '{}' >"$settings"
  tmp="$settings.tmp.$$"
  if jq --arg state "$state" '.skillOverrides = ((.skillOverrides // {}) + ($ARGS.positional | map({(.): $state}) | add))' "$settings" --args "$@" >"$tmp"; then
    cat "$tmp" >"$settings"
  else
    log "WARNING: couldn't update skillOverrides in $settings"
  fi
  rm -f "$tmp"
}

# The private skills are about work at Rowspace, so Claude Code hides them
# (user settings) except in ~/code/rowspace and its worktrees, whose gitignored
# settings.local.json shows them again; local settings win over user settings.
# wt copies settings.local.json into each new worktree (rowspace's
# .worktreeinclude), so only the checkouts that exist now need it here. Other
# agents have no per-project switch and see the skills everywhere.
private_skills=()
for dir in "$private_root"/skills/*/; do
  [[ -f $dir/SKILL.md ]] && private_skills+=("$(basename "$dir")")
done
rowspace="$HOME/code/rowspace"
if [[ ${#private_skills[@]} -gt 0 ]] && command -v jq >/dev/null 2>&1; then
  set_skill_overrides "$HOME/.claude/settings.json" off "${private_skills[@]}"
  if [[ -d $rowspace/.git ]]; then
    while IFS= read -r checkout; do
      [[ -d $checkout/.claude ]] && set_skill_overrides "$checkout/.claude/settings.local.json" on "${private_skills[@]}"
    done < <(git -C "$rowspace" worktree list --porcelain | sed -n 's/^worktree //p')
  fi
fi

# The homelab plugin (agents/homelab) holds ${NAME} placeholders, since this repo
# is public. Fill them from mcp.env (KEY=value lines, parsed rather than
# sourced) into a private copy, leave out servers with a value missing, and
# apply that copy. Keeps the filled-in URLs out of the log.
homelab_src="$repo_root/agents/homelab"
secrets_file="$XDG_CONFIG_HOME/dotfiles/mcp.env"
homelab_out="${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles/homelab"
if is_dry; then
  homelab_out=$(mktemp -d)
  trap 'rm -rf "$homelab_out"' EXIT
fi
if ! command -v jq >/dev/null 2>&1; then
  log "jq not found; skipping the homelab MCP servers"
  exit 0
fi
if [[ ! -f $secrets_file ]]; then
  log "No $secrets_file; skipping the homelab MCP servers"
  exit 0
fi
vars='{}'
while IFS= read -r line || [[ -n $line ]]; do
  line=${line%$'\r'}
  [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
  value=${line#*=}
  value=${value#\"}
  value=${value%\"}
  vars=$(jq --arg k "${line%%=*}" --arg v "$value" '.[$k] = $v' <<<"$vars")
done <"$secrets_file"

placeholder='\$\{(?<name>[A-Za-z_][A-Za-z0-9_]*)\}'
rm -rf "$homelab_out"
mkdir -p "$homelab_out"
chmod 700 "$homelab_out"
tr -d '\r' <"$homelab_src/weft.yaml" >"$homelab_out/weft.yaml"
kept=0
for server in "$homelab_src"/mcp/*/server.json; do
  name=$(basename "$(dirname "$server")")
  missing=$(jq -r --argjson vars "$vars" --arg re "$placeholder" \
    '[.. | strings | match($re; "g").captures[0].string | select(($vars[.] // "") == "")] | unique | join(", ")' "$server")
  if [[ -n $missing ]]; then
    log "Skipping homelab MCP server $name: set $missing in $secrets_file"
    sed -i.bak "\#^  - mcp: mcp/$name\$#d" "$homelab_out/weft.yaml"
    rm -f "$homelab_out/weft.yaml.bak"
    continue
  fi
  mkdir -p "$homelab_out/mcp/$name"
  jq --argjson vars "$vars" --arg re "$placeholder" \
    'walk(if type == "string" then gsub($re; $vars[.name]) else . end)' "$server" >"$homelab_out/mcp/$name/server.json"
  kept=$((kept + 1))
done
chmod -R go-rwx "$homelab_out"
if [[ $kept -eq 0 ]]; then
  log "No homelab MCP server has all its values; nothing to apply"
  exit 0
fi
"${weft[@]}" apply "$homelab_out" "${dry_args[@]}" | sed -E 's#/t/[^/[:space:]"]+/mcp#/t/<token>/mcp#g'
exit "${PIPESTATUS[0]}"
