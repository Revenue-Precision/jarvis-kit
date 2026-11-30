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

function U.readJSON(path)
  local s = U.read(path); if not s or s == "" then return nil end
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
U.tasks = {}
function U.run(name, args, done)
  local path = name:sub(1, 1) == "/" and name or (J.bin .. name)
  if not U.exists(path) then
    if done then done(127, "", name .. " isn't installed") end
    return nil
  end
  local task
  task = hs.task.new(path, function(code, out, err)
    U.tasks[task] = nil
    if done then
      local ok, e = pcall(done, code, out or "", err or "")
      if not ok then print("Jarvis: " .. name .. " callback: " .. tostring(e)) end
    end
  end, args or {})
  if not task then if done then done(126, "", "couldn't start " .. name) end; return nil end
  U.tasks[task] = true   -- keep it alive until it finishes
  task:start()
  pcall(function() task:closeInput() end)   -- an open stdin pipe makes `claude -p` (and anything that reads stdin) wait forever
  return task
end

-- runJSON(name, args, done): the same, handing done() the decoded JSON output (nil when it isn't JSON)
function U.runJSON(name, args, done)
  return U.run(name, args, function(code, out)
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

-- Settings: the defaults below, with ~/.config/jarvis/mac.lua (a Lua file returning a table) laid over them.
U.defaults = {
  mod = { "ctrl", "alt" },          -- the Jarvis modifier: Control + Option
  keys = {                          -- false switches a key off; a table { mods = {...}, key = "x" } sets it exactly
    talk = "v",                     -- hold to talk
    prompt = "j",                   -- type to Jarvis
    look = { shift = true, key = "j" },
    stop = ".",                     -- stop talking / dismiss
    mute = { shift = true, key = "h" },
    privacy = { shift = true, key = "p" },
    tray = "n",                     -- Needs you
    chat = false,                   -- open Jarvis Chat (off by default)
  },
  holdKey = false,                  -- "rightalt" or "rightcmd": hold that one key to talk, as well as the combo above
  hud = { island = true, width = 620 },
  tray = { webview = true },
  windows = false,                  -- true: Control+Option+arrows snap windows (left/right half, maximise, centre)
  timeline = "auto",                -- self module's window timeline: "auto" = only when the self module is installed
  ghostCursor = true,               -- show where Jarvis clicks or presses
  autoLaunch = true,                -- start Hammerspoon (and so Jarvis) when you log in
}
local function merge(base, over)
  for k, v in pairs(over) do
    if type(v) == "table" and type(base[k]) == "table" and #v == 0 then merge(base[k], v) else base[k] = v end
  end
  return base
end
local function copy(t)
  if type(t) ~= "table" then return t end
  local o = {}; for k, v in pairs(t) do o[k] = copy(v) end; return o
end
function U.loadConfig()
  local cfg = copy(U.defaults)
  local path = J.config .. "mac.lua"
  if U.exists(path) then
    local ok, user = pcall(dofile, path)
    if ok and type(user) == "table" then merge(cfg, user)
    elseif not ok then table.insert(J.errors, "mac.lua: " .. tostring(user)) end
  end
  return cfg
end

return U
