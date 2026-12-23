#!/usr/bin/env bash

# Sets up Neovim from source.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

log "Installing build dependencies..."
if is_macos; then
  run_quietly brew install cmake gettext || exit 1
elif is_linux; then
  run_quietly sudo apt-get install -y cmake gettext lua5.3 liblua5.3-dev || exit 1
else
  warn "Unsupported operating system"
  exit 1
fi

# Clone, or update an existing checkout so reruns rebuild the latest nightly.
src=~/apps/neovim
log "Fetching the latest nightly..."
if [[ -d "$src/.git" ]]; then
  # nightly is a tag that upstream moves, so force-refresh tags before checkout.
  run_quietly git -C "$src" fetch --force --tags origin || exit 1
  run_quietly git -C "$src" checkout --force nightly || exit 1
else
  run_quietly mkdir -p "$(dirname "$src")"
  run_quietly git clone -b nightly https://github.com/neovim/neovim.git "$src" || exit 1
fi

# The bundled libghostty-vt is built with Zig, from config/mise/config.toml.
export MISE_GLOBAL_CONFIG_FILE="$repo_root/config/mise/config.toml"
with_zig=(mise exec zig --)
# Its build reads its version from a git tag. Stop git from walking up to
# Neovim's checkout, where it would find the tag "nightly" and give up.
export GIT_CEILING_DIRECTORIES="$src/.deps/build/src"

# Install under ~/.local (already on PATH via .shellrc) so no sudo is needed.
# A cached CMake prefix from an earlier build would win, so start clean.
log "Building (takes a few minutes)..."
run_quietly make -C "$src" distclean || exit 1
run_quietly "${with_zig[@]}" make -C "$src" CMAKE_BUILD_TYPE=RelWithDebInfo CMAKE_INSTALL_PREFIX="$HOME/.local" || exit 1
run_quietly "${with_zig[@]}" make -C "$src" install || exit 1

is_dry || log "Installed $("$HOME/.local/bin/nvim" --version | head -1)"
