# Homebrew Bundle manifest. Install with `dotfiles ui`, or directly:
#   brew bundle --file=~/code/dotfiles/Brewfile
# `dotfiles ui` also uninstalls anything not listed here, so add packages here
# rather than with `brew install`. Preview removals with `dotfiles ui --drier`.

# Homebrew only loads formulae from trusted third-party taps. `brew bundle`
# applies `trusted: true`, and `brew bundle cleanup --force` (dotfiles ui) resets
# the trust store to exactly these, so trust taps here, not with `brew trust`.
tap "jandedobbeleer/oh-my-posh", trusted: true
tap "michaelfromorg/tiled", trusted: true
tap "schpet/tap", trusted: true
tap "pulumi/tap", trusted: true

# Core command line tools
brew "gcc"
brew "git"
brew "gh"
brew "agent-browser"
# pi coding agent CLI (pi.dev); a formula, unlike the agent casks below
brew "pi-coding-agent"
brew "michaelfromorg/tiled/til"
brew "vim"
brew "make"
# NOTE: neovim is built from source (`dotfiles neovim`), not installed here
brew "sqlite"
# Matches rowspace (RDS 16.x). Keg-only, so force-link psql/pg_dump onto PATH
brew "postgresql@16", link: true
brew "qpdf"
brew "wget"
# GNU find; macOS's BSD find is limited
brew "findutils"
brew "fzf"
brew "lazygit"
brew "ripgrep"
brew "fd"
brew "git-delta"
brew "tree"
brew "tmux"
brew "xclip"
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
brew "harlequin"     # SQL client TUI
brew "pgcli"         # Postgres REPL
brew "posting"       # HTTP client TUI
brew "xh"            # HTTP requests from the shell
brew "lazydocker"
brew "lnav"          # log viewer
brew "glow"          # markdown renderer
# Demo media for agents (skills/demo-media)
brew "ffmpeg"        # also needed by `agent-browser record`
brew "gifski"        # high-quality GIF encoder
brew "vhs"           # scripted terminal recordings
brew "schpet/tap/linear"
# Work tooling
brew "awscli"
brew "pulumi/tap/pulumi"
brew "pulumi/tap/esc"        # Pulumi ESC secrets
brew "just"                  # command runner
brew "caddy"                 # local HTTPS / reverse proxy
brew "nss"                   # certutil, for trusting local certs in Firefox
brew "dekit"                 # process manager
brew "entr"                  # rerun commands when files change
brew "esbuild"
brew "cmake"
brew "luarocks"
# Rendering stuff
brew "imagemagick"
brew "ghostscript"
brew "tectonic"
brew "jandedobbeleer/oh-my-posh/oh-my-posh"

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
  cask "zed-delta"
  # Coding agent CLIs
  cask "claude-code"
  cask "codex"
  cask "antigravity-cli"
  cask "docker-desktop" unless installed_outside_brew?("docker-desktop", "Docker.app")
  # Homelab access (see scripts/homelab.sh)
  cask "tailscale-app"

  # Browsers and Communication
  cask "firefox"
  cask "google-chrome"
  cask "slack" unless installed_outside_brew?("slack", "Slack.app")
  cask "zoom" unless installed_outside_brew?("zoom", "zoom.us.app")
  cask "thunderbird"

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
  cask "keepassxc"

  # Cloud Storage
  cask "dropbox"
  cask "google-drive"
  cask "nextcloud"

  # Utilities
  cask "calibre"
  cask "the-unarchiver"
  # dupeguru and qbittorrent casks were disabled by Homebrew (fail Gatekeeper); install manually if needed
  cask "private-internet-access"

  # Additional Mac-specific tools
  cask "alfred"
  cask "thaw" # menu bar manager (maintained fork of Ice); Bartender needs a paid license
  cask "monitorcontrol"
  cask "app-cleaner"
end
