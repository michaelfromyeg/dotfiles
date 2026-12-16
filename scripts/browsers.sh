#!/usr/bin/env bash

# Firefox and Chrome settings and extensions, from ../browsers: the policies
# in firefox.json and chrome.json, the extension list in extensions (one list
# for both browsers), and Betterfox's user.js (pinned below) in every Firefox
# profile. Then lists installed extensions that aren't in the list.
#
# macOS: both browsers' policies go in one configuration profile, which macOS
# makes you approve by hand: the script opens it when it changes, then finish
# in System Settings > General > Device Management. Chrome on a Mac ignores
# extension policies that don't come from a profile.
# Linux desktops: /etc/firefox/policies and /etc/opt/chrome/policies (sudo).
# Windows: scripts/browsers.ps1. WSL and headless machines: nothing to do.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

# Betterfox (github.com/yokoffing/Betterfox): a user.js of performance and
# privacy prefs. Tags follow Firefox releases. Keep in step with browsers.ps1.
betterfox_version="154.0"
betterfox_sha256="38a971c7b15225987baf26dd98b884bfb114531b4f6a8f2e0e281fb0352d5240"

repo_root="${script_dir:-$(cd "$(dirname "$0")/.." && pwd)}"
browsers="$repo_root/browsers"

if is_wsl || ! { is_macos || is_linux_desktop; }; then
  log "No desktop browsers here; nothing to do"
  exit 0
fi
if ! command -v jq >/dev/null 2>&1; then
  log "jq not found (rerun after: dotfiles ui)"
  exit 0
fi

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# --- The extension list ------------------------------------------------------

# Rows of: name, firefox id, AMO slug, chrome id.
extension_rows() {
  awk '{ sub(/\r$/, ""); sub(/(^|[ \t]+)#.*/, "") } NF == 4 && $1 != "ignore"' "$browsers/extensions"
}

firefox_extensions=$(extension_rows | awk '$2 != "-" { print $2 "\t" $3 }' | jq -Rn '
  [inputs | split("\t") | { key: .[0], value: {
    installation_mode: "normal_installed",
    install_url: "https://addons.mozilla.org/firefox/downloads/latest/\(.[1])/latest.xpi"
  } }] | from_entries')
chrome_extensions=$(extension_rows | awk '$4 != "-" { print $4 }' | jq -Rn '
  [inputs | { key: ., value: {
    installation_mode: "normal_installed",
    update_url: "https://clients2.google.com/service/update2/crx"
  } }] | from_entries')

# Both flat: policy name -> value.
firefox_policies=$(jq --argjson ext "$firefox_extensions" '.policies + { ExtensionSettings: $ext }' "$browsers/firefox.json")
chrome_policies=$(jq --argjson ext "$chrome_extensions" '. + { ExtensionSettings: $ext }' "$browsers/chrome.json")

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# --- Policies ----------------------------------------------------------------

if is_macos; then
  # Fixed UUIDs, so a new version replaces the installed profile.
  jq -n --argjson ff "$firefox_policies" --argjson ch "$chrome_policies" '{
    PayloadType: "Configuration",
    PayloadVersion: 1,
    PayloadIdentifier: "dotfiles.browsers",
    PayloadUUID: "6B1E3A52-0C1D-4D0B-9E57-2F7A9C1B4D10",
    PayloadDisplayName: "dotfiles: browser policies",
    PayloadDescription: "Firefox and Chrome settings and extensions from ~/code/dotfiles/browsers",
    PayloadScope: "User",
    PayloadContent: [
      ({
        PayloadType: "org.mozilla.firefox",
        PayloadVersion: 1,
        PayloadIdentifier: "dotfiles.browsers.firefox",
        PayloadUUID: "0F3C5D7E-8A21-4B6C-9D14-5E2F8A7B3C61",
        PayloadDisplayName: "Firefox",
        EnterprisePoliciesEnabled: true
      } + $ff),
      ({
        PayloadType: "com.google.Chrome",
        PayloadVersion: 1,
        PayloadIdentifier: "dotfiles.browsers.chrome",
        PayloadUUID: "A4D2B8E1-3F65-4C97-8B0A-7D1E6C2F9B58",
        PayloadDisplayName: "Chrome"
      } + $ch)
    ]
  }' >"$work/profile.json"
  plutil -convert xml1 -o "$work/dotfiles-browsers.mobileconfig" "$work/profile.json"

  # Open it only when it changed since the last one this script opened.
  applied="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/browsers.mobileconfig"
  if ! cmp -s "$work/dotfiles-browsers.mobileconfig" "$applied"; then
    log "Browser policies changed: approve the profile in System Settings > General > Device Management"
    run_cmd mkdir -p "$(dirname "$applied")"
    run_cmd cp "$work/dotfiles-browsers.mobileconfig" "$applied"
    run_cmd open "$applied"
  fi
else
  # install_policy JSON TARGET: write TARGET (as root) if it differs.
  install_policy() {
    local json=$1 target=$2
    echo "$json" >"$work/policy.json"
    cmp -s "$work/policy.json" "$target" && return 0
    run_cmd sudo install -D -m 644 "$work/policy.json" "$target"
  }
  if command -v firefox >/dev/null 2>&1; then
    install_policy "$(jq -n --argjson p "$firefox_policies" '{ policies: $p }')" /etc/firefox/policies/policies.json
  fi
  if command -v google-chrome >/dev/null 2>&1 || command -v google-chrome-stable >/dev/null 2>&1; then
    install_policy "$chrome_policies" /etc/opt/chrome/policies/managed/dotfiles.json
  fi
fi

# --- Betterfox ---------------------------------------------------------------

if is_macos; then
  firefox_roots=("$HOME/Library/Application Support/Firefox/Profiles")
else
  firefox_roots=("$HOME/.mozilla/firefox" "$HOME/.config/mozilla/firefox" "$HOME/snap/firefox/common/.mozilla/firefox")
fi

# Profiles that have been used (have prefs.js).
firefox_profiles=()
for root in "${firefox_roots[@]}"; do
  for prefs in "$root"/*/prefs.js; do
    [[ -f $prefs ]] && firefox_profiles+=("$(dirname "$prefs")")
  done
done

betterfox="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/betterfox/user-$betterfox_version.js"
for profile in ${firefox_profiles[@]+"${firefox_profiles[@]}"}; do
  [[ -f $profile/user.js && $(sha256 "$profile/user.js") == "$betterfox_sha256" ]] && continue
  if [[ ! -f $betterfox && $dry == "0" ]]; then
    log "Downloading Betterfox $betterfox_version..."
    mkdir -p "$(dirname "$betterfox")"
    curl -fsSL "https://raw.githubusercontent.com/yokoffing/Betterfox/$betterfox_version/user.js" -o "$betterfox.tmp" || exit 1
    if [[ $(sha256 "$betterfox.tmp") != "$betterfox_sha256" ]]; then
      rm -f "$betterfox.tmp"
      log "Betterfox user.js checksum mismatch; not installing it"
      exit 1
    fi
    mv "$betterfox.tmp" "$betterfox"
  fi
  log "Betterfox $betterfox_version -> $(basename "$profile")/user.js (applies on Firefox's next start)"
  run_cmd cp "$betterfox" "$profile/user.js"
done

# --- Drift: installed but not listed -----------------------------------------

known=$({
  extension_rows | awk '{ print $2; print $4 }'
  awk '{ sub(/\r$/, ""); sub(/(^|[ \t]+)#.*/, "") } $1 == "ignore" { print $2 }' "$browsers/extensions"
} | sort -u)

if is_macos; then
  chrome_root="$HOME/Library/Application Support/Google/Chrome"
else
  chrome_root="$HOME/.config/google-chrome"
fi

extra=$({
  for profile in ${firefox_profiles[@]+"${firefox_profiles[@]}"}; do
    [[ -f $profile/extensions.json ]] || continue
    jq -r '.addons[] | select(.location == "app-profile") | "\(.id)\tFirefox: \(.defaultLocale.name // "")"' "$profile/extensions.json"
  done
  for prefs in "$chrome_root"/*/"Secure Preferences"; do
    [[ -f $prefs ]] || continue
    # Location 1 is the Web Store, 4 an unpacked extension; the rest are Chrome's own.
    jq -r '.extensions.settings // {} | to_entries[] | select(.value.location == 1 or .value.location == 4)
      | "\(.key)\tChrome: \(.value.manifest.name // "")"' "$prefs"
  done
} | awk -F'\t' 'NR == FNR { known[$0] = 1; next } !($1 in known) { print "  " $2 " (" $1 ")" }' <(echo "$known") - | sort -u)

if [[ -n $extra ]]; then
  log "Installed but not in browsers/extensions:"
  echo "$extra"
  log "Add them to browsers/extensions (both browsers), ignore them there, or remove them."
fi
