# Security and supply chain

## Secrets

- No secrets in the repo or its history. If you find one, follow step 0 in SKILL.md: stop, tell the user to rotate, never print it.
- Common accidental leaks: `.claude/settings.local.json` (allowed commands with tokens inline), `*.local.*` config, editor/tool configs, notebooks with output, test fixtures recorded against real APIs (VCR cassettes, HAR files).
- Run `gitleaks git` (history) once during the audit (if it isn't installed and installs aren't allowed, mark it Unverified, or use `mise x gitleaks -- gitleaks git` / the docker image when they are) and `gitleaks` on staged changes in pre-commit; add it to CI for PRs.
- `.env` and similar are gitignored; an `.env.example` with safe dummy values is committed. `scan.sh` lists any committed `.env*` files: treat a real one as an incident (tell the user to rotate; don't just delete the file, because history keeps it).
- GitHub secret scanning with push protection (free for public repos, part of GitHub Advanced Security for private ones). Enabling it is a settings change: ask the user.

## Dependencies

- Renovate (preferred: grouping, scheduling, lockfile maintenance, `minimumReleaseAge`) or Dependabot (with `cooldown`). Cover every ecosystem in the repo plus `github-actions` and Docker base images.
- Cooldowns: don't install releases younger than a few days. Most npm and PyPI worm and hijack incidents were caught within that window.
  - Renovate: `"minimumReleaseAge": "3 days"` (security updates can bypass it).
  - pnpm: `minimumReleaseAge` in `pnpm-workspace.yaml` (minutes).
  - uv: `exclude-newer` in `[tool.uv]` (use a relative duration if the installed uv supports it).
- Block install-time scripts by default: pnpm 10 does this; allow specific packages with `onlyBuiltDependencies`. With npm, `ignore-scripts=true` in `.npmrc` where feasible.
- Lockfiles committed and installs frozen in CI (see the language files for the exact flag).
- Vulnerability audit in CI: `pnpm audit --prod`, `pip-audit` (or uv's audit command if available), `govulncheck ./...`, `cargo deny check advisories`, `mix deps.audit` / `mix hex.audit`, Gradle dependency submission feeding Dependabot alerts. Fail on high/critical; run nightly as well, so new advisories surface without a PR.
- License policy where it matters (published software, enterprise): `cargo deny check licenses`, `license-checker`/`pnpm licenses list`, `pip-licenses`.

## Code scanning

- CodeQL default setup for supported languages (free for public repos; GHAS for private). Settings change: ask.
- Language-native security lint is enough for most repos: ruff `S` rules, `gosec` in golangci-lint, `sobelow` for Phoenix, Error Prone for Java.
- Workflow security: `zizmor` (see [ci.md](ci.md)).

## Repo settings

These are settings changes: report the gap and give the user the exact steps or `gh api` call. Don't apply them yourself.

- Ruleset or branch protection on the default branch: require PRs, require the aggregator status check, block force pushes and deletion, require linear history if the team rebases.
- Before recommending "require PRs", check for automation that pushes straight to the default branch (keepalive commits, release bots, generated-file commits from Actions). Either add that actor as a ruleset bypass or change the automation to open PRs; say which in the recommendation, or the ruleset will break it.
- Required reviews from CODEOWNERS on sensitive paths (CI config, auth, infra, migrations).
- Actions: restrict to allowed actions if the org supports it; default `GITHUB_TOKEN` read-only.
- Delete branches on merge.

## Files

- `CODEOWNERS`: covers at least CI workflows, infra and security-sensitive code. Each entry must be a team or a person who exists.
- `SECURITY.md` for public repos: how to report a vulnerability (GitHub private vulnerability reporting is simplest).

## Cross-check

OpenSSF Scorecard (`ossf/scorecard-action`, or `scorecard --repo=...`) scores many of these items automatically. It's a useful second opinion for public repos; don't chase the score itself.
