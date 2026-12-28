# Verification beyond example tests

Load for every audit, but apply each section only where its trigger fits the repo. Most repos need the first two sections; the rest are for specific kinds of code. Recommending TLA+ for a CRUD app is noise: name the trigger you saw in the repo for every item you raise.

The goal is to move checks from agent judgment into deterministic tools, from cheapest to most expensive: types and lint, then example tests, then generated inputs, then runtime checks, then proofs.

## Test depth

- Integration over unit: most behavior tested through real boundaries (a real database in a service container, the HTTP layer, the CLI entry point), with unit tests for dense pure logic. A suite of mock-heavy unit tests is a Partial even with high coverage.
- Golden/snapshot tests where output is large and structured: CLI output, codegen, compilers, rendered templates, API responses. Snapshots are committed, reviewed in the PR diff, and updated with one documented command (`vitest -u`, `insta review`, `pytest --snapshot-update` with syrupy, `go test -update` with a golden helper). Not for UI markup that churns every change.
- Property-based tests where there's an invariant: round-trips (encode/decode, parse/print), idempotence, ordering, "never crashes", agreement with a simpler model. Tools: Hypothesis (Python), fast-check (TS), proptest (Rust), rapid (Go), jqwik (JVM), StreamData (Elixir), swift-testing parameterized tests plus a generator. Failures shrink to a minimal case; commit it as a regular regression test.
- Fuzzing where code parses untrusted input (file formats, network protocols, user-supplied text): `go test -fuzz`, cargo-fuzz, Atheris or Hypothesis, Jazzer (JVM). Short fuzz runs in CI or nightly; the corpus is committed.
- Model-based testing for stateful components (caches, queues, state machines): generate random operation sequences, run them against the real thing and a trivial in-memory model, compare. Hypothesis `RuleBasedStateMachine`, fast-check `commands`, proptest-state-machine.
- Differential tests during rewrites, migrations and optimizations: run old and new implementations on the same inputs (recorded production traffic, or generated) and diff the outputs.
- Contract tests between services owned by different teams: consumer-driven contracts (Pact) or schema breaking-change checks ([services.md](services.md) API contracts). Within one repo, a shared generated client usually makes Pact unnecessary.
- Mutation testing on business-critical modules: checks the tests would catch a real bug. Stryker (TS/JVM/.NET), mutmut or cosmic-ray (Python), cargo-mutants (Rust), gremlins (Go), PIT (JVM). Too slow for every PR across the whole repo; run diff-scoped on PRs or nightly. The test-quality skill, if installed, does diff-scoped runs.

## Runtime verification

- Invariants asserted in code, not only in tests: preconditions at public boundaries, postconditions and invariants on core data structures and state transitions. Assertions stay on in production for cheap checks; they fail loudly (crash the request or job, report to error tracking) instead of logging and continuing. Design by contract libraries (icontract, Python; `debug_assert!` vs `assert!` in Rust) are optional; plain asserts are enough.
- Record and replay for hard-to-reproduce bugs: capture production inputs (requests, events, job payloads, with PII scrubbed) so a failure can be replayed locally as a test. Temporal workflow histories and event-sourced systems get this for free; use their replay tests.
- Canary and progressive rollout: see [deploy.md](deploy.md).

## Deterministic simulation testing

The whole system (several nodes, network, disk, clock, randomness) runs in one process under a seeded scheduler that injects faults: dropped and reordered messages, crashes, slow disks, clock skew. A failing seed replays the exact same run, so a one-in-a-million race becomes a reproducible test. FoundationDB, TigerBeetle and Antithesis are the known examples.

Trigger: the repo implements a distributed or highly concurrent system itself (consensus, replication, a database, a queue, a scheduler, a sync engine). Not for apps that only call such systems. Tools: madsim or turmoil (Rust), Antithesis (hosted, any language; external service, needs the user's OK), or designing I/O behind interfaces so a simulator can drive it. Report as Nice with the trigger; it's an architecture decision, not a config change.

## Formal methods

Use sparingly. Worth it only where a bug is very costly and the state space is too large to test: distributed protocols, concurrency control, permission and billing logic, cryptographic or financial invariants.

- Model checking (TLA+ with TLC or Apalache, P, Alloy): specify the protocol or state machine, check that safety and liveness properties hold across all interleavings. The spec lives in the repo next to the code (`specs/`), with a CI job that runs the model checker.
- SMT solvers (Z3, CVC5): for checking a specific rule set, such as access policies, config constraints or scheduling, has no conflicting or unreachable cases.
- Proof assistants (Lean, Coq/Rocq) and verified languages (Dafny, Verus for Rust, Kani for bounded Rust checks): for small, critical kernels only.

Never add these during a health audit fix pass. Raise them in the report as a Nice with the trigger, and let the user decide.

## Evals for agent instructions

Rules, skills, prompts and AGENTS.md are code that steers agents, and they need tests too. Trigger: the repo ships AGENTS.md beyond a command list, skills, sub-agents, prompts, or an LLM feature.

- A small eval suite: a handful of realistic tasks per instruction file, run with and without the instruction, graded by deterministic checks where possible (tests pass, lint clean, file changed as expected) and an LLM grader only for what can't be checked mechanically.
- Run on changes to the instructions, and periodically against new models. An instruction that doesn't move the score gets cut; it's tokens spent on every run.
- Anything an eval shows a tool could decide instead (a lint rule, a type, a test) moves to that tool.
- For an LLM product feature: a versioned eval dataset, a CI job that fails on regression beyond a threshold, and graders checked against human labels.
