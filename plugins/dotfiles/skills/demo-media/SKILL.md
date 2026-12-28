---
name: demo-media
description: Make screenshots, GIFs and videos that demo a change. Use when the user asks for evidence, a screenshot, GIF, video or recording, when writing a PR whose change is visible, or when work is better shown than described.
---

# Demo media

Pick the medium by what changed:

- Static UI or a single state: a screenshot. Before/after: two screenshots.
- An interaction or flow under ~8 seconds: a GIF. GIFs autoplay inline in
  GitHub, Linear and Slack.
- Longer flows: an MP4.
- CLI or terminal output: a vhs recording (GIF or MP4), or plain text in a code
  block when motion adds nothing.

Keep demos short and on one point. Show the change, not the setup: navigate
and log in first, then start recording.

Put files in a scratch directory outside the repo, unless the repo's own
instructions name a git-ignored folder for them. Never commit them.

## Browser (agent-browser)

Load the agent-browser guide first (`agent-browser skills get core`).

Use a 1280x800 viewport at 2x scale. Set the scale on the viewport, and repeat
the `2` on every later `set viewport`: leaving it out resets the scale to 1x,
even if the browser launched with `--force-device-scale-factor=2`.

```bash
agent-browser open http://localhost:3000/the-page
agent-browser set viewport 1280 800 2
```

Screenshots then come out 2560x1600, which stays crisp on retina displays:

```bash
agent-browser screenshot "$out/after.png"            # viewport
agent-browser screenshot --full "$out/after-full.png" # whole page
agent-browser screenshot "#settings-panel" "$out/panel.png"  # one element
```

Video: record with the cursor overlay so viewers can follow clicks. Pause
about a second after each action so the result registers:

```bash
agent-browser record start "$out/demo.mp4" --cursor
agent-browser click @e12; sleep 1
agent-browser fill @e15 "hello"; sleep 1
agent-browser record stop
```

Use 30 fps (the default); 60 only for short drag or animation work.

GIF from the recording, via gifski (much better colors than ffmpeg alone):

```bash
mkdir -p "$out/frames"
ffmpeg -v error -i "$out/demo.mp4" -vf "fps=15,scale=1280:-1:flags=lanczos" "$out/frames/f%04d.png"
gifski --quality 90 --fps 15 --width 1280 -o "$out/demo.gif" "$out"/frames/*.png
```

A 1280-wide GIF at 15 fps runs about 1.2 MB per second of busy UI. GitHub
rejects images over 10 MB, so keep GIFs under ~8 seconds; drop to
`--width 960` or `--fps 10` before cutting content. Use MP4 for anything
longer (GitHub's video limit is 10 MB on free plans).

## Terminal (vhs)

Write a tape file and render it; vhs types the commands for you, so the
recording is reproducible and has no typos:

```tape
Output demo.gif
Set Shell "bash"
Set FontSize 20
Set Width 1200
Set Height 600
Set Theme "Catppuccin Mocha"
Set TypingSpeed 40ms
Type "mytool --flag"
Enter
Sleep 2s
```

```bash
vhs demo.tape
```

Add a second `Output demo.mp4` line for an MP4 too. Use `Hide`/`Show` around
setup commands the viewer doesn't need to see. Size the window to the output
so text stays large.

## Check before sharing

Look at what you made before handing it over: read the screenshot, or extract
a frame (`ffmpeg -v error -ss 2 -i demo.mp4 -frames:v 1 frame.png`) and read
that. Check the change is visible, nothing sensitive is on screen (tokens,
customer data, other tabs), and the text is legible.

## Getting it into a PR or issue

`gh` uploads media with `--attach` on `pr create`, `pr edit`, `pr comment`,
`issue create`, `issue edit` and `issue comment`. Repeat the flag per file (up
to 50). Supported: png, jpg, gif, webp, svg (10 MB max) and mp4, mov, webm.

Reference each file in the body by its local path, where it should appear;
`gh` swaps in the uploaded URL. Files the body doesn't reference are appended
at the end. Give images alt text after `#` (videos can't have any):

```bash
gh pr view --json body -q .body > "$out/body.md" || exit 1
cat >> "$out/body.md" <<'EOF'

![Login page after the fix](./after.png)
EOF
gh pr edit --body-file "$out/body.md" \
  --attach "$out/after.png" \
  --attach "$out/demo.mp4"
```

Paths in a `--body-file` resolve relative to that file's directory, so keep
the body next to the media. Editing replaces the whole description, so append
to the saved body. Keep stderr separate so GitHub CLI hints stay out of it.

After attaching, open the PR (`gh pr view --web`, or read it with
agent-browser) and check the media renders.

In a cloud session, `gh pr` is blocked and `gh api` can't upload media. Put text
evidence in the description, give the user the files in the session, and say in
the PR that they're there.

To hand files to the user instead, give the absolute paths and say what each
shows. If they're working on another machine through Rex, they can pull the
files over with `rex cp ':<path>' .` run on their own machine.
