#!/usr/bin/env bash

# Sets up Neovim from source.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

log "Installing..."

if [[ $dry == "1" ]] || [[ $dry == "2" ]]; then
  exit
fi

mkdir -p ~/apps

if [[ "$OSTYPE" == "darwin"* ]]; then
  brew install cmake gettext
elif [[ "$OSTYPE" == "linux"* ]]; then
  sudo apt install cmake gettext lua5.3 liblua5.3-dev
else
  log "Unsupported operating system"
  exit 1
fi

# Clone, or update an existing checkout so reruns rebuild the latest nightly.
src=~/apps/neovim
if [[ -d "$src/.git" ]]; then
  # nightly is a tag that upstream moves, so force-refresh tags before checkout.
  git -C "$src" fetch --force --tags origin
  git -C "$src" checkout --force nightly
else
  git clone -b nightly https://github.com/neovim/neovim.git "$src"
fi

cd "$src" || exit 1

# Install under ~/.local (already on PATH via .shellrc) so no sudo is needed.
# A cached CMake prefix from an earlier build would win, so start clean.
make distclean
make CMAKE_BUILD_TYPE=RelWithDebInfo CMAKE_INSTALL_PREFIX="$HOME/.local"
make install
