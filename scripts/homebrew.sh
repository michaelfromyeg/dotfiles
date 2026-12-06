#!/usr/bin/env bash

# Installs Homebrew.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

if command -v brew &>/dev/null; then
  log "Homebrew already installed"
  exit 0
fi

# Homebrew on Linux needs these first; a minimal Debian/Ubuntu server lacks
# most of them. https://docs.brew.sh/Homebrew-on-Linux#requirements
if [[ $(uname -s) == "Linux" ]] && command -v apt-get &>/dev/null; then
  if command -v sudo &>/dev/null; then
    log "Installing Homebrew's Linux requirements..."
    run_cmd sudo apt-get update -qq
    run_cmd sudo apt-get install -y build-essential procps curl file git
  else
    log "No sudo: as root, run 'apt-get install build-essential procps curl file git' first"
  fi
fi

log "Installing Homebrew..."
if [[ $dry == "1" ]] || [[ $dry == "2" ]]; then
  exit 0
fi
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
