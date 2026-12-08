# TypeScript / JavaScript

Recommended stack: pnpm, oxlint (type-aware), oxfmt, `tsc` in strict mode (or oxlint `--type-check`), knip, vitest, Playwright for e2e.

## Toolchain and dependencies

- pnpm, pinned with `"packageManager": "pnpm@<version>"` in `package.json` (corepack or mise installs it). Node pinned via mise / `.tool-versions` / `.nvmrc` and `"engines"`.
- `pnpm-lock.yaml` committed; CI runs `pnpm install --frozen-lockfile`.
- Supply chain (pnpm 10+): install scripts blocked by default, allowlist with `onlyBuiltDependencies`; `minimumReleaseAge` in `pnpm-workspace.yaml` for a release cooldown.
- Migrating from npm/yarn: `pnpm import` converts the lockfile. Fix phantom dependencies (packages used but not declared) that pnpm's strict layout exposes; knip finds them too.
- TypeScript 7 (the native compiler, `tsc` from the `typescript` package since 7.0) is the target. ESLint with typescript-eslint is the usual thing holding a repo on 5.x/6.x (its peer range stops below 7); oxlint with `oxlint-tsgolint` doesn't have that cap. Tools that still need the old JS compiler API can use `@typescript/typescript6` side by side. See [upgrades.md](../upgrades.md).
- Monorepos: pnpm workspaces with `workspace:*` deps; turbo or nx for task caching and affected-only runs; `syncpack` to keep shared dependency versions consistent.

## Format: oxfmt

- `oxfmt --check` in CI, `oxfmt` in `fix` and pre-commit.
- From Prettier: `pnpm add -D oxfmt && pnpm oxfmt --migrate=prettier`. oxfmt's default print width is 100; the migration carries over Prettier's 80 if that's what the repo used. Remove Prettier and its config afterwards. Land the reformat as its own commit in `.git-blame-ignore-revs`.
- A repo with a tuned Biome setup: leave it unless the user wants oxc. It's already fast; the migration buys little. Biome equivalents for the rest of this file: `biome ci` (or `biome check --error-on-warnings`) covers format check, lint and import sorting with warnings failing; `noImportCycles` for cycles; `noRestrictedImports` overrides for boundaries; `noFloatingPromises` (nursery/type-aware rules, check the installed version) for async bugs.

## Lint: oxlint

- `.oxlintrc.json` with the plugins the code needs: `typescript`, `unicorn`, `oxc`, `import`, plus `react`, `react-hooks`, `jsx-a11y`, `nextjs`, `vitest`/`jest` as relevant. Start from the `correctness` category as errors and add `suspicious` and `perf`; enable `pedantic`/`style` rules individually, not wholesale.
- Type-aware rules (`no-floating-promises`, `no-misused-promises`, `await-thenable`, `no-unnecessary-type-assertion`, ...) via `oxlint-tsgolint`: `oxlint --type-aware`. These catch the async bugs agents write most often; enable them.
- CI: `oxlint --type-aware --deny-warnings` (warnings must not pass silently).
- From ESLint: `npx @oxlint/migrate` converts the flat config. List rules with no oxlint equivalent; keep ESLint only for those via oxlint's JS plugin support, or drop them deliberately. Remove ESLint once nothing depends on it.

## Typecheck

- `tsconfig.json`: `"strict": true`, `"noUncheckedIndexedAccess": true`, `"noImplicitOverride": true`, `"noFallthroughCasesInSwitch": true`, `"verbatimModuleSyntax": true` (or `isolatedModules`), `"skipLibCheck": true`. `exactOptionalPropertyTypes` is worth it for new code but noisy to retrofit.
- CI: `tsc --noEmit` (`tsc -b` with project references in monorepos), or `oxlint --type-aware --type-check`, which reports type errors in the same pass and can replace the separate `tsc` step. Pick one and make it blocking.
- No `any` escape hatches without a reason: oxlint `typescript/no-explicit-any` as error, `@ts-expect-error` with a description over `@ts-ignore`.

## Tests

- vitest (`vitest run` in CI, `--coverage` with v8). Jest is fine if established; don't migrate for its own sake.
- Playwright for e2e (see [services.md](../services.md)).
- Test files beside the code (`foo.test.ts`) or in `tests/`; one convention per repo.
- Beyond examples ([verification.md](../verification.md)): fast-check (with `@fast-check/vitest`) for properties and model-based tests, vitest `toMatchSnapshot`/`toMatchFileSnapshot` for golden output, Stryker for mutation testing. Codemods: ts-morph or jscodeshift.

## Dead code and unused dependencies: knip

- `knip` finds unused files, exports, types, dependencies, devDependencies and unlisted (phantom) dependencies. It understands most frameworks via plugins; configure `entry`/`project` in `knip.json` for anything it can't infer.
- CI: `knip` (exits non-zero on findings). For a large existing backlog, start with `--include files,dependencies` blocking and burn down exports later, or use `ignore` entries with a tracking comment.
- `knip --fix` removes unused exports and dependencies; review the diff for dynamic imports and public package API before committing.
- Libraries: mark the public API as entries so exported-but-unused-internally symbols aren't flagged.

## Import cycles and boundaries

- oxlint `import/no-cycle` as an error (set `maxDepth` if it's slow on a large graph).
- Layer and boundary rules (UI may not import from server, packages may not reach into each other's internals): dependency-cruiser (`depcruise --validate`) or package.json `exports` plus `no-restricted-imports`.
- Monorepos: packages import each other only through their public entry (`exports`), never `../other-package/src/...`.

## Structure

- `src/` for source, `package.json` `exports` field for libraries, `"type": "module"`.
- Scripts named consistently: `check` (lint + format check + typecheck + knip), `fix`, `test`, `build`, `dev`. CI calls `pnpm check` and `pnpm test`.

## CI commands

```bash
pnpm install --frozen-lockfile
pnpm oxfmt --check
pnpm oxlint --type-aware --deny-warnings
pnpm tsc --noEmit          # skip if using oxlint --type-check
pnpm knip
pnpm vitest run --coverage
pnpm audit --prod
```
