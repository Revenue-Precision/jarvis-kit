-- What `jarvis-mac <verb> ...` can do to this Mac. The command line sends {verb, args} as base64 JSON through the
-- `hs` tool; cli() runs the verb and answers {"ok":true,"result":...} or {"ok":false,"error":"..."}.
-- Add a verb by adding a function to A.verbs: its arguments are the words after the verb, its return value is printed.
local J = require("jarvis")
local U = J.util
local A = { verbs = {} }
local V = A.verbs

local function fail(msg) error({ jarvis = msg }, 0) end

-- ------------------------------------------------------------------------------------------------ windows and apps
local function winInfo(w)
  if not w then return nil end
  local f = w:frame()
  local app = w:application()
  local scr = w:screen()
  return {
    id = w:id(), app = app and app:name() or "", bundle = app and app:bundleID() or "", pid = app and app:pid() or 0,
    title = w:title() or "", x = math.floor(f.x), y = math.floor(f.y), w = math.floor(f.w), h = math.floor(f.h),
    screen = scr and scr:name() or "", focused = (hs.window.focusedWindow() == w), minimized = w:isMinimized(),
    fullscreen = w:isFullScreen(), standard = w:isStandard(),
  }
end

-- findWindow(target, strict) → a window, or nil
--   nothing / "front"   the window in front
--   "123"               the window with that id (jarvis-mac windows lists them)
--   "Safari"            the running app with that name or bundle id (or the one app whose name contains it): its own
--                       window, never another app's. An app that is running with no window gives nil.
--   "title:Quarterly"   a window whose title contains "Quarterly", in any app
--   anything else       when no running app has that name: a window whose title contains it, unless strict.
-- strict is for what changes something (press, set, close): a name is only ever an app there, so "press Send in Mail"
-- can't press Send in a browser tab called "Inbox - Gmail" while Mail is closed.
function A.findWindow(target, strict)
  if target == nil or target == "" or target == "front" then return hs.window.focusedWindow() end
  local s = tostring(target)
  if s:match("^%d+$") then return hs.window.get(tonumber(s)) end
  local byTitle = s:match("^[Tt]itle:%s*(.-)%s*$")
  if not byTitle then
    local app = A.findApp(s)
    if app then
      local w = app:focusedWindow() or app:mainWindow()
      if w then return w end
      for _, x in ipairs(app:allWindows() or {}) do if x:isStandard() then return x end end
      return (app:allWindows() or {})[1]
    end
    if strict then return nil end
    byTitle = s
  end
  local t = byTitle:lower()
  if t == "" then return nil end
  for _, w in ipairs(hs.window.orderedWindows()) do if (w:title() or ""):lower():find(t, 1, true) then return w end end
  for _, w in ipairs(hs.window.allWindows()) do   -- minimised and hidden windows too (this Space only: macOS shows no others)
    if (w:title() or ""):lower():find(t, 1, true) then return w end
  end
  return nil
end

-- needWindow(target, strict): the same, or a plain reason why not
function A.needWindow(target, strict)
  local w = A.findWindow(target, strict)
  if w then return w end
  if target == nil or target == "" or target == "front" then fail("no window is in front") end
  local s = tostring(target)
  if not s:match("^[Tt]itle:") and not s:match("^%d+$") then
    local app = A.findApp(s)
    if app then fail("'" .. (app:name() or s) .. "' is open but has no window") end
    if strict then
      fail("'" .. s .. "' isn't open (jarvis-mac apps lists what is). To pick a window by its title instead, write title:" .. s)
    end
  end
  fail("no window matches '" .. s .. "' (jarvis-mac windows lists them)")
end

-- findApp("Safari" | "com.apple.Safari" | part of a name) → a running app. The exact name (or bundle id) wins; failing
-- that, the one app in the Dock whose name contains it. Never a window title: "quit Code" must not quit Xcode, and a
-- browser tab called "Zoom pricing" is not Zoom. (hs.application.get is looser than this, so it isn't used.)
function A.findApp(name)
  if not name or name == "" then return hs.application.frontmostApplication() end
  local ok, byId = pcall(hs.application.applicationsForBundleID, name)
  if ok and type(byId) == "table" and byId[1] then return byId[1] end
  local want, partial, several = tostring(name):lower(), nil, false
  for _, a in ipairs(hs.application.runningApplications()) do
    local n = (a:name() or ""):lower()
    if n == want then return a end
    if a:kind() == 1 and n:find(want, 1, true) then
      if partial then several = true else partial = a end
    end
  end
  if several then return nil end
  return partial
end
local function needApp(name)
  local a = A.findApp(name)
  if not a then fail("'" .. tostring(name) .. "' isn't running (jarvis-mac apps lists what is; use the app's exact name)") end
  return a
end

function V.ping() return "pong" end
function V.version() return J.version end
function V.errors() return U.list(J.errors) end
-- status: how Hammerspoon itself is set, for jarvis doctor (things only Hammerspoon can tell)
function V.status()
  local function ask(fn) local ok, v = pcall(fn); if ok then return v end; return U.null end
  return {
    version = J.version,
    openAtLogin = ask(function() return hs.autoLaunch() == true end),
    dockIcon = ask(function() return hs.dockicon.visible() == true end),   -- with it showing, nothing of Jarvis can appear over a full-screen app
    island = (J.cfg.hud and J.cfg.hud.island) ~= false,
    mode = (J.hud and J.hud.mode) or "island",
    dark = U.dark(),
  }
end

function V.windows(all)
  local out = U.list({})
  local wins = (all == "--all") and hs.window.allWindows() or hs.window.orderedWindows()
  for _, w in ipairs(wins) do
    if all == "--all" or w:isStandard() then out[#out + 1] = winInfo(w) end
  end
  return out
end

function V.active()
  local w = hs.window.focusedWindow()
  if w then return winInfo(w) end
  local app = hs.application.frontmostApplication()
  return { id = 0, app = app and app:name() or "", bundle = app and app:bundleID() or "", title = "", pid = app and app:pid() or 0 }
end

function V.focus(target)
  local w = A.findWindow(target)
  if w then
    if w:isMinimized() then w:unminimize() end
    w:focus(); return winInfo(w)
  end
  if target and hs.application.launchOrFocus(target) then return "opened " .. target end
  fail("no window or app matches '" .. tostring(target) .. "'")
end

local units = {
  left = { 0, 0, 0.5, 1 }, right = { 0.5, 0, 0.5, 1 }, top = { 0, 0, 1, 0.5 }, bottom = { 0, 0.5, 1, 0.5 },
  max = { 0, 0, 1, 1 }, maximize = { 0, 0, 1, 1 }, full = { 0, 0, 1, 1 },
  ["left-third"] = { 0, 0, 1 / 3, 1 }, ["middle-third"] = { 1 / 3, 0, 1 / 3, 1 }, ["right-third"] = { 2 / 3, 0, 1 / 3, 1 },
  ["left-two-thirds"] = { 0, 0, 2 / 3, 1 }, ["right-two-thirds"] = { 1 / 3, 0, 2 / 3, 1 },
  ["top-left"] = { 0, 0, 0.5, 0.5 }, ["top-right"] = { 0.5, 0, 0.5, 0.5 },
  ["bottom-left"] = { 0, 0.5, 0.5, 0.5 }, ["bottom-right"] = { 0.5, 0.5, 0.5, 0.5 },
}
-- tile <where> [window]: left right top bottom max center left-third ... (halves and thirds of the window's screen)
function V.tile(where, target)
  local w = A.needWindow(target)
  where = (where or "max"):lower()
  if where == "center" or where == "centre" then w:centerOnScreen(nil, true, 0); return winInfo(w) end
  local u = units[where]; if not u then fail("tile: left, right, top, bottom, max, center, left-third, middle-third, right-third, top-left, ...") end
  if w:isFullScreen() then w:setFullScreen(false) end
  w:moveToUnit({ x = u[1], y = u[2], w = u[3], h = u[4] }, 0)
  return winInfo(w)
end

function V.move(x, y, target)
  local w = A.needWindow(target)
  w:setTopLeft({ x = tonumber(x) or 0, y = tonumber(y) or 0 }); return winInfo(w)
end

function V.resize(wd, ht, target)
  local w = A.needWindow(target)
  w:setSize({ w = tonumber(wd) or 800, h = tonumber(ht) or 600 }); return winInfo(w)
end

function V.fullscreen(mode, target)
  local w = A.needWindow(target)
  if mode == "on" then w:setFullScreen(true) elseif mode == "off" then w:setFullScreen(false) else w:toggleFullScreen() end
  return "ok"
end

function V.minimize(target) local w = A.needWindow(target); w:minimize(); return "ok" end
function V.close(target)
  local w = A.needWindow(target, true)   -- strict: closing is not something to do to a look-alike
  if w:close() == false then fail("that window has no close button") end
  return "ok"
end

-- screen next|prev [window]: move a window to the other display
function V.screen(dir, target)
  local w = A.needWindow(target)
  local s = w:screen()
  w:moveToScreen((dir == "prev" or dir == "previous") and s:previous() or s:next(), false, true, 0)
  return winInfo(w)
end

function V.screens()
  local out = U.list({})
  for _, s in ipairs(hs.screen.allScreens()) do
    local f = s:frame()
    out[#out + 1] = { name = s:name() or "", x = f.x, y = f.y, w = f.w, h = f.h, main = (s == hs.screen.primaryScreen()) }
  end
  return out
end

function V.apps()
  local out = U.list({})
  for _, a in ipairs(hs.application.runningApplications()) do
    if a:kind() == 1 then
      out[#out + 1] = { name = a:name() or "", bundle = a:bundleID() or "", pid = a:pid(), hidden = a:isHidden(),
        front = a:isFrontmost(), windows = #a:allWindows() }
    end
  end
  return out
end

function V.launch(name)
  if not name then fail("launch <App name or bundle id>") end
  if name:find("^[%w%-]+%.[%w%-%.]+$") and hs.application.launchOrFocusByBundleID(name) then return "opened " .. name end
  if hs.application.launchOrFocus(name) then return "opened " .. name end
  fail("couldn't open '" .. name .. "' (is it installed? try the exact name in /Applications)")
end

function V.quit(name)
  if not name or name == "" then fail("quit <App name>") end   -- never the app in front by accident
  local a = needApp(name)
  a:kill(); return "quit " .. (a:name() or name)
end

function V.hide(name) local a = needApp(name); a:hide(); return "ok" end
function V.unhide(name) local a = needApp(name); a:unhide(); return "ok" end
function V.running(name) return A.findApp(name) ~= nil end

-- menu "File > Export as PDF…" [app]: pick a menu item by its path, without touching the pointer
function V.menu(path, appName)
  local a = (appName and appName ~= "") and needApp(appName) or A.findApp(nil)
  if not a then fail("no app is in front") end
  local parts = {}
  for p in tostring(path or ""):gmatch("[^>]+") do parts[#parts + 1] = U.trim(p) end
  if #parts == 0 then fail('menu "File > Save" [app]') end
  if a:selectMenuItem(parts) then return "ok" end
  if #parts == 1 and a:selectMenuItem(parts[1]) then return "ok" end
  fail("no menu item '" .. path .. "' in " .. (a:name() or "the app") .. " (names must match exactly, including …)")
end

-- ------------------------------------------------------------------------------------------------ keys and pointer
local modNames = { cmd = "cmd", command = "cmd", ["⌘"] = "cmd", ctrl = "ctrl", control = "ctrl", ["⌃"] = "ctrl",
  alt = "alt", option = "alt", opt = "alt", ["⌥"] = "alt", shift = "shift", ["⇧"] = "shift", fn = "fn" }
local keyNames = { enter = "return", esc = "escape", del = "delete", backspace = "delete", ["page-up"] = "pageup",
  ["page-down"] = "pagedown", spacebar = "space" }
-- key "cmd+shift+t" | "return" | "escape": press a key combination in the front app
function V.key(combo)
  if not combo then fail('key "cmd+shift+t"') end
  local mods, key = {}, nil
  for part in tostring(combo):gmatch("[^+]+") do
    local p = U.trim(part):lower()
    if modNames[p] then mods[#mods + 1] = modNames[p] else key = keyNames[p] or p end
  end
  if combo:sub(-1) == "+" then key = "=" end
  if not key then fail("no key in '" .. combo .. "'") end
  hs.eventtap.keyStroke(mods, key, 20000)
  return "ok"
end

-- type "text": type it into whatever has the keyboard focus
function V.type(...)
  local text = table.concat({ ... }, " ")
  hs.eventtap.keyStrokes(text)
  return "ok"
end

-- clicks(p, count): left clicks that say which click they are. An app tells a double-click from two single clicks
-- by that number, not by the timing.
local function clicks(p, count)
  local E = hs.eventtap.event
  for n = 1, count do
    for _, kind in ipairs({ E.types.leftMouseDown, E.types.leftMouseUp }) do
      local e = E.newMouseEvent(kind, p)
      e:setProperty(E.properties.mouseEventClickState, n)
      e:post()
      hs.timer.usleep(20000)
    end
  end
end

-- click X Y [right|double]: a real click at screen coordinates. The pointer is put back afterwards.
function V.click(x, y, how)
  x, y = tonumber(x), tonumber(y); if not x or not y then fail("click X Y [right|double]") end
  local back = hs.mouse.absolutePosition()
  local p = { x = x, y = y }
  if J.cursor then J.cursor.flash(x, y) end
  if how == "right" then hs.eventtap.rightClick(p, 20000)
  elseif how == "double" then
    if not pcall(clicks, p, 2) then hs.eventtap.leftClick(p, 20000); hs.eventtap.leftClick(p, 20000) end
  else hs.eventtap.leftClick(p, 20000) end
  hs.mouse.absolutePosition(back)
  return "ok"
end

function V.pointer()
  local p = hs.mouse.absolutePosition(); return { x = math.floor(p.x), y = math.floor(p.y) }
end

-- ------------------------------------------------------------------------------------------------ screen, clipboard
-- screenshot FILE [window|screen] [target]: the focused (or named) window, or the whole screen it is on
local SHOT_TYPES = { jpg = "JPEG", jpeg = "JPEG", tif = "TIFF", tiff = "TIFF", gif = "GIF", bmp = "BMP" }
function V.screenshot(file, what, target)
  if not file then fail("screenshot FILE [window|screen] [window]") end
  -- Without Screen Recording macOS doesn't refuse: it hands over the wallpaper with no windows on it. So ask first.
  if type(hs.screenRecordingState) == "function" then
    local ok, allowed = pcall(hs.screenRecordingState)
    if ok and allowed == false then
      pcall(hs.screenRecordingState, true)   -- macOS shows its own question, once
      fail("macOS hasn't allowed Screen Recording for Hammerspoon yet, so Jarvis can't see the screen. Jarvis menu › Set Up Jarvis… has the button; then quit and reopen Hammerspoon if macOS asks.")
    end
  end
  local img, title, whole = nil, "", false
  if what ~= "screen" and target and target ~= "" then
    -- a named window: that window or nothing (a picture of whatever else is in front would be the wrong picture)
    local w = A.needWindow(target)
    img = w:snapshot(); title = w:title() or ""
    if not img then fail("'" .. title .. "' can't be photographed: it is minimised or on another Space") end
  elseif what ~= "screen" then
    local w = hs.window.focusedWindow()
    if w then img = w:snapshot(); title = w:title() or "" end
  end
  if not img then   -- the whole screen: asked for, or nothing in front to photograph
    local w = hs.window.focusedWindow()
    img = (w and w:screen() or hs.screen.mainScreen()):snapshot(); whole = true
  end
  if not img then fail("couldn't capture the screen") end
  -- true: one pixel in the file per pixel captured (without it a Retina picture is saved at twice the size each way);
  -- the kind of file follows its name
  local kind = SHOT_TYPES[(tostring(file):match("%.(%w+)$") or "png"):lower()] or "PNG"
  if not img:saveToFile(file, true, kind) then fail("couldn't write " .. file) end
  return { file = file, title = title, screen = whole }
end

function V.clipboard(what, ...)
  if what == "set" then hs.pasteboard.setContents(table.concat({ ... }, " ")); return "ok" end
  return hs.pasteboard.getContents() or ""
end

-- ------------------------------------------------------------------------------------------------ system
-- volume [N | +N | -N | mute | unmute]: read or set the output volume (0-100)
function V.volume(v)
  local d = hs.audiodevice.defaultOutputDevice(); if not d then fail("no output device") end
  if d:volume() == nil and v ~= "mute" and v ~= "unmute" then   -- a screen or speaker on HDMI / DisplayPort, some USB ones
    fail("the Mac can't set the volume of '" .. tostring(d:name() or "this output") .. "': use the buttons on the screen or speaker")
  end
  if v == "mute" then d:setMuted(true)
  elseif v == "unmute" then d:setMuted(false)
  elseif v then
    local cur = d:volume() or 0
    local s = tostring(v)
    local n = tonumber(s) or fail("volume N, +N, -N, mute or unmute")
    if s:sub(1, 1) == "+" or s:sub(1, 1) == "-" then n = cur + n end
    d:setVolume(math.max(0, math.min(100, n)))
  end
  return { volume = math.floor((d:volume() or 0) + 0.5), muted = d:muted() or false }
end

function V.brightness(v)
  if v then
    local cur = hs.brightness.get() or 50
    local s = tostring(v); local n = tonumber(s) or fail("brightness N, +N or -N")
    if s:sub(1, 1) == "+" or s:sub(1, 1) == "-" then n = cur + n end
    if hs.brightness.set(math.floor(math.max(0, math.min(100, n)))) == false then
      fail("this screen's brightness can't be set from the Mac (an external screen has its own buttons)")
    end
  end
  local now = hs.brightness.get()
  if now == nil then fail("this screen doesn't report its brightness") end
  return now
end

local function applescript(src)
  local ok, res, raw = hs.osascript.applescript(src)
  if not ok then fail("AppleScript: " .. tostring(raw and raw.NSLocalizedDescription or res)) end
  return res
end
A.applescript = applescript

function V.dark(mode)
  if mode == "on" or mode == "off" then
    applescript('tell application "System Events" to tell appearance preferences to set dark mode to ' .. (mode == "on" and "true" or "false"))
  elseif mode == "toggle" then
    applescript('tell application "System Events" to tell appearance preferences to set dark mode to not dark mode')
  end
  return applescript('tell application "System Events" to tell appearance preferences to return dark mode')
end

-- dnd on|off|status: macOS has no switch for Focus that a program may flip, so this runs two Shortcuts you make once
-- ("Jarvis Focus On" and "Jarvis Focus Off", each with the single action "Set Focus"). See docs/MAC.md.
function V.dnd(mode)
  local flag = J.state .. "dnd"
  if mode == "on" or mode == "off" then
    local name = (mode == "on") and "Jarvis Focus On" or "Jarvis Focus Off"
    local task = hs.task.new("/usr/bin/shortcuts", nil, { "run", name })
    if task then task:start() end
    if mode == "on" then U.write(flag, "on") else os.remove(flag) end
    return mode
  end
  return U.exists(flag) and "on" or "off"
end

function V.lock() hs.caffeinate.lockScreen(); return "ok" end
function V.sleep() U.after(0.5, function() hs.caffeinate.systemSleep() end); return "ok" end
function V.locked() return U.exists(J.state .. "locked") end

local mediaKeys = { playpause = "PLAY", play = "PLAY", pause = "PLAY", toggle = "PLAY", next = "NEXT",
  previous = "PREVIOUS", prev = "PREVIOUS" }
function V.media(what)
  local k = mediaKeys[(what or "playpause"):lower()]; if not k then fail("media playpause|next|previous") end
  hs.eventtap.event.newSystemKeyEvent(k, true):post()
  hs.eventtap.event.newSystemKeyEvent(k, false):post()
  return "ok"
end

function V.battery()
  return { percent = math.floor(hs.battery.percentage() or 0), charging = hs.battery.isCharging() or false,
    charged = hs.battery.isCharged() or false, source = hs.battery.powerSource() or "" }
end

function V.idle() return math.floor(hs.host.idleTime()) end

-- permissions [ask]: what macOS lets Hammerspoon do; "ask" brings up the system prompts
function V.permissions(ask)
  local prompt = (ask == "ask")
  local function state(fn)
    if type(fn) ~= "function" then return true end   -- an older Hammerspoon can't tell: don't cry wolf
    local ok, v = pcall(fn, prompt)
    if not ok then return true end
    return v == true
  end
  return { accessibility = state(hs.accessibilityState), screenRecording = state(hs.screenRecordingState),
    microphone = state(hs.microphoneState), camera = state(hs.cameraState) }
end

-- ------------------------------------------------------------------------------------------------ Jarvis's own UI
function V.notify(json)
  local ok, p = pcall(hs.json.decode, json or "")
  if not ok or type(p) ~= "table" then fail("notify <json>") end
  if not J.notify then fail("notifications didn't load") end
  return J.notify.send(p)
end
function V.alert(...) U.say(table.concat({ ... }, " "), 4); return "ok" end
function V.prompt() if not J.prompt then fail("the prompt didn't load") end; J.prompt.toggle(); return "ok" end
function V.tray(what) if not J.tray then fail("Needs you didn't load") end
  if what == "refresh" then J.tray.refresh() else J.tray.toggle() end; return "ok" end
-- hud [island|overlay|theme]: the mode.  hud say "text" [seconds]: a short line in the island (fails when the island is off,
-- so the caller can send a notification instead)
function V.hud(what, text, seconds)
  if not J.hud then fail("the island didn't load") end
  if what == "say" then
    if not J.hud.flash(text or "", tonumber(seconds) or 4) then fail("the island is switched off") end
    return "ok"
  end
  J.hud.reload(what); return J.hud.mode
end
function V.welcome() if not J.welcome then fail("the set-up window didn't load") end; return J.welcome.show() end
function V.reader(file, title) if not J.reader then fail("the reader didn't load") end; return J.reader.open(file, title) end
function V.keys() return J.keys and J.keys.describe() or U.list({}) end
-- shortcut <name>: one of Jarvis's keys as it is set on this Mac ("⌃⌥N"), so a message can name the real key
function V.shortcut(name)
  local k = J.keys and J.keys.text(name)
  if not k then fail("no key is set for '" .. tostring(name) .. "' (talk, prompt, look, tray, stop, mute, privacy, chat)") end
  return k
end
function V.reload() U.after(0.3, hs.reload); return "reloading" end

function V.ui(...) if not J.ax then fail("ax didn't load") end; return J.ax.tree(...) end
function V.press(...) if not J.ax then fail("ax didn't load") end; return J.ax.press(...) end
function V.set(...) if not J.ax then fail("ax didn't load") end; return J.ax.set(...) end
function V.read(...) if not J.ax then fail("ax didn't load") end; return J.ax.read(...) end

function V.help()
  local names = {}
  for k in pairs(V) do names[#names + 1] = k end
  table.sort(names); return table.concat(names, " ")
end

-- ------------------------------------------------------------------------------------------------ dispatcher
-- add(name, fn, help): a verb from another part of Jarvis, or from your own Lua in ~/.config/jarvis/mac.d/*.lua.
-- fn gets the arguments as strings and returns a value (shown as JSON) or raises error({ jarvis = "why" }, 0).
-- A verb Jarvis already has can't be replaced this way.
A.verbs, A.helps = V, {}
function A.add(name, fn, help)
  if type(name) ~= "string" or not name:match("^[%a][%w%-]*$") or type(fn) ~= "function" then error("add(name, fn): a plain name and a function") end
  if V[name] and not A.helps[name] then error("'" .. name .. "' is one of Jarvis's own verbs") end
  V[name] = fn; A.helps[name] = help or ""
  return true
end

function A.call(verb, args)
  local fn = V[verb]
  if not fn then return { ok = false, error = "unknown verb '" .. tostring(verb) .. "' (try: jarvis-mac help)" } end
  local ok, res = pcall(fn, table.unpack(args or {}))
  if ok then
    if res == nil then res = U.null end
    return { ok = true, result = res }
  end
  if type(res) == "table" and res.jarvis then return { ok = false, error = res.jarvis } end
  return { ok = false, error = tostring(res) }
end

-- cli(base64 of {"verb":..., "args":[...]}) → a JSON string. This is the one function the `hs` tool calls.
-- caller: who is asking (JARVIS_CALLER: "voice", "job:<id>", "agent:<name>"; the person otherwise), so that what one of
-- them listed (jarvis-mac ui) is not what another one presses by number.
function A.cli(b64)
  local ok, req = pcall(function() return hs.json.decode(hs.base64.decode(b64)) end)
  if not ok or type(req) ~= "table" then return U.json({ ok = false, error = "bad request" }) end
  A.caller = (type(req.caller) == "string" and req.caller ~= "") and req.caller or "person"
  local res = A.call(req.verb, req.args)
  A.caller = nil
  return U.json(res)
end

return A
