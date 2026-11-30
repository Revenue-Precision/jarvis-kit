-- The Jarvis keys. The Jarvis modifier is Control+Option (⌃⌥) unless you change `mod` in ~/.config/jarvis/mac.lua:
--   ⌃⌥V (hold)  talk: speak, let go            ⌃⌥J   type to Jarvis          ⌃⌥⇧J  look at this window
--   ⌃⌥.         stop talking / dismiss          ⌃⌥⇧H  mute or unmute          ⌃⌥⇧P  camera + mic listening off/on
--   ⌃⌥N         Needs you
-- A key macOS or another app already owns is left alone and listed by `jarvis-mac keys` (and jarvis doctor).
-- With windows = true in mac.lua, ⌃⌥ + arrows snap the front window (left / right half, maximise, centre).
local J = require("jarvis")
local U = J.util
local K = { bound = {}, skipped = {} }

local LABELS = { talk = "Hold to talk", prompt = "Type to Jarvis", look = "Look at this", stop = "Stop talking / dismiss",
  mute = "Mute / unmute", privacy = "Camera + mic listening off/on", tray = "Needs you", chat = "Open Jarvis" }

-- "v" → Jarvis modifier + v;  { shift = true, key = "j" } → modifier + shift + j;  { mods = {...}, key = "x" } → exactly that
local function resolve(spec)
  if not spec then return nil end
  local mods, key = {}, nil
  if type(spec) == "string" then
    for _, m in ipairs(J.cfg.mod) do mods[#mods + 1] = m end; key = spec
  elseif type(spec) == "table" then
    if spec.mods then mods = spec.mods else
      for _, m in ipairs(J.cfg.mod) do mods[#mods + 1] = m end
      if spec.shift then mods[#mods + 1] = "shift" end
    end
    key = spec.key
  end
  if not key then return nil end
  return mods, key
end

local function bind(name, pressed, released)
  local mods, key = resolve(J.cfg.keys[name])
  if not key then return end
  local combo = table.concat(mods, "+") .. "+" .. key
  local taken = hs.hotkey.systemAssigned and hs.hotkey.systemAssigned(mods, key)
  if taken and taken.enabled ~= false then
    K.skipped[#K.skipped + 1] = { name = name, keys = combo, why = "macOS already uses it" }; return
  end
  local ok, hk = pcall(hs.hotkey.bind, mods, key, pressed, released)
  if ok and hk then K.bound[#K.bound + 1] = { name = name, keys = combo, label = LABELS[name] or name, hotkey = hk }
  else K.skipped[#K.skipped + 1] = { name = name, keys = combo, why = tostring(hk or "couldn't bind") } end
end

function K.describe()
  local out = { bound = U.list({}), skipped = U.list({}) }
  for _, b in ipairs(K.bound) do out.bound[#out.bound + 1] = { name = b.name, keys = b.keys, label = b.label } end
  for _, s in ipairs(K.skipped) do out.skipped[#out.skipped + 1] = s end
  return out
end

local talking = false
local function talkStart() if not talking then talking = true; U.run("voice-command", { "start" }) end end
local function talkStop() if talking then talking = false; U.run("voice-command", { "stop" }) end end

-- Hold one key on its own to talk (holdKey = "rightalt" | "rightcmd" | "rightctrl" | "fn" in mac.lua)
local HOLD = { rightalt = 61, rightcmd = 54, rightctrl = 62, fn = 63 }
local function holdKey(which)
  local code = HOLD[which]; if not code then return end
  K.holdTap = hs.eventtap.new({ hs.eventtap.event.types.flagsChanged, hs.eventtap.event.types.keyDown }, function(e)
    if e:getType() == hs.eventtap.event.types.keyDown then
      if talking and K.holdActive then K.holdActive = false; talking = false; U.run("jarvis-dismiss") end   -- it was a shortcut, not talking
      return false
    end
    if e:getKeyCode() ~= code then return false end
    local f = e:getFlags()
    local down = (which == "rightalt" and f.alt) or (which == "rightcmd" and f.cmd) or (which == "rightctrl" and f.ctrl) or (which == "fn" and f.fn)
    if down then K.holdActive = true; talkStart() elseif K.holdActive then K.holdActive = false; talkStop() end
    return false
  end)
  K.holdTap:start()
end

local function snap(where) return function() if J.api then J.api.call("tile", { where }) end end end

function K.start()
  bind("talk", talkStart, talkStop)
  bind("prompt", function() if J.prompt then J.prompt.toggle() end end)
  bind("look", function() U.run("jarvis-look") end)
  bind("stop", function() U.run("jarvis-dismiss") end)
  bind("mute", function() U.run("say-toggle") end)
  bind("privacy", function() U.run("jarvis-privacy") end)
  bind("tray", function() if J.tray then J.tray.toggle() end end)
  bind("chat", function() U.run("jarvis") end)
  if J.cfg.holdKey then holdKey(J.cfg.holdKey) end
  if J.cfg.windows then
    for key, where in pairs({ left = "left", right = "right", up = "max", down = "center" }) do
      local ok, hk = pcall(hs.hotkey.bind, J.cfg.mod, key, snap(where))
      if ok and hk then K.bound[#K.bound + 1] = { name = "window-" .. where, keys = table.concat(J.cfg.mod, "+") .. "+" .. key, label = "Window: " .. where, hotkey = hk } end
    end
  end
end

return K
