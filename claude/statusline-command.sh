#!/bin/bash

# Claude Code statusline — gruvbox theme (foreground colors)
# Mirrors gruvbox2.omp.json color palette

# shellcheck disable=SC2034  # full palette kept to mirror the omp theme, even colors currently unused

input=$(cat)

current_dir=$(echo "$input" | jq -r '.workspace.current_dir')
model_name=$(echo "$input" | jq -r '.model.display_name')
output_style=$(echo "$input" | jq -r '.output_style.name')

RESET=$'\033[0m'
DIM=$'\033[2m'

# Gruvbox truecolor foreground palette
FG_WHITE=$'\033[38;2;255;255;255m'
FG_GRAY=$'\033[38;2;146;131;116m'    # #928374 gruvbox gray
FG_BLUE=$'\033[38;2;69;133;136m'     # #458588
FG_GREEN=$'\033[38;2;152;151;26m'    # #98971A
FG_MAGENTA=$'\033[38;2;211;134;155m' # #d3869b
FG_ORANGE=$'\033[38;2;255;146;72m'   # #FF9248
FG_PURPLE=$'\033[38;2;179;136;255m'  # #B388FF
FG_RED=$'\033[38;2;204;36;29m'       # #cc241d
FG_YELLOW=$'\033[38;2;250;189;47m'   # #fabd2f

# Git icons as UTF-8 bytes: bash 3.2 (macOS /bin/bash) has no \u escapes
BRANCH=$'\xee\x82\xa0' # U+E0A0
DIRTY=$'\xef\x81\x84'  # U+F044
STAGED=$'\xef\x81\x86' # U+F046

SEP="${DIM} | ${RESET}"
BOLD=$'\033[1m'

# The branch's PRs as clickable #numbers (OSC 8 links): the whole stack when the
# branch is in a gh stack, with this branch's PR highlighted. gh goes over the
# network, so the lookup refreshes in the background at most once a minute and
# the status line shows the last result.
pr_cache_dir="${TMPDIR:-/tmp}/claude-statusline-prs"

refresh_prs() {
  local dir=$1 cache=$2 rows
  rows=$(cd "$dir" && gh stack view --json 2>/dev/null |
    jq -r '.branches[] | select(.pr and (.isMerged | not)) | [.pr.number, .pr.url, .isCurrent] | @tsv')
  if [[ -z $rows ]]; then
    rows=$(cd "$dir" && gh pr view --json number,url --jq '[.number, .url, true] | @tsv' 2>/dev/null)
  fi
  printf '%s\n' "$rows" >"$cache.tmp" && mv "$cache.tmp" "$cache"
}

pr_links() {
  local dir=$1 branch=$2 key cache number url current link out=""
  [[ $branch == main || $branch == master ]] && return

  key=$(printf '%s' "$(git -C "$dir" rev-parse --show-toplevel)/$branch" | cksum | cut -d' ' -f1)
  mkdir -p "$pr_cache_dir"
  cache="$pr_cache_dir/$key"
  if [[ ! -f $cache || -n $(find "$cache" -mmin +1) ]]; then
    # Touching first keeps concurrent renders from starting more refreshes.
    touch "$cache"
    (refresh_prs "$dir" "$cache" >/dev/null 2>&1 &)
  fi

  while IFS=$'\t' read -r number url current; do
    [[ -z $number ]] && continue
    link=$'\033]8;;'"$url"$'\033\\'"#$number"$'\033]8;;\033\\'
    if [[ $current == true ]]; then
      out+="${BOLD}${FG_YELLOW}${link}${RESET} "
    else
      out+="${FG_GRAY}${link}${RESET} "
    fi
  done <"$cache"
  printf '%s' "${out% }"
}

# "1h23m" / "3d4h" until an epoch timestamp.
time_until() {
  local secs=$(($1 - $(date +%s)))
  ((secs < 0)) && secs=0
  local d=$((secs / 86400)) h=$((secs % 86400 / 3600)) m=$((secs % 3600 / 60))
  if ((d > 0)); then
    printf '%dd%dh' "$d" "$h"
  elif ((h > 0)); then
    printf '%dh%02dm' "$h" "$m"
  else
    printf '%dm' "$m"
  fi
}

usage_color() {
  if (($1 >= 90)); then
    printf '%s' "$FG_RED"
  elif (($1 >= 70)); then
    printf '%s' "$FG_YELLOW"
  else
    printf '%s' "$FG_GREEN"
  fi
}

# Plan rate limits (claude.ai subscriptions only; absent with an API key).
IFS="|" read -r h5_pct h5_resets wk_pct wk_resets < <(echo "$input" | jq -r '
  .rate_limits // {} |
  [.five_hour.used_percentage, .five_hour.resets_at, .seven_day.used_percentage, .seven_day.resets_at] |
  map(. // "" | tostring | sub("\\..*"; "")) | join("|")')

mode_text="CLAUDE"
if [[ -n "$output_style" && "$output_style" != "null" && "$output_style" != "default" ]]; then
  mode_text="CLAUDE:${output_style}"
fi

dir_display=""
if [[ -n "$current_dir" && "$current_dir" != "null" ]]; then
  dir_display=$current_dir
  [[ $current_dir == "$HOME" || $current_dir == "$HOME"/* ]] && dir_display="~${current_dir#"$HOME"}"
fi

branch=""
if git -C "$current_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  branch=$(git -C "$current_dir" symbolic-ref --short HEAD 2>/dev/null ||
    git -C "$current_dir" describe --tags --exact-match 2>/dev/null ||
    git -C "$current_dir" rev-parse --short HEAD 2>/dev/null)
fi

if [[ -n "$branch" ]]; then
  ahead=0
  behind=0
  if git -C "$current_dir" rev-parse --abbrev-ref '@{upstream}' >/dev/null 2>&1; then
    ahead=$(git -C "$current_dir" rev-list --count '@{upstream}..HEAD' 2>/dev/null || echo 0)
    behind=$(git -C "$current_dir" rev-list --count 'HEAD..@{upstream}' 2>/dev/null || echo 0)
  fi

  has_working=0
  has_staging=0
  [[ -n "$(git -C "$current_dir" diff --stat 2>/dev/null | tail -1)" ]] && has_working=1
  [[ -n "$(git -C "$current_dir" diff --cached --stat 2>/dev/null | tail -1)" ]] && has_staging=1

  git_color="$FG_GREEN"
  ((has_working || has_staging)) && git_color="$FG_ORANGE"
  ((ahead || behind)) && git_color="$FG_PURPLE"
  ((ahead && behind)) && git_color="$FG_RED"

  git_suffix=""
  ((ahead > 0)) && git_suffix+=" ↑${ahead}"
  ((behind > 0)) && git_suffix+=" ↓${behind}"
  ((has_working)) && git_suffix+=" ${DIRTY}"
  ((has_staging)) && git_suffix+=" ${STAGED}"

  prs=$(pr_links "$current_dir" "$branch")
fi

# One usage window. Detail 0: "5h limit 100% (resets in 31m)",
# 1: "5h 100% (31m)", 2: "5h 100%".
usage_part() {
  local long=$1 short=$2 pct=$3 resets=$4 detail=$5 label=$1 when=""
  ((detail > 0)) && label=$short
  case $detail in
    0) when=" (resets in $(time_until "$resets"))" ;;
    1) when=" ($(time_until "$resets"))" ;;
  esac
  printf '%s' "$(usage_color "$pct")${label} ${pct}%${RESET}${FG_GRAY}${when}${RESET}"
}

# The status line at a level of compaction: 0 shows everything, and each level
# drops the least useful detail so the line fits narrower terminals.
render() {
  local level=$1 parts=() b=$branch max_branch=25 out="" i
  ((level >= 3)) && max_branch=15

  if ((level < 2)); then
    parts+=("${FG_MAGENTA}${mode_text}${RESET}")
    [[ -n "$model_name" && "$model_name" != "null" ]] && parts+=("${FG_GRAY}${model_name}${RESET}")
  fi

  if [[ -n $dir_display ]]; then
    if ((level < 2)); then
      parts+=("${FG_BLUE}${dir_display}${RESET}")
    elif ((level < 4)); then
      parts+=("${FG_BLUE}${dir_display##*/}${RESET}")
    fi
  fi

  if [[ -n $b ]]; then
    ((${#b} > max_branch)) && b="${b:0:max_branch}..."
    parts+=("${git_color}${BRANCH} ${b}${git_suffix}${RESET}")
    [[ -n $prs ]] && parts+=("$prs")
  fi

  local detail=$((level < 1 ? 0 : level < 3 ? 1 : 2))
  [[ -n $h5_pct ]] && parts+=("$(usage_part "5h limit" 5h "$h5_pct" "$h5_resets" "$detail")")
  if [[ -n $h5_pct ]] && ((h5_pct >= 100)); then
    # A full 5-hour window means requests now draw on billed extra usage.
    if ((level < 1)); then
      parts+=("${BOLD}${FG_RED}USING EXTRA USAGE${RESET}")
    else
      parts+=("${BOLD}${FG_RED}EXTRA${RESET}")
    fi
  fi
  if [[ -n $wk_pct ]] && ((level < 3 || wk_pct >= 70)); then
    parts+=("$(usage_part weekly wk "$wk_pct" "$wk_resets" "$detail")")
  fi

  for i in "${!parts[@]}"; do
    ((i > 0)) && out+="$SEP"
    out+="${parts[$i]}"
  done
  printf '%s' "$out"
}

# Columns the text takes up, ignoring color codes and OSC 8 link wrappers.
visible_width() {
  local esc=$'\033' plain
  plain=$(printf '%s' "$1" | sed -e "s/${esc}\[[0-9;]*m//g" -e "s/${esc}]8;;[^${esc}]*${esc}\\\\//g")
  printf '%s' "${#plain}"
}

# Claude Code passes the terminal width in COLUMNS; keep a small margin for
# its padding. Without it, show everything.
max_width=$((${COLUMNS:-0} - 4))
for level in 0 1 2 3 4; do
  line=$(render "$level")
  ((max_width <= 0 || $(visible_width "$line") <= max_width)) && break
done

printf '%s\n' "$line"
