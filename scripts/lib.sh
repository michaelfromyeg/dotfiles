# shellcheck shell=bash
# Shared helpers for the setup scripts in this directory. Source at the top:
#
#   # shellcheck source=lib.sh
#   source "$(dirname "$0")/lib.sh"
#
# run.sh sources it too, for the platform checks.
#
# Deliberately not executable: run.sh runs every executable *.sh in here.
#
# run.sh exports $dry ("0" normal, "1" harness dry run, "2" script-level dry
# run); default to a normal run so scripts also work when invoked directly.

dry="${dry:-0}"

is_dry() { [[ $dry != "0" ]]; }

# The root of this repo, also when a script is run directly.
# shellcheck disable=SC2034 # used by the scripts that source this
repo_root="${script_dir:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

# .shellrc sets this, but launchd/systemd (dotfiles daily-update) don't load it.
# Tools that read it, like Homebrew's tap trust store, would otherwise use a
# different file depending on how a script was started.
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

# Log prefix, e.g. [languages] for languages.sh.
tag="$(basename "$0" .sh)"

log() {
  if is_dry; then
    echo "[$tag] [DRY_RUN] $*"
  else
    echo "[$tag] $*"
  fi
}

# Log a command, then run it unless this is a dry run.
run_cmd() {
  log "$*"
  if is_dry; then
    return 0
  fi
  "$@"
}

# Platform checks: scripts ask these instead of reading uname themselves.
# Files deployed to $HOME (.shellrc, bin/*) and bootstrap.sh run without this
# file, so they keep their own.
is_macos() { [[ $(uname -s) == "Darwin" ]]; }

# True on WSL too; pair with `! is_wsl` for a native Linux install.
is_linux() { [[ $(uname -s) == "Linux" ]]; }

is_wsl() { grep -qi microsoft /proc/version 2>/dev/null; }

# A POSIX shell on native Windows (Git Bash, MSYS, Cygwin), not WSL.
is_windows() {
  case "$(uname -s)" in
    CYGWIN* | MINGW* | MSYS* | Windows*) return 0 ;;
    *) return 1 ;;
  esac
}

# Linux with a desktop (incl. WSLg), not a headless server or container: a
# desktop environment installs a session file, or it's WSL. Same test as
# `linux_gui` in the Brewfile; works over SSH, unlike $DISPLAY. Not
# `systemctl get-default`: servers default to graphical.target too.
is_linux_desktop() {
  is_linux || return 1
  compgen -G "/usr/share/xsessions/*.desktop" >/dev/null ||
    compgen -G "/usr/share/wayland-sessions/*.desktop" >/dev/null ||
    is_wsl
}

# Report whether a command is installed, logging what was found.
check_cmd() {
  if ! command -v "$1" &>/dev/null; then
    log "$1 not found"
    return 1
  else
    log "$1 $(command -v "$1")"
    return 0
  fi
}

# prune_old_backups DIR KEEP: delete all but the newest KEEP subdirectories of
# DIR. Relies on the names sorting by age (env.sh names them YYYYmmdd-HHMMSS).
prune_old_backups() {
  local dir=$1 keep=$2 old
  [ -d "$dir" ] || return 0
  find "$dir" -mindepth 1 -maxdepth 1 -type d | sort -r | tail -n +$((keep + 1)) |
    while IFS= read -r old; do
      run_cmd rm -rf "$old"
    done
}

# Optional second repo for config that can't be public. Scripts skip it when
# it isn't there.
# shellcheck disable=SC2034 # used by the scripts that source this
private_root="${DOTFILES_PRIVATE:-$HOME/code/dotfiles-private}"

# Approve rowspace's Worktrunk hooks, so `wt switch` and `wt remove` don't stop
# to ask (agents can't answer). wt has no setting for this, and asks again when
# a hook's command changes, so both env.sh and the daily update.sh run it.
approve_worktrunk_hooks() {
  local repo="$HOME/code/rowspace"
  command -v wt &>/dev/null && [[ -f $repo/.config/wt.toml ]] || return 0
  run_cmd wt -C "$repo" config approvals add --yes
}

# --- Drift detection ---------------------------------------------------------
#
# env.sh copies files into $HOME, so an edit made there (by hand, or by an
# app's settings UI) is lost on the next sync. To catch that, each sync records
# a checksum of every file it deployed; the next sync compares before it
# overwrites. Usage: note_deploy before each overwrite, finish_deploy once at
# the end.

deploy_manifest="${DOTFILES_DEPLOY_MANIFEST:-${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/deployed.tsv}"
deployed_paths=()
drifted_paths=()

# cksum is POSIX; sha256sum isn't on a stock Mac. A CRC is plenty to notice an edit.
file_checksum() { cksum <"$1"; }

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# fetch_verified URL DEST SHA256: download URL to DEST, unless DEST is already
# there, and keep it only if its sha256 matches. For pinned downloads. Logs to
# stderr, so it can run inside $(...).
fetch_verified() {
  [[ -f $2 ]] && return 0
  mkdir -p "$(dirname "$2")"
  curl -fsSL "$1" -o "$2.tmp" || return 1
  if [[ $(sha256 "$2.tmp") != "$3" ]]; then
    rm -f "$2.tmp"
    log "Checksum mismatch, not using $1" >&2
    return 1
  fi
  mv "$2.tmp" "$2"
}

# note_deploy DEST SRC: call just before overwriting DEST with SRC. Remembers
# DEST as drifted if it changed since the last sync recorded it and isn't
# already what the repo has (an edit ported to the repo is not drift).
note_deploy() {
  local dest=$1 src=$2 recorded
  deployed_paths+=("$dest")
  [[ -f $dest && -f $deploy_manifest ]] || return 0
  recorded=$(awk -F'\t' -v path="$dest" '$1 == path { print $2; exit }' "$deploy_manifest")
  [[ -n $recorded ]] || return 0
  [[ $(file_checksum "$dest") == "$recorded" ]] && return 0
  cmp -s "$dest" "$src" && return 0
  drifted_paths+=("$dest")
}

# finish_deploy: warn about the drifted files, then record what's deployed now.
# Call it after everything that touches the deployed files (the private layer
# appends to some), so those changes aren't mistaken for edits next time.
finish_deploy() {
  local path
  if [[ ${#drifted_paths[@]} -gt 0 ]]; then
    log "Warning: these were edited in place since the last sync; the repo's copy replaces them:"
    for path in "${drifted_paths[@]}"; do
      log "  $path"
    done
    log "Port any edit worth keeping into the repo."
  fi
  if is_dry; then
    return 0
  fi
  mkdir -p "$(dirname "$deploy_manifest")"
  for path in ${deployed_paths[@]+"${deployed_paths[@]}"}; do
    [[ -f $path ]] && printf '%s\t%s\n' "$path" "$(file_checksum "$path")"
  done >"$deploy_manifest.tmp"
  mv "$deploy_manifest.tmp" "$deploy_manifest"
}
