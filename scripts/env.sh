#!/usr/bin/env bash

# Sets up my development environment.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

SYNCED_FILES=()

# copy_file FROM TO_DIR [NAME]: NAME defaults to FROM's basename.
copy_file() {
  local from=$1 to=$2 name=${3:-$(basename "$1")}
  SYNCED_FILES+=("${from#"$repo_root"/}") # for the sync check below
  deploy_file "$from" "$to/$name"
}

# Config directories (nvim, bat, lazygit, ohmyposh, etc.)
run_quietly mkdir -p "$XDG_CONFIG_HOME"
for config_dir in "$repo_root"/config/*/; do
  name=$(basename "$config_dir")
  [[ $name == "ghostty" ]] && ! is_macos && continue
  deploy_dir "$repo_root/config/$name" "$XDG_CONFIG_HOME/$name"
done

# the 'real' dotfiles
for dotfile in "$repo_root"/dotfiles/.*; do
  [[ -f $dotfile && $dotfile != */.DS_Store ]] && copy_file "$dotfile" "$HOME"
done

# SSH config (managed portion — included by ~/.ssh/config)
run_quietly mkdir -p "$HOME/.ssh"
run_quietly chmod 700 "$HOME/.ssh"
run_quietly mkdir -p "$HOME/.ssh/sockets" # ControlPath dir (see config.local)
copy_file "$repo_root/dotfiles/.ssh/config.local" "$HOME/.ssh"
run_quietly chmod 600 "$HOME/.ssh/config.local"
run_quietly mkdir -p "$HOME/.ssh/config.d" # Included by config.local
for host_file in "$repo_root"/dotfiles/.ssh/config.d/*; do
  copy_file "$host_file" "$HOME/.ssh/config.d"
  run_quietly chmod 600 "$HOME/.ssh/config.d/$(basename "$host_file")"
done
if [ -f "$HOME/.ssh/config" ]; then
  if ! grep -q "Include config.local" "$HOME/.ssh/config"; then
    log "Adding Include config.local to ~/.ssh/config"
    if ! is_dry; then
      sed -i.bak '1s/^/Include config.local\n\n/' "$HOME/.ssh/config"
      rm -f "$HOME/.ssh/config.bak"
    fi
  fi
else
  log "Creating ~/.ssh/config with Include"
  if ! is_dry; then
    echo "Include config.local" >"$HOME/.ssh/config"
    chmod 600 "$HOME/.ssh/config"
  fi
fi

# setup vim and neovim
run_quietly mkdir -p "$HOME/.vim"
run_quietly chmod 700 "$HOME/.vim" "$XDG_CONFIG_HOME/nvim"

if [[ ! -f "$HOME/.vim/autoload/plug.vim" ]]; then
  log "Installing vim-plug for Vim"
  run_cmd curl -fsSLo "$HOME/.vim/autoload/plug.vim" --create-dirs \
    https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
fi

# -E -s: without a screen, so it doesn't take over the terminal.
run_quietly vim -E -s -u "$HOME/.vimrc" +PlugInstall +qall </dev/null

# Claude Code user-level config (~/.claude/ is not XDG, so handled separately)
run_quietly mkdir -p "$HOME/.claude"
copy_file "$repo_root/claude/statusline-command.sh" "$HOME/.claude"
# Undo in the prompt is ctrl+z. Elsewhere it's ctrl+shift+z (config/rex/init.lua),
# but Claude Code hardwires ctrl+shift+z to suspend; only ctrl+z can be rebound.
copy_file "$repo_root/claude/keybindings.json" "$HOME/.claude"

# Claude Code writes to settings.json itself (e.g. auto mode's work-specific
# rules, which don't belong in a public repo), so merge instead of replacing:
# keys set here win, keys only in the live file survive. Removing a key here
# doesn't remove it from the live file.
claude_settings="$HOME/.claude/settings.json"
SYNCED_FILES+=("claude/settings.json")
if [ -f "$claude_settings" ]; then
  merged_settings=$(jq -s '.[0] * .[1]' "$claude_settings" "$repo_root/claude/settings.json")
  if [ "$merged_settings" != "$(jq . "$claude_settings")" ]; then
    backup "$claude_settings"
    log "Merging claude/settings.json into $claude_settings"
    if ! is_dry; then
      printf '%s\n' "$merged_settings" >"$claude_settings"
    fi
  fi
else
  run_cmd cp "$repo_root/claude/settings.json" "$claude_settings"
fi

# Skills Rex installs (below) go only to the agents it knows; omp and
# Antigravity read skills from their own directories.
own_skills_dirs=("$HOME/.omp/agent/skills" "$HOME/.gemini/skills")

# Worktrunk: the config file only, since wt keeps its approvals beside it.
run_quietly mkdir -p "$XDG_CONFIG_HOME/worktrunk"
copy_file "$repo_root/worktrunk/config.toml" "$XDG_CONFIG_HOME/worktrunk"

# Zed: copy individual files, not the directory, since ~/.config/zed also holds
# Zed's own state (prompt library, installed extensions).
run_quietly mkdir -p "$XDG_CONFIG_HOME/zed"
copy_file "$repo_root/zed/settings.json" "$XDG_CONFIG_HOME/zed"
copy_file "$repo_root/zed/keymap.json" "$XDG_CONFIG_HOME/zed"

approve_worktrunk_hooks

# Install the Claude Code plugins declared in settings.json (no-op if the
# claude CLI isn't present yet).
bash "$repo_root/scripts/claude-plugins.sh"

# Rex's skill (how to drive the rex CLI) and its SessionStart hook (which Rex
# session the agent runs in). Rex installs them for Claude Code, Codex and pi
# but doesn't know omp or Antigravity, so copy its skill there too. The skill
# is a stub that asks the rex CLI for the current guide, so copies stay fresh.
if command -v rex >/dev/null 2>&1; then
  run_quietly rex skill setup
  if [ -f "$HOME/.agents/skills/rex/SKILL.md" ]; then
    for skills_dir in "${own_skills_dirs[@]}"; do
      run_quietly mkdir -p "$skills_dir/rex"
      run_quietly cp "$HOME/.agents/skills/rex/SKILL.md" "$skills_dir/rex/SKILL.md"
    done
  fi
fi

# Codex's approvals, sandbox profile and effort come from weft
# (agents/settings.yaml); only the keymap is set here.
codex_config="${CODEX_HOME:-$HOME/.codex}/config.toml"
run_quietly mkdir -p "$(dirname "$codex_config")"

# ctrl+shift+z is undo in Codex's composer, matching Rex (config/rex/init.lua).
# Codex reserves ctrl+z for suspend. Its own defaults (alt+z, cmd+z, F7) are
# kept, since setting the action replaces them. Codex writes its own state to
# config.toml, so add the table only when it's missing.
if ! grep -q '^\[tui\.keymap\.composer\]' "$codex_config" 2>/dev/null; then
  backup "$codex_config" || exit 1
  log "Adding ctrl+shift+z undo to $codex_config"
  if ! is_dry; then
    printf '\n[tui.keymap.composer]\nundo = ["ctrl-shift-z", "alt-z", "super-z", "f7"]\n' >>"$codex_config"
  fi
elif ! grep -q 'ctrl-shift-z' "$codex_config"; then
  warn "$codex_config already has [tui.keymap.composer]; add \"ctrl-shift-z\" to its undo list by hand"
fi

# Start Codex's composer in vim mode, matching Claude Code's editorMode. The key
# belongs in [tui], which Codex shares with its own state, so insert it under
# the existing header (a second [tui] table is invalid TOML).
if ! grep -q '^vim_mode_default *=' "$codex_config" 2>/dev/null; then
  backup "$codex_config" || exit 1
  log "Turning on vim mode in $codex_config"
  if ! is_dry; then
    if grep -q '^\[tui\]$' "$codex_config" 2>/dev/null; then
      awk '{ print } /^\[tui\]$/ { print "vim_mode_default = true" }' "$codex_config" >"$codex_config.tmp" &&
        mv "$codex_config.tmp" "$codex_config"
    else
      printf '\n[tui]\nvim_mode_default = true\n' >>"$codex_config"
    fi
  fi
fi

# Agents write bash, so run their commands in Homebrew's bash 5 (macOS ships
# 3.2): pi otherwise uses /bin/bash and omp $SHELL. Claude Code's is
# CLAUDE_CODE_SHELL in claude/settings.json. Codex always uses the login shell
# and Antigravity has no setting, so .agentrc makes zsh act like bash for them.
# pi and omp write to these files too, so set only shellPath.
agent_bash=/opt/homebrew/bin/bash
if [[ -x $agent_bash ]]; then
  pi_settings="$HOME/.pi/agent/settings.json"
  if [[ $(jq -r '.shellPath // empty' "$pi_settings" 2>/dev/null) != "$agent_bash" ]]; then
    backup "$pi_settings" || exit 1
    log "Setting shellPath in $pi_settings"
    if ! is_dry; then
      mkdir -p "$(dirname "$pi_settings")"
      pi_current=$(cat "$pi_settings" 2>/dev/null || echo '{}')
      jq --arg shell "$agent_bash" '.shellPath = $shell' <<<"$pi_current" >"$pi_settings"
    fi
  fi

  omp_config="$HOME/.omp/agent/config.yml"
  if ! grep -q '^shellPath:' "$omp_config" 2>/dev/null; then
    log "Setting shellPath in $omp_config"
    if ! is_dry; then
      mkdir -p "$(dirname "$omp_config")"
      printf 'shellPath: %s\n' "$agent_bash" >>"$omp_config"
    fi
  elif ! grep -qx "shellPath: $agent_bash" "$omp_config"; then
    warn "$omp_config sets a different shellPath; set it to $agent_bash by hand"
  fi
fi

# Instructions, skills, sub-agents, MCP servers, hooks and settings for every coding
# agent, from weft.yaml (agents/ and skills/). weft handles its own dry run.
bash "$repo_root/scripts/agents.sh"

# Run `dotfiles update` daily via launchd (macOS) or a systemd user timer.
bash "$repo_root/scripts/daily-update.sh"

# Windows Terminal settings (WSL only — push config to Windows filesystem)
if is_wsl; then
  win_user=$(cmd.exe /C "echo %USERNAME%" 2>/dev/null | tr -d '\r')
  wt_settings="/mnt/c/Users/$win_user/AppData/Local/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json"
  if [[ -d "$(dirname "$wt_settings")" ]]; then
    # Windows Terminal expects settings.json, not windows-terminal.json
    copy_file "$repo_root/dotfiles/windows-terminal.json" "$(dirname "$wt_settings")" settings.json
  else
    detail "Windows Terminal settings directory not found, skipping"
  fi

  # Native Windows ssh (PowerShell, VS Code Remote-SSH) reads C:\Users\<me>\.ssh.
  # Push only the host files: config.local's ControlMaster and UseKeychain
  # don't work with Windows OpenSSH.
  win_ssh="/mnt/c/Users/$win_user/.ssh"
  if [[ -d "/mnt/c/Users/$win_user" ]]; then
    run_quietly mkdir -p "$win_ssh/config.d"
    for host_file in "$repo_root"/dotfiles/.ssh/config.d/*; do
      copy_file "$host_file" "$win_ssh/config.d"
    done
    if ! grep -qs "Include config.d/\*" "$win_ssh/config"; then
      log "Adding Include config.d/* to Windows ssh config"
      if ! is_dry; then
        backup "$win_ssh/config"
        {
          printf 'Include config.d/*\n\n'
          cat "$win_ssh/config" 2>/dev/null
        } >"$win_ssh/config.tmp"
        mv "$win_ssh/config.tmp" "$win_ssh/config"
      fi
    fi
  fi
fi

# make `run.sh` runnable from anywhere, plus standalone commands in bin/
run_quietly mkdir -p "$HOME/bin"
run_quietly ln -sf "$repo_root/run.sh" "$HOME/bin/dotfiles"
for command_file in "$repo_root"/bin/*; do
  copy_file "$command_file" "$HOME/bin"
done

# Claude Desktop MCP servers (WSL and macOS)
SYNCED_FILES+=("claude/desktop-mcp-servers.json" "claude/desktop-preferences.json")
desktop_changes=$(python3 "$repo_root/scripts/sync-claude-desktop.py") ||
  warn "Couldn't sync Claude Desktop's config"
if [[ -n $desktop_changes ]]; then
  log "Claude Desktop: set $desktop_changes"
fi

# Windows Terminal settings only deploy on WSL; don't warn about them elsewhere.
SYNCED_FILES+=("dotfiles/windows-terminal.json")

# Cold Turkey block lists are imported manually via the app's UI, not deployed.
SYNCED_FILES+=("dotfiles/cold-turkey-block-lists.ctbbl")

# Optional private layer: config that has no business in a public
# repo. It registers itself here by symlink, and deploys on top of everything
# above, so it has to run last. Absent on personal machines.
private_install="$HOME/.config/dotfiles/private-install.sh"
if [ -x "$private_install" ]; then
  log "Running the private dotfiles layer"
  run_cmd bash "$private_install"
fi

# === Sync check: warn about files not handled by this script ===

unsynced=$(cd "$repo_root" && comm -13 \
  <(printf '%s\n' "${SYNCED_FILES[@]}" | sort) \
  <(find dotfiles claude zed bin -type f | sort))
if [[ -n $unsynced ]]; then
  warn "These files are not synced; add a copy_file call to env.sh for each, or remove them:"
  while IFS= read -r file; do
    warn "  $file"
  done <<<"$unsynced"
fi

finish_deploy

if is_dry; then
  log "Files: $changed_files would change, $unchanged_files up to date"
else
  log "Files: $changed_files changed, $unchanged_files already up to date"
fi
if [ -d "$backup_dir" ]; then
  log "Replaced files are in $backup_dir"
fi

# Keep the last few backups so they don't pile up.
prune_old_backups "$backup_root" 5
