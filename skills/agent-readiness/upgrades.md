# Dependencies and toolchains on latest

Load for every repo. The target is every dependency, toolchain and CI action on its latest stable release, minus the repo's release-age cooldown. Old versions are a cost that grows: each skipped major makes the next one harder, security fixes stop being backported, and agents write code against current docs and APIs, so they get the old ones wrong.

## Inventory

List what's behind, per ecosystem, from the project root. These need network; in a read-only audit, use them only if the tool is already installed, otherwise mark the row Unverified.

| Ecosystem | Outdated | Why is it held back |
|---|---|---|
| pnpm / npm | `pnpm outdated -r` (`npm outdated`) | `pnpm why -r <pkg>`, peer-dependency warnings from `pnpm install` |
| uv | `uv tree --outdated --depth 1`, `uv lock --upgrade --dry-run` | `uv tree --invert --package <pkg>` |
| Go | `go list -m -u all` (or `go list -m -u -json all` for direct deps) | `go mod why -m <mod>`, `go mod graph` |
| Rust | `cargo outdated -R` or `cargo upgrade --dry-run --incompatible` (cargo-edit) | `cargo tree -i <crate>` |
| Gradle | `./gradlew dependencyUpdates` (ben-manes versions plugin) or the `refreshVersions` plugin | `./gradlew dependencyInsight --dependency <dep>` |
| Maven | `mvn versions:display-dependency-updates versions:display-plugin-updates` | `mvn dependency:tree -Dincludes=<g:a>` |
| SwiftPM | `swift package update --dry-run` (or update, then diff `Package.resolved`) | `swift package show-dependencies` |
| Elixir | `mix hex.outdated` | `mix deps.tree` |
| Toolchains | `mise outdated`, plus `rust-toolchain.toml`, the `go` directive, `.python-version`, `packageManager` | |
| CI and images | actions and Docker base images: what Dependabot/Renovate would bump; `docker buildx imagetools inspect` for digests | |

Report each one behind by a major (or by more than a few minors on 0.x) as its own row: current, latest, what blocks it.

## Upgrade order

1. Toolchains and the package manager first: a newer runtime is often what newer deps require.
2. All patch and minor updates together in one PR (`pnpm update -r`, `uv lock --upgrade`, `go get -u ./... && go mod tidy`, `cargo update`, `mix deps.update --all`). Run the full `check` and tests; bisect any break by package.
3. Each major on its own PR, read against its changelog or migration guide. Use the official codemod when one exists (framework codemods, `ruff check --fix` with `UP` rules for a new Python target, `go fix`, `cargo fix --edition`, OpenRewrite recipes for JVM, `npx @next/codemod`, ...), then fix what's left by hand.
4. Remove compatibility shims, overrides and `# TODO when we upgrade` comments the upgrade made obsolete.

Release-age cooldown still applies: don't take a release younger than the repo's window (pnpm `minimumReleaseAge`, uv `exclude-newer`, the bot's cooldown), except a security fix.

## Unblocking: change the blocker, not the target

When something can't move because another dependency caps it, the usual best fix is to replace the capping dependency, not to stay behind. Look at the peer range or version constraint that blocks the upgrade, then pick from:

- Swap to the modern tool that already supports the new version, especially when it's a migration this skill recommends anyway:
  - typescript-eslint caps TypeScript (8.x supports `<6.1`), so ESLint holds a repo back from TypeScript 7 (the native compiler). Moving to oxlint with `oxlint-tsgolint` (type-aware rules built on TypeScript 7) removes the cap; see [typescript.md](languages/typescript.md). Keep `@typescript/typescript6` alongside only for tools that still need the old JS API.
  - ts-node or babel-only setups -> Node's built-in type stripping or `tsx`; Jest -> vitest; webpack -> Vite/Rolldown; Prettier -> oxfmt.
  - black/isort/flake8 -> ruff; mypy plugins pinning a version -> ty; poetry/pip-tools/setuptools-only -> uv.
  - golangci-lint v1 -> v2; `pre-commit` -> prek.
- Drop the dependency: the standard library or platform now covers it (`fetch` for request/axios in simple cases, `structuredClone`, `node:test` utilities, Python `tomllib`, Go `slices`/`maps`, Rust `std::sync::LazyLock` for `once_cell`/`lazy_static`).
- Replace an abandoned package with its maintained fork or successor.
- If the blocker is maintained and close: send the upstream fix (or find the open PR) and use a temporary override until it releases: pnpm `overrides`/`peerDependencyRules`, uv `override-dependencies`, Cargo `[patch]`, Go `replace`, Gradle `resolutionStrategy`. Every override gets a comment with the upstream issue and the condition for removing it.

A dependency that really can't move gets a hold with a reason: a comment at the pin (and in the bot config's ignore rule) naming the blocker, the upstream issue, and a ticket. Silent holds are the failure mode this file exists to prevent.

## Staying on latest

- An update bot with a cooldown, configured as in [security.md](security.md), also covering toolchain files: Renovate understands mise, `.tool-versions`, `rust-toolchain.toml`, the `go` directive and `packageManager`; Dependabot covers fewer, so check those by hand when it's the bot.
- Group patch and minor updates (one PR per ecosystem per week), keep majors separate so each gets its own migration. Check that grouped updates still honour the cooldown in the bot version you use.
- Automerge of green patch/minor updates is worth it once checks are enforced; it needs the repo's auto-merge setting, so ask first.
- Toolchain majors (a new Node LTS, Python, Go, Rust edition) are planned upgrades: bump the pin, CI matrix and `engines`/`requires-python` together.

## Done when

- `outdated` lists nothing older than the cooldown, or every remaining item has a documented hold.
- The full `check`, tests and a build pass; for apps, a smoke run of the built artifact too.
- The lockfile diff was reviewed for unexpected new packages (a transitive dependency appearing is worth a look).
