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
  warn "Weft isn't installed (it comes from mise); skipping agent config. Run \`dotfiles languages\`, then \`dotfiles agents\`."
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
    warn "Couldn't rewrite $codex_hooks; the old agent-env hook is still there"
  fi
fi

dry_args=()
if is_dry; then
  dry_args+=(--dry-run)
fi

# group_checkouts: a project component goes into every checkout and worktree of
# its repo, and weft prints a line for each. Print one line per file instead:
# "write  .agents/agents/x.md in 26 checkouts". The path splits at the agent's
# config directory (.claude, .opencode...), the last dot directory in it, since
# a checkout can itself be under .claude/worktrees. Directly under ~ is the user
# config, not a checkout.
group_checkouts() {
  awk '
    {
      key = $0
      if (match($0, /^  [a-z]+ +[^ ]+\/\.[^ \/]+\//)) {
        checkout = substr($0, 1, RLENGTH - 1)
        sub(/\/[^\/]+$/, "", checkout)
        match($0, /^  [a-z]+ +/)
        verb = substr($0, 1, RLENGTH)
        if (checkout != verb "~") key = verb substr($0, length(checkout) + 2)
      }
      if (!(key in count)) order[++keys] = key
      count[key]++
      line[key] = $0
    }
    END {
      for (i = 1; i <= keys; i++) {
        key = order[i]
        print (count[key] > 1 && key != line[key]) ? key " in " count[key] " checkouts" : line[key]
      }
    }'
}

# apply_weft DIR: weft repeats its warnings and its list of settings an agent
# doesn't support on every apply. Show each warning once, and the rest only with
# --verbose or on failure, as with the full list of checkouts. A skip that ends
# "is installed" means an agent is too old, so keep it. Homelab URLs hold
# tokens, so hide those too.
weft_warnings=""
apply_weft() {
  local output status
  output=$("${weft[@]}" apply "$1" ${dry_args[@]+"${dry_args[@]}"} 2>&1)
  status=$?
  output=$(sed -E 's#/t/[^/[:space:]"]+/mcp#/t/<token>/mcp#g' <<<"$output")
  if [[ $status == 0 ]] && ! is_verbose; then
    output=$(awk '(/^  skip / && !/ is installed$/) || /: (made|would make) 0 change/ { next } 1' <<<"$output" | grep -vxF "$weft_warnings")
    weft_warnings+=$(grep '^!' <<<"$output")$'\n'
    output=$(group_checkouts <<<"$output")
  fi
  [[ -z $output ]] || sed -E 's/^([^ ])/  \1/' <<<"$output"
  return "$status"
}

apply_weft "$repo_root" || exit $?

# An optional second repo can add its own weft.yaml.
if [[ -f $private_root/weft.yaml ]]; then
  apply_weft "$private_root" || exit $?
else
  detail "No $private_root; skipping private skills"
fi

# One-time migration: Claude Code used to hide the private skills through
# skillOverrides set to "off" in user settings. weft now places them only in the
# projects they belong to, so drop those entries. Safe to delete once every
# machine has run this.
claude_settings="$HOME/.claude/settings.json"
if ! is_dry && jq -e '.skillOverrides // {} | any(.[]; . == "off")' "$claude_settings" >/dev/null 2>&1; then
  private_skills=()
  for dir in "$private_root"/plugins/dotfiles-private/skills/*/ "$private_root"/skills/*/; do
    [[ -f $dir/SKILL.md ]] && private_skills+=("$(basename "$dir")")
  done
  tmp="$claude_settings.tmp.$$"
  if jq '.skillOverrides |= with_entries(select(.value != "off" or (.key | IN($ARGS.positional[]) | not))) | if .skillOverrides == {} then del(.skillOverrides) else . end' "$claude_settings" --args "${private_skills[@]}" >"$tmp"; then
    cat "$tmp" >"$claude_settings"
  else
    warn "Couldn't remove the old skillOverrides from $claude_settings"
  fi
  rm -f "$tmp"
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
  warn "jq not found; skipping the homelab MCP servers"
  exit 0
fi
if [[ ! -f $secrets_file ]]; then
  detail "No $secrets_file; skipping the homelab MCP servers"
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
    warn "Skipping homelab MCP server $name: set $missing in $secrets_file"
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
apply_weft "$homelab_out"
