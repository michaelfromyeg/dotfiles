#!/usr/bin/env bash

# This is the generic harness for running each of my setup scripts.
# Usage: ./run.sh [filter] [--dry|--drier] [-- script-args...]
#   --dry:   harness dry run (list what would run, run nothing)
#   --drier: script-level dry run (scripts run but log instead of executing)
#   --:      everything after is passed through to the scripts

# The directory of this script, also when run through the ~/bin/dotfiles symlink
script_dir=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)

filter=""
dry="0"
args=()

while [[ $# -gt 0 ]]; do
  # Make this script dry
  if [[ $1 == "--dry" ]]; then
    dry="1"
  # Make the scripts this script runs dry
  elif [[ $1 == "--drier" ]]; then
    dry="2"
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

# For is_windows and is_dry.
# shellcheck source=scripts/lib.sh
source "$script_dir/scripts/lib.sh"

# Colors
BOLD='\033[1m'
DIM='\033[2m'
CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

header() {
  echo ""
  if [[ -n "$filter" ]]; then
    echo -e "${BOLD}${CYAN}dotfiles${NC} ${DIM}>${NC} ${BOLD}$filter${NC}"
  else
    echo -e "${BOLD}${CYAN}dotfiles${NC} ${DIM}> all${NC}"
  fi
  if is_dry; then
    echo -e "  ${YELLOW}(dry run)${NC}"
  fi
  echo ""
}

execute() {
  echo -e "${DIM}[dotfiles]${NC} ${GREEN}Running${NC} $*"

  if [[ $dry == "1" ]]; then
    return
  fi

  "$@" ${args[@]+"${args[@]}"} # bash 3.2 rejects an empty array under set -u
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

for script in $scripts; do
  if [[ -n "$filter" ]] && ! echo "$script" | grep -q -- "$filter"; then
    continue
  fi

  # Scripts run in the caller's directory: some (stats, repo) act on it.
  path="$script_dir/scripts/${script#./}"
  if is_windows; then
    execute powershell.exe -ExecutionPolicy Bypass -File "$path"
  else
    execute "$path"
  fi
done
