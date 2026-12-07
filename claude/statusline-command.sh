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
# A full 5-hour window means further requests draw on extra usage, which is
# billed, so it gets a loud marker.
usage_segment() {
  local label pct resets out=""
  while IFS=$'\t' read -r label pct resets; do
    [[ -z $pct ]] && continue
    pct=${pct%.*}
    out+="${out:+ }$(usage_color "$pct")${label} ${pct}%${RESET}${FG_GRAY} $(time_until "$resets")${RESET}"
    if [[ $label == 5h ]] && ((pct >= 100)); then
      out+=" ${BOLD}${FG_RED}\$EXTRA${RESET}"
    fi
  done < <(echo "$input" | jq -r '
    .rate_limits // {} |
    (["5h", .five_hour], ["7d", .seven_day]) |
    select(.[1].used_percentage != null) |
    [.[0], .[1].used_percentage, .[1].resets_at] | @tsv')
  printf '%s' "$out"
}

parts=()

# --- Claude mode ---
mode_text="CLAUDE"
if [[ -n "$output_style" && "$output_style" != "null" && "$output_style" != "default" ]]; then
  mode_text="CLAUDE:${output_style}"
fi
parts+=("${FG_MAGENTA}${mode_text}${RESET}")

# --- Model ---
if [[ "$model_name" != "null" && -n "$model_name" ]]; then
  parts+=("${FG_GRAY}${model_name}${RESET}")
fi

# --- Path ---
if [[ -n "$current_dir" && "$current_dir" != "null" ]]; then
  dir_display=$current_dir
  [[ $current_dir == "$HOME" || $current_dir == "$HOME"/* ]] && dir_display="~${current_dir#"$HOME"}"
  parts+=("${FG_BLUE}${dir_display}${RESET}")
fi

# --- Git ---
if git -C "$current_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  branch=$(git -C "$current_dir" symbolic-ref --short HEAD 2>/dev/null ||
    git -C "$current_dir" describe --tags --exact-match 2>/dev/null ||
    git -C "$current_dir" rev-parse --short HEAD 2>/dev/null)

  if [[ -n "$branch" ]]; then
    full_branch=$branch
    # Truncate to 25 chars
    if [[ ${#branch} -gt 25 ]]; then
      branch="${branch:0:25}..."
    fi

    # Ahead/behind
    ahead=0
    behind=0
    if git -C "$current_dir" rev-parse --abbrev-ref '@{upstream}' >/dev/null 2>&1; then
      ahead=$(git -C "$current_dir" rev-list --count '@{upstream}..HEAD' 2>/dev/null || echo 0)
      behind=$(git -C "$current_dir" rev-list --count 'HEAD..@{upstream}' 2>/dev/null || echo 0)
    fi

    # Working/staging changes
    has_working=0
    has_staging=0
    [[ -n "$(git -C "$current_dir" diff --stat 2>/dev/null | tail -1)" ]] && has_working=1
    [[ -n "$(git -C "$current_dir" diff --cached --stat 2>/dev/null | tail -1)" ]] && has_staging=1

    # Pick color based on state
    git_color="$FG_GREEN"
    if [[ $has_working -eq 1 || $has_staging -eq 1 ]]; then
      git_color="$FG_ORANGE"
    fi
    if [[ $ahead -gt 0 || $behind -gt 0 ]]; then
      git_color="$FG_PURPLE"
    fi
    if [[ $ahead -gt 0 && $behind -gt 0 ]]; then
      git_color="$FG_RED"
    fi

    git_text="${BRANCH} ${branch}"

    if [[ $ahead -gt 0 ]]; then
      git_text="${git_text} ↑${ahead}"
    fi
    if [[ $behind -gt 0 ]]; then
      git_text="${git_text} ↓${behind}"
    fi
    if [[ $has_working -eq 1 ]]; then
      git_text="${git_text} ${DIRTY}"
    fi
    if [[ $has_staging -eq 1 ]]; then
      git_text="${git_text} ${STAGED}"
    fi

    parts+=("${git_color}${git_text}${RESET}")

    prs=$(pr_links "$current_dir" "$full_branch")
    [[ -n "$prs" ]] && parts+=("$prs")
  fi
fi

usage=$(usage_segment)
[[ -n "$usage" ]] && parts+=("$usage")

# Join with separators
output=""
for i in "${!parts[@]}"; do
  if [[ $i -gt 0 ]]; then
    output+="$SEP"
  fi
  output+="${parts[$i]}"
done

printf "%s\n" "$output"
