#!/usr/bin/env bash

# This is the generic harness for running each of my setup scripts.
# Usage: ./run.sh [filter] [--dry|--drier] [--verbose] [-- script-args...]
#   --dry:         harness dry run (list what would run, run nothing)
#   --drier:       script-level dry run (scripts run but log instead of executing)
#   -v, --verbose: also print what was already up to date, and routine commands
#   --:            everything after is passed through to the scripts

# The directory of this script, also when run through the ~/bin/dotfiles symlink
script_dir=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)

filter=""
dry="0"
verbose="0"
args=()

while [[ $# -gt 0 ]]; do
  # Make this script dry
  if [[ $1 == "--dry" ]]; then
    dry="1"
  # Make the scripts this script runs dry
  elif [[ $1 == "--drier" ]]; then
    dry="2"
  elif [[ $1 == "--verbose" || $1 == "-v" ]]; then
    verbose="1"
  elif [[ $1 == "--" ]]; then
    # Everything after this we pass through as arguments to the scripts
    shift
    args=("$@")
    break
  else
    filter="$1"
  fi
  shift
done

export script_dir="$script_dir"
export dry="$dry"
export verbose="$verbose"

# For is_windows, is_dry and the output helpers.
# shellcheck source=scripts/lib.sh
source "$script_dir/scripts/lib.sh"

header() {
  local note=""
  if is_dry; then
    note=" ${yellow}(dry run)${reset}"
  fi
  echo "${bold}${cyan}dotfiles${reset} ${dim}>${reset} ${bold}${filter:-all}${reset}$note"
}

header

# Find appropriate scripts based on platform. -perm -u+x instead of GNU-only
# -executable: BSD find (a fresh Mac, before findutils is installed) doesn't
# support -executable and would silently discover nothing.
if is_windows; then
  scripts=$(cd "$script_dir/scripts" && find . -maxdepth 1 -mindepth 1 -name "*.ps1" -type f | sort)
else
  scripts=$(cd "$script_dir/scripts" && find . -maxdepth 1 -mindepth 1 -name "*.sh" -type f -perm -u+x | sort)
fi

# A filter that exactly matches a script name (sans extension) runs only that
# script, so `dotfiles test` doesn't also run test-changed.sh. Otherwise fall
# back to substring matching.
if [[ -n "$filter" ]]; then
  for script in $scripts; do
    name=$(basename "$script")
    if [[ "${name%.*}" == "$filter" ]]; then
      scripts="$script"
      break
    fi
  done
fi

selected=()
for script in $scripts; do
  if [[ -z "$filter" ]] || echo "$script" | grep -q -- "$filter"; then
    selected+=("${script#./}")
  fi
done

if [[ ${#selected[@]} -eq 0 ]]; then
  warn "No script matches '$filter'"
  exit 1
fi

status=0
for script in "${selected[@]}"; do
  if [[ $dry == "1" ]]; then
    log "scripts/$script"
    continue
  fi
  # The header already names a script that runs alone.
  if [[ ${#selected[@]} -gt 1 ]]; then
    echo "${bold}${script%.*}${reset}"
  fi
  # Scripts run in the caller's directory: some (stats, repo) act on it.
  command=("$script_dir/scripts/$script")
  if is_windows; then
    command=(powershell.exe -ExecutionPolicy Bypass -File "${command[@]}")
  fi
  "${command[@]}" ${args[@]+"${args[@]}"} || status=$? # bash 3.2 rejects an empty array under set -u
done
exit "$status"
