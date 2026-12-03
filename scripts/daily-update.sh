#!/usr/bin/env bash

# Schedules `dotfiles update` to run daily, unattended. env.sh runs this on
# each sync, so every machine picks it up.
#
# macOS: a launchd agent. A run missed while the Mac sleeps fires on wake.
# Linux: a systemd user timer, where systemd is running (WSL with systemd
# enabled). Machines without systemd are skipped.
#
# Idempotent: rewrites and reloads the job only when its definition changed.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

repo_root="${script_dir:-$(cd "$(dirname "$0")/.." && pwd)}"
label="com.michaelfromyeg.dotfiles-update"
hour=4

schedule_launchd() {
  local plist="$HOME/Library/LaunchAgents/$label.plist"
  local log_file="$HOME/Library/Logs/dotfiles-update.log"
  local desired
  # launchd starts jobs with a bare PATH; brew (and gh, from brew) need theirs.
  desired=$(
    cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$label</string>
  <key>ProgramArguments</key>
  <array>
    <string>$repo_root/run.sh</string>
    <string>update</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key>
    <string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
  </dict>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Hour</key>
    <integer>$hour</integer>
    <key>Minute</key>
    <integer>0</integer>
  </dict>
  <key>StandardOutPath</key>
  <string>$log_file</string>
  <key>StandardErrorPath</key>
  <string>$log_file</string>
  <key>LowPriorityIO</key>
  <true/>
</dict>
</plist>
EOF
  )

  local domain
  domain="gui/$(id -u)"
  if [[ "$(cat "$plist" 2>/dev/null)" == "$desired" ]] &&
    launchctl print "$domain/$label" &>/dev/null; then
    log "launchd job already installed ($plist)"
    return 0
  fi

  log "Installing launchd job $plist (daily at $hour:00, logs to $log_file)"
  if [[ $dry == "1" ]] || [[ $dry == "2" ]]; then
    return 0
  fi
  mkdir -p "$(dirname "$plist")" "$(dirname "$log_file")"
  printf '%s\n' "$desired" >"$plist"
  launchctl bootout "$domain/$label" &>/dev/null
  launchctl bootstrap "$domain" "$plist"
}

schedule_systemd() {
  local unit_dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  local service="$unit_dir/dotfiles-update.service"
  local timer="$unit_dir/dotfiles-update.timer"
  local desired_service desired_timer
  desired_service=$(
    cat <<EOF
[Unit]
Description=dotfiles update

[Service]
Type=oneshot
Environment=PATH=/home/linuxbrew/.linuxbrew/bin:/usr/local/bin:/usr/bin:/bin
ExecStart=$repo_root/run.sh update
EOF
  )
  # Persistent: catch up on a run missed while the machine was off.
  desired_timer=$(
    cat <<EOF
[Unit]
Description=Run dotfiles update daily

[Timer]
OnCalendar=*-*-* $(printf '%02d' "$hour"):00:00
Persistent=true

[Install]
WantedBy=timers.target
EOF
  )

  if [[ "$(cat "$service" 2>/dev/null)" == "$desired_service" ]] &&
    [[ "$(cat "$timer" 2>/dev/null)" == "$desired_timer" ]] &&
    systemctl --user is-enabled dotfiles-update.timer &>/dev/null; then
    log "systemd timer already installed ($timer)"
    return 0
  fi

  log "Installing systemd user timer $timer (daily at $hour:00, logs: journalctl --user -u dotfiles-update)"
  if [[ $dry == "1" ]] || [[ $dry == "2" ]]; then
    return 0
  fi
  mkdir -p "$unit_dir"
  printf '%s\n' "$desired_service" >"$service"
  printf '%s\n' "$desired_timer" >"$timer"
  systemctl --user daemon-reload
  systemctl --user enable --now dotfiles-update.timer
}

if [[ "$(uname -s)" == "Darwin" ]]; then
  schedule_launchd
elif command -v systemctl &>/dev/null && systemctl --user show-environment &>/dev/null; then
  schedule_systemd
else
  log "No launchd or systemd user manager; not scheduling"
fi
