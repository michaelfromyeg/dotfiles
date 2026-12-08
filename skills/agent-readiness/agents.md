# Agent ergonomics

What makes a repo easy for an agent to work in, beyond the checks themselves.

## AGENTS.md

- AGENTS.md is the source of truth; CLAUDE.md is a symlink to it or a one-line `@AGENTS.md` import. Other agents (Codex, pi, Cursor, Gemini) read AGENTS.md directly.
- Contents, in roughly this order:
  - One paragraph: what the repo is and who uses it.
  - Layout map: top-level directories and what lives where, especially non-obvious ones.
  - Commands: setup, `check`, `fix`, `test`, run one test file, run the app, regenerate code. Exact commands, copy-pasteable.
  - Conventions the tools don't enforce: naming, error handling, where new code goes, patterns to follow and to avoid.
  - Gotchas: things that look wrong but are deliberate, slow or flaky areas, generated directories not to edit.
- Short (aim under ~200 lines). Don't restate what the linter enforces or what's obvious from the code. Every line should prevent a likely mistake.
- Monorepos: a short root AGENTS.md plus nested AGENTS.md per package where conventions differ. Agents load the nearest one.
- Verify every command in it actually runs. A stale AGENTS.md is worse than none, because the agent trusts it.

## Fast, targeted feedback

- Documented commands to run one test file, one test, one package. Agents iterate on small loops; a full suite per edit is too slow.
- Lint/format/typecheck commands that accept paths, and incremental modes where the tool has them.
- Quiet output options (no progress bars or spinners; a concise reporter). Large noisy output wastes context.
- Everything works non-interactively: no TTY prompts, no browser logins mid-command, sensible behaviour when `CI=1`.
- Clear exit codes: non-zero on failure, always.

## Deterministic tests

- Unit tests don't touch the network, real clocks, real randomness or developer credentials. Freeze time, seed randomness, fake external services at the boundary.
- No order dependence: run tests in random order or in parallel (pytest-randomly, `go test -shuffle=on`, vitest/jest default isolation).
- Integration tests that need services start them with one command (`docker compose up -d`, a `just` recipe) and are separate from unit tests.
- Flaky tests are tracked and fixed or quarantined with a ticket, not retried silently.

## One-command setup

- From a fresh clone: `mise install && <install deps>` or a single `just setup` / `make setup`. List anything that can't be automated (credentials, licenses) in the README.
- `.env.example` (or equivalent) with safe local defaults, so the app starts without real secrets.
- A devcontainer is a Nice; mise plus a setup recipe covers most of the value.

## Conventions as rules

When the same review comment comes up twice, turn it into a rule an agent hits before review:

- TypeScript: oxlint `no-restricted-imports` / `no-restricted-syntax`, or an oxlint JS plugin for custom rules.
- Python: ruff `flake8-tidy-imports.banned-api` and `banned-module-level-imports`; tach/import-linter contracts.
- Go: golangci-lint `forbidigo`, `depguard`.
- Rust: clippy `disallowed-methods` / `disallowed-types` in `clippy.toml`.
- Kotlin/Java: detekt custom rules, `ForbiddenImport`, ArchUnit/Konsist tests.
- Swift: SwiftLint custom regex rules.
- Elixir: custom Credo checks, `boundary`.

Prefer a failing check with a message that says what to do instead over a paragraph in AGENTS.md.

When the built-in rule options can't express a pattern, ast-grep (`sg`) covers every language above with structural rules in YAML: `sgconfig.yml` plus `rules/*.yml`, each with a `message` and `fix`, run as `sg scan` in CI. Rules ship with tests (`sg test`).

## Codemods

Repo-wide mechanical changes (rename an API, migrate a call pattern, delete a deprecated helper and its callers) go through a syntax-aware codemod, not find-and-replace or an agent editing files one by one:

- Any language: `ast-grep run -p '<pattern>' -r '<rewrite>' -l <lang>` (preview, then `-U` to apply), or a YAML rule with `fix` for repeat use.
- TS/JS: ts-morph or jscodeshift for type-aware changes. Python: LibCST (`python -m libcst.tool codemod`). Go: `gofmt -r`, `gopls rename`, `eg`. Rust: `cargo fix`, rust-analyzer SSR. JVM: OpenRewrite.
- Framework and language upgrades: the official codemod first ([upgrades.md](upgrades.md)).
- After a migration, delete the old API and add a lint or ast-grep rule banning it, so agents can't copy the old pattern back in.
- Commit the codemod script or rule with the change when it might be rerun (long-lived branches, a staged rollout).

## Generated code

- Committed generated files are marked `linguist-generated=true` in `.gitattributes` and excluded from lint/format.
- One documented command regenerates everything.
- CI regenerates and fails on drift: `<regen> && git diff --exit-code`.

## Size hotspots

`scan.sh` lists the longest source files. Files over ~1000 lines are hard for agents to edit accurately; report them as informational findings, not failures, and suggest splits only along real seams.

## Repo-local skills

If the repo has recurring multi-step workflows (release, adding an endpoint, a migration), a repo-local skill in `.claude/skills/` (or `.agents/skills/`) saves every agent from rediscovering them. Report this as a Nice, and only when such workflows exist.
