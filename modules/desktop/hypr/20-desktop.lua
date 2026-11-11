-- Windows-style desktop (jarvis-kit desktop module)
o.rebind("SUPER + LEFT", "Move window left", hl.dsp.window.move({ direction = "l" }))
o.rebind("SUPER + RIGHT", "Move window right", hl.dsp.window.move({ direction = "r" }))
o.rebind("SUPER + UP", "Maximise", hl.dsp.window.fullscreen({ mode = "maximized" }))
-- Super+Down restores a maximised window, otherwise minimises it to the dock;
-- Super+Ctrl+Up brings the last minimised window back.
o.rebind("SUPER + DOWN", "Restore or minimise", "window-down")
o.bind("SUPER + CTRL + UP", "Restore last minimised window", "window-restore")
o.rebind("SUPER + SHIFT + LEFT", "Move window to left monitor", o.workspaces.move_window_to_monitor("l"))
o.rebind("SUPER + SHIFT + RIGHT", "Move window to right monitor", o.workspaces.move_window_to_monitor("r"))
-- Clipboard history on Super+V (Ctrl+V still pastes in apps, Ctrl+Shift+V in terminals).
o.rebind("SUPER + V", "Clipboard manager", { panel = "omarchy.clipboard" })
-- Tap Super on its own to open or close the Omarchy menu (a release bind; every Super + <key> keeps working).
o.bind("SUPER + SUPER_L", "Omarchy menu (tap Super)", "omarchy-menu toggle root", { release = true })
-- Alt+Tab with live previews on every screen (the switcher app). Hold Alt, tap Tab, let go of Alt to switch.
o.rebind("ALT + TAB", "Window switcher", "switcher next")
o.rebind("ALT + SHIFT + TAB", "Window switcher (previous)", "switcher prev")

-- Keep the switcher resident, so the first Alt+Tab is instant too.
o.launch_on_start("switcher daemon")
-- Windows-style maximise on floating workspaces, and the Swipes touchpad gestures.
pcall(require, "hypr.winmax")
pcall(require, "hypr.swipes")
