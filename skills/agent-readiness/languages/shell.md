# Shell

Recommended stack: shellcheck, shfmt, bats-core.

## Lint and format

- `shellcheck` on every script, including extensionless ones with a shell shebang (find them with `git ls-files | xargs grep -lE '^#!.*\b(ba|z)?sh\b'` or `shfmt -f .`). A `.shellcheckrc` for repo-wide settings (`external-sources=true`, disabled checks with a comment explaining why).
- `shfmt -d` in CI with the repo's flags (`-i 2 -ci` is common), `shfmt -w` in `fix`. Put the flags in `.editorconfig` so every invocation agrees.
- GitHub Actions `run:` blocks are shell too: actionlint runs shellcheck on them.

## Conventions

- `#!/usr/bin/env bash` and `set -euo pipefail` for bash scripts; quote variables; arrays for argument lists.
- Scripts that must run on macOS's stock bash 3.2 avoid `mapfile`, associative arrays and `${var,,}`, and GNU-only flags (`sed -i` without a suffix, `find -executable`). Say so in AGENTS.md if it applies.
- A dry-run mode for scripts that change systems.

## Tests

- bats-core for scripts with real logic (`test/*.bats`, `bats test/` in CI). Golden output (diff the script's output against a committed file) suits scripts that generate config.
- Scripts with no tests: at minimum a CI smoke run (`--help`, a dry run) so syntax and missing commands are caught.
- When a script grows past a couple hundred lines of logic, suggest rewriting it in the repo's main language.

## Dead code

No tooling; shellcheck's SC2034 (unused variables) is the only built-in signal. Check for scripts nothing references during the audit.

## CI commands

```bash
shfmt -f . | xargs shellcheck
shfmt -f . | xargs shfmt -i 2 -ci -d
bats test/
```
