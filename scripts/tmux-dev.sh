#!/usr/bin/env bash
# Sets up a dev tmux session in the current directory: claude + scratchpad

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

log "Starting..."

SESSION="dev"

WORK_DIR="$PWD"

# If session exists, attach/switch to it
if tmux has-session -t "=$SESSION" 2>/dev/null; then
  log "Session '$SESSION' exists, reattaching..."

  if [[ "$dry" == "1" ]] || [[ "$dry" == "2" ]]; then
    exit 0
  fi

  if [ -n "$TMUX" ]; then
    tmux switch-client -t "=$SESSION"
  else
    tmux attach-session -t "=$SESSION"
  fi
  exit 0
fi

log "Creating session '$SESSION' in $WORK_DIR"

if [[ "$dry" == "1" ]] || [[ "$dry" == "2" ]]; then
  exit 0
fi

# Create session with claude in the main pane (top 70%)
tmux new-session -d -s "$SESSION" -c "$WORK_DIR"
tmux rename-window -t "$SESSION:1" "main"

# Bottom 30%: scratchpad
tmux split-window -v -t "$SESSION:1.1" -l 30% -c "$WORK_DIR"

# Start claude in the top pane
tmux send-keys -t "$SESSION:1.1" "claude" C-m

# Focus claude pane
tmux select-pane -t "$SESSION:1.1"

# Attach or switch
if [ -n "$TMUX" ]; then
  tmux switch-client -t "=$SESSION"
else
  tmux attach-session -t "=$SESSION"
fi
