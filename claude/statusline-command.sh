#!/bin/bash

# Claude Code statusline — gruvbox theme (foreground colors)
# Mirrors gruvbox2.omp.json color palette. Icons need a Nerd Font.

input=$(cat)

IFS="|" read -r current_dir model_name effort output_style fast ctx_pct h5_pct h5_resets wk_pct wk_resets < <(
  echo "$input" | jq -r '[
    .workspace.current_dir, .model.display_name, .effort.level, .output_style.name, .fast_mode,
    .context_window.used_percentage,
    .rate_limits.five_hour.used_percentage, .rate_limits.five_hour.resets_at,
    .rate_limits.seven_day.used_percentage, .rate_limits.seven_day.resets_at
  ] | map(if type == "number" then floor else . end | . // "" | tostring) | join("|")'
)

RESET=$'\033[0m'
BOLD=$'\033[1m'
DIM=$'\033[2m'

# Gruvbox truecolor foreground palette
FG_GRAY=$'\033[38;2;146;131;116m'    # #928374
FG_BLUE=$'\033[38;2;69;133;136m'     # #458588
FG_GREEN=$'\033[38;2;152;151;26m'    # #98971A
FG_MAGENTA=$'\033[38;2;211;134;155m' # #d3869b
FG_ORANGE=$'\033[38;2;255;146;72m'   # #FF9248
FG_PURPLE=$'\033[38;2;179;136;255m'  # #B388FF
FG_RED=$'\033[38;2;204;36;29m'       # #cc241d
FG_YELLOW=$'\033[38;2;250;189;47m'   # #fabd2f

# Icons as UTF-8 bytes: bash 3.2 (macOS /bin/bash) has no \u escapes
I_BRANCH=$'\xee\x82\xa0' # U+E0A0 powerline branch
I_DIRTY=$'\xef\x81\x84'  # U+F044 pencil
I_STAGED=$'\xef\x81\x86' # U+F046 check square
I_MODEL=$'\xef\x8b\x9b'  # U+F2DB microchip
I_FAST=$'\xef\x83\xa7'   # U+F0E7 bolt
I_DIR=$'\xef\x81\xbc'    # U+F07C open folder
I_PR=$'\xef\x90\x87'     # U+F407 pull request
I_CTX=$'\xef\x83\xa4'    # U+F0E4 gauge
I_5H=$'\xef\x80\x97'     # U+F017 clock
I_WEEK=$'\xef\x81\xb3'   # U+F073 calendar
I_EXTRA=$'\xef\x85\x95'  # U+F155 dollar

SEP="  "

# The branch's PRs as clickable #numbers (OSC 8 links): the whole stack when the
# branch is in a gh stack, with this branch's PR highlighted and merged or
# closed ones dimmed. gh goes over the
# network, so the lookup refreshes in the background at most once a minute and
# the status line shows the last result.
pr_cache_dir="${TMPDIR:-/tmp}/claude-statusline-prs"

refresh_prs() {
  local dir=$1 cache=$2 rows
  rows=$(cd "$dir" && gh stack view --json 2>/dev/null |
    jq -r '.branches[] | select(.pr) | [.pr.number, .pr.url, .isCurrent, (if .isMerged then "MERGED" else .pr.state // "OPEN" end)] | @tsv')
  if [[ -z $rows ]]; then
    rows=$(cd "$dir" && gh pr view --json number,url,state --jq '[.number, .url, true, .state] | @tsv' 2>/dev/null)
  fi
  printf '%s\n' "$rows" >"$cache.tmp" && mv "$cache.tmp" "$cache"
}

pr_links() {
  local dir=$1 branch=$2 key cache number url current state link out=""
  [[ $branch == main || $branch == master ]] && return

  key=$(printf '%s' "$(git -C "$dir" rev-parse --show-toplevel)/$branch" | cksum | cut -d' ' -f1)
  mkdir -p "$pr_cache_dir"
  cache="$pr_cache_dir/$key"
  if [[ ! -f $cache || -n $(find "$cache" -mmin +1) ]]; then
    # Touching first keeps concurrent renders from starting more refreshes.
    touch "$cache"
    (refresh_prs "$dir" "$cache" >/dev/null 2>&1 &)
  fi

  while IFS=$'\t' read -r number url current state; do
    [[ -z $number ]] && continue
    link=$'\033]8;;'"$url"$'\033\\'"#$number"$'\033]8;;\033\\'
    if [[ $state == MERGED || $state == CLOSED ]]; then
      out+="${DIM}${FG_GRAY}${link}${RESET} "
    elif [[ $current == true ]]; then
      out+="${BOLD}${FG_YELLOW}${link}${RESET} "
    else
      out+="${FG_GRAY}${link}${RESET} "
    fi
  done <"$cache"
  [[ -n $out ]] && printf '%s' "${FG_GRAY}${I_PR}${RESET} ${out% }"
}

# "31m" / "1h23m" / "3d4h" until an epoch timestamp.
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

# Green, then yellow at $2%, then red at $3%.
pct_color() {
  if (($1 >= $3)); then
    printf '%s' "$FG_RED"
  elif (($1 >= $2)); then
    printf '%s' "$FG_YELLOW"
  else
    printf '%s' "$FG_GREEN"
  fi
}

dir_display=""
if [[ -n $current_dir ]]; then
  dir_display=$current_dir
  [[ $current_dir == "$HOME" || $current_dir == "$HOME"/* ]] && dir_display="~${current_dir#"$HOME"}"
fi

branch=""
if [[ -n $current_dir ]] && git -C "$current_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  branch=$(git -C "$current_dir" symbolic-ref --short HEAD 2>/dev/null ||
    git -C "$current_dir" describe --tags --exact-match 2>/dev/null ||
    git -C "$current_dir" rev-parse --short HEAD 2>/dev/null)
fi

if [[ -n $branch ]]; then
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
  ((has_working)) && git_suffix+=" ${I_DIRTY}"
  ((has_staging)) && git_suffix+=" ${I_STAGED}"

  prs=$(pr_links "$current_dir" "$branch")
fi

# A plan rate-limit window: icon, used %, and (when $4 is set) time to reset.
usage_part() {
  local icon=$1 pct=$2 resets=$3 show_reset=$4 when=""
  ((show_reset)) && [[ -n $resets ]] && when=" ${FG_GRAY}$(time_until "$resets")${RESET}"
  printf '%s' "$(pct_color "$pct" 70 90)${icon} ${pct}%${RESET}${when}"
}

# The status line at a level of compaction: 0 shows everything, and each level
# drops the least useful detail so the line fits narrower terminals.
render() {
  local level=$1 parts=() b=$branch max_branch=25 out="" i model
  ((level >= 3)) && max_branch=15

  if [[ -n $output_style && $output_style != default ]]; then
    parts+=("${FG_MAGENTA}${output_style}${RESET}")
  fi

  if ((level < 2)) && [[ -n $model_name ]]; then
    model="${FG_GRAY}${I_MODEL} ${model_name}"
    ((level < 1)) && [[ -n $effort ]] && model+=" ${effort}"
    parts+=("${model}${RESET}")
  fi
  [[ $fast == true ]] && parts+=("${FG_YELLOW}${I_FAST}${RESET}")

  if [[ -n $dir_display ]] && ((level < 3)); then
    local dir=$dir_display
    ((level >= 1)) && dir=${dir_display##*/}
    parts+=("${FG_BLUE}${I_DIR} ${dir}${RESET}")
  fi

  if [[ -n $b ]]; then
    ((${#b} > max_branch)) && b="${b:0:max_branch}..."
    parts+=("${git_color}${I_BRANCH} ${b}${git_suffix}${RESET}")
    [[ -n $prs ]] && ((level < 4)) && parts+=("$prs")
  fi

  # Autocompact kicks in near the end of the window, so warn well before.
  [[ -n $ctx_pct ]] && parts+=("$(pct_color "$ctx_pct" 50 75)${I_CTX} ${ctx_pct}%${RESET}")

  # Plan rate limits (claude.ai subscriptions only; absent with an API key).
  local show_reset=$((level < 2))
  if [[ -n $h5_pct ]]; then
    parts+=("$(usage_part "$I_5H" "$h5_pct" "$h5_resets" "$show_reset")")
    # A full 5-hour window means requests now draw on billed extra usage.
    ((h5_pct >= 100)) && parts+=("${BOLD}${FG_RED}${I_EXTRA} extra${RESET}")
  fi
  if [[ -n $wk_pct ]] && ((level < 2 || wk_pct >= 70)); then
    parts+=("$(usage_part "$I_WEEK" "$wk_pct" "$wk_resets" "$show_reset")")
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
