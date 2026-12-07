# Services and apps

Load for repos that deploy something (APIs, web apps, workers). Skip for libraries and CLIs.

## Configuration

- All config comes from the environment (or a config service), parsed and validated once at startup into a typed object; the process fails fast with a clear message on a missing or invalid value. Python: pydantic-settings. TS: zod or valibot schema (t3-env for Next.js). Go: envconfig or a hand-written loader. Rust: figment/envy with serde. Elixir: `config/runtime.exs` with `System.fetch_env!/1`. Kotlin/Java: Spring `@ConfigurationProperties` with validation, or hoplite.
- No `process.env.X` / `os.environ["X"]` scattered through the code.
- `.env.example` lists every variable.

## Runtime behaviour

- Health endpoints: liveness (process is up) and readiness (dependencies reachable), so orchestrators route traffic correctly.
- Graceful shutdown: stop accepting work, finish in-flight requests and jobs, close pools, then exit on SIGTERM.
- Timeouts on every outbound call (HTTP, DB, queues). No default-infinite clients.
- Idempotent handlers for retried work (jobs, webhooks).

## Observability

- Structured (JSON) logs with a request or trace id on every line; no secrets or PII in logs.
- Error tracking (Sentry or equivalent) wired in, with releases tagged so errors map to deploys. Adding a vendor needs the user's OK.
- Metrics and traces through OpenTelemetry, exported to whatever the team uses.
- An agent debugging locally should be able to read logs from a file or one command (`docker compose logs`, `just logs`).

## Database migrations

- One versioned migration tool (Alembic, Prisma/Drizzle migrations, Atlas, goose, sqlx, Ecto, Flyway/Liquibase), migrations committed and applied in CI against a real database (service container), from empty.
- Drift check: models and migrations agree. `alembic check`, `prisma migrate diff --exit-code`, `drizzle-kit check`, `atlas migrate diff` (empty), Ecto: `mix ecto.migrate` plus a schema dump diff.
- Migration safety lint for Postgres: `squawk` on new migration files (flags locking `ALTER`s, non-concurrent index creation, unsafe column changes).
- Destructive changes are split into expand/contract steps across deploys.

## API contracts

- The schema is committed: OpenAPI, GraphQL SDL, protobuf. Either it's the source of truth and code is generated from it, or it's generated from code and drift-checked in CI (`<generate> && git diff --exit-code`).
- Breaking-change check on PRs: `oasdiff breaking` (OpenAPI), `graphql-inspector diff` (GraphQL), `buf breaking` (protobuf, with `buf lint` and `buf format`).
- Generated clients regenerated in the same PR as the schema change.

## End-to-end tests

- A small smoke suite (Playwright for web, HTTP checks for APIs) covering login and the critical paths, run against a preview deploy or a compose stack in CI.
- Keep it small and stable; flaky e2e suites train people to ignore red.

## Frontend extras

- Accessibility lint (oxlint `jsx-a11y` plugin) and a few automated a11y checks in e2e (`@axe-core/playwright`).
- Bundle size budget (`size-limit`) in CI for user-facing bundles and published packages.
- Lighthouse CI only if performance is a stated goal.

## Risky changes

- Feature flags for changes that need gradual rollout or a fast off switch; flags have owners and get removed.
- Runbooks for on-call tasks live in the repo (`docs/runbooks/`) next to the code they describe.
