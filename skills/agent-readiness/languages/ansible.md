# Ansible (and other config management)

Recommended stack: pinned ansible-core and ansible-lint, `collections/requirements.yml` with versions, ansible-lint `production` profile with zero warnings, `--check --diff` plans in CI, molecule for roles that warrant it, nightly drift detection. The same ideas apply to Salt, Chef, Puppet and Nix: pin the tool, lint, plan before apply, detect drift.

## Toolchain

- ansible-core and ansible-lint pinned (mise, or a uv tool requirements file / `uv tool install ansible-core==X`), installed the same way locally and on CI runners.
- Collections pinned in `collections/requirements.yml` (or `requirements.yml`) with versions, installed with `ansible-galaxy collection install -r`. Unpinned `community.*` collections change behaviour under you.
- Python dependencies on the controller (for modules like `community.docker`) pinned too.

## Lint

- `ansible-lint` with `profile: production` in `.ansible-lint`, zero warnings, in CI and (if fast enough) pre-commit. It includes syntax check, schema validation and YAML rules, so it fills the typecheck and format rows.
- `shellcheck` on scripts and `shell:`/`command:` heavy tasks' templates; ruff for Python modules and payload scripts.

## Safety rules worth enforcing

- Check mode is trustworthy: no `check_mode: false` except where reviewed (grep for it in CI), `changed_when` on every `command`/`shell` task (ansible-lint `no-changed-when`).
- `no_log: true` on every task that handles secrets. ansible-lint doesn't catch this generally; a small grep or custom rule for tasks referencing vault variables does.
- Secrets in ansible-vault or sops files only; `.gitattributes` marks them `-diff`. The vault password never lives in the repo or on PR runners.
- Custom modules in `library/` and plugins in `*_plugins/` decide for themselves whether to honour check mode; review them like code that runs as root.

## Testing

- molecule (with a container driver) for roles that are reused or complex; idempotence test included (second run reports no changes).
- `--check --diff` against real hosts is the practical "test" for most homelab and infra repos. Run it in CI on PRs and post the diff, but read the trust-model section of [ci.md](../ci.md) first: a PR-triggered plan executes PR code (lookups, plugins, `ansible.cfg`, lint `rulesdir`) on a runner that can reach the hosts.
- Never run a playbook against real hosts during an audit, not even in check mode. Use CI history.

## Deploy and drift

- Apply only from CI after merge, with a record of what was applied (commit status, deploy log) and a rollback path (snapshots before apply where the platform supports them).
- Nightly drift detection: `--check --diff` on main, opening an issue or alerting when the live state differs.

## Structure

- Standard role layout (`roles/<role>/{tasks,handlers,defaults,vars,templates,files,meta}`), inventory with `group_vars`/`host_vars`, one entry playbook (`site.yml`).
- Files copied to hosts (`roles/*/files/`) are payload: lint them, pin their dependencies, but don't apply the repo's own project conventions (src layout, uv migration) to them. Identical copies of a payload script across roles drift; keep one source and template or symlink it.

## CI commands

```bash
ansible-galaxy collection install -r collections/requirements.yml
ansible-lint            # production profile, from .ansible-lint
shellcheck $(git ls-files '*.sh')
# plan (privileged runner only, see ci.md):
ansible-playbook site.yml --check --diff
```
