#!/usr/bin/env bash

# Installs CLI tools and GUI applications from the Brewfile via `brew bundle`.
# The package list lives in Brewfile at the repo root; casks are macOS-only.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

repo_root="${script_dir:-$(cd "$(dirname "$0")/.." && pwd)}"

if ! command -v brew &>/dev/null; then
  log "Homebrew is not installed. Install it first: https://brew.sh"
  exit 1
fi

if [[ $dry == "1" ]] || [[ $dry == "2" ]]; then
  log "would run: brew bundle --file=$repo_root/Brewfile"
  log "would remove packages not in Brewfile:"
  brew bundle cleanup --file="$repo_root/Brewfile" || true
  exit 0
fi

log "Updating Homebrew..."
HOMEBREW_NO_AUTO_UPDATE=1 brew update

# oh-my-posh moved from its own tap to homebrew-core. brew bundle counts the
# tap's build as installed, and the untrusted tap stops it from upgrading, so
# swap it for core's build once. Remove this once every machine has run it.
if brew tap | grep -qx "jandedobbeleer/oh-my-posh"; then
  log "Moving oh-my-posh from its tap to homebrew-core..."
  run_cmd brew uninstall --formula oh-my-posh
  run_cmd brew untap jandedobbeleer/oh-my-posh
fi

log "Installing from Brewfile..."
brew bundle --file="$repo_root/Brewfile"

# The Brewfile is the source of truth: uninstall anything it doesn't list, so
# deleting a line removes the package on every machine. List it first so a
# surprise removal shows up in the log; `brew install` brings it back.
log "Removing packages not in Brewfile..."
brew bundle cleanup --file="$repo_root/Brewfile" || true
brew bundle cleanup --force --file="$repo_root/Brewfile"

# gh extensions aren't Homebrew packages. Installing needs a gh login, so skip
# with a hint instead of failing a fresh machine.
for extension in github/gh-stack dlvhdr/gh-dash; do
  if gh extension list 2>/dev/null | grep -q "$extension"; then
    log "$extension already installed"
  elif gh auth status &>/dev/null; then
    log "Installing $extension..."
    run_cmd gh extension install "$extension"
  else
    log "Skipping $extension: run 'gh auth login', then rerun this script"
  fi
done

# Casks are macOS-only, so install GUI apps natively on desktop Linux. WSL
# skips this: the Windows clients (scripts/ui.ps1) cover it. So do headless
# servers (e.g. the homelab VMs): a desktop environment installs a session
# file, so no session files means no desktop.
has_desktop_session() {
  compgen -G "/usr/share/xsessions/*.desktop" >/dev/null ||
    compgen -G "/usr/share/wayland-sessions/*.desktop" >/dev/null
}
if [[ $(uname -s) == "Linux" ]] && ! grep -qi microsoft /proc/version 2>/dev/null && command -v apt-get &>/dev/null; then
  if has_desktop_session; then
    log "Installing Linux desktop apps..."
    run_cmd sudo apt-get install -y nextcloud-desktop
  else
    log "No desktop session; skipping Linux desktop apps"
  fi
fi

log "Cleaning up..."
brew cleanup

log "Done. Some apps may need a login or restart."
