-- Jarvis for Mac (jarvis-kit, modules/mac). Loaded by one line in ~/.hammerspoon/init.lua:  pcall(require, "jarvis")
--
-- This is the Mac's version of what Hyprland's Lua config and the Omarchy shell plugins do on a laptop:
--   keys.lua     the Jarvis keys (hold to talk, type to Jarvis, look at this, stop, mute, tray)
--   hud.lua      the island under the notch (listening / thinking / speaking) and the optional full overlay
--   tray.lua     "Needs you": everything waiting on you, one click each
--   menubar.lua  the Jarvis menu in the menu bar (switches, sessions, jobs, routines, focus, briefs)
--   prompt.lua   the type-to-Jarvis box
--   notify.lua   notifications with buttons
--   api.lua      what `jarvis-mac ...` can do to the computer (windows, apps, buttons, menus, keys, screen)
--   watch.lua    which window you're in (for "where was I?" and task nudges), lock/unlock, the microphone
-- Your own settings and keys live in ~/.config/jarvis/mac.lua (kept across updates). Everything here is plain Lua:
-- change it, or ask Jarvis to, then reload with: jarvis-mac reload
local M = { version = "0.1.0", errors = {}, loaded = {} }
package.loaded["jarvis"] = M

M.home = os.getenv("HOME")
M.bin = M.home .. "/.local/bin/"
M.state = M.home .. "/.local/state/jarvis/"
M.share = M.home .. "/.local/share/jarvis/"
M.config = M.home .. "/.config/jarvis/"
M.dir = M.home .. "/.hammerspoon/jarvis/"

pcall(require, "hs.ipc")   -- lets the `hs` command line (and so jarvis-mac) talk to this Hammerspoon

M.util = require("jarvis.util")
M.cfg = M.util.loadConfig()
hs.fs.mkdir(M.home .. "/.local/state")
hs.fs.mkdir(M.state)

-- Each part loads on its own: a mistake in one (or an API this Hammerspoon lacks) never takes the rest down.
-- What failed is kept in M.errors; `jarvis doctor` and `jarvis-mac errors` show it.
for _, name in ipairs({ "api", "ax", "cursor", "notify", "reader", "hud", "tray", "prompt", "menubar", "keys", "watch" }) do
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
-- Jarvis only works while Hammerspoon runs, so it starts at login (autoLaunch = false in mac.lua to leave that alone),
-- and it says once, plainly, when macOS hasn't let it control the Mac yet.
pcall(function()
  if M.cfg.autoLaunch ~= false and hs.autoLaunch and not hs.autoLaunch() then hs.autoLaunch(true) end
end)
pcall(function()
  if hs.accessibilityState and not hs.accessibilityState() then
    hs.accessibilityState(true)   -- brings up macOS's own prompt
    if hs.alert then hs.alert.show("Jarvis needs Accessibility: System Settings › Privacy & Security › Accessibility › Hammerspoon", 8) end
  end
end)

if #M.errors > 0 then
  print("Jarvis: some parts didn't load:\n  " .. table.concat(M.errors, "\n  "))
  if hs.alert then hs.alert.show("Jarvis: " .. #M.errors .. " part(s) didn't load. Run: jarvis doctor", 4) end
end
return M
