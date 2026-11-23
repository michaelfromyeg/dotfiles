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
(`Set-ExecutionPolicy RemoteSigned -Scope CurrentUser` first).

## Usage

Everything runs through the `run.sh` harness (symlinked to `~/bin/dotfiles` by
`env.sh`):

```sh
dotfiles <script>            # run one script (exact name, e.g. `dotfiles env`)
dotfiles                     # run everything
dotfiles <script> --dry      # show what would run, run nothing
dotfiles <script> --drier    # scripts run, but log instead of executing
dotfiles <script> -- <args>  # pass args through to the script
```

### Scripts

| Script | What it does |
|---|---|
| `env` | Sync configs to `$HOME` (backs up anything it overwrites to `~/.dotfiles-backup/`) |
| `ui` | Install CLI tools and apps via `brew bundle` (see `Brewfile`) |
| `languages` | Install language toolchains (rust, go, etc.) |
| `update` | Update apt/brew packages |
| `homebrew` | Install Homebrew itself |
| `neovim` | Build Neovim from source |
| `claude-plugins` | Install Claude Code plugins declared in `claude/settings.json` |
| `claude-mcp` | Register user-scoped Claude Code MCP servers declared in `claude/mcp-servers.json` |
| `test` | Sanity check |
| `test-changed` | Run tests for files changed vs a base branch (notion-next) |
| `tmux-dev` | Start a dev tmux session (claude + scratchpad + notion run); `tdev` alias |
| `stats` | Git contribution stats |
| `cold-turkey` | Quit Cold Turkey Blocker (it breaks headless Chrome) |
| `getignore` | Download a gitignore template |
| `repo` | Show repo files as a tree |
| `toggle-dock` | Restart the macOS Dock |
| `font` | Install a Nerd Font via oh-my-posh |
| `notion` | Run Notion's environment setup |
| `homelab` | Install Tailscale if missing, offer to create `~/.ssh/id_ed25519`, print the remaining manual steps |

Windows-native scripts (`scripts/*.ps1`) run directly in PowerShell, not via
the harness:

| Script | What it does |
|---|---|
| `ui.ps1` | Install apps via winget (admin) |
| `update.ps1` | Windows Update + `winget upgrade --all` (admin) |
| `font.ps1` | Install a Nerd Font via oh-my-posh |
| `display.ps1` | Force an external monitor's resolution when its EDID doesn't come through (`-W 2560 -H 1440`; `-Edid` writes a Dell P2720D override, admin) |

## Layout

```
run.sh          # entry-point harness ($dry, $script_dir contract)
bootstrap.sh    # fresh-machine setup, curl-able
Brewfile        # Homebrew packages + casks (brew bundle)
scripts/        # setup scripts; lib.sh holds shared log/run_cmd helpers
dotfiles/       # home-directory configs (.shellrc, .zshrc, .gitconfig, ...)
config/         # XDG configs (nvim, ghostty, rex, karabiner, lazygit, bat, mise, ohmyposh)
config/git/hooks/  # global git hooks (core.hooksPath)
hermes/         # Hermes Agent config template for the hermes VM (applied by hand)
claude/         # Claude Code user config (settings, CLAUDE.md, statusline, agents/)
codex/          # Codex user config (agents/)
skills/         # agent skills, synced to ~/.claude/skills and ~/.agents/skills
mods/           # Claude Code mods, installed from this repo's marketplace (.claude-plugin/)
zed/            # Zed settings + keymap (synced file by file; ~/.config/zed holds Zed state)
```

Work-specific config (boxy helpers, Opal access requests, internal hostnames)
lives in a separate private repo and layers on top of this one: `.shellrc`
sources `~/.shellrc.notion` when it exists, and `~/.claude/CLAUDE.md` imports
`~/.claude/CLAUDE.notion.md`. Neither is required — this repo stands alone.
That repo symlinks its installer to `~/.config/dotfiles/private-install.sh`;
`env.sh` runs it last when it's there, so one `dotfiles env` covers both.

`env.sh` copies (not symlinks) configs into place and warns about repo files
it doesn't know how to sync. Shell config layering: `.zshrc`/`.bashrc` source
the shared `.shellrc`; mise manages language versions.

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
- Windows-style keys on macOS: Karabiner-Elements swaps Cmd and Ctrl (except in
  terminals, where Ghostty and Rex bind Ctrl+C/V themselves), adds Ctrl+arrow word
  navigation, Home/End, and Win+arrows for Rectangle snapping. AltTab handles
  Alt+Tab. Rectangle needs its "Recommended" (Ctrl+Option) shortcuts.
- VS Code settings sync natively; `.vscode/` here is for this repo only.
- CI runs shellcheck, shfmt, JSON validation, and a harness smoke test on
  macOS and Ubuntu.
