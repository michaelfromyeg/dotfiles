---
name: agent-readiness
description: "Audit a repository's health and fix the gaps so agents (and people) can work in it safely: lint, format, typecheck and tests enforced in CI, dead code and unused dependency detection, import cycle and boundary checks, codemods, test depth (integration, golden, property-based, fuzz, mutation), runtime invariants, evals for agent instructions, conventional structure, modern tooling (oxlint/oxfmt, uv/ruff/ty, golangci-lint v2, clippy, ...), dependencies and toolchains upgraded to latest (swapping tools that block upgrades), supply-chain security, AGENTS.md, CI hygiene. Covers TypeScript/JS, Python, Go, Rust, Java/Kotlin, Swift, Elixir, shell and Ansible. Use when the user asks whether a repo is agent-ready, production-grade or healthy, wants a repo health audit, or wants to set up or tighten linting, CI checks, dead code or cycle detection, bootstrap tooling in a new repo, or upgrade a repo's dependencies to latest."
---

# Agent readiness

An agent is only as good as the feedback the repo gives it. A repo is agent-ready when every mistake an agent is likely to make fails fast, locally and in CI, with a message that says what to fix, and when the docs tell it how to set up, verify and follow conventions without asking.

The core distinction: a check is worth something only when it is enforced. Rate every check at three levels:

1. Configured: the tool and its config exist.
2. Runnable: one documented command runs it locally, and it passes on the default branch.
3. Enforced: CI runs it on every PR and a failure blocks merge (required check, branch protection or ruleset).

A linter that is configured but not blocking is a Partial, not a Pass. Agents learn to ignore warnings that never block.

## Workflow

Default mode is audit, then fix. Only stop at the report if the user asked for an audit only.

### 0. Stop for live secrets

If at any point you find a credential in tracked files or history (the scan's secrets section, gitleaks, or just reading), stop and tell the user before anything else: which file and commit, whether the repo is public, and that they must rotate it (deleting the file doesn't help; history keeps it). Never print the value. Untracking and gitignoring it becomes the first fix PR; rewriting history is the user's call.

### 1. Scan

An audit runs read-only in place: a clean checkout on the latest default branch plus a scratch directory for logs. Create a branch or worktree (per the user's normal workflow) only when you start fixing.

Run the inventory script that sits beside this file (`$HOME/.claude/skills/agent-readiness/scan.sh` in Claude Code, `$HOME/.agents/skills/agent-readiness/scan.sh` in Codex/pi):

```bash
bash <skill dir>/scan.sh <repo root> > <scratch>/scan.log 2>&1
```

Also check in-flight work so the plan doesn't duplicate it: `gh pr list --state open` and recent branches. If an open PR already adds CI or fixes the build, build the plan on top of it.

The scan is read-only and only reports what exists: languages (excluding fixtures), project roots, manifests, lockfiles, toolchain pins, task runner recipes, tool configs, CI workflows (triggers, permissions, timeouts, action pins, risky patterns, the commands they run), git hooks (repo vs user-global), secret-looking files and pattern hit counts (never values), repo files, size hotspots, and GitHub settings, open PRs and recent CI results. Lines starting with `FINDING:` are problems with the checkout itself. Judging is your job.

### 2. Load the references that apply

- Every repo: [agents.md](agents.md), [ci.md](ci.md), [security.md](security.md), [hygiene.md](hygiene.md), [upgrades.md](upgrades.md), [verification.md](verification.md) (test depth, runtime checks, simulation, formal methods, evals; each item only where its trigger fits).
- Per language present: [typescript](languages/typescript.md), [python](languages/python.md), [go](languages/go.md), [rust](languages/rust.md), [jvm](languages/jvm.md) (Java/Kotlin), [swift](languages/swift.md), [elixir](languages/elixir.md), [shell](languages/shell.md), [ansible](languages/ansible.md) (and other config management).
- Deployed services or apps: [services.md](services.md) (runtime: config, logging, migrations, API contracts) and [deploy.md](deploy.md) (containers, IaC, releases).

Other languages: apply the same universal checklist with that ecosystem's standard formatter, linter, type checker, dead-code and dependency tools.

Code that config management copies to hosts (`roles/*/files/`, deploy payload directories) is judged as payload: lint and format it, but don't push the repo's own project layout or a package-manager migration onto it. `scan.sh` lists it separately.

A language counts as present when it has real code outside fixtures and examples. A handful of small scripts (say under 5 files and ~50 lines of logic each) gets its lint/format checks as Nice items, not the full language file.

Scale the checklist to the repo. For a solo personal repo, CODEOWNERS, PR and issue templates, CONTRIBUTING and merge queues are N/A. For a collection of standalone scripts, package layout, module boundaries and cycle checks are N/A. Say why in the Evidence column rather than leaving them as Fails.

### 3. Verify

Do not trust config files. For each check:

- Run it from the project root (the manifest's directory, which may be a subdirectory). Time it. Note whether it passes on the default branch and how many violations exist.
- If it can't run for an environmental reason (a missing system library, an undocumented prerequisite), that's a finding of its own. Verify the remaining checks on a branch that works around it, and label that evidence as such.
- If it can't run without installing dependencies or downloading tools, don't install during an audit. Prefer offline runs of already-cached tools (`uvx --offline <tool>`, `pnpm exec`/`npx --no-install`, binaries on PATH, an existing venv). Otherwise use the latest CI run on the default branch as evidence: `gh run list --branch <default> --limit 5` then `gh run view <id> --json jobs` gives per-job and per-step results and timings. If neither works, mark it Unverified and say why.
- Never run anything that touches real infrastructure or needs production credentials: playbooks (even `--check` against live hosts), `terraform plan/apply`, deploys, live smoke tests, vault decryption. Use CI run history as the evidence for those.
- Before running tests, make sure they can't reach real services: unset credential env vars (direnv and `.env` files load them silently), don't source `.env`, and skim the tests for real network calls first.
- Find where CI runs it and whether that job is a required check (`scan.sh` prints required checks; a check not listed there doesn't block).
- Check recent CI health too: `gh run list --limit 30` shows failing scheduled workflows that nobody noticed.
- Direct evidence that a check isn't enforced: a PR that merged while its check failed. `gh run list --workflow <pr workflow> --json conclusion,headBranch` cross-checked with `gh pr list --state merged --json headRefName,mergedAt`.
- Prove it blocks: for anything you add or tighten, seed a violation, confirm the command exits non-zero, then remove the seed.

### 4. Report

Present a table grouped by tier, then the fix plan:

```
Tier    Area        Check                         Status   Evidence
Must    Lint        oxlint, zero warnings         Partial  configured; CI runs it with continue-on-error
Must    Typecheck   tsc --noEmit                  Pass     ci.yml:42, required check "ci-ok"
Should  Dead code   knip                          Fail     not installed; trial run: 31 unused exports
...
```

Statuses:

- Pass: runs in CI on every PR, blocking (no `continue-on-error`), and green on the default branch.
- Partial: something is missing between configured and enforced. The Evidence column must say what: "local only, not in CI", "in CI but non-blocking", or "failing on main". These need different fixes.
- Fail: not configured.
- Unverified: couldn't run it and found no CI evidence (say why).
- N/A: doesn't apply (say why).

Branch protection is one row of its own. When the platform can't enforce at all (`scan.sh` reports rulesets unavailable, e.g. a private repo on GitHub's free plan), rate it Partial with "platform limit", name the decision for the user (upgrade, make the repo public, or accept it), and list the compensating controls that exist (pre-push guards, a no-direct-push habit, CI that comments on PRs). If the default branch has no protection or ruleset, report that once as a Must Fail and grade the other checks on whether CI runs them; don't downgrade every row for the same root cause.

Follow with an ordered fix list: one line per PR, what it changes, rough effort (S/M/L), and anything that needs the user's decision.

### 5. Fix

Fix in the order below, one area per PR (a stack when they depend on each other). Each PR is small enough to review in one sitting.

0. Leaked secrets (after the user has rotated them): untrack, gitignore.
1. Toolchain pins, lockfile, single entry point (`check`, `fix`, `test` recipes).
2. Formatter. Land the mass reformat as its own commit and add its SHA to `.git-blame-ignore-revs`.
3. Linter, then typecheck.
4. Tests runnable locally and in CI.
5. Dead code and unused dependencies (fewer things to upgrade).
6. Upgrade everything to latest ([upgrades.md](upgrades.md)): toolchains, then one patch/minor PR, then one PR per major. When a dependency blocks an upgrade, replace the blocker (often a migration from this list, e.g. ESLint -> oxlint unblocks TypeScript 7).
7. Import cycles and module boundaries. Use a codemod for mechanical fixes ([agents.md](agents.md)).
8. CI enforcement: required aggregator check, CI hygiene.
9. Pre-commit hooks.
10. AGENTS.md and docs (last, so they describe the real commands).
11. Security and supply chain.
12. Verification depth ([verification.md](verification.md)): only the items whose trigger fits, each its own PR. Recommend the rest.

Rules while fixing:

- Existing violations: fix them when the count is small or the autofix is mechanical. When there are too many, adopt with a baseline or ratchet (the tool's baseline file, an ignore list with a tracking comment, or per-path config) so new violations block now, and create or name a ticket for the remainder. Never leave the check non-blocking "until it's clean".
- Don't disable a rule globally to get green without saying so in the PR. Per-line suppressions carry a reason.
- Upgrades and migrations need the checks from steps 1-4 first: they are how you know an upgrade broke nothing. If tests are thin, add a smoke test of the main paths before a major upgrade.
- Migrations (eslint -> oxlint, prettier -> oxfmt, mypy/pyright -> ty, black/isort/flake8 -> ruff, pip/poetry -> uv, npm/yarn -> pnpm) each get their own PR. Port the config, list rules that have no equivalent, and confirm the new tool still catches what the old one caught.
- Dead code: verify before deleting. Check for dynamic use (reflection, string imports, framework entry points, public library API, scripts outside the import graph). Delete in its own commit so it's easy to revert.
- Keep pre-commit hooks under a few seconds: staged files only, formatters and fast linters. Slow checks (full typecheck, tests, dead code) belong in CI.
- CI calls the same commands as local (`just check`, `pnpm check`, `make check`), so local green means CI green.
- Validate CI changes by pushing and watching the run, not by reading YAML.

Ask the user first, and don't do it on your own, for:

- Changing GitHub or other hosted settings: branch protection, rulesets, required checks, merge methods, secret scanning, Actions permissions. Give them the exact setting or `gh api` command instead.
- Choosing a LICENSE, or anything legal.
- Adding a paid or external service (Codecov, Sentry, SaaS scanners).
- Deleting code that may be public API or used dynamically.
- Replacing a working tool the team chose deliberately (for example a tuned Biome or Prettier setup) when the gain is only speed.

### 6. Close out

Re-run `scan.sh` and the checks, and present the before/after table. List what was deferred, with the ticket or reason for each.

## Universal checklist

Must (an agent can't work safely without these):

- README with what the repo is and how to set it up; AGENTS.md with the commands and conventions ([agents.md](agents.md)).
- Builds and tests pass from a fresh clone using only the documented prerequisites (system libraries included).
- Pinned toolchain (mise / `.tool-versions` or the ecosystem's pin file) and a committed lockfile; CI installs with the frozen/locked flag.
- One entry point for `check` (everything CI runs), `fix` (all autofixers) and `test`, plus a way to run a single test.
- Formatter, enforced.
- Linter, enforced, zero warnings on the default branch (warnings are errors in CI, not `--max-warnings 500`).
- Type checking for any language that has it (TS, Python, Kotlin/Java, Swift, Elixir's compiler warnings), enforced. For Go and Rust the build is the type check; fold it into the build/lint row. For config management (Ansible), syntax check and ansible-lint's schema validation fill this row.
- Tests exist, run locally without secrets or network, and are enforced.
- CI on every PR, with branch protection or a ruleset requiring it.
- No secrets in the repo or its history; `.env` ignored and an env template committed (where the code reads env); secret scanning.

Should (production-grade):

- Dead code and unused dependency detection, blocking.
- Import cycle and module boundary checks, blocking (N/A where the compiler already forbids cycles: Go packages, Rust crates, Gradle/SwiftPM modules).
- Conventional layout for the ecosystem (see the language file).
- Dependencies and toolchains on latest stable (minus the cooldown); every hold-back documented with its blocker and a ticket ([upgrades.md](upgrades.md)).
- Dependency update bot covering every ecosystem plus actions, images and toolchain pins, with a release-age cooldown; vulnerability audit in CI.
- Fast pre-commit hooks (lefthook or prek).
- CI hygiene: least-privilege `permissions`, concurrency cancel, timeouts, actions pinned to SHAs, actionlint and zizmor, a single aggregator required check, PR pipeline under ~10 minutes ([ci.md](ci.md)).
- Coverage reported (a signal, not a target).
- Generated code reproducible, marked, and drift-checked in CI.
- CODEOWNERS, `.editorconfig`, `.gitattributes`, PR template, LICENSE for public repos ([hygiene.md](hygiene.md)).
- Repo-specific conventions encoded as lint rules, not only prose; ast-grep rules for patterns the linter can't express ([agents.md](agents.md)).
- Tests mostly through real boundaries (integration over mocked units), with golden tests for large structured output and property-based tests where there's an invariant ([verification.md](verification.md)).
- Fuzzing for code that parses untrusted input.
- Invariants asserted at runtime and failing loudly (services and libraries with core state).
- Evals for the repo's agent instructions (skills, prompts, a substantial AGENTS.md) or LLM features.

Nice:

- Devcontainer or one-command bootstrap on a fresh machine.
- Release automation and changelog; conventional commits. Publishing runs only on commits that passed the checks.
- Spell checking (typos), config schema validation.
- Flaky test detection, OpenSSF Scorecard, merge queue, ADRs.
- Mutation testing on critical code (the test-quality skill, if installed); model-based and differential tests where they fit.
- Record and replay of production inputs; canary or progressive rollout for services.
- Deterministic simulation testing and formal methods (TLA+, SMT, proofs), only for distributed, concurrent or high-stakes logic. Report with the trigger; never add during a fix pass.
