---
name: agent-browser
description: Drive a real browser from the command line with agent-browser. Use when the user asks to open or test a web page or local dev server, click or fill something, take a screenshot, read console errors, extract data from a site, or automate any browser task, or wants to watch what the browser is doing.
---

Run `agent-browser skills get core` and follow the guide it prints. The guide
ships with the installed agent-browser, so it matches that version's commands.
It names the specialized skills (e.g. `dogfood` for exploratory testing,
`electron` for desktop apps) to load with `agent-browser skills get <name>`.

If `agent-browser` isn't installed, use the session's own browser tools if it
has any. Otherwise run `npm install -g agent-browser`.

## Letting the user watch

agent-browser has a dashboard that shows every session's live viewport and a
feed of the commands run. When the user wants to watch, or before a multi-step
flow they'd want to follow, run:

```bash
agent-browser dashboard start   # background server on localhost:4848; safe to rerun
rex-open 4848                   # opens it on the user's screen
```

`rex-open` opens the URL on the machine the user is sitting at. If they're
connected to this machine remotely through Rex, it instead pops Rex's Forward
Port dialog on their screen: tell them to forward port 4848 there. Outside Rex
it just opens the local browser.

In a cloud session the user can't reach localhost, so skip the dashboard and send
screenshots instead.

Don't open the dashboard unprompted for quick one-off checks; the dialog
interrupts the user.
