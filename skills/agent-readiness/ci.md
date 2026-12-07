# CI

Written for GitHub Actions; map the same ideas to GitLab, CircleCI or Buildkite.

## Coverage

- Runs on `pull_request` and on `push` to the default branch. Add `merge_group` if the repo uses a merge queue.
- Runs every check from the universal checklist by calling the repo's own entry point (`just check`, `pnpm check`), so local and CI can't drift.
- Every check is blocking. No `continue-on-error: true`, `|| true`, or `--exit-zero` on a check that's meant to gate.

## Required checks: one aggregator job

Requiring each job by name breaks when jobs are renamed, matrixed or skipped by path filters (a skipped required check blocks the PR forever). Require a single job that depends on everything:

```yaml
  ci-ok:
    if: always()
    needs: [lint, typecheck, test]
    runs-on: ubuntu-latest
    timeout-minutes: 2
    steps:
      - env:
          NEEDS: ${{ toJSON(needs) }}
        run: echo "$NEEDS" | jq -e 'all(.[]; .result == "success" or .result == "skipped")'
```

Then make `ci-ok` the only required status check in the branch ruleset. A workflow with a single job is already its own aggregator; require that job and skip `ci-ok`. Changing the ruleset is a settings change: give the user the steps, don't change it yourself.

## Hygiene

- Top-level `permissions: contents: read`; grant more per job only where needed.
- Cancel superseded PR runs:

  ```yaml
  concurrency:
    group: ${{ github.workflow }}-${{ github.ref }}
    cancel-in-progress: ${{ github.event_name == 'pull_request' }}
  ```

- `timeout-minutes` on every job (the default is 6 hours).
- Third-party actions pinned to a full commit SHA with a version comment (`uses: foo/bar@<sha> # v4.2.0`). Renovate or Dependabot (`github-actions` ecosystem) keeps them updated.
- Lint the workflows: `actionlint` (syntax, expressions, shellcheck on `run:` blocks) and `zizmor` (security: template injection, excessive permissions, `pull_request_target` misuse, credential persistence). Both can run in CI and pre-commit.
- Never run PR code in a `pull_request_target` (or `workflow_run`) workflow that has access to anything privileged. That includes GitHub secrets, but also what the runner itself holds: SSH keys, cloud credentials or metadata endpoints, network reach to internal hosts. No GitHub secrets is not the same as safe.
- Running "only linters" on a PR checkout still executes PR code through config: `.ansible-lint` `rulesdir`, `ansible.cfg` plugin paths, eslint/oxlint JS plugins, `conftest.py`, build scripts, `package.json` lifecycle scripts. Scripts sourced from the base branch don't make it safe if they read config from the PR tree.
- Who can open PRs decides the trust model, and that includes coding agents, which can be prompt-injected. If a PR-triggered job has privileged access, "an agent opened a PR" is equivalent to that access. Gate such jobs on a label only maintainers can add, or keep them unprivileged.
- Don't interpolate `${{ github.event.* }}` user-controlled fields straight into `run:`; pass them through `env:`.
- `actions/checkout` with `persist-credentials: false` unless a later step pushes.
- Secrets only in the jobs that need them; prefer OIDC (`id-token: write`) to long-lived cloud keys.
- Local composite actions (`.github/actions/*/action.yml`) get the same review: their `uses:` pins and `run:` interpolation of `${{ inputs.* }}` (pass inputs through `env:`).
- Publish/release workflows run the checks first, or only publish commits whose CI passed. A tag push that skips tests ships whatever was tagged.

## Self-hosted runners

- Ephemeral runners (fresh VM or container per job) or, at minimum, a job-completed hook that kills leftover processes and wipes the work directory. Otherwise one job can persist and tamper with later jobs, including the output reviewers rely on.
- One runner (and OS user) per trust level: PR-triggered jobs never share a runner with deploy jobs that hold production credentials.
- A job-started hook that allowlists which workflows/refs may run on the runner stops branches from bringing their own workflow files.
- Public repos: never attach self-hosted runners to workflows that forks can trigger.

## Speed

Target under ~10 minutes wall clock for the PR path; report the current duration from a recent run: `gh api repos/{owner}/{repo}/actions/runs/<id>/timing --jq .run_duration_ms`, or per job with `gh run view <id> --json jobs` (`startedAt`/`completedAt`).

- Dependency caching via the setup actions' built-in cache (`setup-node` `cache: pnpm`, `astral-sh/setup-uv` `enable-cache`, `setup-go` default cache, `Swatinem/rust-cache`, `gradle/actions/setup-gradle`).
- Run independent checks as parallel jobs; split slow test suites (sharding, `pytest -n auto`, nextest partitions).
- Monorepos: only build and test what changed (turbo/nx affected, path filters on non-required jobs, Bazel/Gradle caching), with the aggregator job keeping the required check stable.
- Expensive suites (e2e, full matrix, benchmarks) can run on merge to main or nightly, as long as failures there page someone.

## Reliability

- Pin runner images when reproducibility matters (`ubuntu-24.04` over `ubuntu-latest`).
- Flaky tests: track reruns. A test that passes on retry is a bug with a ticket, not noise. Most CI test reporters can flag flakes; quarantining needs a ticket and an owner.
- Scheduled workflows (nightly audits, dependency checks, cron jobs) should notify on failure, otherwise they rot silently. During the audit, `gh run list --limit 30` shows recent failures; a scheduled workflow failing repeatedly is a finding (and usually a bug ticket of its own).
