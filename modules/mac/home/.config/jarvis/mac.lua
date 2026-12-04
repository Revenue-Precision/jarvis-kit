-- Your Jarvis settings on this Mac. This file is yours: updates never touch it.
-- After a change: Jarvis menu › Settings › Advanced › Reload Jarvis   (or run: jarvis-mac reload)
-- Everything here is optional: take the "--" off the front of a line to switch it on. What you see after the "--" is
-- how Jarvis is set when the line is left alone. A name Jarvis doesn't know, or a value of the wrong kind, is listed
-- under Check Jarvis in the Jarvis menu (and by jarvis-mac errors), and Jarvis uses its own value for it.
--
-- No editor needed: "jarvis-mac setting list" shows every setting, and "jarvis-mac setting set hud.chips off" changes
-- one (or ask Jarvis: "turn the island details off"). Those choices are kept in mac-settings.json, next to this file.
-- A setting written here wins over them.
--
-- Your own Lua goes in ~/.config/jarvis/mac.d/*.lua: loaded after Jarvis, in name order. A file there can add a
-- jarvis-mac command:  require("jarvis").api.add("hello", function() return "hi" end, "hello: says hi")
return {
  -- The Jarvis modifier, held with every Jarvis key. Control + Option (⌃⌥) unless you change it.
  -- mod = { "ctrl", "alt" },

  -- Keys. "x" = the Jarvis modifier + x;  { shift = true, key = "x" } = the modifier + Shift + x;
  -- { mods = { "cmd", "shift" }, key = "space" } = exactly that;  false = no key for it.
  -- Modifiers are ctrl, alt (Option), shift and cmd. A letter, digit or sign needs at least one (only f1 to f20 can
  -- stand alone), so a key never takes a letter from your typing. Each key you write replaces Jarvis's whole key:
  -- mute = { key = "u" } is ⌃⌥U.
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
  -- hud = { island = true, width = 460, chips = true },

  -- Keys of your own, each running a command (as you, like a line in Terminal). The key is written as above, and is
  -- listed with the Jarvis keys (Jarvis menu › Settings › Keyboard Shortcuts).
  -- commands = {
  --   { key = "k", run = "open -a Slack", label = "Open Slack" },                               -- ⌃⌥K
  --   { mods = { "ctrl", "alt", "shift" }, key = "b", run = "morning-brief", label = "Morning brief" },   -- ⌃⌥⇧B
  -- },

  -- The ring that shows where Jarvis presses or clicks.
  -- ghostCursor = false,

  -- Jarvis notes which app and window you're in (the app's name and the window's title, in
  -- ~/.local/share/jarvis/self/timeline/), for "where was I?" and your weekly report. "auto" = only when the self
  -- module is installed; false stops it; true keeps it on.
  -- timeline = false,

  -- Needs you (⌃⌥N) is a small page with buttons. false shows it as a plain list instead.
  -- tray = { webview = false },

  -- The set-up window opens by itself the first time, and when macOS hasn't allowed Accessibility. false stops that
  -- (it is always in the Jarvis menu: Set Up Jarvis…).
  -- welcome = false,

  -- The first time it loads, Jarvis sets Hammerspoon to open at login, because Jarvis lives there. false leaves
  -- that setting alone.
  -- autoLaunch = false,
}
