-- Jarvis keys (jarvis-kit core module)
-- Voice command: hold to talk, release to send it to Claude.
o.bind_hold("SUPER + ALT + V", "Voice command (hold to talk)", "~/.local/bin/voice-command start", "Voice command (send)", "~/.local/bin/voice-command stop")
-- Stop the voice talking + toggle mute.
o.bind("SUPER + SHIFT + M", "Jarvis: mute/unmute voice (stops speech)", "~/.local/bin/say-toggle")
-- Look at the focused window and explain / help.
o.bind("SUPER + SHIFT + J", "Jarvis, look at this", "~/.local/bin/jarvis-look")
-- Type to Jarvis (HUD prompt).
o.bind("SUPER + ALT + J", "Type to Jarvis", "omarchy-shell jarvis-prompt toggle")
-- Stop talking + clear the HUD now.
o.bind("SUPER + PERIOD", "Jarvis: stop / dismiss", "~/.local/bin/jarvis-dismiss")
-- Camera + mic listening off/on (privacy / movie time).
o.bind("SUPER + SHIFT + P", "Jarvis: camera + mic off/on", "~/.local/bin/jarvis-privacy")

-- Jarvis theme (written by jarvis-theme; empty when off)
pcall(require, "hypr.jarvis-theme")
