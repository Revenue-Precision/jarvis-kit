-- Jarvis keys (jarvis-kit core module)
-- Voice command: hold to talk, release to send it to Claude.
o.bind_hold("SUPER + ALT + V", "Voice command (hold to talk)", "~/.local/bin/voice-command start", "Voice command (send)", "~/.local/bin/voice-command stop")
-- Mute on/off (H = hush; SUPER+SHIFT+M is Omarchy's Music key). Saying "mute" / "talk to me" works too.
o.bind("SUPER + SHIFT + H", "Jarvis: mute/unmute voice (stops speech; H = hush)", "~/.local/bin/say-toggle")
-- Look at the focused window and explain / help.
o.bind("SUPER + SHIFT + J", "Jarvis, look at this", "~/.local/bin/jarvis-look")
-- Type to Jarvis (HUD prompt).
o.bind("SUPER + ALT + J", "Type to Jarvis", "omarchy-shell jarvis-prompt toggle")
-- The Jarvis mute key: stop talking + clear the HUD now (SUPER + .). Free on stock Omarchy: its emoji picker is
-- SUPER+CTRL+E, and SUPER+PERIOD only appears there as a commented-out example in bindings.lua.
o.bind("SUPER + PERIOD", "Jarvis: stop / dismiss (the mute key)", "~/.local/bin/jarvis-dismiss")
-- Camera + mic listening off/on (privacy / movie time).
o.bind("SUPER + SHIFT + P", "Jarvis: camera + mic off/on", "~/.local/bin/jarvis-privacy")

-- Jarvis theme (written by jarvis-theme; empty when off)
pcall(require, "hypr.jarvis-theme")
