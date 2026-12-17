-- Jarvis's settings without an editor: `jarvis-mac setting ...` (the voice, the Jarvis menu and you can all use it).
--   jarvis-mac setting list                 every setting: its value, the default, where the value comes from, what it does
--   jarvis-mac setting get <name>           one value
--   jarvis-mac setting set <name> <value>   e.g. setting set keys.talk f5 · hud.chips off · holdKey rightalt · voice Daniel
--   jarvis-mac setting reset <name|all>     back to Jarvis's own value
--   jarvis-mac setting voices               the Mac voices this Mac has
-- What is chosen here is kept in ~/.config/jarvis/mac-settings.json. ~/.config/jarvis/mac.lua is your own file and wins:
-- a setting it sets is changed there, never here (the answer says so). A change applies at once where it can (keys,
-- the island, the click ring); otherwise Jarvis restarts itself in Hammerspoon, and the answer says that too.
local J = require("jarvis")
local U = J.util
local S = { BY = {}, LIST = {} }

local function fail(msg) error({ jarvis = msg }, 0) end
local function add(t) S.LIST[#S.LIST + 1] = t; S.BY[t.name] = t end

-- kind: what the value is · apply: how it takes effect (keys | hud | now | reload) · store: where it lives (cfg = J.cfg,
-- laid over by mac.lua; json = mac-settings.json only, read by a script; voice = ~/.config/say/mac-voice; saver = jarvis-ctl)
local KEYNAMES = { { "talk", "Hold to talk" }, { "prompt", "Type to Jarvis" }, { "look", "Look at this window" },
  { "tray", "Needs you" }, { "stop", "Stop talking" }, { "mute", "Mute or unmute" },
  { "privacy", "Camera and mic listening off or on" }, { "chat", "Open Jarvis Chat" } }
for _, k in ipairs(KEYNAMES) do
  add({ name = "keys." .. k[1], kind = "key", apply = "keys", store = "cfg", label = k[2],
    what = k[2] .. ": a key such as f5, j (the Jarvis modifier + J) or cmd+shift+space; off = no key" })
end
add({ name = "holdKey", kind = "hold", apply = "keys", store = "cfg", label = "Hold a Key to Talk",
  what = "Hold one key on its own to talk: rightalt (Right Option), rightcmd, rightctrl, fn, or off" })
add({ name = "windows", kind = "bool", apply = "keys", store = "cfg", label = "Window Snapping",
  what = "The Jarvis modifier + arrows snap the window in front (left or right half, fill, centre). Rectangle and Magnet use the same keys" })
add({ name = "hud.island", kind = "bool", apply = "hud", store = "cfg", label = "Island",
  what = "The island under the notch (listening, thinking, speaking)" })
add({ name = "hud.chips", kind = "bool", apply = "hud", store = "cfg", label = "Island Details",
  what = "The quiet line in the island: jobs running, next meeting, focus time" })
add({ name = "hud.wings", kind = "tri", apply = "hud", store = "cfg", label = "Island Beside the Notch",
  what = "On a notch, the quiet island spreads across the menu bar either side of it: on (always), auto (only while no menu or icon is there) or off (always under the notch)" })
add({ name = "hud.menu", kind = "bool", apply = "hud", store = "cfg", label = "Jarvis Menu in the Island",
  what = "A J in the island, next to what needs you, that opens the Jarvis menu. For when the menu bar is full and macOS hides the Jarvis icon. Keeps the island out" })
add({ name = "hud.width", kind = "number", min = 300, max = 1200, apply = "hud", store = "cfg", label = "Island Width",
  what = "The island's widest size, in points (300 to 1200)" })
add({ name = "ghostCursor", kind = "bool", apply = "now", store = "cfg", label = "Show Where Jarvis Clicks",
  what = "A ring where Jarvis presses or clicks" })
add({ name = "welcome", kind = "bool", apply = "now", store = "cfg", label = "Open Set-Up by Itself",
  what = "Open the set-up window by itself when macOS hasn't allowed something Jarvis needs" })
add({ name = "timeline", kind = "tri", apply = "reload", store = "cfg", label = "Remember Which Window I'm In",
  what = "Note which app and window you're in, for \"where was I?\" and the weekly report: auto (only with the self module), on or off" })
add({ name = "tray.webview", kind = "bool", apply = "reload", store = "cfg", label = "Needs You as a Page",
  what = "Needs you as a page with buttons; off shows a plain list" })
add({ name = "voice", kind = "voice", apply = "now", store = "voice", label = "Mac Voice",
  what = "The Mac voice Jarvis speaks with until its own voice is downloaded (setting voices lists them); default = the Mac's own" })
add({ name = "focus.minutes", kind = "number", min = 5, max = 240, apply = "now", store = "json", label = "Focus Length",
  what = "How long focus mode lasts when you don't say (5 to 240 minutes)" })
add({ name = "focus.music", kind = "text", apply = "now", store = "json", label = "Focus Music",
  what = "What focus mode plays when nothing is playing (a search, like rain sounds); off = no music" })
add({ name = "saver", kind = "bool", apply = "now", store = "saver", label = "Pause Gestures on Battery",
  what = "Hand gestures pause while the Mac is on battery (needs the battery saver, jarvis-power)" })

local FOCUS_MUSIC = "lofi hip hop beats to focus"
local function voiceFile() return J.home .. "/.config/say/mac-voice" end
local function saverFile() return J.config .. "battery-saver" end

-- the Mac voices, by the name `say -v` takes ("Daniel"), from macOS's own list
function S.voices()
  if S.voiceList then return S.voiceList end
  local out, seen = {}, {}
  local ok, ids = pcall(hs.speech.availableVoices, true)
  for _, id in ipairs((ok and type(ids) == "table") and ids or {}) do
    local ok2, a = pcall(hs.speech.attributesForVoice, id)
    local name = ok2 and type(a) == "table" and a.VoiceName or nil
    if type(name) == "string" and name ~= "" and not seen[name] then seen[name] = true; out[#out + 1] = name end
  end
  table.sort(out)
  S.voiceList = out
  return out
end

-- ------------------------------------------------------------------------------------------------ reading
local function defaultOf(s)
  if s.store == "cfg" then return U.getPath(U.defaults, s.name) end
  if s.name == "voice" then return "default" end
  if s.name == "focus.minutes" then return 60 end
  if s.name == "focus.music" then return FOCUS_MUSIC end
  if s.name == "saver" then return false end
end
local ENV = { voice = "JARVIS_MAC_VOICE", ["focus.minutes"] = "JARVIS_FOCUS_MINUTES", ["focus.music"] = "JARVIS_FOCUS_MUSIC" }
-- valueOf(s) → the value now, and where it comes from: "mac.lua", "settings" (mac-settings.json), "kit.env" or "default"
local function valueOf(s)
  if s.store == "cfg" then
    if U.getPath(U.user or {}, s.name) ~= nil then return U.getPath(J.cfg, s.name), "mac.lua" end
    if (U.saved or {})[s.name] ~= nil then return U.getPath(J.cfg, s.name), "settings" end
    return U.getPath(J.cfg, s.name), "default"
  end
  if s.store == "saver" then
    local on = U.exists(saverFile())
    return on, on and "settings" or "default"
  end
  local v, from
  if s.store == "voice" then
    v = U.trim((U.read(voiceFile()) or ""):match("^[^\n]*"))
    if v ~= "" then from = "settings" end
  else
    local saved = U.readJSON(U.settingsFile()) or {}
    if saved[s.name] ~= nil then v, from = saved[s.name], "settings" end
  end
  if not from then
    local e = U.kitEnv()[ENV[s.name] or ""]
    if e and e ~= "" then v, from = (s.kind == "number" and tonumber(e) or e), "kit.env" end
  end
  if not from then v, from = defaultOf(s), "default" end
  return v, from
end

-- how a key setting reads: "⌃⌥V", or "off"
local function shownKey(s, v)
  if v == false or v == nil then return "off" end
  local K = J.keys
  if not K then return nil end
  local mods, key = K.resolve(v)
  if not mods then return nil end
  local _, text = K.write(mods, type(key) == "number" and (hs.keycodes.map[key] or key) or key)
  return text
end
local function shown(s, v)
  if s.kind == "key" then return shownKey(s, v) end
  if s.kind == "bool" then return v and "on" or "off" end
  if s.kind == "hold" then return v or "off" end
  if s.kind == "tri" then return (v == "auto" and "auto") or (v and "on") or "off" end
  return tostring(v)
end

function S.list()
  local out = U.list({})
  for _, s in ipairs(S.LIST) do
    local v, from = valueOf(s)
    out[#out + 1] = { name = s.name, label = s.label, value = (v == nil) and U.null or v, shown = shown(s, v) or U.null,
      default = defaultOf(s) == nil and U.null or defaultOf(s), from = from, what = s.what }
  end
  return out
end

-- ------------------------------------------------------------------------------------------------ changing
local ON = { on = true, ["true"] = true, yes = true, ["1"] = true, off = false, ["false"] = false, no = false, ["0"] = false }
local HOLD = { rightalt = true, rightcmd = true, rightctrl = true, fn = true }
local function parse(s, text)
  local t = U.trim(text)
  local low = t:lower()
  if t == "" then fail("Say the new value: jarvis-mac setting set " .. s.name .. " <value>. " .. s.what .. ".") end
  if s.kind == "bool" then
    if ON[low] == nil then fail(s.name .. " is on or off.") end
    return ON[low]
  elseif s.kind == "tri" then
    if low == "auto" then return "auto" end
    if ON[low] == nil then fail(s.name .. " is auto, on or off.") end
    return ON[low]
  elseif s.kind == "number" then
    local n = tonumber(t)
    if not n or n ~= math.floor(n) or n < s.min or n > s.max then fail(s.name .. " is a whole number from " .. s.min .. " to " .. s.max .. ".") end
    return math.floor(n)
  elseif s.kind == "hold" then
    if ON[low] == false or low == "none" then return false end
    if not HOLD[low] then fail('holdKey is rightalt (Right Option), rightcmd, rightctrl, fn or off.') end
    return low
  elseif s.kind == "key" then
    if not J.keys then fail("Jarvis's keys didn't load, so they can't be changed now: Jarvis menu › Help › Check Jarvis.") end
    local spec, why = J.keys.parse(t)
    if spec == nil then fail(why) end
    return spec
  elseif s.kind == "voice" then
    if low == "default" or low == "off" then return false end
    for _, name in ipairs(S.voices()) do if name:lower() == low then return name end end
    fail("This Mac has no voice called " .. t .. ". jarvis-mac setting voices lists the ones it has (Samantha and Daniel are on most Macs).")
  elseif s.kind == "text" then
    if #t > 200 or t:find("[%c]") then fail(s.name .. " is one short line.") end
    return t
  end
end

local function writeSaved(saved)
  hs.fs.mkdir(J.config)
  if not U.write(U.settingsFile(), U.json(saved) .. "\n") then fail("Couldn't write " .. U.settingsFile() .. ".") end
end
local function log(line)
  hs.fs.mkdir(J.state .. "logs")
  U.append(J.state .. "logs/settings.log", os.date("%Y-%m-%d %H:%M:%S") .. " " .. ((J.api and J.api.caller) or "person") .. " " .. line .. "\n")
end

-- applyHud(): the island as the settings are now, at once
local function applyHud()
  local H = J.hud
  if not H then return end
  if J.cfg.hud.island == false and H.visible then pcall(H.away) end   -- the picture, and the canvas that takes its clicks
  pcall(H.render)
end

-- keyClash(s, v) → the label of another Jarvis key that already has this combination, or nil
local function keyClash(s, v)
  if v == false or not J.keys then return nil end
  local combo = J.keys.combo(v)
  if not combo then return nil end
  for _, b in ipairs(J.keys.bound or {}) do
    if b.combo == combo and ("keys." .. b.name) ~= s.name then return b.label, b.keys end
  end
  return nil
end

-- put(s, v): the value into J.cfg and into effect; for keys, nil and why when the key couldn't be set (nothing kept)
local function put(s, v, old)
  U.setPath(J.cfg, s.name, U.copy(v))
  if s.apply == "keys" and J.keys then
    J.keys.restart()
    local mine = s.name:match("^keys%.(.+)$")
    if mine then
      for _, e in ipairs(J.keys.skipped) do
        if e.name == mine then   -- macOS, another app or your own Hammerspoon has it: put the old key back
          U.setPath(J.cfg, s.name, U.copy(old)); J.keys.restart()
          return nil, e.why
        end
      end
    end
  elseif s.apply == "hud" then applyHud() end
  return true
end

-- the answer, in a sentence the voice can say
local function said(s, v)
  if s.kind == "key" then
    local k = J.keys and J.keys.text(s.name:match("^keys%.(.+)$"))
    return (v == false or not k) and (s.label .. " has no key now.") or (s.label .. " is " .. k .. " now.")
  end
  if s.kind == "voice" then return v and ("Jarvis speaks with " .. v .. " now (until its own voice is downloaded).") or "Jarvis speaks with the Mac's own voice now." end
  return s.label .. " is " .. shown(s, v) .. " now."
end

function S.set(name, value)
  local s = S.BY[tostring(name or "")]
  if not s then fail("There's no setting called " .. tostring(name) .. ". jarvis-mac setting list shows them.") end
  if s.store == "cfg" and U.getPath(U.user or {}, s.name) ~= nil then
    fail(s.name .. " is set in your own settings file (~/.config/jarvis/mac.lua), which wins, so nothing changed. Change it there (Jarvis menu › Settings › Advanced › Edit Settings), or take that line out to set it here.")
  end
  local v = parse(s, value or "")
  if s.store == "cfg" then
    if s.kind == "key" then
      local label, keys = keyClash(s, v)
      if label then fail(keys .. " is already " .. label .. ". Choose another key, or change that one first.") end
    end
    local old = U.getPath(J.cfg, s.name)
    local ok, why = put(s, v, old)
    if not ok then fail(why) end
    local saved = U.readJSON(U.settingsFile()) or {}
    if U.json(v) == U.json(defaultOf(s)) then v = U.copy(defaultOf(s)); saved[s.name] = nil else saved[s.name] = v end   -- Jarvis's own value: nothing to keep
    writeSaved(saved)
    U.saved = U.saved or {}; U.saved[s.name] = saved[s.name]
    log("set " .. s.name .. " " .. U.json(v))
    if s.apply == "reload" then U.after(0.5, hs.reload); return said(s, v) .. " Jarvis is restarting in Hammerspoon to use it (a moment)." end
    return said(s, v)
  elseif s.store == "json" then
    local saved = U.readJSON(U.settingsFile()) or {}
    saved[s.name] = v
    writeSaved(saved); log("set " .. s.name .. " " .. U.json(v))
    return said(s, v)
  elseif s.store == "voice" then
    hs.fs.mkdir(J.home .. "/.config"); hs.fs.mkdir(J.home .. "/.config/say")
    if v then U.write(voiceFile(), v .. "\n") else os.remove(voiceFile()) end
    log("set voice " .. tostring(v or "default"))
    return said(s, v)
  elseif s.store == "saver" then
    U.run("jarvis-ctl", { "set", "saver", v and "on" or "off" })
    log("set saver " .. tostring(v))
    return said(s, v)
  end
end

function S.reset(name)
  if name == "all" then
    local done = {}
    for _, s in ipairs(S.LIST) do
      local _, from = valueOf(s)
      if from == "settings" then S.reset(s.name); done[#done + 1] = s.name end
    end
    return #done == 0 and "Nothing was set here, so nothing changed." or ("Back to Jarvis's own values: " .. table.concat(done, ", ") .. ".")
  end
  local s = S.BY[tostring(name or "")]
  if not s then fail("There's no setting called " .. tostring(name) .. ". jarvis-mac setting list shows them.") end
  if s.store == "voice" then os.remove(voiceFile()); log("reset voice"); return said(s, false) end
  if s.store == "saver" then return S.set("saver", "off") end
  local saved = U.readJSON(U.settingsFile()) or {}
  local had = saved[s.name] ~= nil
  saved[s.name] = nil
  if had then writeSaved(saved); log("reset " .. s.name) end
  if s.store == "cfg" then
    U.saved = U.saved or {}; U.saved[s.name] = nil
    if U.getPath(U.user or {}, s.name) ~= nil then return s.name .. " comes from your own ~/.config/jarvis/mac.lua, which wins: change it there." end
    local d = U.getPath(U.defaults, s.name)
    put(s, d, U.getPath(J.cfg, s.name))
    if s.apply == "reload" and had then U.after(0.5, hs.reload); return said(s, d) .. " Jarvis is restarting in Hammerspoon to use it (a moment)." end
    return said(s, d)
  end
  local v = valueOf(s)
  return said(s, v)
end

function S.get(name)
  local s = S.BY[tostring(name or "")]
  if not s then fail("There's no setting called " .. tostring(name) .. ". jarvis-mac setting list shows them.") end
  local v = valueOf(s)
  if s.kind == "key" then return shownKey(s, v) or v end
  if v == nil then return U.null end
  return v
end

-- the verb: setting [list] | get <name> | set <name> <value...> | reset <name|all> | voices
function S.verb(what, name, ...)
  what = what or "list"
  if what == "list" then return S.list()
  elseif what == "get" then return S.get(name)
  elseif what == "set" then
    local rest = table.concat({ ... }, " ")
    return S.set(name, rest)
  elseif what == "reset" then return S.reset(name)
  elseif what == "voices" then return U.list(S.voices())
  elseif S.BY[what] then   -- setting <name> [value]: the short form
    if name == nil then return S.get(what) end
    return S.set(what, table.concat({ name, ... }, " "))
  end
  fail("jarvis-mac setting list | get <name> | set <name> <value> | reset <name|all> | voices")
end

-- ------------------------------------------------------------------------------------------------ persona
-- `jarvis-mac persona add "always answer in one sentence"`: one rule for Jarvis, added under ## Rules in
-- ~/.config/jarvis/persona.md, which every Claude call Jarvis makes reads. `persona undo` takes the last change back;
-- `persona show` prints the rules. One short line at a time: no line breaks, no comments, no e-mail addresses.
local function personaFile() return J.config .. "persona.md" end
local function personaBackup() return J.state .. "persona.bak" end
function S.persona(what, ...)
  local text = U.trim(table.concat({ ... }, " "))
  if what == "add" then
    if text == "" then fail('Say the rule: jarvis-mac persona add "always answer in one sentence".') end
    if #text > 300 or text:find("[%c]") or text:find("<!--", 1, true) or text:find("-->", 1, true) or text:find("@", 1, true) then
      fail("A rule is one short line (300 letters at most), with no comments or e-mail addresses.")
    end
    local cur = U.read(personaFile())
    if not cur then fail("There's no ~/.config/jarvis/persona.md to add to. jarvis-kit take persona.md brings the kit's back.") end
    local line = "- " .. text:gsub("^[-*]%s*", "")
    local lines = {}
    for l in (cur:sub(-1) == "\n" and cur or (cur .. "\n")):gmatch("([^\n]*)\n") do lines[#lines + 1] = l end
    local at = #lines + 1                       -- the end of the file, unless there is a ## Rules section
    local rules
    for i, l in ipairs(lines) do
      if l:match("^##%s+Rules%s*$") then rules = i
      elseif rules and l:match("^##%s") then at = i; break end
    end
    if rules then
      while at - 1 > rules and U.trim(lines[at - 1]) == "" do at = at - 1 end   -- right after the last rule
    end
    table.insert(lines, at, line)
    U.write(personaBackup(), cur)
    if not U.write(personaFile(), table.concat(lines, "\n") .. "\n") then fail("Couldn't write persona.md.") end
    log("persona add " .. text)
    return "Got it. From now on: " .. text
  elseif what == "undo" then
    local bak = U.read(personaBackup())
    if not bak then fail("There's nothing to undo.") end
    U.write(personaFile(), bak); os.remove(personaBackup())
    log("persona undo")
    return "Undone: persona.md is as it was before the last change."
  elseif what == "show" or what == nil then
    local cur = U.read(personaFile()) or ""
    local out, inRules = U.list({}), false
    for l in cur:gmatch("[^\n]+") do
      if l:match("^##%s+Rules") then inRules = true
      elseif l:match("^##%s") then inRules = false
      elseif inRules and l:match("^%s*[-*]") then out[#out + 1] = (l:gsub("^%s*[-*]%s*", "")) end
    end
    return out
  end
  fail('jarvis-mac persona add "a rule" | undo | show')
end

function S.start()
  if not J.api then error("api didn't load") end
  if not J.api.verbs.setting then
    J.api.add("setting", S.verb, "setting list | get <name> | set <name> <value> | reset <name|all> | voices")
  end
  if not J.api.verbs.persona then
    J.api.add("persona", S.persona, 'persona add "a rule" | undo | show: the rules in ~/.config/jarvis/persona.md')
  end
end

return S
