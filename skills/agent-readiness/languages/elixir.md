# Elixir

Recommended stack: mix format, `mix compile --warnings-as-errors` (includes the built-in type checker), Credo strict, `mix xref` cycle checks, ExUnit, mix_audit, sobelow (Phoenix), dialyxir where it pays off.

## Toolchain and dependencies

- Erlang/OTP and Elixir pinned in `.tool-versions` or `mise.toml`; CI uses the same versions (`erlef/setup-beam` with `version-file`).
- `mix.lock` committed; CI runs `mix deps.get --check-locked`.
- Unused dependencies: `mix deps.unlock --check-unused` fails when the lockfile has unused entries.
- Cache `deps/` and `_build/` in CI keyed on the lockfile and versions.

## Format

`mix format --check-formatted` in CI. Plugins (Styler, Phoenix LiveView HEEx formatter) configured in `.formatter.exs`.

## Compile and typecheck

- `mix compile --warnings-as-errors`. Elixir 1.18+ runs a gradual set-theoretic type checker during compilation and reports type mismatches as warnings, so this flag makes them blocking. Run it in the `test` env too (`MIX_ENV=test mix compile --warnings-as-errors`) so test support files are checked.
- Dialyzer via dialyxir: still useful for libraries and typespec-heavy code; costs CI time (cache the PLT). Optional for apps now that the compiler checks more each release.

## Lint

`mix credo --strict`. Custom Credo checks for repo conventions.

## Tests

- `mix test --warnings-as-errors`; coverage via `mix test --cover` or excoveralls.
- Async tests by default (`use ExUnit.Case, async: true`); Ecto sandbox for DB tests.
- Beyond examples ([verification.md](../verification.md)): StreamData (`ExUnitProperties`) for properties. Codemods: ast-grep, or Sourceror for AST rewrites.

## Dead code

- The compiler warns on unused variables, aliases, imports and private functions (blocking with `--warnings-as-errors`).
- Unused public functions: the `mix_unused` compiler tracer, with an ignore list for callbacks and entry points. Report as Nice if not set up.

## Import cycles and boundaries

- Compile-time cycles cause recompilation cascades. Gate them:

  ```bash
  mix xref graph --format cycles --label compile-connected --fail-above 0
  ```

  Elixir 1.19 reports cycles more precisely (strongly connected components), so a threshold tuned on older versions may need resetting; 1.19.4 added `--min-cycle-label` to help with that. Check the flags against the installed version's `mix help xref`.
- Boundaries between contexts: the `boundary` library (compile-time enforcement of declared deps and exports).

## Security

- `mix hex.audit` (retired packages) and `mix deps.audit` (mix_audit, known vulnerabilities).
- Phoenix: `mix sobelow --config` (security static analysis), failing on findings above the accepted threshold.

## Structure

- `lib/<app>/` for the domain (Phoenix contexts), `lib/<app>_web/` for the web layer, `test/` mirroring `lib/`. Umbrella apps only when the parts deploy separately.

## CI commands

```bash
mix deps.get --check-locked
mix deps.unlock --check-unused
mix format --check-formatted
MIX_ENV=test mix compile --warnings-as-errors
mix credo --strict
mix xref graph --format cycles --label compile-connected --fail-above 0
mix test --warnings-as-errors --cover
mix hex.audit && mix deps.audit
mix sobelow --config        # Phoenix
```
