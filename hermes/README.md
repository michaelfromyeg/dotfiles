# Hermes

Settings for Hermes Agent on the `hermes` VM, tracked as a template.
`~/.hermes/config.yaml` itself stays untracked and is never symlinked: Hermes
rewrites it (`/approvals`, `/model --global`) and its installer manages
`~/.hermes`.

To apply on the VM (`ssh hermes`):

1. `cp ~/.hermes/config.yaml ~/.hermes/config.yaml.bak`
2. Merge `config.yaml.example` into `~/.hermes/config.yaml`. The live file
   already has `model:` and `approvals:` blocks, so edit those in place
   instead of appending duplicate keys.
3. `systemctl --user restart hermes-gateway`

Secrets (Anthropic key, Slack bot/app tokens) live in `~/.hermes/.env`. Neither
that file nor anything else under `~/.hermes` (memories, sessions, skills,
logs, auth.json) belongs in this repo; `.gitignore` only lets `*.example` and
this README through.
