# agent-env

Runs `~/bin/agent-env` (from `bin/agent-env` in this repo) at the start of each
Claude Code session, so Claude knows which machine it's on, how the shell
behaves, and whether the user is at this machine or watching through Rex.
Codex gets the same hook from `scripts/env.sh`.
