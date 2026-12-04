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

# Newer Homebrew refuses to load formulae from third-party taps until they are
# trusted, so trust every tap the Brewfile declares.
if brew trust --help &>/dev/null; then
  log "Trusting taps from Brewfile..."
  grep -E '^tap "' "$repo_root/Brewfile" | cut -d'"' -f2 | while read -r t; do
    brew trust "$t"
  done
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
# skips this: the Windows clients (scripts/ui.ps1) cover it.
if [[ $(uname -s) == "Linux" ]] && ! grep -qi microsoft /proc/version 2>/dev/null && command -v apt-get &>/dev/null; then
  log "Installing Linux desktop apps..."
  sudo apt-get install -y nextcloud-desktop
fi

log "Cleaning up..."
brew cleanup

log "Done. Some apps may need a login or restart."
