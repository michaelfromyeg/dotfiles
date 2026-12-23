#!/usr/bin/env bash

# Updates everything you can update on your system.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

log "Running system updates..."

# Unattended runs (the daily-update.sh job) have no terminal to type a sudo
# password into; skip apt there unless sudo is passwordless.
if command -v apt &>/dev/null && ! [[ -t 0 ]] && ! sudo -n true 2>/dev/null; then
  log "Skipping apt: no terminal for a sudo password"
elif command -v apt &>/dev/null; then
  run_cmd sudo apt update &&
    run_cmd sudo apt -y upgrade
  run_cmd sudo apt -y dist-upgrade
  run_cmd sudo apt -y autoremove
fi

if command -v brew &>/dev/null; then
  if is_dry; then
    log "would run: brew update && brew upgrade"
  else
    HOMEBREW_NO_AUTO_UPDATE=1 brew update "${brew_quiet[@]}" &&
      brew upgrade --yes "${brew_quiet[@]}"
  fi
fi

if command -v gh &>/dev/null && gh extension list 2>/dev/null | grep -q .; then
  run_cmd gh extension upgrade --all
fi

approve_worktrunk_hooks
