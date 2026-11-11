-- Alex's exact keybindings (profile-alex), copied from his ~/.config/hypr/bindings.lua on 2026-11-11.
-- Note: SUPER+SHIFT+M and SUPER+SHIFT+P also have Omarchy defaults (Music, Google Photos); o.bind keeps both, as on his laptop.
o.rebind("SUPER + SHIFT + S", "Screenshot", "omarchy capture screenshot")
-- o.rebind("SUPER + LEFT", "Move window left", "hyprctl dispatch movewindow l")
-- o.rebind("SUPER + RIGHT", "Move window right", "hyprctl dispatch movewindow r")
-- o.rebind("SUPER + UP", "Maximise", "hyprctl dispatch fullscreen 1")
--
o.rebind("SUPER + LEFT", "Move window left", hl.dsp.window.move({ direction = "l" }))
o.rebind("SUPER + RIGHT", "Move window right", hl.dsp.window.move({ direction = "r" }))
o.rebind("SUPER + UP", "Maximise", hl.dsp.window.fullscreen({ mode = "maximized" }))
-- Windows-style: Super+Down restores a maximised window, otherwise minimises
-- it to the dock; Super+Ctrl+Up brings the last minimised window back.
o.rebind("SUPER + DOWN", "Restore or minimise", "window-down")
o.bind("SUPER + CTRL + UP", "Restore last minimised window", "window-restore")

o.rebind("SUPER + SHIFT + LEFT", "Move window to left monitor", o.workspaces.move_window_to_monitor("l"))
o.rebind("SUPER + SHIFT + RIGHT", "Move window to right monitor", o.workspaces.move_window_to_monitor("r"))

-- Windows-style clipboard history (was: universal paste; Ctrl+V still pastes in apps, Ctrl+Shift+V in terminals).
o.rebind("SUPER + V", "Clipboard manager", { panel = "omarchy.clipboard" })

-- Windows-style: tap Super on its own to open or close the Omarchy menu.
-- A release bind, so it only fires when Super is let go without another key
-- in between; every Super + <key> shortcut keeps working. Super + Space stays.
-- Runs the menu command rather than { menu = "root" }: that route goes through a
-- Hyprland global shortcut, and a release bind only sends it the key-up, which
-- the menu ignores.
o.bind("SUPER + SUPER_L", "Omarchy menu (tap Super)", "omarchy-menu toggle root", { release = true })

-- Windows-style Alt+Tab with live previews on every screen (~/Work/switcher).
-- Hold Alt, tap Tab to move, let go of Alt to switch.
o.rebind("ALT + TAB", "Window switcher", "switcher next")
o.rebind("ALT + SHIFT + TAB", "Window switcher (previous)", "switcher prev")

-- Voice command: hold to talk, release to send it to Claude.
o.bind_hold("SUPER + ALT + V", "Voice command (hold to talk)", "~/.local/bin/voice-command start", "Voice command (send)", "~/.local/bin/voice-command stop")

-- Jarvis: stop Nicole talking + toggle mute (~/.local/bin/say-toggle).
o.bind("SUPER + SHIFT + M", "Jarvis: mute/unmute voice (stops speech)", "~/.local/bin/say-toggle")

-- Jarvis: look at the focused window and explain / help (~/.local/bin/jarvis-look).
o.bind("SUPER + SHIFT + J", "Jarvis, look at this", "~/.local/bin/jarvis-look")
o.bind("SUPER + ALT + J", "Type to Jarvis", "omarchy-shell jarvis-prompt toggle")

-- Jarvis: stop talking + clear the HUD now.
o.bind("SUPER + PERIOD", "Jarvis: stop / dismiss", "~/.local/bin/jarvis-dismiss")

-- Jarvis: camera + mic listening off/on (privacy / movie time).
o.bind("SUPER + SHIFT + P", "Jarvis: camera + mic off/on", "~/.local/bin/jarvis-privacy")

-- From his autostart.lua
o.launch_on_start("switcher daemon")

pcall(require, "hypr.winmax")
pcall(require, "hypr.swipes")
pcall(require, "hypr.jarvis-theme")
