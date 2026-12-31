# Dotfiles

Cross-platform (macOS, Linux/WSL, Windows) development environment: shell
configs, app configs, setup scripts, git hooks, and Claude Code configuration.

## Quick start

On a fresh macOS or Linux machine:

```sh
curl -fsSL https://raw.githubusercontent.com/michaelfromyeg/dotfiles/main/bootstrap.sh | bash
```

This installs git if needed, clones the repo to `~/code/dotfiles` (the path
the configs assume), and syncs configs to your home directory. Then:

```sh
dotfiles ui         # Homebrew CLI tools + apps (from Brewfile)
dotfiles languages  # language toolchains
exec $SHELL
```

On Windows: install WSL + Ubuntu from the Microsoft Store, run the Linux steps
inside WSL, and for native apps run `scripts/ui.ps1` in an elevated PowerShell
(`Set-ExecutionPolicy RemoteSigned -Scope CurrentUser` first). It installs the
apps listed in `Wingetfile`, the Windows counterpart to the `Brewfile`.

## Usage

Everything runs through the `run.sh` harness (symlinked to `~/bin/dotfiles` by
`env.sh`):

```sh
dotfiles <script>            # run one script (exact name, e.g. `dotfiles env`)
dotfiles                     # run everything
dotfiles <script> --dry      # show what would run, run nothing
dotfiles <script> --drier    # scripts run, but log instead of executing
dotfiles <script> --verbose  # also show what was already up to date
dotfiles <script> -- <args>  # pass args through to the script
```

### Scripts

| Script | What it does |
|---|---|
| `env` | Sync configs to `$HOME` (backs up anything it overwrites to `~/.dotfiles-backup/`, and warns about files edited in place since the last sync) |
| `ui` | Install CLI tools and apps via `brew bundle` (see `Brewfile`), then turn off startup items not on its `# startup:` allowlist. Safe on a headless Linux server |
| `android` | Uninstall the `Androidfile`'s `remove` packages from connected Android devices (USB debugging on), apply its `setting` values, and report how their apps differ from its `app` list. Checks removals against [UAD-ng](https://github.com/Universal-Debloater-Alliance/universal-android-debloater-next-generation)'s list: never removes a package it rates Unsafe, and suggests the ones it recommends removing |
| `languages` | Install language toolchains (rust, go, etc.) |
| `update` | Update apt/brew packages |
| `homebrew` | Install Homebrew itself |
| `neovim` | Build Neovim from source |
| `claude-plugins` | Install Claude Code plugins declared in `claude/settings.json` |
| `agents` | Apply `mochila.yaml` (instructions, skills, sub-agents, MCP servers, hooks, settings) to Claude Code, Codex, Cursor, OpenCode, pi, omp, Antigravity and Claude Desktop with [mochila](https://github.com/michaelfromyeg/mochila) |
| `test` | Sanity check |
| `tmux-dev` | Start a dev tmux session in the current directory (claude + scratchpad); `tdev` alias |
| `stats` | Git contribution stats |
| `cold-turkey` | Quit Cold Turkey Blocker (it breaks headless Chrome) |
| `getignore` | Download a gitignore template |
| `repo` | Show repo files as a tree |
| `toggle-dock` | Restart the macOS Dock |
| `macos` | Apply macOS system preferences (Dock, Finder, key repeat, screenshots, privacy); no-op elsewhere |
| `browsers` | Firefox and Chrome policies (no telemetry, sponsored content or encrypted DNS, which would get around the Pi-hole), the extensions in `browsers/extensions` in both, and [Betterfox](https://github.com/yokoffing/Betterfox) in every Firefox profile; lists extensions not in the list. macOS: opens a configuration profile to approve. Linux desktops: `/etc` policy files (sudo) |
| `font` | Install a Nerd Font via oh-my-posh |
| `homelab` | Install Tailscale if missing, offer to create `~/.ssh/id_ed25519`, print the remaining manual steps |

Windows-native scripts (`scripts/*.ps1`) run directly in PowerShell, not via
the harness:

| Script | What it does |
|---|---|
| `ui.ps1` | Install the `Wingetfile` apps via winget, list undeclared ones, turn off startup entries not on its `startup` allowlist, and set Tailscale's always-on policy (admin; `-Cleanup` uninstalls undeclared apps, `-DryRun` previews) |
| `update.ps1` | Windows Update + `winget upgrade --all` (admin) |
| `browsers.ps1` | Windows `browsers`: the same policies, extensions and Betterfox (admin; `-DryRun` previews) |
| `debloat.ps1` | Run a pinned, checksum-verified [Win11Debloat](https://github.com/Raphire/Win11Debloat): its default tweaks (telemetry, ads, Copilot/Recall, widgets) and default Store-app removal, listed in the script. Reruns only after a Windows update or a change to the list (admin; `-DryRun` previews, `-Force` reruns) |
| `font.ps1` | Install a Nerd Font via oh-my-posh |
| `display.ps1` | Force an external monitor's resolution when its EDID doesn't come through (`-W 2560 -H 1440`; `-Edid` writes a Dell P2720D override, admin) |

## Layout

```
run.sh          # entry-point harness ($dry, $script_dir contract)
bootstrap.sh    # fresh-machine setup, curl-able
Brewfile        # Homebrew packages + casks (brew bundle)
Wingetfile      # Windows apps (winget), installed by scripts/ui.ps1
Androidfile     # Android apps and bloatware, applied by scripts/android.sh
browsers/       # Firefox + Chrome policies and one extension list for both, applied by scripts/browsers.{sh,ps1}
scripts/        # setup scripts; lib.sh holds shared log/run_cmd helpers
dotfiles/       # home-directory configs (.shellrc, .zshrc, .gitconfig, ...)
config/         # XDG configs (nvim, ghostty, rex, karabiner, lazygit, bat, mise, ohmyposh, direnv)
config/git/hooks/  # global git hooks (core.hooksPath)
hermes/         # Hermes Agent config template for the hermes VM (applied by hand)
mochila.yaml    # what every coding agent gets: lists the instructions, skills, sub-agents, MCP servers, hooks and settings below
agents/         # shared by all coding agents: AGENTS.md, mcp/<name>/server.json, hooks/
claude/         # Claude Code-only config (settings, statusline, keybindings, Desktop)
plugins/        # agent skills (SKILL.md folders), as a plugin for claude.ai and cloud sessions
cloud/          # setup for Claude Code cloud sessions
mods/           # Claude Code mods, installed from this repo's marketplace (.claude-plugin/)
zed/            # Zed settings + keymap (synced file by file; ~/.config/zed holds Zed state)
worktrunk/      # wt user config (one file; ~/.config/worktrunk holds wt's approvals)
```

Personal config that doesn't belong in a public repo lives in
`dotfiles-private`, cloned to `~/code/dotfiles-private`. Scripts that use it
skip it when it isn't there.

Private config can also layer on top of this repo: a private repo symlinks its
installer to `~/.config/dotfiles/private-install.sh`, and `env.sh` runs it last
when it's there, so one `dotfiles env` covers both. This repo stands alone
without it.

`env.sh` copies (not symlinks) configs into place and warns about repo files
it doesn't know how to sync. Shell config layering: `.zshrc`/`.bashrc` source
the shared `.shellrc`; mise manages language versions.

## Cloud sessions

Claude Code cloud sessions and claude.ai don't read anything from my machines.
To get my skills and instructions there:

1. Skills: at [claude.ai/customize/plugins](https://claude.ai/customize/plugins),
   Add > Add marketplace > `michaelfromyeg/dotfiles`, add the `dotfiles` plugin,
   and turn on Sync automatically.
2. Instructions, git settings and tools: at [claude.ai/code](https://claude.ai/code),
   edit a personal cloud environment and set its setup script to:

   ```sh
   #!/bin/bash
   curl -fsSL https://raw.githubusercontent.com/michaelfromyeg/dotfiles/main/cloud/setup.sh | bash || true
   ```

   Then pick that environment in each project's Project settings > Environment.
   The result is cached for about two days, so later changes here take that
   long to show up.

For a project that has to use a shared environment, put this in its project
instructions instead of adding a personal script to that environment:

```text
Before anything else, run `curl -fsSL https://raw.githubusercontent.com/michaelfromyeg/dotfiles/main/cloud/setup.sh | bash`, then read ~/.claude/CLAUDE.md and follow it.
```

## Homelab

Proxmox host `ugreen` and its guests (e.g. the `claude` VM) are reachable only
over Tailscale, by MagicDNS short name. SSH hosts live in
`dotfiles/.ssh/config.d/homelab`, pulled in by `Include config.d/*` in
`config.local`. On WSL, `dotfiles env` also copies `config.d/` to
`C:\Users\<me>\.ssh\config.d` and adds the Include there, for native Windows ssh.

```sh
dotfiles homelab   # install Tailscale, create an SSH key; then follow its prompts
ssh claude         # shell on the VM (Tailscale SSH, no key)
ssh claude-rc      # attach to the claude-rc tmux session
ssh hermes         # shell on the Hermes Agent VM (Tailscale SSH, no key)
ssh ugreen         # Proxmox host as root (key auth)
```

The WSL and Windows keys are separate files: authorize each on `ugreen` if you
use both. Hermes settings are tracked as a template in `hermes/` (see its
README). Nothing here runs `tailscale up` or stores an auth key; sign in by hand.

Firefox: if DNS-over-HTTPS is on, it bypasses MagicDNS and Tailscale names
stop resolving. In `about:config`, set `network.trr.excluded-domains` to
`ts.net` (append with a comma if it already has values).

## Notes

- Window managers: Rectangle on macOS, FancyZones (PowerToys) on Windows.
- Startup is kept minimal on purpose: only input tools, Tailscale,
  Cold Turkey, Nextcloud (and f.lux on Windows) run at login. Everything else
  starts when opened. To keep an app starting at login, add it to the
  allowlist (`# startup:` in the Brewfile, `startup` in the Wingetfile).
- Windows-style keys on macOS: Karabiner-Elements swaps Cmd and Ctrl (except in
  terminals, where Ghostty and Rex bind Ctrl+C/V themselves), adds Ctrl+arrow word
  navigation, Home/End, and Win+arrows for Rectangle snapping. AltTab handles
  Alt+Tab. Rectangle needs its "Recommended" (Ctrl+Option) shortcuts.
- VS Code settings sync natively; `.vscode/` here is for this repo only.
- CI runs shellcheck, shfmt, JSON validation, and a harness smoke test on
  macOS and Ubuntu.
