-- Your Jarvis settings on this Mac. This file is yours: updates never touch it.
-- After a change, reload with:  jarvis-mac reload   (or "Reload Jarvis" in the menu bar)
-- Everything here is optional: take the "--" off a line to switch it on. The defaults are in
-- ~/.hammerspoon/jarvis/util.lua (U.defaults).
return {
  -- The Jarvis modifier. Default: Control + Option.
  -- mod = { "ctrl", "alt" },

  -- Keys. "x" = modifier + x;  { shift = true, key = "x" } = modifier + Shift + x;
  -- { mods = { "cmd", "shift" }, key = "space" } = exactly that;  false = off.
  keys = {
    -- talk = "v",                                -- hold to talk
    -- prompt = "j",                              -- type to Jarvis
    -- look = { shift = true, key = "j" },        -- look at this window
    -- stop = ".",                                -- stop talking
    -- mute = { shift = true, key = "h" },
    -- privacy = { shift = true, key = "p" },     -- camera + mic listening off/on
    -- tray = "n",                                -- Needs you
    -- chat = "c",                                -- open Jarvis (off by default)
  },

  -- Hold one key on its own to talk: "rightalt", "rightcmd", "rightctrl" or "fn".
  -- holdKey = "rightalt",

  -- Control+Option+arrows snap the front window (left / right half, up = maximise, down = centre).
  -- windows = true,

  -- The ring that shows where Jarvis presses or clicks.
  -- ghostCursor = false,

  -- Jarvis starts Hammerspoon at login, because it lives there. false leaves that setting alone.
  -- autoLaunch = false,

  -- The island: its widest size in points, or switch it off.
  -- hud = { island = true, width = 620 },
}
