-- Your Jarvis settings on this Mac. This file is yours: updates never touch it.
-- After a change: Jarvis menu › Settings › Reload Jarvis   (or run: jarvis-mac reload)
-- Everything here is optional: take the "--" off the front of a line to switch it on. What you see after the "--" is
-- how Jarvis is set when the line is left alone.
return {
  -- The Jarvis modifier, held with every Jarvis key. Control + Option (⌃⌥) unless you change it.
  -- mod = { "ctrl", "alt" },

  -- Keys. "x" = the Jarvis modifier + x;  { shift = true, key = "x" } = the modifier + Shift + x;
  -- { mods = { "cmd", "shift" }, key = "space" } = exactly that;  false = no key for it.
  -- None of these is a key macOS, Rectangle or Magnet uses. The Jarvis menu (Settings › Keyboard Shortcuts) lists the
  -- keys as they are now, and says when one couldn't be set.
  keys = {
    -- talk = "v",                                -- ⌃⌥V   hold to talk
    -- prompt = "h",                              -- ⌃⌥H   type to Jarvis ("Hey Jarvis")
    -- look = "l",                                -- ⌃⌥L   look at this window
    -- tray = "n",                                -- ⌃⌥N   Needs you
    -- stop = ".",                                -- ⌃⌥.   stop talking
    -- mute = { shift = true, key = "m" },        -- ⌃⌥⇧M  mute or unmute
    -- privacy = { shift = true, key = "p" },     -- ⌃⌥⇧P  camera and mic listening off or on
    -- chat = "o",                                -- ⌃⌥O   open Jarvis Chat (no key unless you set one)
  },

  -- Hold one key on its own to talk, as well as ⌃⌥V: "rightalt" (Right Option), "rightcmd", "rightctrl" or "fn".
  -- It starts after a short moment, so typing an accent with that key doesn't start it.
  -- For "fn", also set System Settings › Keyboard › "Press 🌐 key to" to Do Nothing.
  -- holdKey = "rightalt",

  -- ⌃⌥ + arrows snap the window in front (left / right half, up = fill the screen, down = centre).
  -- Leave it off if you use Rectangle or Magnet: they use the same keys.
  -- windows = true,

  -- The island under the notch: switch it off, set its widest size in points, or keep the quiet line
  -- (jobs running, next meeting, focus time) out of it with chips = false.
  -- hud = { island = true, width = 620, chips = true },

  -- The ring that shows where Jarvis presses or clicks.
  -- ghostCursor = false,

  -- The set-up window opens by itself the first time, and when macOS hasn't allowed Accessibility. false stops that
  -- (it is always in the Jarvis menu: Set Up Jarvis…).
  -- welcome = false,

  -- The first time it loads, Jarvis sets Hammerspoon to open at login, because Jarvis lives there. false leaves
  -- that setting alone.
  -- autoLaunch = false,
}
