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

# --- Output ------------------------------------------------------------------
#
# Say what changed and what needs attention; keep quiet about what was already
# fine. run.sh exports $verbose for --verbose, which shows the rest.
#
#   log          a step or a result
#   warn         something to act on
#   detail       routine, e.g. "already installed" (--verbose only)
#   run_cmd      run a command, and show it
#   run_quietly  run a routine command, and show it only if it fails. It gets no
#                stdin, since nobody would see it ask a question.

verbose="${verbose:-0}"

is_verbose() { [[ $verbose == "1" ]]; }

if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
  bold=$'\033[1m' dim=$'\033[2m' red=$'\033[0;31m' green=$'\033[0;32m'
  yellow=$'\033[0;33m' cyan=$'\033[0;36m' reset=$'\033[0m'
else
  # shellcheck disable=SC2034 # bold is for run.sh
  bold="" dim="" red="" green="" yellow="" cyan="" reset=""
fi

# print_line COLOR MARK TEXT: one line of output, with $HOME shortened to ~.
print_line() {
  # shellcheck disable=SC2088 # a literal ~, for display
  local home="$HOME/" home_prefix='~/' text=$3
  # In variables because bash 3.2 keeps quotes used inside the ${//} itself.
  text=${text//$home/$home_prefix}
  printf '  %s%s%s %s\n' "$1" "$2" "$reset" "$text"
}

log() { print_line "$cyan" ">" "$*"; }
warn() { print_line "$yellow" "!" "$*"; }
# For checks that carry on after a failure: warn, and count it in $failures.
failures=0
fail() {
  warn "$*"
  failures=$((failures + 1))
}

detail() { ! is_verbose || print_line "$dim" "." "$*"; }

# On a dry run, only shows the command.
run_cmd() {
  print_line "$dim" "$" "$*"
  is_dry || "$@"
}

run_quietly() {
  if is_verbose; then
    run_cmd "$@" </dev/null
    return
  fi
  is_dry && return 0
  local output status output_log
  output=$("$@" 2>&1 </dev/null) && return 0
  status=$?
  warn "Failed (exit $status): $*"
  if [[ $(wc -l <<<"$output") -gt 20 ]]; then
    output_log=$(mktemp "${TMPDIR:-/tmp}/dotfiles-output.XXXXXX")
    printf '%s\n' "$output" >"$output_log"
    output=$(tail -n 20 <<<"$output")
    warn "Last 20 lines (all of it is in $output_log):"
  fi
  [[ -z $output ]] || printf '%s\n' "$output" | sed 's/^/    /'
  return "$status"
}

export HOMEBREW_NO_ENV_HINTS=1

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

# Report whether a command is installed, warning if it isn't.
check_cmd() {
  if ! command -v "$1" &>/dev/null; then
    warn "$1 not found"
    return 1
  else
    detail "$1 $(command -v "$1")"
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
      run_quietly rm -rf "$old"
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
  run_quietly wt -C "$repo" config approvals add --yes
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
    warn "Checksum mismatch, not using $1" >&2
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
    warn "Edited in place since the last sync; the repo's copy replaces them:"
    for path in "${drifted_paths[@]}"; do
      warn "  $path"
    done
    warn "Port any edit worth keeping into the repo."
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

# --- Deploying ---------------------------------------------------------------
#
# Copy files from the repo into $HOME, touching (and mentioning) only the ones
# that differ. These call note_deploy; call finish_deploy once at the end.

changed_files=0
unchanged_files=0

# Where backup puts what this run overwrites. Only created when needed.
backup_root="$HOME/.dotfiles-backup"
backup_dir="$backup_root/$(date +%Y%m%d-%H%M%S)"

# backup PATH: call before changing PATH. Keeps its path relative to $HOME, and
# only the first copy, so a second change in the same run can't replace the
# original.
backup() {
  local copy="$backup_dir/${1#"$HOME"/}"
  if is_dry || [[ ! -e $1 || -e $copy ]]; then
    return 0
  fi
  mkdir -p "$(dirname "$copy")" && cp -a "$1" "$copy"
}

# Whether DEST already is what copying SRC there would give. A symlink isn't: an
# app writing through it would write into the repo. Only a missing executable
# bit counts, since every file looks executable on WSL's Windows drives.
is_deployed() {
  local src=$1 dest=$2
  [[ ! -L $dest ]] && cmp -s "$src" "$dest" && [[ ! -x $src || -x $dest ]]
}

# note_change PATH: count and report a file that is about to be written.
note_change() {
  changed_files=$((changed_files + 1))
  if [[ -e $1 || -L $1 ]]; then
    print_line "$yellow" "~" "$1"
  else
    print_line "$green" "+" "$1"
  fi
}

# write_file DEST: make stdin the content of DEST, keeping its mode. For files an
# app also writes to, so later changes there aren't drift. Refuses empty input,
# which means the command that made it failed. It leaves DEST alone and warns when
# something goes wrong, so callers can carry on. Feed it with < <(...), not a pipe:
# a pipe would run it in a subshell and lose the count.
write_file() {
  local dest=$1 new status=0
  new=$(mktemp)
  cat >"$new"
  if [[ ! -s $new ]]; then
    warn "Nothing to write to $dest; leaving it alone"
    status=1
  elif cmp -s "$new" "$dest"; then
    unchanged_files=$((unchanged_files + 1))
    detail "$dest"
  else
    note_change "$dest"
    if ! is_dry; then
      { backup "$dest" && mkdir -p "$(dirname "$dest")" && cat "$new" >"$dest"; } || status=1
    fi
  fi
  rm -f "$new"
  return "$status"
}

# deploy_file SRC DEST
deploy_file() {
  local src=$1 dest=$2
  if is_deployed "$src" "$dest"; then
    deployed_paths+=("$dest") # all note_deploy would do: nothing is overwritten
    unchanged_files=$((unchanged_files + 1))
    detail "$dest"
    return 0
  fi
  note_deploy "$dest" "$src"
  note_change "$dest"
  is_dry && return 0
  backup "$dest" || return 1
  rm -rf "$dest"
  mkdir -p "$(dirname "$dest")" && cp "$src" "$dest"
}

# deploy_dir SRC DEST: make DEST's files match SRC's, removing any others.
deploy_dir() {
  local src=$1 dest=$2 file
  if [[ -L $dest ]]; then
    print_line "$red" "-" "$dest (a symlink)"
    is_dry || rm "$dest"
  fi
  while IFS= read -r file; do
    [[ -f $src/$file ]] && continue
    changed_files=$((changed_files + 1))
    print_line "$red" "-" "$dest/$file"
    is_dry || { backup "$dest/$file" && rm -f "$dest/$file"; }
  done < <(list_files "$dest")
  while IFS= read -r file; do
    deploy_file "$src/$file" "$dest/$file"
  done < <(list_files "$src")
}

# Everything in DIR that isn't a directory, as paths relative to it. Finder's
# litter is skipped.
list_files() {
  [[ -d $1 ]] || return 0
  (cd "$1" && find . ! -type d ! -name .DS_Store | sed 's|^\./||' | sort)
}
