# Switcher

Alt+Tab with live window previews for Omarchy. Hold Alt and tap Tab to see
every open window as a live preview, and let go of Alt to switch to the
selected one. Each screen shows the windows that belong to it, in rows that
wrap, and Alt+Tab walks all of them in the order you last used them, so a
quick Alt+Tab flips between your last two windows.

![Switcher showing six windows in two rows, with the second selected](docs/screenshot.png)

Previews include windows on other workspaces, in the scratchpad, and
minimised to Omarchy's dock; each tile carries a badge with its workspace.
Picking a minimised window brings it back onto its screen, as the dock does. The overlay follows the Omarchy
theme's accent and Hyprland's window rounding, and Omarchy's language.

## Shortcuts

| Key | Action |
| --- | --- |
| Alt + Tab | Open the switcher, then next window |
| Alt + Shift + Tab | Open the switcher, then previous window |
| Release Alt | Switch to the selected window |
| ← → | Previous or next window |
| ↑ ↓ | Row above or below, on the selected window's screen |
| Enter / Space | Switch to the selected window |
| Esc / Q | Close without switching |
| ? | Show or hide the shortcuts |

Pointing at a preview selects it; clicking switches to it, and clicking
outside closes the switcher.

## Setup

```sh
bin/install
```

Then bind it in `~/.config/hypr/bindings.lua`, replacing Omarchy's Alt+Tab:

```lua
o.rebind("ALT + TAB", "Window switcher", "switcher next")
o.rebind("ALT + SHIFT + TAB", "Window switcher (previous)", "switcher prev")
```

and start it with the desktop in `~/.config/hypr/autostart.lua`, so the first
Alt+Tab is as quick as the rest:

```lua
o.launch_on_start("switcher daemon")
```

Without the autostart, the first Alt+Tab starts it.

## How it works

`switcher next` hands its command to a resident process over
`$XDG_RUNTIME_DIR/switcher.sock` and exits, so each press is a socket write
rather than a Qt start-up. The resident process reads the windows from
Hyprland's IPC socket, captures each one through Hyprland's
`hyprland_toplevel_export_v1` protocol on a worker thread, and shows a
layer-shell overlay on every screen that has windows. Only the focused
screen's overlay takes the keyboard.

Opened from the app launcher (`switcher show`), it stays up until you pick a
window or press Escape, since there's no Alt to let go of.

```text
switcher [next|prev|show|daemon|quit]
```

## Development

```sh
bin/build     # build/switcher
bin/test      # unit tests, offscreen
```

C++ and Qt Quick, built with qmake6. Needs `layer-shell-qt`, and Hyprland for
window capture.
