# shellcheck shell=sh
# Every zsh reads this file, interactive or not, so settings for the shells
# coding agents run commands in (`zsh -c`, `zsh -lc`) belong here.
[ -f "$HOME/.agentrc" ] && . "$HOME/.agentrc"

[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
