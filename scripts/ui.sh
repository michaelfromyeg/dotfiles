#!/usr/bin/env bash

# Installs CLI tools and GUI applications from the Brewfile via `brew bundle`,
# then trims what runs at startup to the Brewfile's `# startup:` allowlist.
# The package list lives in Brewfile at the repo root; casks are macOS-only.
# Safe on a headless Linux server: GUI-only bits are skipped there.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

# Right after `dotfiles homebrew`, Linuxbrew isn't on PATH until a new shell.
if ! command -v brew &>/dev/null && [[ -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
fi

if ! command -v brew &>/dev/null; then
  warn "Homebrew is not installed. Install it first: dotfiles homebrew"
  exit 1
fi

# --- Startup -----------------------------------------------------------------

startup_allow=(
  "com\.michaelfromyeg\."       # this repo's own agents (daily-update)
  "homebrew\.mxcl\.|sh\.brew\." # `brew services` (old and new label prefixes): started on purpose
  # Updaters run briefly and exit; turning them off stops security updates.
  # Matched by name since every vendor labels them differently (GoogleUpdater,
  # dropboxmacupdate, com.microsoft.update.agent, ...); keystone is Google's.
  "updat(e|er)" "com\.google\.keystone"
  # Compliance agents a work laptop must run. MDM ones live in /Library and are
  # never touched; these are per-user login items instead.
  "drata"
)
while IFS= read -r re; do
  startup_allow+=("$re")
done < <(sed -nE 's/^# startup: *(.*[^ ]) *$/\1/p' "$repo_root/Brewfile")

startup_allowed() {
  local re
  shopt -s nocasematch
  for re in "${startup_allow[@]}"; do
    if [[ $1 =~ $re ]]; then
      shopt -u nocasematch
      return 0
    fi
  done
  shopt -u nocasematch
  return 1
}

startup_macos() {
  local name plist label state domain
  # Login items added the classic way: System Events can list and remove them.
  # (The first run asks to let the terminal control System Events.)
  while IFS= read -r name; do
    [[ -z $name ]] && continue
    startup_allowed "$name" && continue
    # The name goes in as an argument, so quotes in it need no escaping.
    run_cmd osascript -e 'on run argv' \
      -e 'tell application "System Events" to delete login item (item 1 of argv)' \
      -e 'end run' "$name"
  done < <(osascript \
    -e 'tell application "System Events" to set names to name of every login item' \
    -e 'set AppleScript'"'"'s text item delimiters to linefeed' \
    -e 'names as text' 2>/dev/null)

  # The user's own launch agents. disable persists across reboots; bootout
  # stops a running one. `launchctl enable` undoes it.
  domain="gui/$(id -u)"
  for plist in "$HOME"/Library/LaunchAgents/*.plist; do
    [[ -e $plist ]] || continue
    label=$(/usr/libexec/PlistBuddy -c 'Print :Label' "$plist" 2>/dev/null) || label=$(basename "$plist" .plist)
    startup_allowed "$label" && continue
    state=$(launchctl print-disabled "$domain" 2>/dev/null | grep -F "\"$label\" =>")
    [[ $state =~ (disabled|true) ]] && continue
    run_cmd launchctl disable "$domain/$label"
    run_cmd launchctl bootout "$domain/$label" 2>/dev/null || true
  done

  log "Login items apps add from their own settings can't be scripted:"
  log "  review System Settings > General > Login Items & Extensions."
}

startup_linux() {
  local unit f
  # Distro defaults that phone home or report crashes. Not allowlisted like
  # the apps: a Linux box needs too many system services to list them all.
  local units=(
    motd-news.timer apport.service apport-autoreport.timer whoopsie.service
    kerneloops.service wsl-pro.service
  )
  # Ubuntu Pro and Landscape only when the machine isn't attached/enrolled.
  if [[ ! -e /var/lib/ubuntu-advantage/private/machine-token.json ]]; then
    units+=(ua-timer.timer)
  fi
  if [[ ! -s /etc/landscape/client.conf ]]; then
    units+=(landscape-client.service)
  fi
  # snapd is wired into boot (cloud-init waits on snapd.seeded), so don't
  # half-disable it; suggest removing it when nothing uses it.
  if command -v snap &>/dev/null && [[ -z $(snap list 2>/dev/null | tail -n +2) ]]; then
    log "No snaps installed: 'sudo apt purge snapd' would remove snapd entirely"
  fi
  if [[ -d /run/systemd/system ]]; then
    for unit in "${units[@]}"; do
      [[ $(systemctl is-enabled "$unit" 2>/dev/null) == "enabled" ]] || continue
      run_cmd sudo systemctl disable --now "$unit"
    done
  fi

  # The user's XDG autostart entries; Hidden=true is the spec's "off" switch.
  for f in "$XDG_CONFIG_HOME"/autostart/*.desktop; do
    [[ -e $f ]] || continue
    startup_allowed "$(basename "$f" .desktop)" && continue
    grep -q '^Hidden=true' "$f" && ! grep -q '^Hidden=false' "$f" && continue
    # Drop any existing Hidden= line first: parsers take the last one.
    run_cmd sed -i -e '/^Hidden=/d' -e '/^\[Desktop Entry\]/a Hidden=true' "$f"
  done
}

trim_startup() {
  log "Trimming startup items to the Brewfile allowlist..."
  if is_macos; then
    startup_macos
  elif is_linux; then
    startup_linux
  fi
}

# --- gh extensions -----------------------------------------------------------

# gh extensions aren't Homebrew packages. Installing needs a gh login, so skip
# with a hint instead of failing a fresh machine.
install_gh_extensions() {
  local extensions=(github/gh-stack dlvhdr/gh-dash) extension installed
  # ~/code/rowspace marks my work machine; its extensions are in private repos.
  if [[ -d $HOME/code/rowspace && -f $private_root/work-gh-extensions ]]; then
    while IFS= read -r extension; do
      extensions+=("$extension")
    done < <(grep -v '^#' "$private_root/work-gh-extensions")
  fi

  installed=$(gh extension list 2>/dev/null)
  for extension in "${extensions[@]}"; do
    if grep -q "$extension" <<<"$installed"; then
      detail "$extension already installed"
    elif gh auth status &>/dev/null; then
      log "Installing $extension..."
      run_cmd gh extension install "$extension"
    else
      warn "Skipping $extension: run 'gh auth login', then rerun this script"
    fi
  done
}

# --- Packages ----------------------------------------------------------------

if is_dry; then
  log "would run: brew bundle --file=$repo_root/Brewfile"
  log "would remove packages not in Brewfile:"
  brew bundle cleanup --file="$repo_root/Brewfile" || true
  install_gh_extensions
  trim_startup
  exit 0
fi

# Cask installers and uninstallers that touch /Applications or run a .pkg
# call sudo partway through, where it can't prompt without a terminal. Ask
# once up front and keep the ticket fresh for the rest of the run.
if is_macos; then
  if [[ -t 0 ]] && sudo -v; then
    while sudo -n true 2>/dev/null && kill -0 "$$" 2>/dev/null; do sleep 50; done &
  else
    warn "No sudo (not a terminal?): casks that need it will fail"
  fi
fi

# Keep going after a failed step so one broken cask doesn't block the rest,
# but exit non-zero at the end so the failure isn't mistaken for success.
failed=()

log "Updating Homebrew..."
HOMEBREW_NO_AUTO_UPDATE=1 run_quietly brew update

# oh-my-posh moved from its own tap to homebrew-core. brew bundle counts the
# tap's build as installed, and the untrusted tap stops it from upgrading, so
# swap it for core's build once. Remove this once every machine has run it.
if brew tap | grep -qx "jandedobbeleer/oh-my-posh"; then
  log "Moving oh-my-posh from its tap to homebrew-core..."
  run_cmd brew uninstall --formula oh-my-posh
  run_cmd brew untap jandedobbeleer/oh-my-posh
fi

log "Installing from Brewfile..."
bundle_args=(--file="$repo_root/Brewfile")
is_verbose || bundle_args+=(--quiet) # don't list what's already installed
brew bundle "${bundle_args[@]}" || failed+=("brew bundle")

# The Brewfile is the source of truth: uninstall anything it doesn't list, so
# deleting a line removes the package on every machine. List it first so a
# surprise removal shows up in the log; `brew install` brings it back.
log "Removing packages not in Brewfile..."
brew bundle cleanup --file="$repo_root/Brewfile" || true
brew bundle cleanup --force --file="$repo_root/Brewfile" || failed+=("brew bundle cleanup")

install_gh_extensions

# Casks are macOS-only, so install GUI apps natively on desktop Linux. WSL
# skips this (the Windows clients in the Wingetfile cover it), and so do
# headless servers such as the homelab VMs (see is_linux_desktop in lib.sh).
if is_linux && ! is_wsl && command -v apt-get &>/dev/null; then
  if is_linux_desktop; then
    log "Installing Linux desktop apps..."
    run_cmd sudo apt-get install -y nextcloud-desktop
  else
    log "No desktop session; skipping Linux desktop apps"
  fi
fi

trim_startup

log "Cleaning up..."
run_quietly brew cleanup

if ((${#failed[@]})); then
  warn "Failed: ${failed[*]} (see the errors above)"
  exit 1
fi

log "Done. Some apps may need a login or restart."
