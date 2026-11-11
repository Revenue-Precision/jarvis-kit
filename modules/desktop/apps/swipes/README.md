# Swipes

Three- and four-finger touchpad swipes for Omarchy, like the ones on Windows
and macOS. Pick "Windows" or "Mac" for their usual set, or choose what each
swipe does yourself. Changes take effect as soon as you make them.

![Swipes set up like Windows: three fingers go back to the last app, show all windows, and show the desktop; four fingers switch workspaces](docs/screenshot.png)

| Set | Three fingers | Four fingers |
| --- | --- | --- |
| Windows | ← → last app · ↑ all windows · ↓ show desktop | ← → workspaces · ↑ all windows · ↓ show desktop |
| Mac | ← → workspaces (Spaces) · ↑ all windows (Mission Control) | — |

What a swipe can do:

- **Switch workspaces** — Hyprland's own workspace swipe, which follows your fingers.
- **Go back to the last app** — flips to the window you used before this one.
- **Show all windows** — opens [Switcher](../switcher)'s overview of every window.
- **Show the desktop** — hides this workspace's windows to Omarchy's dock; swipe again to bring them back.
- **Maximise or restore**, **Open apps**, **Open the Omarchy menu**.

## Shortcuts

| Key | Action |
| --- | --- |
| ↑ ↓ | Pick a swipe |
| ← → | Change what it does |
| Space | Show every choice |
| W / M / O | Work like Windows, like a Mac, or turn every swipe off |
| Ctrl + Z / Ctrl + Shift + Z | Undo / redo |
| ? | Show or hide shortcuts |
| Q | Quit |

## Setup

```sh
bin/install
```

Then open Swipes from the app launcher and press **Turn on**. That writes
`~/.config/hypr/swipes.lua` and adds one `require("hypr.swipes")` line to
`~/.config/hypr/hyprland.lua`; nothing else in your config changes.

## From the command line

```sh
swipes list [--json]          # what each swipe does
swipes preset windows         # or mac, off
swipes set 3 up windows       # fingers, horizontal|up|down, action
swipes enable                 # add the require line
swipes do show-desktop        # run an action now (what the swipes call)
```

Each exits 0 or 1, with errors on stderr.

## How it works

Settings live in `~/.config/swipes/gestures.json`. Every change rewrites
`~/.config/hypr/swipes.lua` as `hl.gesture(...)` calls and has Hyprland
reload, then reports any config errors Hyprland finds. The two actions that
need to look at your windows first, going back to the last app and showing
the desktop, run `swipes do`, which talks to Hyprland through `hyprctl`.
