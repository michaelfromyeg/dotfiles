#!/usr/bin/env bash

# Sets up my development environment.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

log "Setting up your environment..."

if [[ -z "$script_dir" ]]; then
  log "Error: Required variable 'script_dir' is not set"
  exit 1
fi

# Back up anything we're about to overwrite, preserving its path relative to
# $HOME, so a bad sync (or a machine with hand-written configs) is recoverable.
BACKUP_DIR="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

backup() {
  target=$1
  [ -e "$target" ] || return 0
  if [[ $dry != "1" ]] && [[ $dry != "2" ]]; then
    dest="$BACKUP_DIR/${target#"$HOME"/}"
    mkdir -p "$(dirname "$dest")"
    cp -a "$target" "$dest"
  fi
}

copy_dirs() {
  from=$1
  to=$2

  log "Copying directories in $from to $to"

  pushd "$from" >/dev/null || exit

  # the 'sed' removes the './' from the beginning of the path
  dirs=$(find . -mindepth 1 -maxdepth 1 -type d | sed 's|^\./||')
  for dir in $dirs; do
    log "Copying the directory $from/$dir to $to"

    while IFS= read -r file; do
      note_deploy "$to/$dir/$file" "$from/$dir/$file"
    done < <(cd "$dir" && find . -type f | sed 's|^\./||')
    backup "$to/$dir"
    run_cmd rm -rf "$to/$dir"
    run_cmd cp -r "$from/$dir" "$to"
  done

  popd >/dev/null || exit
}

SYNCED_FILES=()

# copy_file FROM TO_DIR [NAME]: NAME defaults to FROM's basename.
copy_file() {
  from=$1
  to=$2
  name=${3:-$(basename "$from")}

  # Track relative path from script_dir for sync check
  SYNCED_FILES+=("${from#"$script_dir"/}")

  log "Copying the file $from to $to"

  note_deploy "$to/$name" "$from"
  backup "$to/$name"
  run_cmd rm -f "$to/$name"
  run_cmd cp "$from" "$to/$name"
}

# Copy config directories (nvim, bat, lazygit, ohmyposh, etc.)
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
run_cmd mkdir -p "$config_home"
copy_dirs "$script_dir"/config "$config_home"

# Remove ghostty config on non-macOS (it's macOS-only)
if ! is_macos; then
  run_cmd rm -rf "$config_home/ghostty"
fi

# the 'real' dotfiles
copy_file "$script_dir"/dotfiles/.shellrc "$HOME"
copy_file "$script_dir"/dotfiles/.zshrc "$HOME"
copy_file "$script_dir"/dotfiles/.zshenv "$HOME"
copy_file "$script_dir"/dotfiles/.agentrc "$HOME"
copy_file "$script_dir"/dotfiles/.zsh_plugins.txt "$HOME"
copy_file "$script_dir"/dotfiles/.bashrc "$HOME"
copy_file "$script_dir"/dotfiles/.bash_profile "$HOME"
copy_file "$script_dir/dotfiles/.vimrc" "$HOME"
copy_file "$script_dir/dotfiles/.gitconfig" "$HOME"
copy_file "$script_dir/dotfiles/.tmux.conf" "$HOME"
copy_file "$script_dir/dotfiles/.ripgreprc" "$HOME"
copy_file "$script_dir/dotfiles/.gitignore_global" "$HOME"

# SSH config (managed portion — included by ~/.ssh/config)
run_cmd mkdir -p "$HOME/.ssh"
run_cmd chmod 700 "$HOME/.ssh"
run_cmd mkdir -p "$HOME/.ssh/sockets" # ControlPath dir (see config.local)
copy_file "$script_dir/dotfiles/.ssh/config.local" "$HOME/.ssh"
run_cmd chmod 600 "$HOME/.ssh/config.local"
run_cmd mkdir -p "$HOME/.ssh/config.d" # Included by config.local
for host_file in "$script_dir"/dotfiles/.ssh/config.d/*; do
  copy_file "$host_file" "$HOME/.ssh/config.d"
  run_cmd chmod 600 "$HOME/.ssh/config.d/$(basename "$host_file")"
done
if [ -f "$HOME/.ssh/config" ]; then
  if ! grep -q "Include config.local" "$HOME/.ssh/config"; then
    log "Adding Include config.local to ~/.ssh/config"
    if [[ $dry != "1" ]] && [[ $dry != "2" ]]; then
      sed -i.bak '1s/^/Include config.local\n\n/' "$HOME/.ssh/config"
      rm -f "$HOME/.ssh/config.bak"
    fi
  fi
else
  log "Creating ~/.ssh/config with Include"
  if [[ $dry != "1" ]] && [[ $dry != "2" ]]; then
    echo "Include config.local" >"$HOME/.ssh/config"
    chmod 600 "$HOME/.ssh/config"
  fi
fi

# setup vim and neovim
run_cmd mkdir -p "$HOME/.vim"
run_cmd mkdir -p "$HOME/.vim/undodir"
run_cmd mkdir -p "$HOME/.config/nvim"
run_cmd mkdir -p "$HOME/.local/share/nvim/site/autoload"

run_cmd mkdir -p "$HOME/.vim/backup"
run_cmd mkdir -p "$HOME/.vim/swap"
run_cmd mkdir -p "$HOME/.local/share/nvim/backup"
run_cmd mkdir -p "$HOME/.local/share/nvim/swap"

run_cmd chmod 700 "$HOME/.vim" "$HOME/.config/nvim"
run_cmd chmod 700 "$HOME/.vim/backup" "$HOME/.vim/swap" "$HOME/.vim/undodir"
run_cmd chmod 700 "$HOME/.local/share/nvim/backup" "$HOME/.local/share/nvim/swap"

if [[ ! -f "$HOME/.vim/autoload/plug.vim" ]]; then
  log "Installing vim-plug for Vim"
  run_cmd curl -fLo "$HOME/.vim/autoload/plug.vim" --create-dirs \
    https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
fi

log "Installing Vim plugins"
run_cmd vim +PlugInstall +qall

# Claude Code user-level config (~/.claude/ is not XDG, so handled separately)
run_cmd mkdir -p "$HOME/.claude"
copy_file "$script_dir/claude/statusline-command.sh" "$HOME/.claude"
# Undo in the prompt is ctrl+z. Elsewhere it's ctrl+shift+z (config/rex/init.lua),
# but Claude Code hardwires ctrl+shift+z to suspend; only ctrl+z can be rebound.
copy_file "$script_dir/claude/keybindings.json" "$HOME/.claude"

# Claude Code writes to settings.json itself (e.g. auto mode's work-specific
# rules, which don't belong in a public repo), so merge instead of replacing:
# keys set here win, keys only in the live file survive. Removing a key here
# doesn't remove it from the live file.
claude_settings="$HOME/.claude/settings.json"
SYNCED_FILES+=("claude/settings.json")
if [ -f "$claude_settings" ]; then
  merged_settings=$(jq -s '.[0] * .[1]' "$claude_settings" "$script_dir/claude/settings.json")
  if [ "$merged_settings" != "$(jq . "$claude_settings")" ]; then
    backup "$claude_settings"
    log "Merging $script_dir/claude/settings.json into $claude_settings"
    if [[ $dry != "1" ]] && [[ $dry != "2" ]]; then
      printf '%s\n' "$merged_settings" >"$claude_settings"
    fi
  fi
else
  run_cmd cp "$script_dir/claude/settings.json" "$claude_settings"
fi

# Skills Rex installs (below) go only to the agents it knows; omp and
# Antigravity read skills from their own directories.
own_skills_dirs=("$HOME/.omp/agent/skills" "$HOME/.gemini/skills")

# Zed: copy individual files, not the directory, since ~/.config/zed also holds
# Zed's own state (prompt library, installed extensions).
run_cmd mkdir -p "$config_home/zed"
copy_file "$script_dir/zed/settings.json" "$config_home/zed"
copy_file "$script_dir/zed/keymap.json" "$config_home/zed"

# direnv: keep the worktrees Rowspace's scripts have trusted on this machine.
run_cmd mkdir -p "$config_home/direnv"
direnv_merged=$(mktemp)
merge_direnv_config "$script_dir/direnv/direnv.toml" "$config_home/direnv/direnv.toml" >"$direnv_merged"
copy_file "$direnv_merged" "$config_home/direnv" direnv.toml
run_cmd chmod 644 "$config_home/direnv/direnv.toml" # mktemp files are 600
rm -f "$direnv_merged"

approve_worktrunk_hooks

# Install the Claude Code plugins declared in settings.json (no-op if the
# claude CLI isn't present yet).
run_cmd bash "$script_dir/scripts/claude-plugins.sh"

# Rex's skill (how to drive the rex CLI) and its SessionStart hook (which Rex
# session the agent runs in). Rex installs them for Claude Code, Codex and pi
# but doesn't know omp or Antigravity, so copy its skill there too. The skill
# is a stub that asks the rex CLI for the current guide, so copies stay fresh.
if command -v rex >/dev/null 2>&1; then
  run_cmd rex skill setup
  if [ -f "$HOME/.agents/skills/rex/SKILL.md" ]; then
    for skills_dir in "${own_skills_dirs[@]}"; do
      run_cmd mkdir -p "$skills_dir/rex"
      run_cmd cp "$HOME/.agents/skills/rex/SKILL.md" "$skills_dir/rex/SKILL.md"
    done
  fi
fi

# Codex's approvals, sandbox profile and effort come from weft
# (agents/settings.yaml); only the keymap is set here.
codex_config="${CODEX_HOME:-$HOME/.codex}/config.toml"
backup "$codex_config" || exit 1

# ctrl+shift+z is undo in Codex's composer, matching Rex (config/rex/init.lua).
# Codex reserves ctrl+z for suspend. Its own defaults (alt+z, cmd+z, F7) are
# kept, since setting the action replaces them. Codex writes its own state to
# config.toml, so add the table only when it's missing.
if ! grep -q '^\[tui\.keymap\.composer\]' "$codex_config" 2>/dev/null; then
  log "Adding ctrl+shift+z undo to $codex_config"
  if [[ $dry != "1" ]] && [[ $dry != "2" ]]; then
    printf '\n[tui.keymap.composer]\nundo = ["ctrl-shift-z", "alt-z", "super-z", "f7"]\n' >>"$codex_config"
  fi
elif ! grep -q 'ctrl-shift-z' "$codex_config"; then
  log "Warning: $codex_config already has [tui.keymap.composer]; add \"ctrl-shift-z\" to its undo list by hand"
fi

# Start Codex's composer in vim mode, matching Claude Code's editorMode. The key
# belongs in [tui], which Codex shares with its own state, so insert it under
# the existing header (a second [tui] table is invalid TOML).
if ! grep -q '^vim_mode_default *=' "$codex_config" 2>/dev/null; then
  log "Turning on vim mode in $codex_config"
  if [[ $dry != "1" ]] && [[ $dry != "2" ]]; then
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
    if [[ $dry != "1" ]] && [[ $dry != "2" ]]; then
      mkdir -p "$(dirname "$pi_settings")"
      pi_current=$(cat "$pi_settings" 2>/dev/null || echo '{}')
      jq --arg shell "$agent_bash" '.shellPath = $shell' <<<"$pi_current" >"$pi_settings"
    fi
  fi

  omp_config="$HOME/.omp/agent/config.yml"
  if ! grep -q '^shellPath:' "$omp_config" 2>/dev/null; then
    log "Setting shellPath in $omp_config"
    if [[ $dry != "1" ]] && [[ $dry != "2" ]]; then
      mkdir -p "$(dirname "$omp_config")"
      printf 'shellPath: %s\n' "$agent_bash" >>"$omp_config"
    fi
  elif ! grep -qx "shellPath: $agent_bash" "$omp_config"; then
    log "Warning: $omp_config sets a different shellPath; set it to $agent_bash by hand"
  fi
fi

# Instructions, skills, sub-agents, MCP servers, hooks and settings for every coding
# agent, from weft.yaml (agents/ and skills/). weft handles its own dry run.
bash "$script_dir/scripts/agents.sh"

# Run `dotfiles update` daily via launchd (macOS) or a systemd user timer.
run_cmd bash "$script_dir/scripts/daily-update.sh"

# Windows Terminal settings (WSL only — push config to Windows filesystem)
if is_wsl; then
  win_user=$(cmd.exe /C "echo %USERNAME%" 2>/dev/null | tr -d '\r')
  wt_settings="/mnt/c/Users/$win_user/AppData/Local/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json"
  if [[ -d "$(dirname "$wt_settings")" ]]; then
    log "Syncing Windows Terminal settings..."
    # Windows Terminal expects settings.json, not windows-terminal.json
    copy_file "$script_dir/dotfiles/windows-terminal.json" "$(dirname "$wt_settings")" settings.json
  else
    log "Windows Terminal settings directory not found, skipping"
  fi

  # Native Windows ssh (PowerShell, VS Code Remote-SSH) reads C:\Users\<me>\.ssh.
  # Push only the host files: config.local's ControlMaster and UseKeychain
  # don't work with Windows OpenSSH.
  win_ssh="/mnt/c/Users/$win_user/.ssh"
  if [[ -d "/mnt/c/Users/$win_user" ]]; then
    log "Syncing SSH host files to Windows..."
    run_cmd mkdir -p "$win_ssh/config.d"
    for host_file in "$script_dir"/dotfiles/.ssh/config.d/*; do
      copy_file "$host_file" "$win_ssh/config.d"
    done
    if ! grep -qs "Include config.d/\*" "$win_ssh/config"; then
      log "Adding Include config.d/* to Windows ssh config"
      if [[ $dry != "1" ]] && [[ $dry != "2" ]]; then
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
run_cmd mkdir -p "$HOME/bin"
run_cmd ln -sf "$script_dir/run.sh" "$HOME/bin/dotfiles"
for command_file in "$script_dir"/bin/*; do
  copy_file "$command_file" "$HOME/bin"
done

# Claude Desktop MCP servers (WSL and macOS)
SYNCED_FILES+=("claude/desktop-mcp-servers.json" "claude/desktop-preferences.json")
python3 "$script_dir/scripts/sync-claude-desktop.py"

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

WARN_YELLOW='\033[0;33m'
WARN_NC='\033[0m'
unsynced=0

for dir in dotfiles claude zed bin; do
  [[ ! -d "$script_dir/$dir" ]] && continue
  while IFS= read -r file; do
    rel="$dir/$file"
    skip=false
    for synced in "${SYNCED_FILES[@]}"; do
      [[ "$synced" == "$rel" ]] && skip=true && break
    done
    if ! $skip; then
      if [[ $unsynced -eq 0 ]]; then
        echo ""
        echo -e "${WARN_YELLOW}[env] Warning: the following files are not synced by env.sh:${WARN_NC}"
      fi
      echo -e "${WARN_YELLOW}  - $rel${WARN_NC}"
      unsynced=$((unsynced + 1))
    fi
  done < <(cd "$script_dir/$dir" && find . -type f | sed 's|^\./||' | sort)
done

if [[ $unsynced -gt 0 ]]; then
  echo -e "${WARN_YELLOW}[env] Add a copy_file call to env.sh for each, or remove them.${WARN_NC}"
fi

finish_deploy

if [ -d "$BACKUP_DIR" ]; then
  log "Overwritten files backed up to $BACKUP_DIR"
fi

# Every run adds a backup; keep the last few so they don't pile up.
prune_old_backups "$HOME/.dotfiles-backup" 5
