-- A stand-in for Hammerspoon's `hs`, enough to load and exercise ~/.hammerspoon/jarvis under plain Lua 5.4
-- (tests/mac/lua_check.py). It records what Jarvis asks of the system; nothing here touches a real desktop.
-- PY_RUN(path, args) → code, out, err  is supplied by the Python side and runs real kit scripts.
local M = { calls = {}, timers = {}, watchers = {}, hotkeys = {}, notes = {}, canvases = {}, alerts = {} }
local function rec(name, ...) M.calls[#M.calls + 1] = { name = name, args = { ... } } end
M.rec = rec

-- an object whose every method records itself and returns the object, unless given in `over`
local function obj(kind, over)
  local o = { _kind = kind, _calls = {} }
  over = over or {}
  return setmetatable(o, { __index = function(t, k)
    if type(k) == "number" then return nil end
    if over[k] ~= nil then return over[k] end
    return function(self, ...) self._calls[#self._calls + 1] = { k, ... }; self["_" .. k] = select("#", ...) > 0 and (...) or true; return self end
  end })
end
M.obj = obj

local hs = {}
hs.fs = {
  attributes = function(p, what) return PY_MTIME(p) end,
  mkdir = function(p) os.execute('mkdir -p "' .. p .. '"'); return true end,
  dir = function(p)
    local names, i = {}, 0
    local f = io.popen('ls -1a "' .. p .. '" 2>/dev/null')
    if f then for l in f:lines() do names[#names + 1] = l end; f:close() end
    return function() i = i + 1; return names[i] end, nil
  end,
}
hs.json = { decode = function(s) return PY_JSON_DECODE(s) end, encode = function(t) return PY_JSON_ENCODE(t) end }
hs.base64 = { decode = function(s) return PY_B64(s) end }
hs.task = { new = function(path, cb, args)
  local t = obj("task")
  rawset(t, "start", function(self)
    rec("task", path, table.unpack(args or {}))
    local code, out, err = PY_RUN(path, args or {})
    if cb then cb(code, out, err) end
    return self
  end)
  return t
end }
hs.timer = {
  doEvery = function(n, fn) local t = obj("timer"); t.every = n; t.fn = fn; M.timers[#M.timers + 1] = t; return t end,
  doAfter = function(n, fn) local t = obj("timer"); t.after = n; t.fn = fn; M.timers[#M.timers + 1] = t; return t end,
}
hs.pathwatcher = { new = function(path, fn) local w = obj("pathwatcher"); w.path = path; w.fn = fn; M.watchers[#M.watchers + 1] = w; return w end }
local SCREEN = { fullFrame = function() return { x = 0, y = 0, w = 1512, h = 982 } end, frame = function() return { x = 0, y = 38, w = 1512, h = 944 } end,
  name = function() return "Built-in" end, snapshot = function() return { saveToFile = function(_, f) local h = io.open(f, "w"); h:write("png"); h:close(); return true end } end }
SCREEN.next = function() return SCREEN end; SCREEN.previous = function() return SCREEN end
hs.screen = { primaryScreen = function() return SCREEN end, mainScreen = function() return SCREEN end, allScreens = function() return { SCREEN } end,
  watcher = { new = function(fn) return obj("screenwatcher") end } }
hs.canvas = { windowLevels = { overlay = 102, desktop = -2147483623, status = 25, popUpMenu = 101 },
  new = function(frame)
    local c = { _kind = "canvas", _frame = frame, _shown = false, _calls = {} }
    setmetatable(c, { __index = function(t, k)
      if type(k) == "number" then return nil end
      if k == "show" then return function(self) self._shown = true; return self end end
      if k == "hide" then return function(self) self._shown = false; return self end end
      if k == "frame" then return function(self, f) if f then self._frame = f; return self end; return self._frame end end
      if k == "mouseCallback" then return function(self, fn) self._mouse = fn; return self end end
      return function(self, ...) self._calls[#self._calls + 1] = { k, ... }; return self end
    end })
    M.canvases[#M.canvases + 1] = c
    return c
  end }
hs.drawing = { getTextDrawingSize = function(s) return { w = #s * 7, h = 16 } end, windowLevels = { popUpMenu = 101, overlay = 102 } }
M.buttons = { left = true }
hs.eventtap = {
  checkMouseButtons = function() return M.buttons end,
  new = function(types, fn) local t = obj("eventtap"); t.fn = fn; return t end,
  event = { types = { leftMouseDown = 1, keyDown = 10, flagsChanged = 12 },
    newSystemKeyEvent = function(k, down) return { post = function() rec("mediakey", k, down) end } end },
  keyStroke = function(mods, key) rec("keyStroke", table.concat(mods, "+"), key) end,
  keyStrokes = function(text) rec("keyStrokes", text) end,
  leftClick = function(p) rec("leftClick", p.x, p.y) end, rightClick = function(p) rec("rightClick", p.x, p.y) end,
}
hs.hotkey = {
  bind = function(mods, key, pressed, released) local h = obj("hotkey"); h.mods = mods; h.key = key; h.pressed = pressed; h.released = released; M.hotkeys[#M.hotkeys + 1] = h; return h end,
  new = function(mods, key, fn) local h = obj("hotkey"); h.fn = fn; return h end,
  systemAssigned = function(mods, key) if key == "taken" then return { enabled = true } end; return false end,
}
hs.menubar = { new = function() local m = obj("menubar"); M.menubar = m; return m end }
hs.chooser = { new = function(fn) local c = obj("chooser", { isVisible = function() return false end }); c.fn = fn; M.chooser = c; return c end }
hs.webview = {
  usercontent = { new = function(name) local u = obj("usercontent"); rawset(u, "setCallback", function(self, fn) self.fn = fn; M.usercontent = self; return self end); return u end },
  new = function(rect, prefs, uc)
    local v = obj("webview", { frame = false })
    rawset(v, "frame", function(self, f) if f then self._rect = f; return self end; return self._rect or rect end)
    rawset(v, "html", function(self, h) self._html = h; return self end)
    rawset(v, "windowCallback", function(self, fn) self._wcb = fn; return self end)
    M.webview = v; return v
  end }
hs.notify = { activationTypes = { none = 0, contentsClicked = 1, actionButtonClicked = 2, replied = 3, additionalActionClicked = 4 },
  new = function(fn, attrs)
    local n = obj("notify"); n.fn = fn; n.attrs = attrs; n.kind = 0; n.chosen = nil
    rawset(n, "activationType", function(self) return self.kind end)
    rawset(n, "additionalActivationAction", function(self) return self.chosen end)
    M.notes[#M.notes + 1] = n; return n
  end }

-- a small fake desktop: two windows, two apps
local function app(name, bundle, pid)
  local a = { _name = name, _hidden = false }
  a.name = function() return name end; a.bundleID = function() return bundle end; a.pid = function() return pid end
  a.kind = function() return 1 end; a.isHidden = function(self) return self._hidden end; a.isFrontmost = function() return name == "Safari" end
  a.allWindows = function() return {} end; a.kill = function() rec("kill", name) end
  a.hide = function(self) self._hidden = true; rec("hide", name) end; a.unhide = function(self) self._hidden = false; rec("unhide", name) end
  a.selectMenuItem = function(self, path) rec("menu", name, type(path) == "table" and table.concat(path, ">") or path); return type(path) ~= "table" or path[1] ~= "Nope" end
  return a
end
local SAFARI, NOTES = app("Safari", "com.apple.Safari", 501), app("Notes", "com.apple.Notes", 502)
local function win(id, a, title)
  local w = { _id = id, _frame = { x = 10, y = 50, w = 800, h = 600 } }
  w.id = function() return id end; w.application = function() return a end; w.title = function() return title end
  w.frame = function(self) return self._frame end; w.screen = function() return SCREEN end
  w.isMinimized = function() return false end; w.isFullScreen = function() return false end; w.isStandard = function() return true end
  w.focus = function() rec("focus", id); M.focused = w end; w.unminimize = function() end
  w.moveToUnit = function(self, u) rec("moveToUnit", id, u.x, u.y, u.w, u.h) end
  w.centerOnScreen = function() rec("center", id) end; w.setTopLeft = function(self, p) rec("setTopLeft", id, p.x, p.y) end
  w.setSize = function(self, s) rec("setSize", id, s.w, s.h) end; w.minimize = function() rec("minimize", id) end
  w.close = function() rec("close", id) end; w.setFullScreen = function(self, on) rec("fullscreen", id, on) end
  w.toggleFullScreen = function() rec("fullscreen", id, "toggle") end; w.moveToScreen = function() rec("moveToScreen", id) end
  w.snapshot = function() return SCREEN.snapshot() end
  return w
end
M.wins = { win(11, SAFARI, "Invoices — Acme"), win(12, NOTES, "Shopping list") }
M.focused = M.wins[1]
local filter = { windowFocused = "windowFocused", windowTitleChanged = "windowTitleChanged" }
filter.new = function() local f = obj("filter"); f.subs = {}
  rawset(f, "subscribe", function(self, ev, fn) self.subs[ev] = fn; M.filter = self; return self end); return f end
hs.window = { focusedWindow = function() return M.focused end, orderedWindows = function() return M.wins end,
  allWindows = function() return M.wins end, get = function(id) for _, w in ipairs(M.wins) do if w:id() == id then return w end end end, filter = filter }
hs.application = { frontmostApplication = function() return SAFARI end, runningApplications = function() return { SAFARI, NOTES } end,
  get = function(n) for _, a in ipairs({ SAFARI, NOTES }) do if a.name() == n then return a end end end,
  find = function(n) for _, a in ipairs({ SAFARI, NOTES }) do if a.name():lower():find(tostring(n):lower(), 1, true) then return a end end end,
  launchOrFocus = function(n) rec("launch", n); return n ~= "Nope" end, launchOrFocusByBundleID = function(n) rec("launchBundle", n); return true end }
local cw = { screensDidLock = 1, screensDidUnlock = 2, screensaverDidStart = 3, screensaverDidStop = 4, systemWillSleep = 5 }
cw.new = function(fn) local w = obj("caffeinate"); w.fn = fn; M.caffeinate = w; return w end
hs.caffeinate = { watcher = cw, lockScreen = function() rec("lock") end, systemSleep = function() rec("sleep") end }
M.volume, M.muted, M.micInUse = 40, false, false
local OUT = { volume = function() return M.volume end, setVolume = function(_, v) M.volume = v end, muted = function() return M.muted end, setMuted = function(_, m) M.muted = m end }
hs.audiodevice = { defaultOutputDevice = function() return OUT end, defaultInputDevice = function() return { inUse = function() return M.micInUse end } end }
M.idle = 0
hs.host = { idleTime = function() return M.idle end }
hs.battery = { percentage = function() return 81 end, isCharging = function() return true end, isCharged = function() return false end, powerSource = function() return "AC Power" end }
M.brightness = 50
hs.brightness = { get = function() return M.brightness end, set = function(v) M.brightness = v end }
hs.mouse = { absolutePosition = function(p) if p then rec("mouseTo", p.x, p.y) end; return { x = 100, y = 100 } end }
M.clip = "copied"
hs.pasteboard = { getContents = function() return M.clip end, setContents = function(s) M.clip = s end }
hs.osascript = { applescript = function(src) rec("applescript", src); return true, true, {} end }
hs.alert = { show = function(s) M.alerts[#M.alerts + 1] = s end }
hs.reload = function() rec("reload") end
hs.focus = function() end
hs.dialog = { textPrompt = function() return "Cancel", "" end }
M.autoLaunch = false
hs.autoLaunch = function(v) if v ~= nil then M.autoLaunch = v end; return M.autoLaunch end
hs.accessibilityState = function() return true end
hs.screenRecordingState = function() return true end
hs.microphoneState = function() return false end

-- Accessibility: a window with a few controls
local function el(role, attrs, kids, actions)
  local e = { role = role, attrs = attrs or {}, pressed = 0 }
  e.attributeValue = function(self, name)
    if name == "AXRole" then return role end
    if name == "AXChildren" then return kids end
    return self.attrs[name]
  end
  e.setAttributeValue = function(self, name, v) self.attrs[name] = v; rec("axset", role, name, v); return self end
  e.actionNames = function() return actions or {} end
  e.performAction = function(self, a) self.pressed = self.pressed + 1; rec("axpress", self.attrs.AXTitle or role, a); return self end
  return e
end
M.ax = {
  send = el("AXButton", { AXTitle = "Send", AXPosition = { x = 300, y = 400 }, AXSize = { w = 80, h = 24 } }, nil, { "AXPress" }),
  to = el("AXTextField", { AXDescription = "To", AXValue = "" }),
  off = el("AXButton", { AXTitle = "Disabled thing", AXEnabled = false }, nil, { "AXPress" }),
  label = el("AXStaticText", { AXValue = "Quote for Acme: 3 seats" }),
}
local TREE = el("AXWindow", { AXTitle = "Invoices" }, { el("AXGroup", {}, { M.ax.label, M.ax.to, M.ax.send, M.ax.off }) })
hs.axuielement = { windowElement = function() return TREE end, applicationElement = function() return TREE end }

package.preload["hs.ipc"] = function() return {} end
_G.hs = hs
return M
