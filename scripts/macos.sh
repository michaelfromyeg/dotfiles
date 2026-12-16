#!/usr/bin/env bash

# macOS system preferences (`defaults write`) for the Dock, Finder, keyboard,
# screenshots and privacy. Only writes what differs, and only restarts the
# apps whose settings changed, so rerunning it is free.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

if ! is_macos; then
  log "Not macOS; nothing to do"
  exit 0
fi

# Apps to restart at the end so they pick up new settings.
restart=""
changed=0

# set_default APP DOMAIN KEY TYPE VALUE: TYPE is bool, int or string. APP is
# the process that has to restart to see the change ("" if none does).
set_default() {
  local app=$1 domain=$2 key=$3 type=$4 value=$5 expected=$5
  # `defaults read` prints booleans as 1/0.
  if [[ $type == "bool" ]]; then
    [[ $value == "true" ]] && expected=1 || expected=0
  fi
  if [[ $(defaults read "$domain" "$key" 2>/dev/null) == "$expected" ]]; then
    return 0
  fi
  run_cmd defaults write "$domain" "$key" "-$type" "$value"
  changed=$((changed + 1))
  if [[ -n $app && " $restart " != *" $app "* ]]; then
    restart="$restart $app"
  fi
}

# --- Dock --------------------------------------------------------------------

# No "recent applications" section.
set_default Dock com.apple.dock show-recents bool false
# Keep Spaces in the order I put them, not most recently used.
set_default Dock com.apple.dock mru-spaces bool false

# --- Finder ------------------------------------------------------------------

set_default Finder NSGlobalDomain AppleShowAllExtensions bool true
set_default Finder com.apple.finder AppleShowAllFiles bool true
set_default Finder com.apple.finder ShowPathbar bool true
set_default Finder com.apple.finder ShowStatusBar bool true
# List view, folders first, and search the current folder rather than the Mac.
set_default Finder com.apple.finder FXPreferredViewStyle string Nlsv
set_default Finder com.apple.finder _FXSortFoldersFirst bool true
set_default Finder com.apple.finder FXDefaultSearchScope string SCcf
set_default Finder com.apple.finder FXEnableExtensionChangeWarning bool false
# No .DS_Store litter on network shares and USB drives.
set_default "" com.apple.desktopservices DSDontWriteNetworkStores bool true
set_default "" com.apple.desktopservices DSDontWriteUSBStores bool true

# --- Keyboard ----------------------------------------------------------------

# Fast key repeat, and holding a key repeats it instead of offering accents
# (vim's hjkl). These apply to apps started after the next login.
set_default "" NSGlobalDomain KeyRepeat int 2
set_default "" NSGlobalDomain InitialKeyRepeat int 15
set_default "" NSGlobalDomain ApplePressAndHoldEnabled bool false

# --- Screenshots -------------------------------------------------------------

# Out of the Desktop, as PNG, without the window drop shadow.
screenshots="$HOME/Pictures/Screenshots"
[[ -d $screenshots ]] || run_cmd mkdir -p "$screenshots"
set_default SystemUIServer com.apple.screencapture location string "$screenshots"
set_default SystemUIServer com.apple.screencapture type string png
set_default SystemUIServer com.apple.screencapture disable-shadow bool true

# --- Privacy -----------------------------------------------------------------

# No personalized ads from Apple, no Siri recordings shared with Apple (2 is
# "opted out"), and no Look Up/Spotlight suggestions sent to Apple. Sharing
# analytics with Apple and developers is a root-owned setting: turn it off in
# System Settings > Privacy & Security > Analytics & Improvements. The
# homelab's Pi-hole (via Tailscale DNS) blocks trackers for every app.
set_default "" com.apple.AdLib allowApplePersonalizedAdvertising bool false
set_default "" com.apple.assistant.support "Siri Data Sharing Opt-In Status" int 2
set_default "" com.apple.lookup.shared LookupSuggestionsDisabled bool true

# -----------------------------------------------------------------------------

if [[ $changed -eq 0 ]]; then
  log "Already up to date"
  exit 0
fi

for app in $restart; do
  # Not running (e.g. over SSH before login) is fine: it reads them on start.
  run_cmd killall "$app" || true
done

log "Changed $changed setting(s); keyboard changes need a logout to reach running apps"
