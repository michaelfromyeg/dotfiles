# Rust

Recommended stack: rustfmt, clippy with `-D warnings`, `[workspace.lints]`, cargo-nextest, cargo-deny, cargo-shear or cargo-machete.

## Toolchain and dependencies

- `rust-toolchain.toml` pins the channel and components (`rustfmt`, `clippy`).
- Prefer rustls over native-tls (`reqwest` with `default-features = false, features = ["rustls-tls"]`). native-tls pulls in `openssl-sys`, which needs `pkg-config` and OpenSSL headers and is a common reason a fresh clone fails to build. Any system library the build needs goes in the README.
- `Cargo.lock` committed (recommended for libraries too, since 2023); CI builds with `--locked`.
- `rust-version` (MSRV) set for published crates, verified by a CI job on that toolchain.
- Workspaces: shared versions in `[workspace.dependencies]`, members use `dep.workspace = true`.

## Format

`cargo fmt --all --check` in CI. A `rustfmt.toml` only for settings the team actually wants.

## Lint: clippy

- `cargo clippy --all-targets --all-features --locked -- -D warnings`.
- Lint config lives in `Cargo.toml`, not in `#![deny]` attributes scattered through crates:

  ```toml
  [workspace.lints.rust]
  unsafe_code = "forbid"       # unless the crate (or its tests) needs unsafe; see below
  unreachable_pub = "warn"
  [workspace.lints.clippy]
  all = { level = "warn", priority = -1 }
  # pick pedantic lints individually rather than enabling the whole group
  ```

  and `[lints] workspace = true` in each member.
- `clippy.toml` `disallowed-methods` / `disallowed-types` for repo conventions.
- Docs: `RUSTDOCFLAGS="-D warnings" cargo doc --no-deps` catches broken intra-doc links.

## Tests

- `cargo nextest run` (faster, better output, per-test retries and flake reporting). nextest doesn't run doctests: add `cargo test --doc`.
- Integration tests in `tests/`; slow or external ones behind a feature or `#[ignore]` with their own recipe. Timing assertions (benchmarks) don't belong in the default suite.
- Beyond examples ([verification.md](../verification.md)): proptest for properties (and proptest-state-machine), cargo-fuzz for parsers, insta for snapshots (`cargo insta review`), cargo-mutants for mutation testing, Kani for bounded proofs of small critical functions, turmoil or madsim for deterministic simulation of networked code. Codemods: rust-analyzer SSR, `cargo fix`.
- Tests that mutate process env (`std::env::set_var`, which is `unsafe` in edition 2024) race with each other under parallel test runners. Inject config instead of reading env in the code under test, or serialize those tests (`temp-env`, `serial_test`). This is also why `unsafe_code = "forbid"` may need a test-only exception.

## Dead code and unused dependencies

- rustc's `dead_code` lint is on by default; `-D warnings` makes it blocking. `unreachable_pub` surfaces items that are `pub` but not reachable from outside the crate.
- Unused dependencies: `cargo shear` (or `cargo machete`); both are fast and stable. `cargo +nightly udeps` is more precise but needs nightly.

## Import cycles and boundaries

- Cycles: N/A between crates (Cargo forbids them). Module-level cycles inside a crate are legal and rarely a problem.
- Boundaries: split into crates along real seams; `pub(crate)` by default.

## Supply chain: cargo-deny

`cargo deny check` with a `deny.toml` covering `advisories` (RustSec), `licenses` (allowlist), `bans` (duplicate versions, banned crates) and `sources` (only crates.io and approved git sources).

## Published crates

`cargo semver-checks` in CI before release; release-plz or cargo-release for versioning.

## CI commands

```bash
cargo fmt --all --check
cargo clippy --all-targets --all-features --locked -- -D warnings
cargo nextest run --all-features --locked
cargo test --doc --locked
cargo deny check
cargo shear
```
