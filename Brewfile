# Homebrew Bundle manifest. Install with `dotfiles ui`, or directly:
#   brew bundle --file=~/code/dotfiles/Brewfile
# `dotfiles ui` also uninstalls anything not listed here, so add packages here
# rather than with `brew install`. Preview removals with `dotfiles ui --drier`.

# Homebrew only loads formulae from trusted third-party taps. `brew bundle`
# applies `trusted: true`, and `brew bundle cleanup --force` (dotfiles ui) resets
# the trust store to exactly these, so trust taps here, not with `brew trust`.
tap "michaelfromorg/tiled", trusted: true
tap "schpet/tap", trusted: true
tap "pulumi/tap", trusted: true
tap "azure/kubelogin", trusted: true
tap "databricks/tap", trusted: true

# Safe on a headless Linux server too (e.g. Debian over SSH): casks are
# macOS-only, and GUI-only formulae sit behind linux_gui. Desktop means a
# desktop environment installed a session file, or WSL (WSLg shows Linux GUI
# apps). Homebrew strips $DISPLAY, so it can't be checked here. Same test as
# is_linux_desktop in scripts/lib.sh.
linux_gui = OS.linux? && (
  Dir.glob("/usr/share/{xsessions,wayland-sessions}/*.desktop").any? ||
  File.read("/proc/version").match?(/microsoft/i)
)

# Core command line tools
brew "bash"              # bash 5 for agent shells (CLAUDE_CODE_SHELL); macOS ships 3.2
brew "gcc"
brew "git"
brew "gh"
brew "bitwarden-cli"
brew "rclone"          # cloud storage sync
brew "d2"              # diagram scripting language
brew "agent-browser"
# pi coding agent CLI (pi.dev); a formula, unlike the agent casks below
brew "pi-coding-agent"
brew "opencode"
brew "michaelfromorg/tiled/til"
brew "vim"
brew "make"
# NOTE: neovim is built from source (`dotfiles neovim`), not installed here
brew "sqlite"
# Matches rowspace (RDS 16.x). Keg-only, so force-link psql/pg_dump onto PATH
brew "postgresql@16", link: true
brew "qpdf"
brew "wget"
brew "unzip"
# GNU find; macOS's BSD find is limited
brew "findutils"
brew "fzf"
brew "lazygit"
brew "ripgrep"
brew "fd"
# syntax-aware search, lint rules and codemods (`sg`)
brew "ast-grep"
brew "git-delta"
brew "tree"
brew "tmux"
brew "xclip" if linux_gui # X11 clipboard; macOS has pbcopy
brew "jq"
brew "bat"
brew "eza"
brew "htop"
# tldr formula was removed from Homebrew; tlrc is the official client (`tldr` command)
brew "tlrc"
brew "zoxide"
# zsh plugin manager (a formula, not a cask)
brew "antidote"
brew "hyperfine"
brew "direnv"
# version manager (node, ...); config in config/mise, activated in .shellrc
brew "mise"
brew "openssl@3" # mise's Ruby builds link it instead of compiling their own
brew "shellcheck"
brew "shfmt"
brew "check-jsonschema" # dotfiles validate-schemas
brew "git-branchless"
brew "worktrunk"       # `wt` worktree manager; rowspace hooks in .config/wt.toml
# Terminal-native replacements for GUI dev tools
brew "yazi"          # file manager
brew "pgcli"         # Postgres REPL
brew "posting"       # HTTP client TUI
brew "xh"            # HTTP requests from the shell
brew "lazydocker"
brew "lnav"          # log viewer
brew "glow"          # markdown renderer
# Demo media for agents (plugins/dotfiles/skills/demo-media)
brew "ffmpeg"        # also needed by `agent-browser record`
brew "yt-dlp"        # video/audio downloader
brew "gifski"        # high-quality GIF encoder
brew "vhs"           # scripted terminal recordings
brew "schpet/tap/linear"
# Work tooling
brew "awscli"
brew "azure/kubelogin/kubelogin" # Entra ID auth for AKS kubectl contexts (core kubelogin is int128's OIDC plugin)
brew "databricks/tap/databricks" # Databricks CLI
brew "pulumi/tap/pulumi"
brew "pulumi/tap/esc"        # Pulumi ESC secrets
brew "just"                  # command runner
brew "temporal"              # Temporal CLI + dev server
brew "caddy"                 # local HTTPS / reverse proxy
brew "nss"                   # certutil, for trusting local certs in Firefox
brew "dekit"                 # process manager
brew "entr"                  # rerun commands when files change
brew "pre-commit"            # hooks in repos with .pre-commit-config.yaml
brew "pipx"                  # isolated Python CLI apps
brew "openjdk"               # Java runtime
brew "nvm"                   # one-off Node versions; mise is the default
brew "esbuild"
brew "cmake"
brew "luarocks"
# Rendering stuff
brew "imagemagick"
brew "exiftool"              # read/fix photo metadata
brew "ghostscript"
brew "tectonic"
brew "oh-my-posh"

if OS.mac?
  # Leave apps alone when something other than Homebrew installed them (e.g. IT
  # pushing Zoom via MDM on a work laptop): brew can't upgrade over those.
  def installed_outside_brew?(token, app)
    File.exist?("/Applications/#{app}") && !File.exist?("#{HOMEBREW_PREFIX}/Caskroom/#{token}")
  end

  # Core Utilities
  cask "ghostty"
  # Ghostty's font (config/ghostty/config)
  cask "font-cascadia-code-nf"
  cask "rectangle"
  # Windows-style keys; config in config/karabiner
  cask "karabiner-elements"
  cask "alt-tab"
  # Rex (terminal multiplexer) has no cask; install it by hand from superlogical.com. Config in config/rex

  # Development
  cask "visual-studio-code"
  cask "powershell@preview" # pwsh, to run the Windows scripts (scripts/*.ps1) locally; the stable cask was removed
  cask "zed"
  cask "zed-delta"       # CLI is `zed-delta` (bin/); git-delta keeps `delta`
  # Coding agent CLIs
  cask "claude-code@latest" # latest channel; conflicts with the stable "claude-code" cask
  cask "codex"
  cask "antigravity-cli"
  cask "copilot-cli"
  cask "cursor-cli"      # `cursor-agent`
  cask "devin-desktop"
  cask "android-platform-tools" # adb, for `dotfiles android`
  cask "docker-desktop" unless installed_outside_brew?("docker-desktop", "Docker.app")
  cask "azure-cli"       # az, for AKS credentials (work)
  # Homelab access (see scripts/homelab.sh)
  cask "tailscale-app"

  # Browsers and Communication
  cask "firefox"
  cask "google-chrome"
  cask "slack" unless installed_outside_brew?("slack", "Slack.app")
  cask "zoom" unless installed_outside_brew?("zoom", "zoom.us.app")
  cask "thunderbird"

  # AI apps
  cask "claude"
  cask "chatgpt"
  cask "granola"

  # Media and File Management
  cask "vlc"
  cask "gimp"
  cask "handbrake-app"
  cask "obs"
  cask "spotify"
  cask "skim"

  # Office and Productivity
  cask "libreoffice"
  cask "notion"
  cask "notion-calendar"
  cask "linear"
  cask "figma"
  cask "beeper"
  cask "cold-turkey-blocker"
  cask "logi-options+"
  cask "1password"
  cask "1password-cli"
  cask "bitwarden"   # desktop client for the homelab's Vaultwarden

  # Cloud Storage
  cask "google-drive"
  cask "nextcloud"

  # Utilities
  cask "calibre"
  cask "the-unarchiver"
  # dupeguru and qbittorrent casks were disabled by Homebrew (fail Gatekeeper); install manually if needed

  # Additional Mac-specific tools
  cask "alfred"
  cask "thaw" # menu bar manager (maintained fork of Ice); Bartender needs a paid license
  cask "monitorcontrol"
  cask "app-cleaner"
  # Objective-See security tools (objective-see.org): LuLu is an outbound
  # firewall, BlockBlock flags anything that installs itself to run at login,
  # KnockKnock lists everything that already does (run it to audit this list)
  cask "lulu"
  cask "blockblock"
  cask "knockknock"
end

# Startup allowlist: the only apps that run at login. `dotfiles ui` reads these
# `# startup:` lines (case-insensitive regexes, matched against a login item's
# name or a launch agent's label) and turns off everything else it can reach:
#   macOS: login items, and agents in ~/Library/LaunchAgents. Not /Library:
#          on a work laptop that's where MDM and security agents live. Apps
#          that open at login from their own settings can't be scripted:
#          check System Settings > General > Login Items by hand.
#   Linux: ~/.config/autostart entries (desktop), plus distro services listed
#          in scripts/ui.sh.
# Windows has its own allowlist in the Wingetfile.
# startup: rectangle
# startup: karabiner|org\.pqrs
# startup: alt-?tab|lwouis
# startup: alfred
# startup: thaw
# startup: monitorcontrol
# startup: logi ?options|com\.logi\.
# startup: tailscale
# startup: cold ?turkey
# startup: nextcloud
# (LuLu and BlockBlock only protect while running)
# startup: lulu|blockblock|com\.objective-see
