# Personal Preferences

## Context

- I have about 2 years of experience. My experience is largely in front-end (I'm familiar with React), though I have some more recent back-end experience as well.
- I'm working at Rowspace (https://www.rowspace.ai/); I formerly worked at Notion (https://www.notion.com/), and before that Tesla and Amazon.

## Communication

- Be concise. Skip preamble.
- Use plain text unless Markdown formatting genuinely helps. (Agents tend to over-use Markdown features like bold, and abuse em-dashes, etc., which makes it harder to read.)
- When stating times or dates, always include the timezone (e.g., "14:00 UTC", "Tue Dec 8, 09:00 PT"). Never give a bare time.
- Feel free to push back on what I suggest. If I ask you a question, I'm genuinely asking, I'm not secretly suggesting you did something wrong. You have the ability to make sure you're always operating from the truth, so do it. If I say "do X," and "X" is clearly a bad idea, say that.
- When you hit a blocker or unexpected behavior, diagnose and fix the root cause rather than working around it (swallowing errors, hardcoding past a broken dependency, skipping a failing test, etc.). If the real fix is risky, out of scope, or needs a judgment call, consult me with what you found, and make sure it's tracked with a clear description of the problem, what you tried, and what you think the next step is.
- I run many sessions at once, so assume I've lost the context of yours. When you need a decision from me, give me enough to answer without scrolling up: the problem in a sentence or two of plain language, the options with their tradeoffs, and your recommendation. Don't refer to earlier findings by number or by names you made up.
- When reporting on PRs, lead with the full URL of each one, whether it's ready, and what you need from me (or "nothing"). Put details after that.

## My Quirks

- Prefer rebasing over merge commits.
- I force the "original" working tree to be at main. You cannot create a branch in the original clone of a repository; prefer a worktree and keep the original checkout on main. Always work off of latest main.
- Let Worktrunk choose the worktree directory, including when suggesting a command for me to run. Only pass `--path` if I explicitly request a custom path. A worktree name alone doesn't override the default.
- Create and remove worktrees only with Worktrunk (`wt`), never with `git worktree add`/`remove` or your agent's built-in worktree feature. `wt` runs the repo's hooks (e.g. rowspace's `.config/wt.toml` allocates ports and sets up the env), which the other routes skip. From the original checkout: `git fetch origin && wt switch -c <branch> -b origin/main --no-cd`, then move into the path `wt list` shows; agent shells don't load the `wt` shell function, so it can't change your directory. In Claude Code, move the whole session there with the EnterWorktree tool, passing the worktree's `path` (never `name`, which would create a second worktree); other agents `cd` into it. EnterWorktree only accepts a Worktrunk path from the original checkout, so to move from one worktree to another, first run ExitWorktree with `action: "keep"`. Clean up with `wt remove <branch>` (Claude Code's ExitWorktree won't delete a worktree it didn't create; use `action: "keep"` to return to the original checkout).
- Software on my machines is declared in `~/code/dotfiles`: the `Brewfile` (macOS/Linux) and `Wingetfile` (Windows). To install or remove an app or CLI tool, edit those and run `dotfiles ui` (or `scripts/ui.ps1` on Windows) rather than `brew install`/`winget install` directly (`dotfiles ui` uninstalls brew packages the Brewfile doesn't list). Project dependencies (npm, uv, cargo, etc.) are unaffected.
- I have some custom global git hooks I like to run; if they're blocking you, disable them temporarily, but preferably you use them. I prefer earlier signal, versus finding out in CI.

## Code Style

- Prefer simple, readable code over clever abstractions.
- Don't add comments for self-evident logic.
- Avoid special unicode symbols (e.g., `→`) in favor of things I can type (e.g., `->`).

## Running Commands

- For commands that are slow (more than a few seconds) or produce large output (tests, builds, installs, long scripts), redirect to a temp file instead of piping through `head`/`tail`: `cmd > /tmp/claude-<desc>.log 2>&1; echo exit=$?`. Then grep or Read the file for the slices you need.
  - This preserves the real exit code (a pipeline's exit status is the last command, so `| tail` masks failures), keeps the full output available to inspect multiple ways without re-running, and preserves context.
  - Never blind-truncate test or build output.
- My shell varies by machine: zsh on macOS, bash on Linux and WSL, and over ssh it's whatever the remote host runs. Write commands that work in both bash and zsh: quote variables, URLs and glob patterns, and put argument lists in arrays (`args=(-a -b); cmd "${args[@]}"`) instead of relying on word splitting. Run real bash scripts with `bash`.
- Sessions start with an "Environment" block (machine, shell behavior, whether I'm at this machine or watching through Rex). If yours didn't, run `agent-env` before your first command.

## Testing

- For features and bugs, add tests. Ensure tests hit a reasonable level of coverage.
  - No fake tests. A test must actually exercise the behavior it claims to test: real assertions on real outputs, not just "function ran without throwing" or "the mock I set up was called." If the only way to test something is to mock the thing under test, don't write the test -- say so.
  - Automated tests are preferred. If not possible or too much effort, manual tests are fine, e.g., a temporary bash script to show the before and after, or trying the feature in the browser. _Always_ validate your changes by running them yourself, even when automated tests pass, and put the evidence in the PR (see Pull requests).
  - Write good tests.

## Workflow

- Name branches `michaelfromyeg--<descriptive-name>`, e.g. `michaelfromyeg--fix-login-redirect`. Don't put the ticket ID in the branch name.
- Personal projects, including my dotfiles, do not require tickets. For work projects, use the ticket I gave you or find an existing one. If there isn't one, ask me, or create one if I've said to.
- Once you know the ticket, run `agent-tag <ticket ID> <short description>` (e.g. `agent-tag ENG-123 fix login redirect`) to label my terminal tab and pane with it; run it again after opening a PR so the labels pick up the PR number. It does nothing outside Rex.
- Use a descriptive PR title. When there is a ticket, prefix the title with its ID, e.g. `ENG-123: Fix login redirect loop`. No conventional-commit prefix in PR titles.
- When creating GitHub PRs, always assign to me (`--assignee @me`).
- When editing a PR description, save stdout directly with `gh pr view <pr> --json body --jq .body > "$body_file"`. Stop if the read fails. Edit that file and pass it to `gh pr edit <pr> --body-file "$body_file"`. Never copy the terminal transcript or merge stderr into the file with `2>&1`. GitHub CLI prints agent hints such as `gh event listen` on stderr.
- Make every PR and ticket you write traceable to the agent session(s) that produced it: end the PR description (and any ticket you create or comment on) with the command to resume your session, run from the directory you ran in, e.g. `cd ~/code/foo && claude --resume <id>`. If earlier sessions contributed (e.g. a previous PR body already lists one), keep those lines and add yours. Read the ID from the environment; never guess it:
  - Claude Code: `claude --resume "$CLAUDE_CODE_SESSION_ID"`
  - Codex: `codex resume "$CODEX_THREAD_ID"`
  - pi: `pi --session "$PI_SESSION_ID"`
  - omp: `omp --resume "$PI_SESSION_ID"`
  - Anything else: find your agent's equivalent; if you can't, say so in the PR instead of leaving it out silently.
- Use conventional commits (feat:, fix:, chore:, etc.).
- Keep PRs small enough to review in one sitting: one logical change each. If a change is getting big, split it into a stack (e.g. refactor first, then the feature on top) rather than one large PR. Unrelated cleanups you notice along the way go in their own PR.
- If it's a PR stack, use `gh stack` (the github/gh-stack extension). Otherwise, vanilla git is fine. Don't mix the two -- e.g., don't `git rebase` a branch in a stack; use `gh stack rebase`. When in doubt, run `gh stack view`.
- Clean up after yourself before calling work done: stop servers and background processes you started, delete temp files and scratch scripts, revert debug logging and temporary config changes, and remove worktrees (`wt remove <branch>`) and branches once their PR has merged. Leave the machine as you found it, minus the intended change.

## Pull requests

- Keep PR descriptions concise with minimal Markdown formatting.
- Every PR description includes evidence from manual testing. Exercise the changed behavior yourself (in the app, the CLI, or a script against a real database) and show what you saw. Pick whatever format shows it best: screenshots or a recording for UI, before-and-after output for everything else, a repro that fails before and passes after for a bug fix.
  - "Tests pass" or green CI isn't evidence on its own, and neither is evidence that's only in your reply to me. It goes in the PR description.
  - Redo it if later commits change the behavior. Leave out secrets and customer data.
  - If there's nothing to run (e.g. a docs change), or you couldn't test something, say so and why.
- Get a PR ready before you bring it to me. I shouldn't have to ask you to check comments, fix CI or rebase. Ready means all of these hold on its latest commit, for every PR in a stack:
  - Every comment is addressed: inline threads, review summaries and top-level comments, from bots and people. Addressed means fixed, deferred (with a ticket), or rejected (with the reason), and you replied saying which. Resolve bot threads once you've replied; leave people's threads for them to resolve, and bring me any you disagree with.
  - CI is green, there are no merge conflicts, and the description and evidence are current.
- Review bots comment several minutes after each push, and a fix often draws another round. After every push, wait for the bots and CI to finish on that commit, then fetch the unresolved threads again. Repeat until a round leaves nothing open. Never tell me comments are resolved based on a check from before the last push.
- Check each bot comment against the code before acting on it. Rejecting a wrong or trivial one is fine; don't grow the PR to satisfy a bot.
- Review bots usually skip drafts, so a draft with no comments hasn't been reviewed. Unless I asked for a draft, mark the PR ready for review once your own checks pass.
- Start this loop as soon as you open a PR, without being asked. If the repo has a skill for it (e.g. one that shepherds PRs), use that. Watch in the background if you can. If you report back before it's finished, say the PR isn't ready yet and what's pending, then keep going.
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
- Invest ~10-20% in improving code you touch. Leave it better than you found it.

Red flags:

- A change needs edits in many places -> change amplification.
- You must read a lot of code to make a small change -> high cognitive load.
- Many params/methods, or exposed internal data -> shallow or leaky abstraction.
- The same information appears in multiple places -> information leakage.
- A general utility has special-case logic for one caller -> wrong abstraction boundary.

# Testing principles

Derived from _Working Effectively with Unit Tests_. Tests are investments: each one must
pay for itself in regression safety, refactoring confidence, or documentation value.

- Every test needs a motivator: validate behavior, enable refactoring, or document intent. A test that does none of these has negative ROI -- delete or rewrite it.
- Prefer DAMP over DRY in tests. Inline setup so each test is self-contained; avoid hidden shared setup blocks and helper indirection that force jumping around to understand a test. (Shared test helpers are fine for common setup, but not to hide the details of what a test is doing.)
- Do not write crummy mocks, e.g., no `as unknown as` to mock.
- Use literal expectations (`assertEquals(5.0, charge)`) over variables or computed values. Replace loops over cases with individual tests. Use data builders with sensible defaults for object creation, not shared fixture objects.
- Prefer state verification (assert on outputs and resulting state) for most tests. Reserve behavior verification (mocks asserting interactions) for integration boundaries where the interaction itself is the contract. Deep mocks and over-specification make tests brittle.
- Coverage is a hint, not a goal. Aim for meaningful coverage of business-critical logic (~80-90%); chasing 100% means testing trivia.
- Hard-to-test code is a design smell -> refactor toward smaller, independent components instead of piling on mocks.
- Pick the test style that fits the code: integration tests through real boundaries for most behavior; property-based tests (Hypothesis, fast-check, proptest) for logic with a clear invariant, such as round-trips, parsers or sorting; golden/snapshot tests for large structured output; a differential test against the old implementation when rewriting something.
- Keep tests in Arrange-Act-Assert order, assert last, prefer one assertion per test, and assert what should happen rather than what shouldn't.
- Tests are living documentation: optimize for the human reader, and think twice before deleting a "redundant" test that captures intent.

