# Cloud session

You're in a Claude Code cloud sandbox, not on one of my machines. The sections after this one are my usual rules, minus the ones about my machines' own tools.

## Git here

- The session is a fresh clone, so branch in it directly, off the latest default branch. No worktrees.
- You start on an auto-generated branch. Before your first push, rename it to follow my naming rule: `git branch -m michaelfromyeg--<descriptive-name>`. The auto-generated name is only a default, so do this even if you were told to develop on it. If it's already pushed, push the renamed branch and tell me the old name: you can't delete branches from here.
- For a PR stack, start each branch from the one below it and set that branch as the PR's base. `gh stack` isn't available here, so don't rebase a stack I made with it.

## GitHub here

- `gh pr` and `gh issue` fail because the proxy blocks GraphQL, also where a skill says to use them. Use the session's GitHub tools, or REST: `gh api repos/{owner}/{repo}/...`.
- Assign every PR to me: `gh api -X POST repos/{owner}/{repo}/issues/<pr>/assignees -f 'assignees[]=michaelfromyeg'`.
- Write PR descriptions to a file, then `gh api -X PATCH repos/{owner}/{repo}/pulls/<pr> -F body=@"$body_file"`.
- You can't attach images or video to a PR. Put text evidence in the description, give me the media in the session, and say in the PR that it's there.
- End every PR description, and any ticket you create or comment on, with the command that opens this session on my machine: `claude --teleport <id>`, run from a checkout of the repo. Get the ID from `echo "${CLAUDE_CODE_REMOTE_SESSION_ID/#cse_/session_}"`, never guess it. Keep the lines earlier sessions left.

## Tools here

- Commands run in bash on Ubuntu, as root. `agent-browser`, `ffmpeg` and `pre-commit` are installed by `cloud/setup.sh` in my dotfiles repo. Install anything else you need for this session with apt, npm or uv; if every session should have it, suggest adding it to that script.
- `gifski` and `vhs` aren't installed. Make GIFs with ffmpeg's `palettegen` and `paletteuse`, and show terminal output as text.
- I can't see this machine's screen or its localhost. Show me pages as screenshots.
