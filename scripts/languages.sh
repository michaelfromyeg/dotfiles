#!/usr/bin/env bash

# Installs programming language environments and tools
# This script is idempotent - safe to run multiple times

set -e

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

# Installers print a lot, so each runs through run_quietly, which shows output
# only on failure. A failure stops the script, except where `|| true` follows.

export PATH="$HOME/.local/bin:$PATH"
export PATH="$HOME/go/bin:$PATH"

# PowerShell (macOS only)
if is_macos; then
  # The stable powershell cask was removed from Homebrew, so use preview, which
  # installs its binary as pwsh-preview.
  log "Installing PowerShell..."
  run_quietly brew install --cask powershell@preview || true
  check_cmd pwsh-preview || true
fi

# Rust
log "Installing Rust..."
if [ -f "$HOME/.cargo/env" ]; then
  source "$HOME/.cargo/env"
  run_quietly rustup update stable
else
  run_quietly bash -o pipefail -c "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y"
  is_dry || source "$HOME/.cargo/env"
fi
run_quietly rustup default stable
run_quietly rustup component add rust-src rust-analyzer
run_quietly cargo install --locked cargo-edit cargo-watch cccc-cli || true

check_cmd rustc || true
check_cmd cargo || true

# mise: Node, pnpm, Go, Erlang, Elixir, Ruby and Zig. Versions live in config/mise/config.toml
# (synced to ~/.config/mise by `dotfiles env`); point mise at the repo copy so
# this works even before env has run.
log "Installing Node, pnpm, Go, Erlang, Elixir, Ruby and Zig via mise (slow when Erlang has to compile)..."
if ! command -v mise &>/dev/null; then
  if command -v brew &>/dev/null; then
    run_quietly brew install mise
  else
    # Installs to ~/.local/bin, which is on PATH above
    run_quietly bash -o pipefail -c "curl -fsSL https://mise.run | sh"
  fi
fi

# Erlang compiles from source where no prebuilt exists (Linux); install its build deps.
if is_linux && ! dpkg -s libncurses-dev &>/dev/null; then
  log "Installing Erlang build dependencies..."
  run_quietly sudo apt-get update -qq
  run_quietly sudo apt-get install -y build-essential autoconf m4 libncurses-dev libssl-dev \
    libwxgtk3.2-dev libwxgtk-webview3.2-dev libgl1-mesa-dev libglu1-mesa-dev \
    libpng-dev libssh-dev unixodbc-dev xsltproc fop libxml2-utils libyaml-dev ||
    true
fi

MISE_GLOBAL_CONFIG_FILE="$repo_root/config/mise/config.toml" run_quietly mise install
export PATH="$HOME/.local/share/mise/shims:$PATH"

check_cmd node || true
check_cmd npm || true
check_cmd pnpm || true
check_cmd go || true
check_cmd erl || true
check_cmd elixir || true
check_cmd mix || true
check_cmd ruby || true
check_cmd gem || true
check_cmd zig || true

run_quietly go install golang.org/x/tools/gopls@latest
check_cmd gopls || true

# uv (Python)
log "Installing uv for Python..."
if ! command -v uv &>/dev/null; then
  run_quietly bash -o pipefail -c "curl -LsSf https://astral.sh/uv/install.sh | sh"
else
  run_quietly uv self update || true
fi

check_cmd python3 || true
check_cmd uv || true

# SDKMAN (Java, Kotlin, Gradle)
# Note: requires release-assets.githubusercontent.com to be accessible
# If blocked by DNS, add to /etc/hosts: 185.199.108.133 release-assets.githubusercontent.com
log "Installing Java, Kotlin, and Gradle via SDKMAN..."

export SDKMAN_DIR="$HOME/.sdkman"

if [ ! -s "$SDKMAN_DIR/bin/sdkman-init.sh" ]; then
  run_quietly bash -o pipefail -c 'curl -s "https://get.sdkman.io?rcupdate=false" | bash' || true
fi

if [ -s "$SDKMAN_DIR/bin/sdkman-init.sh" ]; then
  source "$SDKMAN_DIR/bin/sdkman-init.sh"

  # sdk install is idempotent - skips if already installed
  run_quietly sdk install java || true
  run_quietly sdk install gradle || true
  run_quietly sdk install kotlin || true
  # run_quietly runs sdk in a subshell, so load what it added to PATH.
  source "$SDKMAN_DIR/bin/sdkman-init.sh"

  check_cmd java || true
  check_cmd gradle || true
  check_cmd kotlin || true
elif ! is_dry; then
  warn "SDKMAN installation failed - skipping Java/Gradle/Kotlin"
fi

# Lua (for neovim plugins)
log "Installing Lua and LuaRocks..."
if is_macos; then
  run_quietly brew install lua luarocks || true
elif ! command -v lua &>/dev/null; then
  run_quietly sudo apt-get install -y lua5.4 luarocks || run_quietly brew install lua luarocks || true
fi

check_cmd lua || true
check_cmd luarocks || true

# Language dependencies for neovim
log "Installing language-specific packages..."
run_quietly npm install -g neovim @mermaid-js/mermaid-cli typescript typescript-language-server || true

run_quietly uv pip install --system --break-system-packages pynvim || true

run_quietly gem install neovim || true

# oh-my-pi (`omp`), a pi coding agent fork. It runs on Bun, so install it with Bun
# (globals land in ~/.bun/bin) rather than npm, whose globals reset when mise
# moves Node to a new LTS.
log "Installing oh-my-pi..."
run_quietly bun install -g @oh-my-pi/pi-coding-agent || true
export PATH="$HOME/.bun/bin:$PATH"
check_cmd omp || true

run_quietly luarocks install --local luacheck || true

# Phoenix's project generator, and the tools mix needs to fetch packages
run_quietly mix local.hex --force
run_quietly mix local.rebar --force
run_quietly mix archive.install hex phx_new --force || true

log "Done. Restart your shell to apply changes."
