#!/usr/bin/env bash

# Prepares this machine to reach the homelab (see dotfiles/.ssh/config.d/homelab):
# installs Tailscale if it's missing and offers to create the SSH key ugreen
# expects. Joining the tailnet and authorizing the key are left to you: this
# repo is public, so no auth keys or passwords go anywhere near it.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

is_wsl() { grep -qi microsoft /proc/version 2>/dev/null; }

install_tailscale() {
  if is_wsl; then
    # WSL shares the Windows host's network (MagicDNS names resolve too), so
    # the Windows client covers it; tailscaled inside WSL would be a second node.
    log "WSL: Tailscale runs on Windows (scripts/ui.ps1 installs Tailscale.Tailscale)"
    return
  fi
  if command -v tailscale &>/dev/null || [[ -d /Applications/Tailscale.app ]]; then
    log "Tailscale already installed"
    return
  fi
  case "$(uname -s)" in
    Darwin)
      # Also in the Brewfile, so `brew bundle cleanup` doesn't flag it.
      run_cmd brew install --cask tailscale-app
      ;;
    Linux)
      run_cmd sh -c 'curl -fsSL https://tailscale.com/install.sh | sh'
      ;;
    *)
      log "Unsupported platform $(uname -s); install Tailscale by hand"
      ;;
  esac
}

remind_tailscale_up() {
  local cli=tailscale
  is_wsl && cli=tailscale.exe
  if command -v "$cli" &>/dev/null && "$cli" status &>/dev/null; then
    log "Tailscale is connected"
    return
  fi
  case "$(uname -s)" in
    Darwin) log "Next: open Tailscale.app and sign in" ;;
    Linux)
      if is_wsl; then
        log "Next: sign in to Tailscale on Windows"
      else
        log "Next: sudo tailscale up"
      fi
      ;;
  esac
}

ensure_ssh_key() {
  local key="$HOME/.ssh/id_ed25519"
  local answer="n"
  if [[ ! -f $key ]]; then
    if [[ -t 0 ]] && [[ $dry == "0" ]]; then
      read -r -p "[$tag] $key doesn't exist. Generate it? [y/N] " answer
    fi
    if [[ $answer != [yY]* ]]; then
      log "No SSH key; generate one later with: ssh-keygen -t ed25519 -f $key"
      return
    fi
    run_cmd ssh-keygen -t ed25519 -C "$(whoami)@$(hostname)" -f "$key"
  fi
  log "To authorize $key on ugreen (asks for root's password once):"
  log "  ssh root@ugreen 'cat >> /root/.ssh/authorized_keys' < $key.pub"
}

install_tailscale
remind_tailscale_up
ensure_ssh_key
