-- The Jarvis keys. The Jarvis modifier is Control and Option together (⌃⌥) unless you change `mod` in ~/.config/jarvis/mac.lua:
--   ⌃⌥V (hold)  talk: speak, let go            ⌃⌥H   type to Jarvis ("Hey Jarvis")   ⌃⌥L   look at this window
--   ⌃⌥N         Needs you                       ⌃⌥.   stop talking, like ⌘.           ⌃⌥⇧M  mute or unmute
--   ⌃⌥⇧P        camera + mic listening off/on
-- None of these is a key macOS, Rectangle or Magnet uses out of the box. A key that is already taken (by macOS, or by
-- your own Hammerspoon setup) is left alone and listed by `jarvis-mac keys`, the Jarvis menu and jarvis doctor.
-- With windows = true in mac.lua, ⌃⌥ + arrows snap the front window (left / right half, maximise, centre).
local J = require("jarvis")
local U = J.util
local K = { bound = {}, skipped = {} }

local LABELS = { talk = "Hold to talk", prompt = "Type to Jarvis", look = "Look at this window", stop = "Stop talking",
  mute = "Mute or unmute", privacy = "Camera and mic listening off or on", tray = "Needs you", chat = "Open Jarvis Chat" }
local ORDER = { "talk", "prompt", "look", "tray", "stop", "mute", "privacy", "chat" }

-- ------------------------------------------------------------------------------------------------ how keys are written
-- On a Mac a shortcut is written with the modifier signs, in this order: ⌃ ⌥ ⇧ ⌘, then the key.
local MODS = { ctrl = "ctrl", control = "ctrl", ["⌃"] = "ctrl", alt = "alt", option = "alt", opt = "alt", ["⌥"] = "alt",
  shift = "shift", ["⇧"] = "shift", cmd = "cmd", command = "cmd", ["⌘"] = "cmd" }
local SIGN = { ctrl = "⌃", alt = "⌥", shift = "⇧", cmd = "⌘" }
local WORD = { ctrl = "Control", alt = "Option", shift = "Shift", cmd = "Command" }
local SHOWN = { "ctrl", "alt", "shift", "cmd" }
local KEYSIGN = { space = "Space", ["return"] = "↩", enter = "↩", escape = "⎋", tab = "⇥", delete = "⌫",
  left = "←", right = "→", up = "↑", down = "↓" }
local KEYWORD = { ["."] = "Period", [","] = "Comma", ["/"] = "Slash", [";"] = "Semicolon", space = "Space",
  ["return"] = "Return", enter = "Return", escape = "Escape", tab = "Tab", delete = "Delete",
  left = "Left Arrow", right = "Right Arrow", up = "Up Arrow", down = "Down Arrow" }

local function modSet(mods)
  local set = {}
  for _, m in ipairs(mods or {}) do
    local name = MODS[tostring(m):lower()]
    if name then set[name] = true end
  end
  return set
end

-- write(mods, key) → { "⌃", "⌥", "V" }, "⌃⌥V", "Control-Option-V"
function K.write(mods, key)
  local set, signs, words = modSet(mods), {}, {}
  for _, m in ipairs(SHOWN) do
    if set[m] then signs[#signs + 1] = SIGN[m]; words[#words + 1] = WORD[m] end
  end
  key = tostring(key or "")
  local k = key:lower()
  signs[#signs + 1] = KEYSIGN[k] or (#key == 1 and key:upper() or (key:sub(1, 1):upper() .. key:sub(2)))
  words[#words + 1] = KEYWORD[k] or (#key == 1 and key:upper() or (key:sub(1, 1):upper() .. key:sub(2)))
  return signs, table.concat(signs), table.concat(words, "-")
end

-- "v" → Jarvis modifier + v;  { shift = true, key = "m" } → modifier + shift + m;  { mods = {...}, key = "x" } → exactly that
-- → mods (normalised), key; or nil, key, why (a modifier Hammerspoon doesn't know, or a key with no modifier)
local CHANGE = "Choose another key: Jarvis menu › Settings › Advanced › Edit Settings."

-- normMods({ "ctrl", "opt" }) → { "ctrl", "alt" }: Hammerspoon's own names, in the order ⌃⌥⇧⌘, each once. Hammerspoon
-- quietly drops a name it doesn't know (so { "ctrl", "opt" } would be ⌃ alone, and { "hyper" } no modifier at all):
-- here an unknown name is a reason instead, and the key isn't set.
local function normMods(list)
  if type(list) ~= "table" then return nil, 'The modifiers should be a list, like { "ctrl", "alt" }.' end
  local set = {}
  for _, m in ipairs(list) do
    local name = MODS[tostring(m):lower()]
    if not name then return nil, '"' .. tostring(m) .. '" isn\'t a modifier: use ctrl, alt, shift or cmd.' end
    set[name] = true
  end
  local out = {}
  for _, m in ipairs(SHOWN) do if set[m] then out[#out + 1] = m end end
  return out
end
K.normMods = normMods

-- A letter, digit or sign with no modifier would be taken from your typing in every app (typing "v" would start the
-- microphone). Only f1 to f20 may stand alone.
local function bareOK(mods, key)
  if #mods > 0 then return true end
  local name = type(key) == "number" and hs.keycodes.map[key] or key
  local n = tostring(name or ""):lower():match("^f(%d%d?)$")
  return n ~= nil and tonumber(n) >= 1 and tonumber(n) <= 20
end
local function bareWhy(key)
  return '"' .. tostring(key) .. '" on its own would be taken from your typing in every app. Give it a modifier (ctrl, alt, shift or cmd), or use f1 to f20. ' .. CHANGE
end

local function resolve(spec)
  if not spec then return nil end
  local raw, key = {}, nil
  if type(spec) == "string" or type(spec) == "number" then
    for _, m in ipairs(J.cfg.mod or {}) do raw[#raw + 1] = m end; key = spec
  elseif type(spec) == "table" then
    if spec.mods then raw = spec.mods else
      for _, m in ipairs(J.cfg.mod or {}) do raw[#raw + 1] = m end
      if spec.shift then raw[#raw + 1] = "shift" end
    end
    key = spec.key
  end
  if not key then return nil end
  local mods, why = normMods(raw)
  if not mods then return nil, key, why .. " " .. CHANGE end
  if not bareOK(mods, key) then return nil, key, bareWhy(key) end
  return mods, key
end
K.resolve = resolve

-- ------------------------------------------------------------------------------------------------ who else has the key
-- Hammerspoon's own name for a combination (what hs.hotkey.getHotkeys() lists), built the way Hammerspoon builds it:
-- the signs in the order ⌘⌃⌥⇧ (one ✧ when it is all four, the "Hyper" key), then the key's name in capitals.
local function hsName(mods, key)
  local set, out, n = modSet(mods), "", 0
  for _, m in ipairs({ "cmd", "ctrl", "alt", "shift" }) do if set[m] then out = out .. SIGN[m]; n = n + 1 end end
  if n == 4 then out = "✧" end
  local code = type(key) == "number" and key or hs.keycodes.map[tostring(key):lower()]
  local name = code and hs.keycodes.map[code]
  return out .. ((type(name) == "string" and name:upper()) or (code and ("[#" .. tostring(code) .. "]")) or tostring(key):upper())
end

local function ownedByYou(mods, key)   -- a hotkey your own ~/.hammerspoon/init.lua made before Jarvis loaded
  local ok, list = pcall(hs.hotkey.getHotkeys)
  if not ok or type(list) ~= "table" then return false end
  local name = hsName(mods, key)
  for _, h in ipairs(list) do if h.idx == name then return true end end
  return false
end

-- Rectangle and Magnet both come with ⌃⌥ + these keys. Jarvis's own keys avoid them; this only speaks up when a key
-- you chose in mac.lua (or windows = true) lands on one while the app is installed.
local TILERS = { { id = "com.knollsoft.Rectangle", name = "Rectangle" }, { id = "com.knollsoft.Hookshot", name = "Rectangle Pro" },
  { id = "com.crowdcafe.windowmagnet", name = "Magnet" } }
local TILER_KEYS = { left = true, right = true, up = true, down = true, u = true, i = true, j = true, k = true, d = true,
  f = true, g = true, e = true, t = true, c = true, ["return"] = true, delete = true }
local function tiler(mods, key)
  local set = modSet(mods)
  if not (set.ctrl and set.alt) or set.cmd or set.shift or not TILER_KEYS[tostring(key):lower()] then return nil end
  for _, app in ipairs(TILERS) do
    local ok, path = pcall(hs.application.pathForBundleID, app.id)
    if ok and path and path ~= "" then return app.name end
  end
  return nil
end

-- set(entry, mods, key, pressed, released): make the key Jarvis's, or say why not.
-- Your own Hammerspoon keys come first (Jarvis would take them over without a word). Whether macOS lets the key go is
-- asked with hs.hotkey.assignable, which tries it; the list of system shortcuts alone is not a reliable guide.
local function set(entry, mods, key, pressed, released)
  if type(key) ~= "number" and hs.keycodes.map[tostring(key):lower()] == nil then
    entry.why = '"' .. tostring(key) .. '" isn\'t a key name Jarvis knows. Use a letter, a digit, space, return or f1 to f12. ' .. CHANGE
  elseif ownedByYou(mods, key) then
    entry.why = "Your own Hammerspoon setup already uses " .. entry.keys .. ". " .. CHANGE
  else
    local asked, can = pcall(hs.hotkey.assignable, mods, key)
    if asked and can == false then
      entry.why = "macOS already uses " .. entry.keys .. ". Turn that off in System Settings › Keyboard › Keyboard Shortcuts, or choose another key: Jarvis menu › Settings › Advanced › Edit Settings."
    else
      local ok, hk = pcall(hs.hotkey.bind, mods, key, pressed, released)
      if ok and hk then
        entry.hotkey = hk
        entry.combo = hsName(mods, key)     -- "⌃⌥V" the way Hammerspoon names it: how two settings are found to clash
        entry.shared = tiler(mods, key)     -- "Rectangle": both would answer the key
        K.bound[#K.bound + 1] = entry
        return true
      end
      entry.why = "Another app already uses " .. entry.keys .. ". " .. CHANGE
    end
  end
  K.skipped[#K.skipped + 1] = entry
  return false
end

-- bindSpec(name, label, spec, pressed, released): a key as the settings write it ("v", { shift = true, key = "m" }, ...)
local function bindSpec(name, label, spec, pressed, released)
  local mods, key, why = resolve(spec)
  if not key then return end
  local shown = key
  if type(key) == "number" then   -- a key code: show the key it is on this keyboard
    local known = hs.keycodes.map[key]
    shown = type(known) == "string" and known or ("key " .. key)
  end
  local signs, text, spoken = K.write(mods or (type(spec) == "table" and spec.mods) or J.cfg.mod, shown)
  local entry = { name = name, keys = text, spoken = spoken, signs = signs, label = label }
  if why then entry.why = why; K.skipped[#K.skipped + 1] = entry; return false end
  return set(entry, mods, key, pressed, released), entry
end
local function bind(name, pressed, released)
  return bindSpec(name, LABELS[name] or name, J.cfg.keys[name], pressed, released)
end

-- ------------------------------------------------------------------------------------------------ what's set
local function find(name)
  for _, b in ipairs(K.bound) do if b.name == name then return b end end
  return nil
end

-- shown(name) → { signs = { "⌃", "⌥", "V" }, text = "⌃⌥V", spoken = "Control-Option-V" } for a key that is set, else nil
function K.shown(name)
  local b = find(name)
  if not b then return nil end
  return { signs = U.list({ table.unpack(b.signs) }), text = b.keys, spoken = b.spoken }
end
function K.text(name) local b = find(name); return b and b.keys or nil end

function K.describe()
  local out = { bound = U.list({}), skipped = U.list({}), hold = J.cfg.holdKey or false }
  for _, b in ipairs(K.bound) do
    out.bound[#out.bound + 1] = { name = b.name, keys = b.keys, spoken = b.spoken, label = b.label, shared = b.shared or U.null }
  end
  for _, s in ipairs(K.skipped) do
    out.skipped[#out.skipped + 1] = { name = s.name, keys = s.keys, spoken = s.spoken, label = s.label, why = s.why }
  end
  return out
end

-- list(): the keys in the order people meet them, for the menu and the set-up window
function K.list()
  local out = {}
  for _, name in ipairs(ORDER) do
    local b = find(name)
    if b then out[#out + 1] = b end
  end
  for _, b in ipairs(K.bound) do
    if not LABELS[b.name] then out[#out + 1] = b end   -- the window keys
  end
  return out
end

-- ------------------------------------------------------------------------------------------------ talking
-- `voice-command stop` looks for the recording that `voice-command start` began. Each is its own script, so a very
-- short press could let stop get there first: it would find nothing, and the recording would then start with nothing
-- left to end it. So stop is held back until start has come back.
local talking, starting, stopWanted, dismissWanted, press = false, false, false, false, 0
local function doStop()
  U.run("voice-command", { "stop" }, function()
    -- voice-command stop only comes back when it has dealt with what was said. If the island still says "Listening…"
    -- then nothing was being recorded: the microphone isn't allowed, or the recorder (sox) didn't start. Say so,
    -- rather than leave "Listening…" up with nothing happening.
    if talking then return end   -- the keys are down again: that is a new recording
    local st = U.readJSON(J.state .. "hud.json") or {}
    if st.state == "listening" then
      U.run("jarvis-hud", { "idle" }, function()
        if J.hud then J.hud.readState() end   -- now, not when the file watcher gets round to it
        U.say("Jarvis couldn't record that. Is the microphone allowed? Jarvis menu › Set Up Jarvis…", 7)
      end)
    end
  end)
end

local function stopTalkTap()
  if K.talkTap then
    pcall(function() K.talkTap:stop() end)
    K.talkTap = nil
  end
  if K.talkSafetyTimer then
    pcall(function() K.talkSafetyTimer:stop() end)
    K.talkSafetyTimer = nil
  end
end

local function talkStop()
  if not talking then return end
  talking = false
  stopTalkTap()
  if starting then   -- start hasn't come back yet: stop as soon as it has (or after 3 s, if it never does)
    stopWanted = true
    local mine = press
    U.after(3, function() if stopWanted and mine == press then stopWanted, starting = false, false; doStop() end end)
    return
  end
  doStop()
end

local function talkCancel()   -- it was typing or a shortcut, not talking: throw the recording away
  talking = false
  stopTalkTap()
  if not starting then U.run("jarvis-dismiss"); return end
  dismissWanted = true           -- as with stop: once start has come back, or after 3 s if it never does
  local mine = press
  U.after(3, function() if dismissWanted and mine == press then dismissWanted, starting = false, false; U.run("jarvis-dismiss") end end)
end

-- On macOS, Carbon HotKey callbacks (hs.hotkey.bind) fail to send the release event if the user releases a
-- modifier key (Control / Option) before or simultaneously with the main key (V). startTalkTap watches for
-- modifier release (flagsChanged) and key release (keyUp) so talkStop is reliably invoked when letting go.
local function startTalkTap()
  stopTalkTap()
  local types = hs.eventtap and hs.eventtap.event and hs.eventtap.event.types
  if not types or not types.flagsChanged then return end
  local mods, key = resolve(J.cfg.keys.talk)
  local reqMods = modSet(mods)
  local vCode = type(key) == "number" and key or (hs.keycodes and hs.keycodes.map and hs.keycodes.map[tostring(key or ""):lower()])
  local evTypes = { types.flagsChanged }
  if types.keyUp then evTypes[#evTypes + 1] = types.keyUp end
  local ok, tap = pcall(hs.eventtap.new, evTypes, function(e)
    if not talking then return false end
    pcall(function()
      local t = e:getType()
      if types.keyUp and t == types.keyUp and vCode and e:getKeyCode() == vCode then
        talkStop()
      elseif t == types.flagsChanged then
        local flags = e:getFlags()
        for m, _ in pairs(reqMods) do
          if not flags[m] then
            talkStop()
            return
          end
        end
      end
    end)
    return false
  end)
  if ok and tap then
    K.talkTap = tap
    pcall(function() tap:start() end)
  end
  -- Safety timeout: never leave recording open indefinitely if events are dropped
  K.talkSafetyTimer = U.after(45, function() if talking then talkStop() end end)
end

local function talkStart()
  if talking then
    -- A new press arrived while still talking: previous release was dropped. Stop and heal.
    talkStop()
    return
  end
  press = press + 1
  local mine = press
  talking, starting, stopWanted, dismissWanted = true, true, false, false
  startTalkTap()
  -- say so at once: people start speaking the moment the key is down, before the script has had time to report
  if J.hud and J.hud.show then J.hud.show("listening") end
  local started = U.run("voice-command", { "start" }, function(code)
    if mine ~= press then return end   -- the keys have been pressed again since: that press decides
    starting = false
    if code ~= 0 and J.hud then J.hud.readState() end   -- it didn't start: show what is really going on
    if dismissWanted then dismissWanted, stopWanted = false, false; U.run("jarvis-dismiss")
    elseif stopWanted then stopWanted = false; doStop() end
  end)
  if not started then
    starting, talking = false, false
    stopTalkTap()
    if J.hud then J.hud.readState() end
  end
end

-- Hold one key on its own to talk (holdKey = "rightalt" | "rightcmd" | "rightctrl" | "fn" in mac.lua).
-- It starts once the key has been down for a moment with nothing else pressed, so Option-E for an accent or a
-- shortcut that uses the key never starts the microphone. The right-hand key is told from the left-hand one by the
-- keyboard's own per-side bits, so holding Left Option at the same time doesn't confuse it.
local HOLD = { rightalt = { "Right Option", "deviceRightAlternate" }, rightcmd = { "Right Command", "deviceRightCommand" },
  rightctrl = { "Right Control", "deviceRightControl" }, fn = { "fn", "secondaryFn" } }
local ARM = 0.22
local function holdCancel(wasTyping)
  if K.holdArm then K.holdArm:stop(); K.holdArm = nil end
  if K.holdActive then
    K.holdActive = false
    if wasTyping then talkCancel() else talkStop() end
  end
end
local function holdKey(which)
  local spec = HOLD[which]
  local entry = { name = "hold", keys = spec and spec[1] or tostring(which), spoken = spec and spec[1] or tostring(which), signs = {}, label = "Hold to talk" }
  local code = spec and hs.keycodes.map[which]
  local mask = spec and hs.eventtap.event.rawFlagMasks and hs.eventtap.event.rawFlagMasks[spec[2]]
  if not code or not mask then
    entry.why = '"' .. tostring(which) .. '" can\'t be the hold key. Use "rightalt", "rightcmd", "rightctrl" or "fn": Jarvis menu › Settings › Advanced › Edit Settings.'
    K.skipped[#K.skipped + 1] = entry; return
  end
  local types = hs.eventtap.event.types
  K.holdTap = hs.eventtap.new({ types.flagsChanged, types.keyDown }, function(e)
    -- a tap whose function fails swallows the key: nothing in here may raise
    local ok = pcall(function()
      if e:getType() == types.keyDown then holdCancel(true); return end        -- it was typing or a shortcut, not talking
      if e:getKeyCode() ~= code then
        if K.holdArm or K.holdActive then holdCancel(true) end                 -- another modifier joined in
        return
      end
      local down = (e:rawFlags() & mask) ~= 0
      if down then
        if not K.holdArm and not K.holdActive then
          K.holdArm = hs.timer.doAfter(ARM, function() K.holdArm = nil; K.holdActive = true; talkStart() end)
        end
      else
        holdCancel(false)
      end
    end)
    if not ok then K.holdArm = nil; K.holdActive = false end
    return false
  end)
  K.holdTap:start()
  K.holdName = spec[1]
  -- macOS only lets a key tap run once Accessibility is allowed (welcome.lua restarts Hammerspoon when it is)
  local asked, on = pcall(function() return K.holdTap:isEnabled() end)
  if asked and on == false then
    entry.why = "It starts once macOS allows Accessibility: Jarvis menu › Set Up Jarvis…"; K.skipped[#K.skipped + 1] = entry
  end
end

local function snap(where) return function() if J.api then J.api.call("tile", { where }) end end end
local SNAP_LABEL = { left = "Window to the left half", right = "Window to the right half", max = "Window fills the screen", center = "Window to the centre" }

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
  if J.cfg.windows then   -- the Jarvis modifier + an arrow, checked like every other key
    for _, pair in ipairs({ { "left", "left" }, { "right", "right" }, { "up", "max" }, { "down", "center" } }) do
      local key, where = pair[1], pair[2]
      bindSpec("window-" .. where, SNAP_LABEL[where], key, snap(where))
    end
  end
  -- Your own keys (commands = { { key = "k", run = "open -a Slack", label = "Slack" } } in mac.lua). A key is written as
  -- the others are: key alone = the Jarvis modifier + it; shift = true adds Shift; mods = { ... } sets them exactly.
  -- The command runs as you, with /bin/sh, like a line in Terminal; its output goes nowhere.
  for i, c in ipairs(J.cfg.commands or {}) do
    local name, label = "command-" .. i, U.trim(type(c.label) == "string" and c.label or (type(c.run) == "string" and c.run or ""))
    if label == "" then label = "Your command " .. i end
    if type(c.run) ~= "string" or U.trim(c.run) == "" or c.key == nil then
      local signs, text, spoken = K.write(c.mods or J.cfg.mod, c.key or "?")
      K.skipped[#K.skipped + 1] = { name = name, keys = text, spoken = spoken, signs = signs, label = label,
        why = 'Each of your commands needs a key and something to run, like { key = "k", run = "open -a Slack" }. Jarvis menu › Settings › Advanced › Edit Settings.' }
    else
      local run = c.run
      local ok, entry = bindSpec(name, label, c, function() U.run("/bin/sh", { "-c", run }) end)
      if ok and entry then entry.run = run end
    end
  end
end

-- stop(): let go of every Jarvis key (and the hold key), so start() can set them again with new settings
function K.stop()
  for _, b in ipairs(K.bound) do if b.hotkey then pcall(function() b.hotkey:delete() end) end end
  if K.holdTap then pcall(function() K.holdTap:stop() end) end
  if K.holdArm then K.holdArm:stop() end
  stopTalkTap()
  K.bound, K.skipped, K.holdTap, K.holdName, K.holdArm, K.holdActive = {}, {}, nil, nil, nil, false
end
-- combo(spec) → Hammerspoon's name for the key a setting would give ("⌃⌥J"), or nil and why it can't be a key
function K.combo(spec)
  local mods, key, why = resolve(spec)
  if not mods then return nil, why end
  return hsName(mods, key)
end
-- restart(): the keys again, as the settings are now (jarvis-mac setting set keys.talk f5 uses it: no reload needed)
function K.restart() K.stop(); K.start(); return K.describe() end

-- parse("cmd+shift+space" | "f5" | "v" | "off") → a key as the settings write it, or nil and why. A letter on its own
-- means the Jarvis modifier + that letter, as in mac.lua; f1 to f20 on their own are just that key; "off" means no key.
function K.parse(text)
  text = U.trim(text):lower()
  if text == "" then return nil, "Say which key, like f5, v (the Jarvis modifier + V) or cmd+shift+space." end
  if text == "off" or text == "none" or text == "false" then return false end
  local parts = {}
  for p in (text .. "+"):gmatch("(.-)%+") do parts[#parts + 1] = U.trim(p) end
  if text:sub(-1) == "+" then parts[#parts] = nil; parts[#parts] = "+" end   -- "ctrl++" is ctrl and the + key
  local key = table.remove(parts)
  if not key or key == "" then return nil, "Say which key, like f5 or cmd+shift+space." end
  if hs.keycodes.map[key] == nil then return nil, '"' .. key .. '" isn\'t a key name Jarvis knows. Use a letter, a digit, space, return or f1 to f20.' end
  local spec = key
  if #parts == 0 and key:match("^f%d%d?$") then spec = { mods = U.list({}), key = key } end   -- f5 is F5 alone, as people mean it
  if #parts > 0 then
    local mods, why = normMods(parts)
    if not mods then return nil, why end
    spec = { mods = mods, key = key }
  end
  local mods, _, why = resolve(spec)
  if not mods then return nil, (why:gsub(" " .. CHANGE:gsub("%p", "%%%0") .. "$", "")) end
  return spec
end

return K
