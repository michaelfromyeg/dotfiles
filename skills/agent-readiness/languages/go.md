# Go

Recommended stack: golangci-lint v2 (with gofumpt/goimports formatters), go vet, `go test -race`, govulncheck, `deadcode`.

## Toolchain and dependencies

- `go.mod` has a `go` directive and, if needed, a `toolchain` line; Go itself pinned via mise.
- Dev tools pinned in `go.mod` with the `tool` directive (Go 1.24+): `go get -tool golang.org/x/tools/cmd/deadcode@latest`, run with `go tool deadcode`. Replaces the old `tools.go` pattern.
- CI checks tidiness: `go mod tidy -diff` (Go 1.23+) exits non-zero when `go.mod`/`go.sum` are stale.
- Multi-module repos: `go.work` for local development; CI runs checks per module.

## Format and lint: golangci-lint v2

- v2 config (`version: "2"` in `.golangci.yml`). Migrate a v1 config with `golangci-lint migrate`.
- Formatters section: `gofumpt` and `goimports` (or `gci`). `golangci-lint fmt` formats; `golangci-lint fmt --diff` checks in CI.
- Linters: start from `default: standard` (errcheck, govet, ineffassign, staticcheck, unused) and add `errorlint`, `bodyclose`, `nilerr`, `noctx`, `gosec`, `revive`, `gocritic`, `unparam`, `exhaustive`, `misspell`, `usestdlibvars`, `sloglint` (if using slog), `testifylint` (if using testify), `depguard`/`forbidigo` for repo conventions.
- `deadcode` was removed in v2; `unused` replaces it.
- Existing backlog: `issues.new-from-rev` (or `new-from-merge-base`) to block only new findings while burning down.

## Typecheck

The compiler is the type checker; `go build ./...` and `go vet ./...` (also run by golangci-lint's `govet`).

## Tests

- `go test -race -shuffle=on ./...`; `-coverprofile=cover.out` for coverage.
- Integration tests behind a build tag (`//go:build integration`) or `testing.Short()` guards, with their own recipe.
- Table-driven tests are idiomatic; keep each case readable.
- Beyond examples ([verification.md](../verification.md)): native fuzzing (`func FuzzX`, `go test -fuzz`, corpus in `testdata/fuzz/`), rapid for properties, golden files under `testdata/` with an `-update` flag, gremlins for mutation testing. Codemods: `gofmt -r`, `gopls rename`, `eg`.

## Dead code

- `unused` (in golangci-lint) catches unused unexported identifiers.
- Whole-program reachability (exported functions nothing calls): `go tool deadcode -test ./...` from `golang.org/x/tools/cmd/deadcode`. It needs `main` packages as roots, so it suits binaries more than libraries. It prints findings but exits 0, so gate it: `test -z "$(go tool deadcode -test ./...)"`.

## Import cycles and boundaries

- Cycles: N/A, the compiler rejects import cycles.
- Boundaries: `internal/` packages for anything not meant for outside import; `depguard` rules for layer restrictions.

## Structure

- `cmd/<binary>/main.go` for each binary, `internal/` for private packages, packages named for what they provide. Avoid `utils`/`common`/`helpers` and a catch-all `pkg/`.

## CI commands

```bash
go mod tidy -diff
golangci-lint fmt --diff
golangci-lint run
go test -race -shuffle=on -coverprofile=cover.out ./...
govulncheck ./...
test -z "$(go tool deadcode -test ./...)"
```
