-- Jarvis for Mac (jarvis-kit, modules/mac). Loaded by one line in ~/.hammerspoon/init.lua:  pcall(require, "jarvis")
--
-- This is the Mac's version of what Hyprland's Lua config and the Omarchy shell plugins do on a laptop:
--   keys.lua     the Jarvis keys (hold to talk, type to Jarvis, look at this, stop, mute, tray)
--   hud.lua      the island under the notch (listening / thinking / speaking) and the optional full-screen rings
--   tray.lua     "Needs you": everything waiting on you, one click each
--   menubar.lua  the Jarvis menu in the menu bar (switches, sessions, jobs, routines, focus, briefs, settings)
--   welcome.lua  the set-up window: what macOS has to allow, and four things to try
--   prompt.lua   the type-to-Jarvis box
--   notify.lua   notifications with buttons
--   api.lua      what `jarvis-mac ...` can do to the computer (windows, apps, buttons, menus, keys, screen)
--   watch.lua    which window you're in (for "where was I?" and task nudges), lock/unlock, the microphone
-- Your own settings and keys live in ~/.config/jarvis/mac.lua (kept across updates). Everything here is plain Lua:
-- change it, or ask Jarvis to, then reload with: jarvis-mac reload   (or Jarvis menu › Settings › Reload Jarvis)
local M = { version = "0.2.0", errors = {}, loaded = {} }
package.loaded["jarvis"] = M

M.home = os.getenv("HOME")
M.bin = M.home .. "/.local/bin/"
M.state = M.home .. "/.local/state/jarvis/"
M.share = M.home .. "/.local/share/jarvis/"
M.config = M.home .. "/.config/jarvis/"
M.dir = M.home .. "/.hammerspoon/jarvis/"

-- hs.ipc lets the `hs` command line (and so jarvis-mac) talk to this Hammerspoon
local ipcOk, ipcWhy = pcall(require, "hs.ipc")
if not ipcOk then table.insert(M.errors, "the command line link (hs.ipc) didn't load, so jarvis-mac can't reach Jarvis: " .. tostring(ipcWhy)) end

M.util = require("jarvis.util")
M.cfg = M.util.loadConfig()
hs.fs.mkdir(M.home .. "/.local/state")
hs.fs.mkdir(M.state)

-- Each part loads on its own: a mistake in one (or an API this Hammerspoon lacks) never takes the rest down.
-- What failed is kept in M.errors; `jarvis doctor` and `jarvis-mac errors` show it.
for _, name in ipairs({ "api", "ax", "cursor", "notify", "reader", "hud", "tray", "prompt", "menubar", "keys", "watch", "welcome" }) do
  local ok, mod = pcall(require, "jarvis." .. name)
  if not ok then
    table.insert(M.errors, name .. ": " .. tostring(mod))
  else
    M[name] = mod
    if type(mod) == "table" and type(mod.start) == "function" then
      local ok2, err = pcall(mod.start)
      if ok2 then M.loaded[name] = true else table.insert(M.errors, name .. " (start): " .. tostring(err)) end
    else
      M.loaded[name] = true
    end
  end
end
-- Jarvis only works while Hammerspoon runs, so the first time it loads it sets Hammerspoon to open at login
-- (autoLaunch = false in mac.lua to leave that alone). Once: if you switch it off afterwards, in Hammerspoon's own
-- settings or under Login Items, it stays off.
pcall(function()
  local mark = M.state .. "autolaunch-set"
  if M.cfg.autoLaunch ~= false and hs.autoLaunch and not M.util.exists(mark) then
    if not hs.autoLaunch() then hs.autoLaunch(true) end
    M.util.write(mark, os.date("%Y-%m-%d") .. "\n")
  end
end)
-- When macOS hasn't let Jarvis control the Mac yet, the set-up window says so and has the button (welcome.lua).
-- Without that window (it is switched off, or didn't load), one plain line instead.
pcall(function()
  if hs.accessibilityState and not hs.accessibilityState() and (M.cfg.welcome == false or not M.loaded.welcome) then
    M.util.say("macOS hasn't allowed Accessibility for Hammerspoon yet. Jarvis menu › Set Up Jarvis…", 8)
  end
end)

if #M.errors > 0 then
  print("Jarvis: some parts didn't load:\n  " .. table.concat(M.errors, "\n  "))
  pcall(M.util.say, (#M.errors == 1 and "One part of Jarvis didn't load." or (#M.errors .. " parts of Jarvis didn't load.")) .. " Jarvis menu › Check Jarvis…", 6)
end
return M
