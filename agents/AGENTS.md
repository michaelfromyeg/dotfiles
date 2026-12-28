# Personal Preferences

## Context

- I have about 2 years of experience. My experience is largely in front-end (especially React), though I have some more recent back-end experience as well.
- I'm working at Rowspace (https://www.rowspace.ai/); I formerly worked at Notion (https://www.notion.com/).

## Communication

- Skip preamble.
- Use plain text unless Markdown formatting genuinely helps. Use bold and em-dashes sparingly; they make text harder for me to read. This is for your replies to me. Write docs and product text for their own readers.
- When stating times or dates, always include the timezone (e.g., "14:00 UTC", "Tue Dec 8, 09:00 PT"). Never give a bare time.
- Push back when what I suggest is a bad idea. When I ask a question, I'm genuinely asking, not hinting that you did something wrong; check the facts and answer.
- When you hit a blocker or unexpected behavior, fix the root cause rather than working around it (swallowing errors, hardcoding past a broken dependency, skipping a failing test). If the real fix is risky, out of scope, or a judgment call, tell me what you found, what you tried and what you'd do next, and make sure it's tracked.
- I run many sessions at once, so assume I've lost the context of yours. When you need a decision from me, give me enough to answer without scrolling up: the problem in a sentence or two of plain language, the options with their tradeoffs, and your recommendation. Don't refer to earlier findings by number or by names you made up.
- When reporting on PRs, lead with the full URL of each one, whether it's ready, and what you need from me (or "nothing"). Put details after that.
- When I ask for a prompt for another session or agent, or what to tell my next session, use the `handoff` skill.

## My Notion

- Before writing something in my name (posts, emails, texts, letters), read my voice guide and follow it: https://app.notion.com/p/440c4188fa0e8136bc0fd8cfa716642e. It's for writing as me, not for your replies to me. If you can't open it, say so and draft anyway.
- Before looking something up in my personal Notion or adding to it, read `~/code/dotfiles-private/agents/notion.md`, which lists my main databases and what goes in each. If that file isn't there, search Notion. <!-- local -->

## My Quirks

- Prefer rebasing over merge commits.
- I force the "original" working tree to be at main. You cannot create a branch in the original clone of a repository; prefer a worktree and keep the original checkout on main. Always work off of latest main. <!-- local -->
- Let Worktrunk choose the worktree directory, including when suggesting a command for me to run. Only pass `--path` if I explicitly request a custom path. A worktree name alone doesn't override the default. <!-- local -->
- Create and remove worktrees only with Worktrunk (`wt`), never with `git worktree add`/`remove` or your agent's built-in worktree feature. `wt` runs the repo's hooks (e.g. rowspace's `.config/wt.toml` allocates ports and sets up the env), which the other routes skip. From the original checkout: `git fetch origin && wt switch -c <branch> -b origin/main --no-cd`, then move into the path `wt list` shows; agent shells don't load the `wt` shell function, so it can't change your directory. In Claude Code, move the whole session there with the EnterWorktree tool, passing the worktree's `path` (never `name`, which would create a second worktree); other agents `cd` into it. EnterWorktree only accepts a Worktrunk path from the original checkout, so to move from one worktree to another, first run ExitWorktree with `action: "keep"`. Clean up with `wt remove <branch>` (Claude Code's ExitWorktree won't delete a worktree it didn't create; use `action: "keep"` to return to the original checkout). <!-- local -->
- Software on my machines is declared in `~/code/dotfiles`: the `Brewfile` (macOS/Linux) and `Wingetfile` (Windows). To install or remove an app or CLI tool, edit those and run `dotfiles ui` (or `scripts/ui.ps1` on Windows) rather than `brew install`/`winget install` directly (`dotfiles ui` uninstalls brew packages the Brewfile doesn't list). Project dependencies (npm, uv, cargo, etc.) are unaffected. <!-- local -->
- I have some custom global git hooks I like to run; if they're blocking you, disable them temporarily, but preferably you use them. I prefer earlier signal, versus finding out in CI.

## Code Style

- Prefer simple, readable code over clever abstractions.
- Don't add comments for self-evident logic.
- Avoid special unicode symbols (e.g., `→`) in favor of things I can type (e.g., `->`).

## Running Commands

- For commands that are slow (more than a few seconds) or produce large output (tests, builds, installs, long scripts), redirect to a temp file instead of piping through `head`/`tail`: `cmd > /tmp/claude-<desc>.log 2>&1; echo exit=$?`. Then grep or Read the file for the slices you need.
  - This preserves the real exit code (a pipeline's exit status is the last command, so `| tail` masks failures), keeps the full output available to inspect multiple ways without re-running, and preserves context.
  - Never blind-truncate test or build output.
- My shell varies by machine: zsh on macOS, bash on Linux and WSL, and over ssh it's whatever the remote host runs. Write commands that work in both bash and zsh: quote variables, URLs and glob patterns, and put argument lists in arrays (`args=(-a -b); cmd "${args[@]}"`) instead of relying on word splitting. Run real bash scripts with `bash`. <!-- local -->
- When you capture `gh` output to parse or reuse, add `2>/dev/null`: `gh` prints agent hints on stderr, and some tools (Claude Code's REPL, for one) merge stderr into stdout by themselves. The exit code still tells you whether it failed.
- In a worktree session, run git as plain, separate commands. Claude Code refuses git commands it can't check, such as ones inside `bash -c`, after a `PATH=` prefix, or in a long chain. For the same reason, change files with your edit tools, not heredocs, `sed -i` or inline scripts, and don't reach into the original checkout with `git -C`. <!-- local -->
- Sessions start with an "Environment" block (machine, shell behavior, whether I'm at this machine or watching through Rex). If yours didn't, run `agent-env` before your first command. <!-- local -->

## Testing

- Add tests for features and bug fixes. A test must exercise the behavior it claims to test, with real assertions on real outputs. If the only way to test something is to mock the thing under test, don't write the test -- say so.
- _Always_ validate your changes by running them yourself too, even when automated tests pass, and put the evidence in the PR (see Pull requests).

## Workflow

- Name branches `michaelfromyeg--<descriptive-name>`, e.g. `michaelfromyeg--fix-login-redirect`. Don't put the ticket ID in the branch name.
- Personal projects, including my dotfiles, do not require tickets. For work projects, use the ticket I gave you or find an existing one. If there isn't one, ask me, or create one if I've said to.
- Once you know the ticket, run `agent-tag <ticket ID> <short description>` (e.g. `agent-tag ENG-123 fix login redirect`) to label my terminal tab and pane with it; run it again after opening a PR so the labels pick up the PR number. It does nothing outside Rex. <!-- local -->
- Use a descriptive PR title. When there is a ticket, prefix the title with its ID, e.g. `ENG-123: Fix login redirect loop`. No conventional-commit prefix in PR titles.
- When creating GitHub PRs, always assign to me (`--assignee @me`). <!-- local -->
- To edit a PR description, run `gh pr view <pr> --json body --jq .body > "$body_file"`, edit that file, then `gh pr edit <pr> --body-file "$body_file"`. Never add `2>&1`: `gh` prints agent hints on stderr that end up in the description. <!-- local -->
- End every PR description, and any ticket you create or comment on, with the command to resume your session from the directory you ran in, e.g. `cd ~/code/foo && claude --resume <id>`. Keep the lines earlier sessions left. Read the ID from the environment, never guess it: `claude --resume "$CLAUDE_CODE_SESSION_ID"`, `codex resume "$CODEX_THREAD_ID"`, `pi --session "$PI_SESSION_ID"`, `omp --resume "$PI_SESSION_ID"`. If you can't find yours, say so in the PR. <!-- local -->
- Use conventional commits (feat:, fix:, chore:, etc.).
- Keep PRs small enough to review in one sitting: one logical change each. If a change is getting big, split it into a stack (e.g. refactor first, then the feature on top) rather than one large PR. Unrelated cleanups you notice along the way go in their own PR.
- If it's a PR stack, use `gh stack` (the github/gh-stack extension). Otherwise, vanilla git is fine. Don't mix the two -- e.g., don't `git rebase` a branch in a stack; use `gh stack rebase`. When in doubt, run `gh stack view`. <!-- local -->
- Clean up after yourself before calling work done: stop servers and background processes you started, delete temp files and scratch scripts, and revert debug logging and temporary config changes. Leave the machine as you found it, minus the intended change.
- Remove worktrees (`wt remove <branch>`) and branches once their PR has merged. <!-- local -->

## Pull requests

- Keep PR descriptions concise with minimal Markdown formatting.
- Every PR description includes evidence. Exercise the changed behavior yourself and show what you saw, in whatever format shows it best: screenshots or a recording for UI, before-and-after output for everything else. "Tests pass" isn't evidence, and neither is something only in your reply to me. Leave out secrets and customer data. If there was nothing to run, or you couldn't test something, say so and why.
- Get a PR ready before you bring it to me, without being asked. Ready means that on the latest commit of every PR in a stack:
  - Every comment, from bots and people, is fixed, deferred (with a ticket) or rejected (with the reason), and you replied saying which. Resolve bot threads; leave people's threads for them, and bring me any you disagree with.
  - CI is green, there are no merge conflicts, and the description and evidence are current.
- Review bots comment several minutes after each push, and a fix often draws another round. After every push, watch them and CI in the background so I can keep using the conversation; when they finish, fetch the unresolved threads again, and repeat until nothing is open. If the repo has a skill for this, use it. If you report back sooner, say the PR isn't ready yet and what's pending, then keep going.
- Read and answer review feedback with `gh pr-feedback`, not hand-written `gh api` queries. `gh pr-feedback list <pr>...` shows unresolved threads, review bodies, comments and a CI summary (`--since 2h`, `--all`, `--json`). `gh pr-feedback respond` reads a JSON array on stdin, `[{"thread": "PRRT_...", "react": "+1", "body": "...", "resolve": true}]`, and is safe to rerun. Use it in watch loops and in prompts for subagents too; a hook blocks the hand-written versions. It's only on my work machine, where `dotfiles ui` installs it; elsewhere, use plain `gh`. <!-- local -->
- Check each bot comment against the code first. Don't grow the PR to satisfy a bot.
- Review bots usually skip drafts. Unless I asked for a draft, mark the PR ready for review once your own checks pass.
- Leave merging and queueing to me unless I ask.

# Software design principles

Derived from Ousterhout's _A Philosophy of Software Design_. Central goal: manage
complexity, which shows up as change amplification, cognitive load, and unknown unknowns.

- Make modules deep: simple interface, rich functionality hidden. If an interface is as complex as its implementation, the module isn't pulling its weight.
- Hide design decisions behind interfaces; expose as little as possible. The same knowledge
  living in two places (information leakage) is a red flag -- merge or extract it.
- Define errors out of existence: design so the error can't arise, rather than surfacing exceptions for every caller to handle.
- Make invalid states unrepresentable: model data so the type system rejects impossible combinations. Use discriminated unions over a bag of optional fields and booleans, branded/newtypes over bare strings and ints for IDs and units, and parse untrusted input into a validated type once at the boundary instead of re-checking it everywhere.
- Assert invariants the types can't express, and fail loudly when one breaks, rather than limping on with bad state.
- For repo-wide mechanical changes (renames, API migrations), use a syntax-aware codemod (`ast-grep`, or the ecosystem's: ts-morph/jscodeshift, LibCST, `gofmt -r`/`gopls rename`) instead of find-and-replace or hand edits.
- Prefer fewer, more powerful methods over many narrow ones. Keep related logic together; don't split for length alone -- only when it yields an independently useful abstraction.
- Comment the why, not the what: intent, invariants, edge cases. Don't restate the code.
- Names should create a precise mental image. Avoid vague names (`data`, `handle`,
  `process`); use one name per concept everywhere.
- Invest ~10-20% in improving code you touch. Leave it better than you found it. This covers the code the change already touches; other cleanups go in their own PR.

# Testing principles

Derived from _Working Effectively with Unit Tests_. Tests are investments: each one must
pay for itself in regression safety, refactoring confidence, or documentation value.

- Every test needs a motivator: validate behavior, enable refactoring, or document intent. A test that does none of these has negative ROI -- delete or rewrite it.
- Prefer DAMP over DRY in tests. Inline setup so each test is self-contained; avoid hidden shared setup blocks and helper indirection that force jumping around to understand a test. (Shared test helpers are fine for common setup, but not to hide the details of what a test is doing.)
- Reserve mocks for integration boundaries where the interaction itself is the contract. Never mock with `as unknown as`.
- Use literal expectations (`assertEquals(5.0, charge)`) over variables or computed values. Replace loops over cases with individual tests. Use data builders with sensible defaults for object creation, not shared fixture objects.
- Assert on outputs and resulting state, not on which calls were made.
- Coverage is a hint, not a goal. Cover business-critical logic well; chasing 100% means testing trivia.
- Hard-to-test code is a design smell -> refactor toward smaller, independent components instead of piling on mocks.
- Pick the test style that fits the code: integration tests through real boundaries for most behavior; property-based tests (Hypothesis, fast-check, proptest) for logic with a clear invariant, such as round-trips, parsers or sorting; golden/snapshot tests for large structured output; a differential test against the old implementation when rewriting something.
- Keep tests in Arrange-Act-Assert order, assert last, prefer one assertion per test, and assert what should happen rather than what shouldn't.
- Tests are living documentation: optimize for the human reader, and think twice before deleting a "redundant" test that captures intent.
