#!/usr/bin/env bash

# Applies the Androidfile to every connected Android device: uninstalls and
# replaces apps, applies settings, offers to open the Play Store for missing
# apps, and lists installed apps it doesn't mention. Checks it all against
# UAD-ng's package list. Does nothing when no device is connected. The
# Androidfile's header documents the format.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

manifests=("$repo_root/Androidfile")
[[ -f $private_root/Androidfile ]] && manifests+=("$private_root/Androidfile")

# Universal Android Debloater's package list (uad_lists.json), pinned to a
# release and checked. To upgrade: pick a tag from its releases and put the
# sha256 of resources/assets/uad_lists.json at that tag here.
uad_version="v1.3.1"
uad_sha256="a1815bdcadb9a08431138af491d2bcec83eebd89ff4df67318c681ca8ff44eb8"
uad_repo="Universal-Debloater-Alliance/universal-android-debloater-next-generation"

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# Print the path of a TSV of the list: package, rating (Recommended, Advanced,
# Expert, Unsafe), first line of its description. $UAD_LISTS overrides the
# downloaded JSON (the tests use it). Fails, so checks are skipped, without jq
# or a network.
uad_table() {
  local cache="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/uad"
  local json=${UAD_LISTS:-$cache/uad_lists-$uad_version.json}
  command -v jq >/dev/null 2>&1 || return 1
  if [[ ! -f $json ]]; then
    mkdir -p "$cache"
    curl -fsSL "https://raw.githubusercontent.com/$uad_repo/$uad_version/resources/assets/uad_lists.json" -o "$json.tmp" || return 1
    if [[ $(sha256 "$json.tmp") != "$uad_sha256" ]]; then
      rm -f "$json.tmp"
      log "UAD-ng list checksum mismatch; skipping its checks"
      return 1
    fi
    mv "$json.tmp" "$json"
  fi
  if [[ ! -f $json.tsv || $json -nt $json.tsv ]]; then
    jq -r 'to_entries[] | [.key, .value.removal, (.value.description | split("\n")[0])] | @tsv' "$json" >"$json.tsv" || return 1
  fi
  echo "$json.tsv"
}

# rating PACKAGE: UAD-ng's rating, or nothing if it isn't listed.
rating() {
  [[ -n $uad ]] || return 0
  awk -F'\t' -v p="$1" '$1 == p { print $2; exit }' "$uad"
}

# WSL can't see USB devices, so it has to use the Windows adb. winget's PATH
# entry only reaches shells started after the install, hence the glob.
find_adb() {
  if [[ -n ${ADB:-} ]]; then
    echo "$ADB"
  elif is_wsl; then
    command -v adb.exe ||
      compgen -G "/mnt/c/Users/*/AppData/Local/Microsoft/WinGet/Packages/Google.PlatformTools_*/platform-tools/adb.exe" | head -n 1
  else
    command -v adb
  fi
}

# entries KIND DIRECTIVE: the arguments of each DIRECTIVE line that applies to
# a KIND (phone or tablet) of device.
entries() {
  awk -v kind="$1" -v directive="$2" '
    { sub(/\r$/, ""); sub(/[ \t]+#.*/, "") }
    FNR == 1 { section = "" }
    /^\[/ { section = substr($1, 2, length($1) - 2); next }
    $1 == directive && (section == "" || section == kind) {
      sub(/^[^ \t]+[ \t]+/, "")
      print
    }' "${manifests[@]}"
}

# adb reads stdin, which would swallow the loops' input; adb.exe prints CRLF.
adb_shell() {
  local serial=$1
  shift
  "$adb" -s "$serial" shell "$@" </dev/null | tr -d '\r'
  return "${PIPESTATUS[0]}"
}

# Packages installed for the main user. Takes extra `pm list packages` flags.
installed() {
  local serial=$1 packages
  shift
  packages=$(adb_shell "$serial" pm list packages --user 0 "$@") || return 1
  echo "$packages" | cut -d: -f2 | sort
}

# Offer to open each missing app's Play Store page on the device. Without a
# terminal (an agent, CI), just print the links.
offer_apps() {
  local serial=$1 package answer
  shift
  for package in "$@"; do
    log "Missing: https://play.google.com/store/apps/details?id=$package"
  done
  { [[ $# -gt 0 && -t 0 ]] && ! is_dry; } || return 0
  for package in "$@"; do
    read -r -p "Open $package in the Play Store? [Y/n/q] " answer
    case $answer in
      q*) return 0 ;;
      n*) continue ;;
    esac
    run_cmd adb_shell "$serial" am start -a android.intent.action.VIEW \
      -d "market://details?id=$package" -p com.android.vending
  done
}

apply_manifest() {
  local serial=$1 kind=phone failed=0
  local all third_party wanted old new package namespace key value command
  local missing=()

  [[ $(adb_shell "$serial" getprop ro.build.characteristics) == *tablet* ]] && kind=tablet
  log "Device: $(adb_shell "$serial" getprop ro.product.model) ($kind, $serial)"
  if ! all=$(installed "$serial") || ! third_party=$(installed "$serial" -3); then
    log "Couldn't list packages on $serial"
    return 1
  fi

  while IFS= read -r package; do
    grep -qxF "$package" <<<"$all" || continue
    if [[ $(rating "$package") == "Unsafe" ]]; then
      log "Not removing $package: UAD-ng rates it Unsafe (it can stop the device booting)"
      failed=1
      continue
    fi
    # -k keeps the app's data, in case it has to come back.
    run_cmd adb_shell "$serial" pm uninstall -k --user 0 "$package" || failed=1
  done < <(
    entries "$kind" remove
    entries "$kind" replace | while read -r old new; do
      grep -qxF "$new" <<<"$all" && echo "$old"
    done
  )

  while read -r namespace key value; do
    # <package>/<class> names a component: wait until its app is installed.
    [[ $value == */* ]] && ! grep -qxF "${value%%/*}" <<<"$all" && continue
    [[ $(adb_shell "$serial" settings get "$namespace" "$key") == "$value" ]] && continue
    run_cmd adb_shell "$serial" settings put "$namespace" "$key" "$value" || failed=1
  done < <(entries "$kind" setting)

  while IFS= read -r command; do
    run_cmd adb_shell "$serial" "$command" || failed=1
  done < <(entries "$kind" shell)

  wanted=$({
    entries "$kind" app
    entries "$kind" replace | awk '{ print $2 }'
  } | sort -u)
  log "Installed apps not in an Androidfile:"
  comm -13 <(echo "$wanted") <(echo "$third_party") | sed 's/^/  /'
  while IFS= read -r package; do
    missing+=("$package")
  done < <(comm -23 <(echo "$wanted") <(echo "$all"))

  # UAD-ng's suggestions: installed, rated Recommended, and in no Androidfile.
  if [[ -n $uad ]]; then
    local mentioned suggestions
    mentioned=$({
      echo "$wanted"
      entries "$kind" remove
      entries "$kind" replace | awk '{ print $1 }'
      entries "$kind" keep
    } | sort -u)
    # Three inputs, told apart by counting files (each has at least one line).
    suggestions=$(awk -F'\t' '
      FNR == 1 { file++ }
      file == 1 { installed[$0] = 1; next }
      file == 2 { mentioned[$0] = 1; next }
      $2 == "Recommended" && ($1 in installed) && !($1 in mentioned) { printf "  %-55s %s\n", $1, $3 }
    ' <(echo "$all") <(echo "$mentioned") "$uad" | sort)
    if [[ -n $suggestions ]]; then
      log "UAD-ng recommends removing these (add each to remove or keep in an Androidfile):"
      echo "$suggestions"
    fi
  fi

  offer_apps "$serial" ${missing[@]+"${missing[@]}"}
  return "$failed"
}

# comm needs its inputs in the same order that sort produced.
export LC_ALL=C

adb=$(find_adb)
if [[ -z $adb ]]; then
  log "adb is not installed. Install it first: dotfiles ui (scripts/ui.ps1 on Windows)"
  exit 0
fi

devices=$("$adb" devices | tr -d '\r') || exit 1
if grep -q 'unauthorized$' <<<"$devices"; then
  log "Skipping an unauthorized device: unlock it and allow USB debugging"
fi

serials=()
while IFS= read -r serial; do
  serials+=("$serial")
done < <(awk '$2 == "device" { print $1 }' <<<"$devices")
[[ ${#serials[@]} -gt 0 ]] || log "No Android device ready"

uad=""
if [[ ${#serials[@]} -gt 0 ]] && ! uad=$(uad_table); then
  uad=""
  log "Couldn't load UAD-ng's package list (needs jq and a network); skipping its checks"
fi

status=0
for serial in ${serials[@]+"${serials[@]}"}; do
  apply_manifest "$serial" || status=1
done
exit "$status"
