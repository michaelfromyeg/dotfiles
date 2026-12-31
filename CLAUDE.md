# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Cross-platform dotfiles management system for macOS, Linux (Ubuntu/WSL), and Windows. Automates development environment setup including tools, languages, shell configs, and application settings.

## Commands

### Running Setup Scripts

```bash
# Via harness (preferred)
bash ~/code/dotfiles/run.sh <script-name> [--dry|--drier] [--verbose]

# After env.sh runs, use the symlink. It always runs the main checkout
# (~/code/dotfiles); in a worktree, use `bash run.sh <script-name>` instead
# (except `env`: see "Modifying configs").
dotfiles <script-name>

# Examples
dotfiles env           # Sync configs to home directory (backs up overwrites to ~/.dotfiles-backup/)
dotfiles update        # Update package managers (apt, brew)
dotfiles daily-update  # Schedule `update` daily (launchd / systemd timer); env runs it too
dotfiles test          # Sanity check
dotfiles homebrew      # Install Homebrew itself
dotfiles ui            # Install CLI tools + apps via `brew bundle` (Brewfile)
dotfiles languages     # Install programming languages
dotfiles neovim        # Build Neovim from source
dotfiles macos         # macOS system preferences (`defaults write`); no-op elsewhere
dotfiles browsers      # Firefox + Chrome policies, browsers/extensions in both, Betterfox (Windows: scripts/browsers.ps1)
dotfiles claude-plugins # Install Claude Code plugins from claude/settings.json
dotfiles agents         # mochila apply: mochila.yaml -> every coding agent's user config
dotfiles validate-schemas # Check every JSON/YAML/TOML config against its declared schema (CI runs it too)
```

Fresh machines bootstrap with `bootstrap.sh` (curl-able; clones to `~/code/dotfiles` and runs `env`).

The filter matches a script name exactly first (`dotfiles test` runs only test.sh), falling back to substring match.

### Dry-Run Modes

- `--dry`: Harness-level dry run (shows what scripts would run)
- `--drier`: Script-level dry run (scripts log but don't execute). Routine commands are hidden; add `--verbose` to see them all

### Windows-native scripts

`scripts/*.ps1` run directly in PowerShell (elevated), not via the harness:

```powershell
scripts/ui.ps1 -DryRun    # preview: missing apps, undeclared apps, startup entries to turn off (no admin)
scripts/ui.ps1            # install from Wingetfile + trim startup
scripts/ui.ps1 -Cleanup   # ...and uninstall winget packages not in the Wingetfile
scripts/update.ps1        # Windows Update + winget upgrade --all
scripts/debloat.ps1       # Win11Debloat (pinned release): default tweaks + Store-app removal, rerun after Windows updates; -DryRun, -Force
scripts/browsers.ps1      # browser policies + extensions from browsers/; -DryRun previews (no admin)
```

### Linting (what CI runs)

```bash
git ls-files '*.sh' | xargs shellcheck
git ls-files '*.sh' | xargs shfmt -i 2 -ci -d
bash scripts/validate-schemas.sh
```

CI also runs `bash run.sh --dry` and `bash run.sh test --drier` on macOS and Ubuntu. The unit tests are `bash tests/drift.sh` (drift detection in lib.sh), `bash tests/deploy.sh` (file deployment and `run_quietly` in lib.sh), `bash tests/android.sh` (scripts/android.sh against a fake adb), `bash tests/agents.sh` (what scripts/agents.sh prints, against a fake mochila), `bash tests/pr-feedback-guard.sh` (the agent hook in bin/) and `bash tests/cloud.sh` (cloud/setup.sh against this checkout, with fake installers), which CI runs too; validate other script changes with `--drier` runs.

## Architecture

```
run.sh                 # Main entry point harness
scripts/               # Modular setup scripts (.sh for POSIX, .ps1 for Windows)
config/                # XDG-compliant app configs (nvim, ghostty, rex, karabiner, lazygit, bat, mise, ohmyposh, direnv)
dotfiles/              # Shell configs (.shellrc, .zshrc, .bashrc, .gitconfig, .tmux.conf)
mochila.yaml           # Lists what every coding agent gets (applied by scripts/agents.sh via mochila)
agents/                # Shared by every coding agent: AGENTS.md, mcp/<name>/server.json, hooks/*.json
claude/                # Claude Code-only config (settings.json, statusline, keybindings, Desktop)
plugins/dotfiles/      # Agent skills (skills/<name>/SKILL.md), listed in mochila.yaml; also a plugin for claude.ai and cloud sessions
cloud/                 # Claude Code cloud sessions: setup.sh and the instructions it puts before agents/AGENTS.md
zed/                   # Zed settings.json + keymap.json -> ~/.config/zed (files, not the dir)
worktrunk/             # wt's user config.toml -> ~/.config/worktrunk (the file, not the dir: wt keeps approvals there)
browsers/              # Firefox + Chrome policies (firefox.json, chrome.json), one extension list for both (extensions), and the Betterfox pin (betterfox)
bin/                   # Standalone commands -> ~/bin (e.g. rex-open, $BROWSER inside Rex)
schemas/               # JSON Schemas for this repo's own config formats (e.g. claude/desktop-mcp-servers.json)
```

### Key Design Patterns

**Shell Configuration Hierarchy:**

```
.zshrc / .bashrc (shell-specific)
  └─ sources .shellrc (universal)
      └─ mise (single version manager: node, go, erlang/elixir; nvm is lazy-stubbed)
      └─ environment variables
      └─ aliases and functions
```

**Script Pattern:** Scripts source shared helpers from `scripts/lib.sh`, which also sets `$repo_root`, and run in the directory you called `dotfiles` from. `run.sh` exports `$dry` (lib.sh defaults it to "0" for direct invocation):

```bash
#!/usr/bin/env bash
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"
log "Trimming startup..."  # a step or a result
warn "jq not found"        # something to act on
detail "already installed" # routine: only shown with --verbose
run_cmd some command       # shows the command, then runs it unless it's a dry run
run_quietly some command   # same, but only shown with --verbose or if it fails
deploy_file SRC DEST       # copy if different: backs up, reports, tracks drift (deploy_dir for a directory)
write_file DEST < <(cmd)   # same for a file an app also writes to, from stdin, without tracking drift
is_dry                     # true for --dry and --drier; ask this, not $dry
is_macos / is_linux / is_wsl / is_windows   # platform checks; don't read uname directly
# $dry == "0" -> normal, "1" -> harness dry run, "2" -> script-level dry run
# lib.sh is deliberately NOT executable: run.sh runs every executable *.sh in scripts/
```

**Output:** Say what changed and what needs attention, and nothing about what was already fine. Each line starts with a mark: `>` step or result, `$` command, `+`/`~`/`-` file added/changed/removed, `!` warning, `.` verbose-only detail. Print through the helpers above rather than `echo`, so colors, `--verbose` and dry runs work everywhere.

**Config Deployment:** `env.sh` copies (not symlinks) configs from this repo to:

- `config/*` → `~/.config/`
- `dotfiles/*` → `~/`
- `dotfiles/.ssh/config.local` → `~/.ssh/` (auto-included via `~/.ssh/config`)
- `claude/*` → `~/.claude/` (`settings.json` is merged, not replaced: Claude Code writes to it too)
- `mochila.yaml` -> every coding agent (Claude Code, Codex, Cursor, OpenCode, pi, omp, Antigravity, Claude Desktop) via `scripts/agents.sh`, which runs `mochila apply`. It lists the global instructions (`agents/AGENTS.md`, installed as CLAUDE.md/AGENTS.md/GEMINI.md), skills, sub-agents (one Markdown file each; Codex gets TOML), MCP servers (`agents/mcp/<name>/server.json`, the MCP registry format), hooks (`agents/hooks/*.json`, Claude's hooks.json shape) and settings (`agents/settings.yaml`: permission mode, effort, and Codex's sandbox profile via `passthrough`, which replaces whole top-level keys, so list only keys dotfiles owns outright). Claude Code's effort is per model, in `claude/settings.json` `modelSettings`, since it ignores a user-scope `effortLevel`. A component's `targets` list limits which agents get it, e.g. Linear/Notion skip Claude Code and Codex, which have first-party connectors. mochila records what it placed in `~/.mochila/applied.json` and removes anything mochila.yaml stops declaring; otherwise it only edits its own keys in shared files like `~/.claude.json` and `~/.codex/config.toml`. Preview with `mochila apply --dry-run`.
- `agents/homelab/mochila.yaml` -> a second mochila plugin: the homelab's MCP servers (Karakeep inbox, Sure, and one each for Nextcloud, Immich, Karakeep, media, service status and Anki). This repo is public, so their URLs and tokens hold `${NAME}` placeholders; `agents.sh` fills them from the untracked `~/.config/dotfiles/mcp.env` into `~/.local/share/dotfiles/homelab`, leaves out servers missing a value, and applies that copy. No `mcp.env`, no homelab servers.
- `bin/*` → `~/bin/`

Copies, not symlinks, on purpose: apps and the private layer write to deployed files, and a symlink would send those writes into this repo. The cost is that an edit made in `$HOME` is overwritten by the next sync, so `env.sh` records a checksum of each file it deploys (`~/.local/state/dotfiles/deployed.tsv`) and warns when it overwrites one that changed in place since (`note_deploy`/`finish_deploy` in `scripts/lib.sh`). Files that already match are left alone; whatever a run replaces is copied to `~/.dotfiles-backup/` first.

**Cloud Sessions:** Claude Code cloud sessions and claude.ai read nothing from `$HOME` on my machines, so `env.sh` and mochila don't reach them. Two routes do:

- `cloud/setup.sh`, run by a cloud environment's setup script, writes `~/.claude/CLAUDE.md` from `cloud/instructions.md` plus `agents/AGENTS.md`. A line in `AGENTS.md` that ends in `<!-- local -->` is left out: add that to any rule that needs my machines (Worktrunk, Rex, Homebrew, `~/code`), keep it on one line, and put the cloud equivalent, if there is one, in `cloud/instructions.md`.
- The `dotfiles` plugin in this repo's marketplace carries the skills, added once at claude.ai/customize/plugins. On my machines mochila places the same skills, so `claude/settings.json` turns off the copy that syncs down (`dotfiles@synced`).

**Config Schemas:** Every JSON, YAML and TOML config declares a JSON Schema: a `"$schema"` key (JSON), a first-line `# yaml-language-server: $schema=<url>` (YAML), or `#:schema <url>` (TOML). Prefer the tool's published schema (SchemaStore has most); write one in `schemas/` for this repo's own formats. Files with no usable schema are listed, with a reason, in `scripts/validate-schemas.sh`. Run `bash scripts/validate-schemas.sh` after editing configs.

**Package Manifests:** `Brewfile` (macOS/Linux) and `Wingetfile` (Windows) are the source of truth for installed software. Add packages there, never with ad-hoc `brew install`/`winget install`:

- `dotfiles ui` runs `brew bundle cleanup --force`, so deleting a Brewfile line uninstalls the package on every machine. `ui.ps1` only reports undeclared winget packages unless given `-Cleanup` (runtimes and built-ins are ignored via `$ignore` in `ui.ps1`).
- The Brewfile must stay safe on a headless Linux server: casks live inside `if OS.mac?`, GUI-only formulae sit behind `linux_gui`. That test (desktop session files, or WSL) is duplicated as `is_linux_desktop` in `scripts/lib.sh`; change both together. Homebrew strips `$DISPLAY` and `PATH` when evaluating the Brewfile, so don't test those there.
- Wingetfile format: `<winget id> [extra install args]`, split on whitespace (no quoted args). Apps winget can't install are listed in its header comment.

**Startup Allowlists:** Startup is kept minimal on purpose. `# startup: <regex>` lines in the Brewfile and `startup <regex>` lines in the Wingetfile list what may run at login; `ui.sh`/`ui.ps1` turn everything else off reversibly (StartupApproved bytes, `launchctl disable`, `Hidden=true`, services to Manual), never by uninstalling. Deliberate exceptions, kept in the scripts: app updaters (turning them off stops security updates), `brew services` agents, Microsoft-signed Windows services, anything in macOS `/Library` (MDM/security agents on work laptops), and compliance login items such as Drata. On Linux, distro services are a fixed denylist in `ui.sh`, not an allowlist.

## Key Files

| Purpose                 | File                   |
| ----------------------- | ---------------------- |
| Universal shell config  | `dotfiles/.shellrc`    |
| Git settings & aliases  | `dotfiles/.gitconfig`  |
| Neovim config (LazyVim) | `config/nvim/init.lua` |
| Homebrew packages/apps  | `Brewfile` (installed by `scripts/ui.sh`) |
| Windows apps (winget)   | `Wingetfile` (installed by `scripts/ui.ps1`) |
| Language installers     | `scripts/languages.sh` |
| Shared script helpers   | `scripts/lib.sh`       |

## Workflow

### Git and Branch Management

I use vanilla git with `gh` for PRs, and `gh stack` (the github/gh-stack extension) for stacked PRs. Detect which is in use before running commands:

- **Stack:** Run `gh stack view` — if the current branch is part of a stack, use `gh stack` commands (`gh stack add`, `gh stack rebase`, `gh stack sync`, `gh stack submit`, etc.) instead of raw git for branching, rebasing, and PR submission.
- **Vanilla git:** Use standard git commands and `gh` for PRs.

Don't mix: e.g., don't `git rebase` a branch in a stack.

### Modifying configs:

1. Edit files in `dotfiles/` or `config/`
2. Run `dotfiles env` to sync to home. It deploys the main checkout, so changes made in a worktree have to be merged and pulled into `~/code/dotfiles` first. Don't run `bash run.sh env` from a worktree: it deploys unmerged files and points `~/bin/dotfiles` at that worktree.
3. Reload shell: `exec zsh`

**Adding new setup script:**

1. Create `scripts/my-script.sh` following the pattern above
2. `chmod +x scripts/my-script.sh`
3. Run via `dotfiles my-script`

## Platform Notes

- **macOS:** Homebrew, zsh default, xcode-select required. Scripts may run under `/bin/bash` 3.2 with BSD userland before Homebrew exists: no `mapfile`, `declare -A`, GNU-only `sed -i`/`find -executable`.
- **Linux:** apt, bash primary, Linuxbrew optional. Machines include headless Debian/Proxmox VMs that use cloud-init; don't disable services that boot depends on.
- **Windows:** WSL 2 (Ubuntu), PowerShell scripts for native tasks. `run.sh` launches `.ps1` with `powershell.exe`, so they must stay Windows PowerShell 5.1-compatible (no `??`, ternaries, `&&`). The Windows checkout has CRLF line endings (`core.autocrlf`; the index is LF): to lint or run `.sh` files from WSL, copy them and strip `\r` first.
