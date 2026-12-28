---
name: handoff
description: Write a prompt that lets a fresh agent session pick up the current work with no other context. Use when the user asks for a prompt for a new Claude, another agent or their next session, asks "what do I prompt next?", wants to hand work off, is pausing work to resume later, or wants a prompt for another session to validate what was just built.
---

# Handoff

The user will paste your prompt into a new session, often days later and often on their phone. The agent reading it has none of this conversation, and the user has usually forgotten the details too. The prompt has to stand alone.

## Before writing

Check the facts you're about to state instead of recalling them:

- PRs: `gh pr view <n> --json url,state,isDraft,mergeable 2>/dev/null` for each one (`gh api repos/{owner}/{repo}/pulls/<n>` where `gh pr` is blocked, as in cloud sessions). Say merged, open or draft as it is now.
- Branches and worktrees: `git status -sb`, and `wt list` if `wt` is installed (otherwise `git worktree list`). Push anything that only exists locally, or say that it's unpushed and where.
- Background work you started (servers, watchers, long jobs): stop it, or say what's still running and how to check on it.
- Files the next session needs (reports, logs, data): confirm they exist and aren't in a scratch directory that goes away with this session. Move them if they are.

## The prompt

Give it in one fenced code block so it copies cleanly, with nothing to fill in. No `<placeholders>`, `[brackets]` or "replace X with": look the value up now, or leave it as a question the next agent asks. Write it as a brief to a capable colleague, in this order:

1. Goal: what we're trying to achieve and why, in a sentence or two.
2. State: what's done, with full PR URLs and commit or branch names, and what's verified versus assumed.
3. Next steps: numbered, concrete, starting with the directory to work in. Include the exact commands or files where you know them.
4. Constraints: decisions the user already made, things not to touch, approvals still needed, and anything you tried that didn't work (so it isn't tried again).
5. Done when: how the next agent will know it's finished, and what to verify.

Rules:

- Point to files, PRs and docs by path or URL rather than pasting their contents.
- Use real names: hosts, repos, paths, PR numbers. Not "the second fix" or a label you invented in this session.
- Never include secrets. Say where a credential lives, not what it is.
- Keep it under about 300 words. If it needs more, write the detail to a file in the repo or the work directory and have the prompt point there.
- If the next session has steps only the user can do first (merge a PR, run a command as root), list those above the code block, not inside it.

After the code block, say in one line what state you're leaving things in. Don't repeat the prompt's content.
