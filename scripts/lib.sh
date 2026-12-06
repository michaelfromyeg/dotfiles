# shellcheck shell=bash
# Shared helpers for the setup scripts in this directory. Source at the top:
#
#   # shellcheck source=lib.sh
#   source "$(dirname "$0")/lib.sh"
#
# Deliberately not executable: run.sh runs every executable *.sh in here.
#
# run.sh exports $dry ("0" normal, "1" harness dry run, "2" script-level dry
# run); default to a normal run so scripts also work when invoked directly.

dry="${dry:-0}"

# .shellrc sets this, but launchd/systemd (dotfiles daily-update) don't load it.
# Tools that read it, like Homebrew's tap trust store, would otherwise use a
# different file depending on how a script was started.
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

# Log prefix, e.g. [languages] for languages.sh.
tag="$(basename "$0" .sh)"

log() {
  if [[ $dry == "1" ]] || [[ $dry == "2" ]]; then
    echo "[$tag] [DRY_RUN] $*"
  else
    echo "[$tag] $*"
  fi
}

# Log a command, then run it unless this is a dry run.
run_cmd() {
  log "$*"
  if [[ $dry == "1" ]] || [[ $dry == "2" ]]; then
    return 0
  fi
  "$@"
}

# Linux with a desktop (incl. WSLg), not a headless server or container: a
# desktop environment installs a session file, or it's WSL. Same test as
# `linux_gui` in the Brewfile; works over SSH, unlike $DISPLAY. Not
# `systemctl get-default`: servers default to graphical.target too.
is_linux_desktop() {
  [[ $(uname -s) == "Linux" ]] || return 1
  compgen -G "/usr/share/xsessions/*.desktop" >/dev/null ||
    compgen -G "/usr/share/wayland-sessions/*.desktop" >/dev/null ||
    grep -qi microsoft /proc/version 2>/dev/null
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
