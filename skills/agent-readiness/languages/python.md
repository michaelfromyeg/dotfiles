# Python

Recommended stack: uv, ruff (lint and format), ty, pytest, vulture or deadcode, deptry, tach or import-linter.

## Toolchain and dependencies

- uv for everything: Python install (`.python-version`), venv, dependencies, lockfile, tool running. `requires-python` set in `pyproject.toml`.
- `pyproject.toml` is the single source: dependencies, dependency groups (`[dependency-groups] dev = [...]`), tool config. No `setup.py`, `setup.cfg`, `requirements*.txt` (export them from uv only if a deploy target needs them, and drift-check the export).
- `uv.lock` committed; CI runs `uv sync --locked`. Run tools with `uv run <tool>` so versions come from the lockfile.
- Migrating from pip-tools/poetry/pipenv: `uvx migrate-to-uv`, then remove the old files.
- Monorepos: uv workspaces (`[tool.uv.workspace]`).

## Standalone scripts (PEP 723)

Repos of self-contained `uv run script.py` files declare dependencies inline (`# /// script` with `requires-python` and `dependencies`) instead of in `pyproject.toml`. That's a deliberate, valid layout:

- Lock each script: `uv lock --script foo.py` writes `foo.py.lock`; commit it.
- Tool config goes in `ruff.toml` / `ty.toml` (no pyproject needed). Test deps via `uv run --with pytest pytest`.
- Package layout, `[project.scripts]`, deptry (doesn't read PEP 723 metadata) and module-boundary tools are N/A.
- Pin the interpreter with `.python-version` unless it's deliberately left to the machine (check `git check-ignore .python-version`).

## Format and lint: ruff

- `ruff format --check` and `ruff check` in CI; `ruff format && ruff check --fix` in `fix` and pre-commit.
- Rule selection: ruff's default (`E4`, `E7`, `E9`, `F`) plus `I` (isort), `B` (bugbear), `UP` (pyupgrade), `SIM`, `C4`, `RUF`, `PTH`, `PERF`, `T20` (no stray prints in library code), `TID` (banned imports, `ban-relative-imports`), `ARG`, `ERA` (commented-out code). Add `S` (bandit) for services, `D` only if docstrings are a team convention, `PL` selectively.
- Replaces black, isort, flake8 and most of pylint. Remove them and their configs when migrating.
- `[tool.ruff.lint.flake8-tidy-imports.banned-api]` is the place for repo conventions ("use our `http` wrapper, not `requests`").

## Typecheck: ty

- ty is Astral's type checker (1.0 and later are stable); it replaces mypy and pyright, and is much faster. `ty check` in CI, configured under `[tool.ty]` (per-rule severities in `[tool.ty.rules]`).
- Make warnings fail CI: `ty check --error-on-warning`, or raise the relevant rules to `error`.
- Migrating from mypy/pyright: run both side by side once, compare findings, and port `ignore` comments (`# type: ignore[code]` -> `# ty: ignore[rule]` where the rule differs). Keep the old checker only if ty misses something the repo depends on, and say which.
- Libraries ship `py.typed`.

## Tests

- pytest with `pytest-xdist` (`-n auto`), `pytest-randomly` (random order, catches order dependence), `pytest-cov`.
- `[tool.pytest.ini_options]`: `addopts = "--strict-markers --strict-config"`, `filterwarnings = ["error"]` (with targeted ignores), `testpaths = ["tests"]`, `xfail_strict = true`.
- Integration tests marked (`@pytest.mark.integration`) or in a separate directory, with their own recipe.
- Beyond examples ([verification.md](../verification.md)): Hypothesis for properties, stateful (`RuleBasedStateMachine`) and fuzz-style tests (Atheris for coverage-guided fuzzing of parsers), syrupy or inline-snapshot for golden output, mutmut for mutation testing. Codemods: LibCST.

## Dead code and unused dependencies

- ruff only catches local unused names (F401, F841); it doesn't find unused functions, classes or modules across the codebase.
- vulture: `vulture src/ vulture_allowlist.py --min-confidence 80`, with an allowlist file (`vulture --make-whitelist`) for framework entry points and dynamic use. Alternative: `deadcode` (understands tach interfaces, has `--fix`).
- deptry: unused, missing and transitive-only dependencies against `pyproject.toml`. `deptry src` in CI.

## Import cycles and boundaries

- tach: declare modules and their allowed dependencies in `tach.toml`; `forbid_circular_dependencies = true` blocks cycles; `tach check` in CI. Supports incremental adoption.
- import-linter (`lint-imports`) is the alternative if the team prefers contract-style rules (layers, independence, forbidden).
- Zero-config fallback for cycles only: `pylint --disable=all --enable=cyclic-import src/`.

## Structure

- `src/<package>/` layout, `tests/` mirroring it. Absolute imports.
- For packages: no top-level scripts that import from the package by path hacks (`sys.path.append`); use `[project.scripts]` entry points.

## CI commands

```bash
uv sync --locked
uv run ruff format --check
uv run ruff check
uv run ty check --error-on-warning
uv run vulture src/ vulture_allowlist.py --min-confidence 80
uv run deptry src
uv run tach check
uv run pytest -n auto --cov
uvx pip-audit           # or uv's audit command, if available
```
