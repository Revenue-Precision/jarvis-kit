-- Small helpers shared by the Jarvis modules: files, JSON, running kit scripts, settings.
local J = require("jarvis")
local U = {}

function U.read(path)
  local f = io.open(path, "r"); if not f then return nil end
  local s = f:read("a"); f:close(); return s
end

function U.write(path, text)   -- written next to the file, then renamed over it: readers never see half a file
  local tmp = path .. ".tmp"
  local f = io.open(tmp, "w"); if not f then return false end
  f:write(text); f:close()
  return os.rename(tmp, path)
end

function U.append(path, text)
  local f = io.open(path, "a"); if not f then return false end
  f:write(text); f:close(); return true
end

function U.exists(path)
  local f = io.open(path, "r"); if f then f:close(); return true end
  return false
end

function U.trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- clip(s, n): at most n bytes of s, never cut in the middle of a character (é, ’ and emoji are several bytes), then …
function U.clip(s, n)
  s = tostring(s or "")
  if #s <= n then return s end
  local cut = n
  while cut > 0 and (s:byte(cut + 1) or 0) >= 0x80 and (s:byte(cut + 1) or 0) < 0xC0 do cut = cut - 1 end
  return s:sub(1, cut) .. "…"
end

-- Timers. Hammerspoon stops a timer the moment Lua forgets it, and stops a repeating one for good the first time its
-- function fails. after() keeps a one-off timer until it has fired; every() keeps going after a failure.
U.keep = {}
function U.after(seconds, fn)
  local t
  t = hs.timer.doAfter(seconds, function()
    U.keep[t] = nil
    local ok, e = pcall(fn)
    if not ok then print("Jarvis timer: " .. tostring(e)) end
  end)
  U.keep[t] = true
  return t
end
function U.every(seconds, fn)
  return hs.timer.doEvery(seconds, function()
    local ok, e = pcall(fn)
    if not ok then print("Jarvis timer: " .. tostring(e)) end
  end)
end

function U.readJSON(path)
  local s = U.read(path); if not s or U.trim(s) == "" then return nil end
  local ok, v = pcall(hs.json.decode, s)
  if ok then return v end
  return nil
end

-- A JSON encoder of our own: hs.json.encode refuses plain values and can't tell an empty list from an empty object.
local function esc(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    local map = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
    return map[c] or string.format("\\u%04x", c:byte())
  end) .. '"'
end
function U.json(v)
  local t = type(v)
  if v == nil or v == U.null then return "null"
  elseif t == "boolean" then return v and "true" or "false"
  elseif t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if math.type(v) == "integer" or v == math.floor(v) then return string.format("%d", v) end
    return string.format("%.4f", v)
  elseif t == "string" then return esc(v)
  elseif t == "table" then
    local n = #v
    if n > 0 or v.__array then
      local out = {}
      for i = 1, n do out[i] = U.json(v[i]) end
      return "[" .. table.concat(out, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do if type(k) == "string" and k ~= "__array" then keys[#keys + 1] = k end end
    table.sort(keys)
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = esc(k) .. ":" .. U.json(v[k]) end
    return "{" .. table.concat(out, ",") .. "}"
  end
  return esc(tostring(v))
end
U.null = setmetatable({}, { __tostring = function() return "null" end })
function U.list(t) t = t or {}; t.__array = true; return t end   -- marks a table as a JSON list even when empty

-- run(name, args, done): start a kit script from ~/.local/bin (or an absolute path) without blocking Hammerspoon.
-- done(exitCode, stdout, stderr) is optional. Scripts carry their own PATH (jrun), so nothing is set up here.
--
-- The script's output goes to two files (or nowhere), never to a pipe. Hammerspoon reads a task's output pipes to the
-- end, on its main thread, when the task exits; anything the script left running (the recorder, the voice, a
-- notification waiting for a click) would keep those pipes open and freeze every key until it stopped. Its input is
-- /dev/null, so nothing waits for typing that will never come.
U.tasks = {}
local WRAP = 'o=$1; e=$2; shift 2; exec "$@" >"$o" 2>"$e" </dev/null'
function U.run(name, args, done)
  local path = name:sub(1, 1) == "/" and name or (J.bin .. name)
  if not U.exists(path) then
    if done then done(127, "", name .. " isn't installed") end
    return nil
  end
  local out, err = "/dev/null", "/dev/null"
  if done then out, err = os.tmpname(), os.tmpname() end
  local argv = { "-c", WRAP, "jarvis-run", out, err, path }
  for _, a in ipairs(args or {}) do argv[#argv + 1] = tostring(a) end
  local function finish(code, note)
    if not done then return end
    local so, se = U.read(out) or "", U.read(err) or ""
    os.remove(out); os.remove(err)
    local ok, e = pcall(done, code, so, (note and se == "") and note or se)
    if not ok then print("Jarvis: " .. name .. " callback: " .. tostring(e)) end
  end
  local task
  task = hs.task.new("/bin/sh", function(code)
    U.tasks[task] = nil
    finish(code)
  end, argv)
  if not task then finish(126, "couldn't start " .. name); return nil end
  U.tasks[task] = true   -- keep it alive until it finishes
  if not task:start() then U.tasks[task] = nil; finish(126, "couldn't start " .. name); return nil end
  return task
end

-- runJSON(name, args, done): the same, handing done() the decoded JSON output (nil when it isn't JSON)
function U.runJSON(name, args, done)
  return U.run(name, args, function(code, out)
    if U.trim(out) == "" then return done(nil, code) end   -- hs.json.decode logs an error for every empty answer
    local ok, v = pcall(hs.json.decode, out)
    done(ok and v or nil, code)
  end)
end

-- opt(object, "method", ...): call a method that only affects how something looks or behaves at the edges. If this
-- Hammerspoon doesn't have it (or wants other arguments) the feature carries on without it, and the miss is noted once
-- for `jarvis-mac errors`.
U.missed = {}
function U.opt(object, method, ...)
  local args = table.pack(...)
  local ok, err = pcall(function() return object[method](object, table.unpack(args, 1, args.n)) end)
  if not ok and not U.missed[method] then
    U.missed[method] = true
    table.insert(J.errors, "optional call " .. method .. "(): " .. tostring(err))
  end
  return ok
end

function U.shellQuote(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end

-- kitEnv(): the settings install.sh wrote (~/.config/jarvis/kit.env, KEY="value" lines), e.g. JARVIS_USER_NAME
function U.kitEnv()
  local out = {}
  for line in (U.read(J.config .. "kit.env") or ""):gmatch("[^\n]+") do
    local k, v = line:match("^([A-Z_][A-Z0-9_]*)=(.*)$")
    if k then
      v = v:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
      out[k] = v
    end
  end
  return out
end

-- How this Mac is set to look. Jarvis follows it: dark or light, and the Accessibility › Display switches
-- (Reduce Motion, Reduce Transparency, Increase Contrast).
function U.dark()
  local ok, style = pcall(hs.host.interfaceStyle)
  return ok and style == "Dark"
end
function U.display()
  local ok, t = pcall(hs.screen.accessibilitySettings)
  return (ok and type(t) == "table") and t or {}
end

-- The system font's names, for text Jarvis draws itself (the island, the overlay).
function U.fonts()
  if U.fontNames then return U.fontNames end
  local f = { regular = ".AppleSystemUIFont", bold = ".AppleSystemUIFontBold" }
  pcall(function()
    local d = hs.styledtext.defaultFonts
    if d.system and d.system.name then f.regular = d.system.name end
    if d.boldSystem and d.boldSystem.name then f.bold = d.boldSystem.name end
  end)
  U.fontNames = f
  return f
end

-- say(text, seconds): a short line from Jarvis that isn't worth a notification ("Muted.", "That didn't finish").
-- It goes where Jarvis already talks, the island; without the island, a small banner at the top of the screen.
U.alertStyle = { textSize = 14, radius = 10, strokeWidth = 0, padding = 12, atScreenEdge = 1,
  fillColor = { white = 0.1, alpha = 0.94 }, textColor = { white = 1, alpha = 0.96 }, fadeInDuration = 0.12, fadeOutDuration = 0.25 }
function U.say(text, seconds)
  text = U.trim(text)
  if text == "" then return end
  if J.hud and J.hud.flash and J.hud.flash(text, seconds or 4) then return end
  -- hs.alert draws one line however long it is: wrap it here (four lines at most)
  local lines, cur = {}, ""
  for word in text:gsub("%s+", " "):gmatch("%S+") do
    if cur ~= "" and #cur + #word + 1 > 56 then lines[#lines + 1] = cur; cur = word
    else cur = (cur == "" and word) or (cur .. " " .. word) end
  end
  if cur ~= "" then lines[#lines + 1] = cur end
  if #lines > 4 then
    for i = #lines, 5, -1 do lines[i] = nil end
    lines[4] = lines[4] .. " …"
  end
  pcall(hs.alert.show, table.concat(lines, "\n"), U.alertStyle, hs.screen.mainScreen(), seconds or 4)
end

-- Settings: the defaults below, with ~/.config/jarvis/mac.lua (a Lua file returning a table) laid over them.
U.defaults = {
  mod = { "ctrl", "alt" },          -- the Jarvis modifier: Control + Option (⌃⌥)
  keys = {                          -- false switches a key off; a table { mods = {...}, key = "x" } sets it exactly
    talk = "v",                     -- ⌃⌥V   hold to talk (Voice)
    prompt = "h",                   -- ⌃⌥H   type to Jarvis ("Hey Jarvis")
    look = "l",                     -- ⌃⌥L   look at this window
    stop = ".",                     -- ⌃⌥.   stop talking, like ⌘. stops things on a Mac
    tray = "n",                     -- ⌃⌥N   Needs you
    mute = { shift = true, key = "m" },      -- ⌃⌥⇧M  mute or unmute
    privacy = { shift = true, key = "p" },   -- ⌃⌥⇧P  camera + mic listening off/on
    chat = false,                   -- open Jarvis Chat (off by default)
  },
  holdKey = false,                  -- "rightalt", "rightcmd", "rightctrl" or "fn": hold that one key to talk, as well as the keys above
  hud = { island = true, width = 460, chips = true, notch = "auto", notchWidth = 190, inBar = false, wings = true, menu = false },   -- notch: "auto", true or false; wings: true, "auto" or false; menu: a J in the island that opens the Jarvis menu
  tray = { webview = true },
  windows = false,                  -- true: ⌃⌥ + arrows snap windows (left/right half, maximise, centre)
  timeline = "auto",                -- self module's window timeline: "auto" = only when the self module is installed
  ghostCursor = true,               -- show where Jarvis clicks or presses
  autoLaunch = true,                -- start Hammerspoon (and so Jarvis) when you log in
  welcome = true,                   -- show the set-up window the first time, and when macOS hasn't allowed something Jarvis needs
  commands = {},                    -- your own keys: { { key = "k", run = "open -a Slack", label = "Slack" }, ... }
}

-- getPath(t, "hud.chips") → t.hud.chips;  setPath(t, "hud.chips", false) sets it, making the tables on the way
function U.getPath(t, path)
  for part in tostring(path):gmatch("[^.]+") do
    if type(t) ~= "table" then return nil end
    t = t[part]
  end
  return t
end
function U.setPath(t, path, v)
  local parts = {}
  for part in tostring(path):gmatch("[^.]+") do parts[#parts + 1] = part end
  for i = 1, #parts - 1 do
    if type(t[parts[i]]) ~= "table" then t[parts[i]] = {} end
    t = t[parts[i]]
  end
  t[parts[#parts]] = v
end

local function copy(t)
  if type(t) ~= "table" then return t end
  local o = {}; for k, v in pairs(t) do o[k] = copy(v) end; return o
end
U.copy = copy
-- merge(base, over): over laid on base. A key under keys is replaced whole: { mute = { key = "u" } } means ⌃⌥U, not
-- the default's ⌃⌥⇧U with another letter. A list (mod, commands) is replaced whole too.
local function merge(base, over, path)
  for k, v in pairs(over) do
    if path ~= "keys" and type(v) == "table" and type(base[k]) == "table" and #v == 0 and #base[k] == 0 then
      merge(base[k], v, (path and (path .. ".") or "") .. tostring(k))
    else base[k] = copy(v) end
  end
  return base
end

-- ------------------------------------------------------------------------------------------------ checking mac.lua
-- A name Jarvis doesn't know, or a value of the wrong kind, would otherwise be ignored without a word (or break the
-- island later). Each one is listed with the other load errors (Jarvis menu, jarvis-mac errors, jarvis doctor) and
-- left out, so Jarvis carries on with its own value for it.
local function distance(a, b)   -- how many letters apart two names are (for "did you mean")
  local prev, prev2 = {}, {}
  for j = 0, #b do prev[j] = j end
  for i = 1, #a do
    local cur = { [0] = i }
    for j = 1, #b do
      cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + ((a:sub(i, i) == b:sub(j, j)) and 0 or 1))
      if i > 1 and j > 1 and a:sub(i, i) == b:sub(j - 1, j - 1) and a:sub(i - 1, i - 1) == b:sub(j, j) then   -- two letters swapped
        cur[j] = math.min(cur[j], (prev2[j - 2] or 0) + 1)
      end
    end
    prev2, prev = prev, cur
  end
  return prev[#b]
end
local function near(name, known)
  local best, bestD = nil, 3
  for k in pairs(known) do
    local d = distance(tostring(name):lower(), tostring(k):lower())
    if d < bestD or (d == bestD and best and tostring(k) < tostring(best)) then best, bestD = k, d end
  end
  return best
end
local function isList(v) return type(v) == "table" and (#v > 0 or next(v) == nil) end
local function keySpec(v)   -- what a Jarvis key may be: "x", a key code, false, or { key = ..., shift = ..., mods = {...} }
  local t = type(v)
  if t == "string" or t == "number" or v == false then return true end
  return t == "table" and (type(v.key) == "string" or type(v.key) == "number") and (v.mods == nil or isList(v.mods))
end
local SHAPE = {   -- the kind of value each setting holds (the default's own type when it isn't listed here)
  mod = function(v) return isList(v) end,
  holdKey = function(v) return v == false or type(v) == "string" end,
  timeline = function(v) return v == "auto" or type(v) == "boolean" end,
  commands = function(v)
    if not isList(v) then return false end
    for _, c in ipairs(v) do if type(c) ~= "table" then return false end end
    return true   -- each one is checked where it is bound (keys.lua), and one that can't be set is listed with why
  end,
}
local WANT = { mod = 'a list of modifiers, like { "ctrl", "alt" }', holdKey = '"rightalt", "rightcmd", "rightctrl", "fn" or false',
  timeline = '"auto", true or false', commands = 'a list like { { key = "k", run = "open -a Slack", label = "Slack" } }',
  boolean = "true or false", number = "a number", string = "some text in quotes", table = "a table { ... }" }

-- clean(user, source): the settings in `user` that Jarvis can use; each mistake goes into J.errors as "<source>: ..."
function U.cleanConfig(user, source)
  local out = {}
  local function complain(msg) table.insert(J.errors, source .. ": " .. msg) end
  for k, v in pairs(user) do
    local d = U.defaults[k]
    if d == nil then
      local guess = near(k, U.defaults)
      complain("'" .. tostring(k) .. "' isn't a setting Jarvis knows" .. (guess and (" (did you mean " .. guess .. "?)") or "") .. ". Jarvis left it out.")
    elseif SHAPE[k] then
      if SHAPE[k](v) then out[k] = v else complain(k .. " should be " .. WANT[k] .. ". Jarvis uses its own value for now.") end
    elseif k == "keys" then
      if type(v) ~= "table" then complain("keys should be a table { talk = \"v\", ... }. Jarvis uses its own keys for now.")
      else
        out.keys = {}
        for name, spec in pairs(v) do
          if d[name] == nil then
            local guess = near(name, d)
            complain("keys." .. tostring(name) .. " isn't one of Jarvis's keys" .. (guess and (" (did you mean " .. guess .. "?)") or "")
              .. ". For a key of your own, use commands = { ... }.")
          elseif not keySpec(spec) then complain("keys." .. tostring(name) .. ' should be "x", false or { key = "x" }. Jarvis uses its own key for now.')
          else out.keys[name] = spec end
        end
      end
    elseif type(d) == "table" then   -- hud, tray: a few named switches
      if type(v) ~= "table" then complain(k .. " should be " .. WANT.table .. ". Jarvis uses its own value for now.")
      else
        out[k] = {}
        for name, x in pairs(v) do
          if d[name] == nil then complain(k .. "." .. tostring(name) .. " isn't a setting Jarvis knows. Jarvis left it out.")
          elseif k == "hud" and (name == "notch" or name == "wings") then
            if x == "auto" or type(x) == "boolean" then out[k][name] = x
            else complain('hud.' .. name .. ' should be "auto", true or false. Jarvis uses its own value for now.') end
          elseif type(x) ~= type(d[name]) then complain(k .. "." .. tostring(name) .. " should be " .. WANT[type(d[name])] .. ". Jarvis uses its own value for now.")
          else out[k][name] = x end
        end
      end
    elseif type(v) ~= type(d) then complain(k .. " should be " .. WANT[type(d)] .. ". Jarvis uses its own value for now.")
    else out[k] = v end
  end
  return out
end

-- Settings: the defaults above; then what was chosen without an editor (jarvis-mac setting set, the Jarvis menu), kept in
-- ~/.config/jarvis/mac-settings.json as { "hud.chips": false, ... }; then ~/.config/jarvis/mac.lua, your own file,
-- which wins. U.user and U.saved keep what each one said, so `jarvis-mac setting list` can tell where a value comes from.
U.settingsFile = function() return J.config .. "mac-settings.json" end
function U.loadConfig()
  local cfg = copy(U.defaults)
  U.saved, U.user = {}, {}
  local saved = U.readJSON(U.settingsFile())
  if type(saved) == "table" then
    for name, v in pairs(saved) do
      local top = tostring(name):match("^[^.]+")
      -- names that aren't in mac.lua (voice, focus.*, saver) belong to settings.lua and are kept, not applied here
      if U.getPath(U.defaults, name) ~= nil or top == "keys" then
        local wrapped = v
        if name ~= top then wrapped = {}; U.setPath(wrapped, name:sub(#top + 2), v) end
        local one = U.cleanConfig({ [top] = wrapped }, "mac-settings.json")
        local ok = U.getPath(one, name)
        if ok ~= nil then U.setPath(cfg, name, copy(ok)); U.saved[name] = ok end
      else U.saved[name] = v end
    end
  elseif U.exists(U.settingsFile()) and U.trim(U.read(U.settingsFile()) or "") ~= "" then
    table.insert(J.errors, "mac-settings.json couldn't be read, so the settings in it are left out. jarvis-mac setting reset all starts it again.")
  end
  local path = J.config .. "mac.lua"
  if U.exists(path) then
    local ok, user = pcall(dofile, path)
    if ok and type(user) == "table" then U.user = U.cleanConfig(user, "mac.lua"); merge(cfg, U.user)
    elseif not ok then table.insert(J.errors, "mac.lua: " .. tostring(user))
    else table.insert(J.errors, "mac.lua should end with return { ... }. Jarvis uses its own settings for now.") end
  end
  return cfg
end

return U
