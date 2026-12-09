-- A stand-in for Hammerspoon's `hs`, enough to load and exercise ~/.hammerspoon/jarvis under plain Lua 5.4
-- (tests/mac/lua_check.py). It records what Jarvis asks of the system; nothing here touches a real desktop.
-- PY_RUN(path, args) → code, out, err  is supplied by the Python side and runs real kit scripts.
local M = { calls = {}, timers = {}, watchers = {}, hotkeys = {}, notes = {}, canvases = {}, alerts = {}, fading = {}, webviews = {} }
-- advance(): let every running fade-out finish
function M.advance() for _, c in ipairs(M.fading) do c._shown = false end; M.fading = {} end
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
-- Jarvis starts every kit script through  /bin/sh -c '<redirect to two files>' jarvis-run OUT ERR script args...
-- (util.lua explains why). The task is recorded as the script and its own arguments, which is what tests ask about;
-- M.wrapped counts how many went through the wrapper.
M.wrapped = 0
hs.task = { new = function(path, cb, args)
  local t = obj("task")
  rawset(t, "start", function(self)
    args = args or {}
    for i, a in ipairs(args) do   -- the real hs.task.new refuses anything but strings
      if type(a) ~= "string" then error("hs.task.new: argument " .. i .. " is a " .. type(a) .. ", not a string") end
    end
    local name
    if path == "/bin/sh" and args[3] == "jarvis-run" then
      M.wrapped = M.wrapped + 1
      rec("task", table.unpack(args, 6))
      name = table.concat({ table.unpack(args, 6) }, " ")
    else
      rec("task", path, table.unpack(args))
      name = path .. " " .. table.concat(args, " ")
    end
    -- A real script takes its time. MOCK.hold = "voice-command start" keeps a matching script from finishing (and its
    -- callback from running) until MOCK.release(): what happens meanwhile is what the test is about.
    if M.hold and name:find(M.hold, 1, true) then
      M.held[#M.held + 1] = function() local code, out, err = PY_RUN(path, args); if cb then cb(code, out, err) end end
      return self
    end
    local code, out, err = PY_RUN(path, args)
    if cb then cb(code, out, err) end
    return self
  end)
  return t
end }
M.held = {}
M.release = function() local held = M.held; M.held = {}; for _, finish in ipairs(held) do finish() end end
hs.timer = {
  doEvery = function(n, fn) local t = obj("timer"); t.every = n; t.fn = fn; M.timers[#M.timers + 1] = t; return t end,
  doAfter = function(n, fn) local t = obj("timer"); t.after = n; t.fn = fn; M.timers[#M.timers + 1] = t; return t end,
  secondsSinceEpoch = function() return os.time() + (M.clockSkew or 0) end,
  usleep = function(us) rec("usleep", us) end,
}
hs.pathwatcher = { new = function(path, fn) local w = obj("pathwatcher"); w.path = path; w.fn = fn; M.watchers[#M.watchers + 1] = w; return w end }
local SCREEN = { fullFrame = function() return { x = 0, y = 0, w = 1512, h = 982 } end, frame = function() return { x = 0, y = 38, w = 1512, h = 944 } end,
  name = function() return "Built-in" end, snapshot = function() return { saveToFile = function(_, f, scale, kind) rec("saveToFile", f, scale, kind); local h = io.open(f, "w"); h:write("png"); h:close(); return true end } end }
SCREEN.next = function() return SCREEN end; SCREEN.previous = function() return SCREEN end
hs.screen = { primaryScreen = function() return SCREEN end, mainScreen = function() return SCREEN end, allScreens = function() return { SCREEN } end,
  watcher = { new = function(fn) return obj("screenwatcher") end } }
hs.canvas = { windowLevels = { overlay = 102, desktop = -2147483623, status = 25, popUpMenu = 101 },
  new = function(frame)
    local c = { _kind = "canvas", _frame = frame, _shown = false, _calls = {} }
    setmetatable(c, { __index = function(t, k)
      if type(k) == "number" then return nil end
      if k == "show" then return function(self) self._shown = true; return self end end
      -- hide(seconds) fades: the window goes when the fade ENDS (MOCK.advance()), whatever happened in between
      if k == "hide" then return function(self, fade)
        if fade and fade > 0 then M.fading[#M.fading + 1] = self else self._shown = false end
        return self
      end end
      if k == "alpha" then return function(self, a) if a == nil then return self._alpha or 1 end; self._alpha = a; return self end end
      if k == "frame" then return function(self, f) if f then self._frame = f; return self end; return self._frame end end
      if k == "mouseCallback" then return function(self, fn) self._mouse = fn; return self end end
      if k == "minimumTextSize" then return function(self, a, b)
        local text = tostring(b ~= nil and b or a)
        return { w = (utf8.len(text) or #text) * 6.7, h = 16 }
      end end
      if k == "imageFromCanvas" then return function(self) return M.image("canvas") end end
      if k == "delete" then return function(self) self._shown = false; self._deleted = true end end
      return function(self, ...) self._calls[#self._calls + 1] = { k, ... }; return self end
    end })
    M.canvases[#M.canvases + 1] = c
    return c
  end }
-- click(x, y [, "right"]): a mouse button goes down at a point of the screen. As on a Mac:
--   * a canvas that is showing and has a mouse callback takes every click inside its frame, where it is drawn on and
--     where it is clear alike (libcanvas.m: mouseCallback() switches the window's ignoresMouseEvents off); a canvas
--     without a callback lets every click through;
--   * the callback is called only for an element with trackMouseDown under the pointer, with that element's id
--     (libcanvas.m mouseDown: the topmost such element whose shape holds the point). A click on the rest of the
--     canvas is taken and nothing is called (canvasMouseEvents, which would report those as "_canvas_", is off unless
--     asked for, and Jarvis never asks).
-- Returns the canvas that took the click and the id it reported (nil: no element), or nothing at all when the click
-- went through every Jarvis canvas to whatever is under them: the menu bar, a window. (Window levels aren't modelled:
-- of two listening canvases at one point, the one made last takes it.)
local function holds(e, c, px, py)
  local f = e.frame or { x = 0, y = 0, w = c._frame.w, h = c._frame.h }
  if e.type == "rectangle" then
    if px < f.x or py < f.y or px > f.x + f.w or py > f.y + f.h then return false end
    local r = e.roundedRectRadii and e.roundedRectRadii.xRadius or 0
    local cx = math.max(f.x + r, math.min(f.x + f.w - r, px))     -- the nearest point of the rectangle its corners are rounded from
    local cy = math.max(f.y + r, math.min(f.y + f.h - r, py))
    return (px - cx) ^ 2 + (py - cy) ^ 2 <= r * r + 1e-9
  elseif e.type == "circle" then
    return (px - e.center.x) ^ 2 + (py - e.center.y) ^ 2 <= e.radius ^ 2
  elseif e.type == "segments" then   -- a closed path, its curves taken as straight lines between their ends
    local inside, pts = false, e.coordinates
    local j = #pts
    for i = 1, #pts do
      local a, b = pts[i], pts[j]
      if ((a.y > py) ~= (b.y > py)) and (px < (b.x - a.x) * (py - a.y) / (b.y - a.y) + a.x) then inside = not inside end
      j = i
    end
    return inside
  end
  return false
end
function M.click(x, y, button)
  local was = M.buttons
  M.buttons = { [button or "left"] = true }
  local took, id
  for i = #M.canvases, 1, -1 do
    local c = M.canvases[i]
    local f = c._frame
    if c._shown and rawget(c, "_mouse") and x >= f.x and x < f.x + f.w and y >= f.y and y < f.y + f.h then
      took = c
      local n = 0
      while rawget(c, n + 1) do n = n + 1 end
      for k = n, 1, -1 do
        local e = rawget(c, k)
        if e.trackMouseDown and e.action ~= "skip" and holds(e, c, x - f.x, y - f.y) then id = e.id or k; break end
      end
      if id then c._mouse(c, "mouseDown", id, x - f.x, y - f.y) end
      break
    end
  end
  M.buttons = was
  return took, id
end
-- hs.drawing is deprecated in Hammerspoon and due to go: it is left out here so a new use fails the tests
M.buttons = { left = true }
hs.eventtap = {
  checkMouseButtons = function() return M.buttons end,
  new = function(types, fn) local t = obj("eventtap"); t.fn = fn; return t end,
  event = { types = { leftMouseDown = 1, leftMouseUp = 2, keyDown = 10, keyUp = 11, flagsChanged = 12 },
    properties = { mouseEventClickState = 1 },
    rawFlagMasks = { deviceRightAlternate = 0x40, deviceRightCommand = 0x10, deviceRightControl = 0x2000, secondaryFn = 0x800000, deviceLeftAlternate = 0x20 },
    newMouseEvent = function(kind, p)
      local e = { kind = kind, x = p.x, y = p.y, state = 0 }
      e.setProperty = function(self, prop, v) if prop == 1 then self.state = v end; return self end
      e.post = function(self) rec("mouseEvent", self.kind, self.x, self.y, self.state); return self end
      return e
    end,
    newSystemKeyEvent = function(k, down) return { post = function() rec("mediakey", k, down) end } end },
  keyStroke = function(mods, key) rec("keyStroke", table.concat(mods, "+"), key) end,
  keyStrokes = function(text) rec("keyStrokes", text) end,
  leftClick = function(p) rec("leftClick", p.x, p.y) end, rightClick = function(p) rec("rightClick", p.x, p.y) end,
}
hs.hotkey = {
  -- like the real one: nil (and no error) when the combination can't be registered
  bind = function(mods, key, pressed, released)
    if key == "taken" or key == "busy" then return nil end
    local h = obj("hotkey"); h.mods = mods; h.key = key; h.pressed = pressed; h.released = released; M.hotkeys[#M.hotkeys + 1] = h; return h
  end,
  assignable = function(mods, key) return key ~= "taken" end,
  new = function(mods, key, fn) local h = obj("hotkey"); h.fn = fn; return h end,
  systemAssigned = function(mods, key) if key == "taken" then return { enabled = true } end; return false end,
}
-- where Jarvis's icon is in the menu bar (hs.menubar:frame()): well to the right of the notch unless a test moves it;
-- false = not in the menu bar (frame() then gives nil); "missing" = a Hammerspoon whose menu bar items have no frame()
M.menubarFrame = { x = 1290, y = 0, w = 30, h = 38 }
hs.menubar = { new = function(inBar, autosave)
  local m = obj("menubar", { frame = function()
    if M.menubarFrame == "missing" then error("attempt to call a nil value (method 'frame')") end
    return M.menubarFrame or nil
  end }); m.autosave = autosave; M.menubar = m; return m end }
hs.chooser = { new = function(fn) local c = obj("chooser", { isVisible = function() return false end }); c.fn = fn; M.chooser = c; return c end }
hs.webview = {
  usercontent = { new = function(name) local u = obj("usercontent"); rawset(u, "setCallback", function(self, fn) self.fn = fn; M.usercontent = self; return self end); return u end },
  new = function(rect, prefs, uc)
    local v = obj("webview", { frame = false })
    v._level = "normal"
    rawset(v, "frame", function(self, f) if f then self._rect = f; return self end; return self._rect or rect end)
    rawset(v, "html", function(self, h) self._html = h; return self end)
    rawset(v, "windowCallback", function(self, fn) self._wcb = fn; return self end)
    -- in Hammerspoon this is not "raise once": it pins the window above everything (or above normal windows), for good
    rawset(v, "bringToFront", function(self, top) self._level = top and "screenSaver" or "floating"; return self end)
    rawset(v, "level", function(self, l) self._level = l; return self end)
    rawset(v, "hswindow", function(self) return { focus = function() self._focused = true end } end)
    M.webview = v; M.webviews[#M.webviews + 1] = v; return v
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
  -- its windows, from the fake desktop (like hs.application:allWindows / focusedWindow / mainWindow)
  a.allWindows = function() local out = {}; for _, w in ipairs(M.wins or {}) do if w:application() == a then out[#out + 1] = w end end; return out end
  a.focusedWindow = function() for _, w in ipairs(M.wins or {}) do if w:application() == a then return w end end end
  a.mainWindow = a.focusedWindow
  a.kill = function() rec("kill", name) end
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
-- M.cgWindows: what the window server lists (hs.window.list), as CGWindowListCopyWindowInfo names things. Tests put
-- other apps' menu bar icons here: { kCGWindowLayer = 25, kCGWindowOwnerName = "Dropbox", kCGWindowBounds = { X, Y, Width, Height } }
M.cgWindows = {}
hs.window = { list = function(all) rec("windowList", all); return M.cgWindows end,
  focusedWindow = function() return M.focused end, orderedWindows = function() return M.wins end,
  allWindows = function() return M.wins end, get = function(id) for _, w in ipairs(M.wins) do if w:id() == id then return w end end end, filter = filter }
-- M.running: the apps "open" right now (tests add to it). get() and find() are as loose as the real ones: part of a
-- name is enough, then window titles, and then what comes back is a window, not an app.
M.running = { SAFARI, NOTES }
M.app = app
M.win = win
local function loose(n)
  n = tostring(n):lower()
  for _, a in ipairs(M.running) do if a.name():lower():find(n, 1, true) then return a end end
  for _, w in ipairs(M.wins or {}) do if w:title():lower():find(n, 1, true) then return w end end
end
hs.application = { frontmostApplication = function() return M.front or SAFARI end, runningApplications = function() return M.running end,
  get = loose, find = loose,
  applicationsForBundleID = function(id) local out = {}; for _, a in ipairs(M.running) do if a.bundleID() == id then out[#out + 1] = a end end; return out end,
  launchOrFocus = function(n) rec("launch", n); return n ~= "Nope" end, launchOrFocusByBundleID = function(n) rec("launchBundle", n); return true end }
local cw = { screensDidLock = 1, screensDidUnlock = 2, screensaverDidStart = 3, screensaverDidStop = 4, systemWillSleep = 5,
  systemDidWake = 6, screensDidWake = 7 }
cw.new = function(fn) local w = obj("caffeinate"); w.fn = fn; M.caffeinate = w; return w end
M.session = {}   -- what macOS says about the login session; CGSSessionScreenIsLocked = true while the lock screen is up
hs.caffeinate = { watcher = cw, lockScreen = function() rec("lock") end, systemSleep = function() rec("sleep") end,
  sessionProperties = function() return M.session end }
M.volume, M.muted, M.micInUse = 40, false, false
local OUT = { volume = function() return M.volume end, setVolume = function(_, v) if M.volume == nil then return false end; M.volume = v; return true end,
  muted = function() return M.muted end, setMuted = function(_, m) M.muted = m end, name = function() return "MacBook Pro Speakers" end }
M.mic = { inUse = function() return M.micInUse end }
M.mic.watcherCallback = function(self, fn) self.fn = fn; return self end
M.mic.watcherStart = function(self) self.watching = true; return self end
M.mic.watcherStop = function(self) self.watching = false; return self end
hs.audiodevice = { defaultOutputDevice = function() return OUT end, defaultInputDevice = function() return M.mic end,
  watcher = { setCallback = function(fn) M.audioWatcher = fn end, start = function() end } }
M.idle = 0
hs.host = { idleTime = function() return M.idle end }
hs.battery = { percentage = function() return 81 end, isCharging = function() return true end, isCharged = function() return false end, powerSource = function() return "AC Power" end }
M.brightness = 50
hs.brightness = { get = function() return M.brightness end, set = function(v) if M.brightness == nil then return false end; M.brightness = v; return true end }
hs.mouse = { absolutePosition = function(p) if p then rec("mouseTo", p.x, p.y) end; return { x = 100, y = 100 } end }
M.clip = "copied"
hs.pasteboard = { getContents = function() return M.clip end, setContents = function(s) M.clip = s end }
hs.osascript = { applescript = function(src) rec("applescript", src); return true, true, {} end }
M.alertStyles = {}
hs.alert = { show = function(s, style, screen, seconds) M.alerts[#M.alerts + 1] = tostring(s); M.alertStyles[#M.alertStyles + 1] = style or false end }
hs.reload = function() rec("reload") end
hs.relaunch = function() rec("relaunch") end
hs.closePreferences = function() rec("closePreferences") end
hs.dockicon = { visible = function() return M.dockIcon == true end }
-- Like the real one, the map goes both ways: a name gives its key code, a code gives its name. Every name is known
-- except "nokey" (a typing mistake in mac.lua) and "capslock" as a hold key; a name not listed here is key code 1.
local CODES = { rightalt = 61, rightcmd = 54, rightctrl = 62, fn = 63, alt = 58, v = 9, h = 4, j = 38, l = 37, n = 45, m = 46, p = 35, o = 31, ["."] = 47 }
local NAMES = {}
for name, code in pairs(CODES) do NAMES[code] = name end
hs.keycodes = { map = setmetatable({}, { __index = function(_, k)
  if type(k) == "number" then return NAMES[k] end
  if k == "nokey" or k == "capslock" then return nil end
  return CODES[k] or 1
end }) }
hs.focus = function() end
-- blockAlert: the button M.alertAnswer names, else the first (Jarvis puts Cancel first, so a stray Return is safe)
hs.dialog = { textPrompt = function() return "Cancel", "" end,
  blockAlert = function(msg, info, one, two, style) M.alerted = msg; return M.alertAnswer or one end }
M.autoLaunch = false
hs.autoLaunch = function(v) if v ~= nil then M.autoLaunch = v end; return M.autoLaunch end

-- Accessibility: a window with a few controls
local function el(role, attrs, kids, actions)
  local e = { role = role, attrs = attrs or {}, pressed = 0 }
  e.attributeValue = function(self, name)
    if name == "AXRole" then return role end
    if name == "AXChildren" then return kids end
    return self.attrs[name]
  end
  -- setAttributeValue and performAction never raise: they answer the element, or false / nil when the app said no.
  -- A test sets `refuses` (a list of attribute names) or `actionResult` (false, or "none" for nil) on an element.
  e.setAttributeValue = function(self, name, v)
    for _, r in ipairs(self.refuses or {}) do if r == name then return nil, "refused" end end
    self.attrs[name] = v; rec("axset", role, name, v); return self
  end
  e.actionNames = function() return actions or {} end
  e.performAction = function(self, a)
    if self.actionResult == "none" then return nil, "couldn't send" end
    self.pressed = self.pressed + 1; rec("axpress", self.attrs.AXTitle or role, a)
    if self.actionResult == false then return false end
    return self
  end
  e.allAttributeValues = function(self)
    M.axAll = (M.axAll or 0) + 1
    if M.slowAX then M.clockSkew = (M.clockSkew or 0) + M.slowAX end   -- an app that takes that many seconds to answer
    local all = { AXRole = role, AXChildren = kids }
    for k, v in pairs(self.attrs) do all[k] = v end
    return all
  end
  e.pid = function(self) return self.ownerPid or 501 end
  e.isValid = function(self) return not self.gone end   -- a test sets gone when the window has changed under it
  return e
end
M.ax = {
  send = el("AXButton", { AXTitle = "Send", AXPosition = { x = 300, y = 400 }, AXSize = { w = 80, h = 24 } }, nil, { "AXPress" }),
  to = el("AXTextField", { AXDescription = "To", AXValue = "" }),
  off = el("AXButton", { AXTitle = "Disabled thing", AXEnabled = false }, nil, { "AXPress" }),
  label = el("AXStaticText", { AXValue = "Quote for Acme: 3 seats" }),
}
local TREE = el("AXWindow", { AXTitle = "Invoices" }, { el("AXGroup", {}, { M.ax.label, M.ax.to, M.ax.send, M.ax.off }) })
hs.axuielement = { windowElement = function() return TREE end, applicationElement = function() return TREE end,
  systemWideElement = function() return { setTimeout = function(_, n) M.axTimeout = n end } end }

-- hs.styledtext: text in runs, each with its own attributes. As in Hammerspoon, object .. object and object .. string
-- give a styled text; string .. object gives a plain string.
local ST = {}
ST.__index = ST
local function st(runs) return setmetatable({ _styled = true, runs = runs }, ST) end
function ST:getString() local t = {}; for _, r in ipairs(self.runs) do t[#t + 1] = r.text end; return table.concat(t) end
ST.__tostring = function(x) return x:getString() end
ST.__len = function(x) return #x:getString() end
ST.__concat = function(a, b)
  if type(a) ~= "table" then return tostring(a) .. tostring(b) end
  local runs = {}
  for _, r in ipairs(a.runs) do runs[#runs + 1] = r end
  if type(b) == "table" and b._styled then for _, r in ipairs(b.runs) do runs[#runs + 1] = r end
  else runs[#runs + 1] = { text = tostring(b), attrs = a.runs[#a.runs] and a.runs[#a.runs].attrs or {} } end
  return st(runs)
end
hs.styledtext = {
  new = function(text, attrs) return st({ { text = tostring(text), attrs = attrs or {} } }) end,
  defaultFonts = { system = { name = ".AppleSystemUIFont", size = 13 }, boldSystem = { name = ".AppleSystemUIFontBold", size = 13 },
    menu = { name = ".AppleSystemUIFont", size = 13 } },
}

M.image = function(name) local i = obj("image"); i.name = name; return i end
hs.image = { imageFromName = function(name) if name == nil or name == "" then return nil end; return M.image(name) end,
  systemImageNames = { StatusAvailable = "NSStatusAvailable", StatusPartiallyAvailable = "NSStatusPartiallyAvailable",
    StatusUnavailable = "NSStatusUnavailable", StatusNone = "NSStatusNone", Caution = "NSCaution" } }

M.dark = true
hs.host.interfaceStyle = function() return M.dark and "Dark" or nil end
M.display = { ReduceMotion = false, ReduceTransparency = false, IncreaseContrast = false, InvertColors = false, DifferentiateWithoutColor = false }
hs.screen.accessibilitySettings = function() return M.display end
hs.spaces = { watcher = { new = function(fn) local w = obj("spacewatcher"); w.fn = fn; M.spaces = w; return w end } }
M.apps = {}                                   -- bundle id → path, for apps that are "installed"
hs.application.pathForBundleID = function(id) return M.apps[id] end
-- What the person's own Hammerspoon config bound: { { idx = "⌃⌥H", msg = "⌃⌥H" } }. Hammerspoon writes idx as the signs
-- in the order ⌘⌃⌥⇧ (one ✧ for all four), then the key's name in capitals, or [#code] for a key without a name.
M.userHotkeys = {}
hs.hotkey.getHotkeys = function() return M.userHotkeys end
M.opened = {}
hs.urlevent = { openURL = function(url) M.opened[#M.opened + 1] = url; rec("openURL", url); return true end }
M.perm = { accessibility = true, screenRecording = true, microphone = false, camera = true }
M.asked = {}
local function perm(name) return function(ask) if ask then M.asked[#M.asked + 1] = name end; return M.perm[name] end end
hs.accessibilityState = perm("accessibility")
hs.screenRecordingState = perm("screenRecording")
hs.microphoneState = perm("microphone")
hs.cameraState = perm("camera")
hs.openConsole = function() rec("openConsole") end

package.preload["hs.ipc"] = function() return {} end
_G.hs = hs
-- control additions (tests/mac/lua_check_control.py): more of Hammerspoon, for app control and the system verbs
do
  local S = hs.screen.mainScreen()
  M.scale = 2
  S.currentMode = function() return { w = 1512, h = 982, scale = M.scale } end
  -- the element at a point of the screen belongs to M.atPid (Safari's 501 unless a test says otherwise)
  M.atPid = 501
  hs.axuielement.systemElementAtPosition = function(x, y)
    rec("elementAt", x, y)
    return { pid = function() return M.atPid end, attributeValue = function(_, n) if n == "AXRole" then return "AXButton" end; if n == "AXTitle" then return "Seven" end end,
      actionNames = function() return { "AXPress" } end }
  end
  hs.eventtap.event.types.leftMouseDragged = 6
  hs.eventtap.scrollWheel = function(off, mods, unit) rec("scroll", off[1], off[2], unit) end
  -- keys sent to one app (the application argument) are recorded as keyTo with that app's name
  hs.eventtap.keyStroke = function(mods, key, delay, app) rec("keyStroke", table.concat(mods, "+"), key); if app then rec("keyTo", app:name(), key) end end
  hs.eventtap.keyStrokes = function(text, app) rec("keyStrokes", text); if app then rec("keyTo", app:name(), text) end end
  -- Shortcuts: the person's list; a task for a path in M.fakeTask finishes at once with that exit code
  M.shortcuts = {}
  hs.shortcuts = { list = function() return M.shortcuts end }
  M.fakeTask = {}
  local realTask = hs.task.new
  hs.task.new = function(path, cb, args)
    if M.fakeTask[path] == nil then return realTask(path, cb, args) end
    local t = obj("task")
    rawset(t, "start", function(self) rec("task", path, table.unpack(args or {})); if cb then cb(M.fakeTask[path], "", M.fakeTask[path] == 0 and "" or "it broke") end; return self end)
    return t
  end
  -- players: nil means "not open"
  M.playing = {}
  hs.spotify = { isPlaying = function() return M.playing.Spotify end }
  hs.itunes = { isPlaying = function() return M.playing.Music end }
  -- keeping awake
  M.awake = false
  hs.caffeinate.set = function(kind, on) if kind == "displayIdle" then M.awake = on end; rec("caffeinate", kind, on) end
  hs.caffeinate.get = function(kind) if kind == "displayIdle" then return M.awake end end
  -- clipboard pictures
  M.clipImage = nil
  hs.pasteboard.readImage = function() return M.clipImage end
  hs.pasteboard.writeObjects = function(o) M.clipImage = o; return true end
  hs.pasteboard.readAllData = function() return { ["public.utf8-plain-text"] = M.clip } end
  hs.pasteboard.writeAllData = function(t) M.clip = t["public.utf8-plain-text"]; rec("clipRestored", M.clip); return true end
  hs.image.imageFromPath = function(p) local f = io.open(p, "r"); if not f then return nil end; f:close(); return M.image(p) end
  -- audio devices
  local function dev(name)
    local d = { _name = name }
    d.name = function() return name end
    d.setDefaultOutputDevice = function() M.outName = name; rec("audioOut", name); return true end
    d.setDefaultInputDevice = function() M.inName = name; rec("audioIn", name); return true end
    return d
  end
  M.outputs = { dev("MacBook Pro Speakers"), dev("AirPods Pro") }
  M.inputs = { dev("MacBook Pro Microphone"), dev("AirPods Pro") }
  hs.audiodevice.allOutputDevices = function() return M.outputs end
  hs.audiodevice.allInputDevices = function() return M.inputs end
  M.mic.name = function() return "MacBook Pro Microphone" end
  M.mic.inputVolume = function() return M.micVolume or 50 end
  M.mic.setInputVolume = function(_, v) M.micVolume = v; return true end
  M.mic.inputMuted = function() return M.micMuted == true end
  M.mic.setInputMuted = function(_, b) M.micMuted = b; return true end
  -- Spaces: two desktops on the one screen; moving a window fails like macOS does for a full-screen one
  M.spaceIds = { 1, 3 }
  hs.spaces.spacesForScreen = function() return M.spaceIds end
  hs.spaces.activeSpaceOnScreen = function() return 1 end
  hs.spaces.spaceType = function() return "user" end
  hs.spaces.gotoSpace = function(id) rec("gotoSpace", id); return true end
  hs.spaces.moveWindowToSpace = function(w, id) rec("moveToSpace", w:id(), id); if M.spaceRefuses then return nil, "not allowed for this window" end; return true end
  -- apps: force quit, menus, and finding one by its process id
  local function more(a)
    a.kill9 = function() rec("kill9", a:name()) end
    a.getMenuItems = function() return { { AXTitle = "File", AXChildren = { { { AXTitle = "New" }, { AXTitle = "" }, { AXTitle = "Save…" } } } },
      { AXTitle = "Edit", AXChildren = { { { AXTitle = "Paste" } } } } } end
    return a
  end
  for _, a in ipairs(M.running) do more(a) end
  local makeApp = M.app
  M.app = function(...) return more(makeApp(...)) end
  hs.application.applicationForPID = function(pid) for _, a in ipairs(M.running) do if a:pid() == pid then return a end end end
  -- Accessibility: build a control (like the one above) to add to the window: M.addControl(role, attrs, actions)
  -- toggles: an AXPress flips AXValue between 0 and 1 (a checkbox); M.ax.group is the group the controls are in
  local TREE = hs.axuielement.windowElement()
  M.ax.group = TREE:attributeValue("AXChildren")[1]
  function M.control(role, attrs, kids, actions, toggles)
    local e = { role = role, attrs = attrs or {}, pressed = 0 }
    e.attributeValue = function(self, name) if name == "AXRole" then return role end; if name == "AXChildren" then return kids end; return self.attrs[name] end
    e.setAttributeValue = function(self, name, v)
      for _, r in ipairs(self.refuses or {}) do if r == name then return nil, "refused" end end
      self.attrs[name] = v; rec("axset", role, name, v); return self
    end
    e.actionNames = function() return actions or {} end
    e.performAction = function(self, a)
      self.pressed = self.pressed + 1; rec("axpress", self.attrs.AXTitle or role, a)
      if toggles and a == "AXPress" then self.attrs.AXValue = (self.attrs.AXValue == 1) and 0 or 1 end
      return self
    end
    e.allAttributeValues = function(self) local all = { AXRole = role, AXChildren = kids }; for k, v in pairs(self.attrs) do all[k] = v end; return all end
    e.pid = function() return 501 end
    e.isValid = function() return true end
    return e
  end
  function M.addControl(e) local kids = M.ax.group:attributeValue("AXChildren"); kids[#kids + 1] = e; return e end
  -- the field with the keyboard (the To field), for jarvis-mac selection
  TREE.attrs.AXFocusedUIElement = M.ax.to
end

-- customisation additions (tests/mac/lua_check_customisation.py): the Mac voices, as macOS lists them (an id, and
-- attributes whose VoiceName is what `say -v` takes)
M.voices = { ["com.apple.voice.compact.en-GB.Daniel"] = "Daniel", ["com.apple.speech.synthesis.voice.samantha"] = "Samantha",
  ["com.apple.speech.synthesis.voice.BadNews"] = "Bad News" }
hs.speech = {
  availableVoices = function(full)
    local out = {}
    for id in pairs(M.voices) do out[#out + 1] = full and id or id:gsub("^com%.apple%.speech%.synthesis%.voice%.", "") end
    table.sort(out); return out
  end,
  attributesForVoice = function(id) local n = M.voices[id]; return n and { VoiceName = n, VoiceIdentifier = id } or nil end,
}
-- Lua under lupa has no io.popen, so the hs.fs.dir above always fails. With JARVIS_MOCK_LISTDIRS=1 in the environment
-- (lua_check_customisation.py sets it, for ~/.config/jarvis/mac.d) folders are listed for real; a missing folder
-- raises, like the real hs.fs.dir. Without it nothing changes for the other checks.
local mockDir = hs.fs.dir
hs.fs.dir = function(p)
  if os.getenv("JARVIS_MOCK_LISTDIRS") ~= "1" then return mockDir(p) end
  local tmp = os.tmpname()
  os.execute('ls -1a "' .. p .. '" > "' .. tmp .. '" 2>/dev/null')
  local names, i = {}, 0
  local f = io.open(tmp, "r")
  if f then for l in f:lines() do names[#names + 1] = l end; f:close() end
  os.remove(tmp)
  if #names == 0 then error("cannot open " .. p) end
  return function() i = i + 1; return names[i] end, nil
end
return M
