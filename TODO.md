# To-dos

Things I should do. At some point.

- ~~`macos.sh` defaults script~~ (`dotfiles macos`: Dock, Finder, key repeat, screenshots)
- ~~tmux plugin manager + session persistence~~ (tpm, tmux-resurrect, tmux-continuum in `.tmux.conf`)
- ~~A winget manifest for `ui.ps1` (the Brewfile equivalent on Windows)~~ (`Wingetfile`)
- ~~Consider symlink-based deployment (or managed blocks) to end repo-vs-$HOME drift~~ (kept copies: apps and the private layer write to deployed files, which symlinks would send into the repo. `dotfiles env` now warns when it overwrites a file edited in place)
- ~~Prune old `~/.dotfiles-backup/` entries automatically~~ (`prune_old_backups` in scripts/lib.sh keeps 5)
- ~~Make the initial setup nicer~~ (bootstrap.sh)
- ~~`tmux` setup~~
- ~~`vscode` settings and extensions~~ (VS Code sync + `.vscode/` for this repo)
- ~~`terminal` and `ghostty` configs~~
- ~~Centralize the OS check~~ (`is_macos`/`is_linux`/`is_wsl`/`is_windows` in scripts/lib.sh)
- ~~`git worktree`~~
