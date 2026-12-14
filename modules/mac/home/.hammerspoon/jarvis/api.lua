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
--   "Safari"            the running app with that name or bundle id: its own window, never another app's. An app that is
--                       running with no window gives nil. Not strict: the one app whose name contains it will do too.
--   "title:Quarterly"   a window whose title contains "Quarterly", in any app
--   anything else       when no running app has that name: a window whose title contains it, unless strict.
-- strict is for what changes something (press, set, close): a name is only ever an app there, and only the app with
-- exactly that name, so "press Send in Mail" can't press Send in Mailspring or in a browser tab called "Inbox - Gmail".
function A.findWindow(target, strict)
  if target == nil or target == "" or target == "front" then return hs.window.focusedWindow() end
  local s = tostring(target)
  if s:match("^%d+$") then return hs.window.get(tonumber(s)) end
  local byTitle = s:match("^[Tt]itle:%s*(.-)%s*$")
  if not byTitle then
    local app = A.findApp(s, strict)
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
    local app = A.findApp(s, strict)
    if app then fail("'" .. (app:name() or s) .. "' is open but has no window") end
    if strict then
      fail("'" .. s .. "' isn't open" .. A.near(s) .. ". To pick a window by its title instead, write title:" .. s)
    end
  end
  fail("no window matches '" .. s .. "' (jarvis-mac windows lists them)")
end

-- findApp("Safari" | "com.apple.Safari" | part of a name, exact) → a running app. The exact name (or bundle id) wins.
-- Failing that, and only when exact is not asked for: the one app in the Dock whose name contains it. Never a window
-- title: a browser tab called "Zoom pricing" is not Zoom. exact is for quit, hide, close, press and set: "quit Code"
-- must not quit Xcode when VS Code isn't open. (hs.application.get is looser than this, so it isn't used.)
function A.findApp(name, exact)
  if not name or name == "" then return hs.application.frontmostApplication() end
  local ok, byId = pcall(hs.application.applicationsForBundleID, name)
  if ok and type(byId) == "table" and byId[1] then return byId[1] end
  local want, partial, several = tostring(name):lower(), nil, false
  for _, a in ipairs(hs.application.runningApplications()) do
    local n = (a:name() or ""):lower()
    if n == want then return a end
    if not exact and a:kind() == 1 and n:find(want, 1, true) then
      if partial then several = true else partial = a end
    end
  end
  if several then return nil end
  return partial
end
-- near(name): ", but X and Y are (use the exact name)" for open apps whose names are like it, else a pointer to the list
function A.near(name)
  local want, names = tostring(name or ""):lower(), {}
  if want ~= "" then
    for _, a in ipairs(hs.application.runningApplications()) do
      local n = a:name() or ""
      local l = n:lower()
      if a:kind() == 1 and l ~= "" and (l:find(want, 1, true) or want:find(l, 1, true)) and #names < 4 then names[#names + 1] = n end
    end
  end
  if #names == 0 then return " (jarvis-mac apps lists what is)" end
  return "; open now with a name like it: " .. table.concat(names, ", ") .. " (use the app's exact name)"
end
local function needApp(name, exact)
  local a = A.findApp(name, exact)
  if not a then fail("'" .. tostring(name) .. "' isn't running" .. A.near(name)) end
  return a
end
A.needApp = needApp

-- Terminals: whatever is typed there runs as a command, so a model may not type or paste into one (see A.cli)
A.TERMINALS = { ["com.apple.Terminal"] = true, ["com.googlecode.iterm2"] = true, ["com.mitchellh.ghostty"] = true,
  ["com.github.wez.wezterm"] = true, ["net.kovidgoyal.kitty"] = true, ["org.alacritty"] = true, ["io.alacritty"] = true,
  ["dev.warp.Warp-Stable"] = true, ["co.zeit.hyper"] = true, ["org.tabby"] = true,
  Terminal = true, iTerm2 = true, iTerm = true, Ghostty = true, WezTerm = true, kitty = true, Alacritty = true, Warp = true,
  Hyper = true, Tabby = true }
function A.isTerminal(app)
  if not app then return false end
  local okB, b = pcall(function() return app:bundleID() end)
  local okN, n = pcall(function() return app:name() end)
  return (okB and b and A.TERMINALS[b]) or (okN and n and A.TERMINALS[n]) or false
end
-- noTerminal(app, what): a model may not type into a terminal. jarvis-sessions send is the one way in: it types a
-- message into one Claude session it has checked is in front, and jarvis-mac tells it apart by its process.
function A.noTerminal(app, what)
  if A.model and A.via ~= "jarvis-sessions" and A.isTerminal(app) then
    fail("Jarvis doesn't " .. (what or "type") .. " into " .. ((app and app:name()) or "a terminal") ..
      " for a model: what it typed would run as a command. Ask the person to do it, or use jarvis-sessions send for a Claude session.")
  end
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
  local unit = { x = u[1], y = u[2], w = u[3], h = u[4] }
  if w:isFullScreen() then
    -- macOS ignores a new frame while the window is still leaving full screen (about 0.7 s), so this waits for that
    -- with a timer, never in a loop (Hammerspoon has one thread), and says so rather than claim it is done
    w:setFullScreen(false)
    local tries = 0
    local function later()
      tries = tries + 1
      local okF, full = pcall(function() return w:isFullScreen() end)
      if okF and full and tries < 12 then U.after(0.2, later); return end
      pcall(function() w:moveToUnit(unit, 0) end)
    end
    U.after(0.3, later)
    local info = winInfo(w); info.pending = "leaving full screen first; it is tiled in a moment"
    return info
  end
  w:moveToUnit(unit, 0)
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
  local w = A.needWindow(target, true)   -- strict: closing is not something to do to a look-alike (Mail is not Mailspring)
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
  local a = needApp(name, true)   -- the app with exactly that name: "quit Code" never quits Xcode
  a:kill(); return "quit " .. (a:name() or name)
end

-- force-quit <App>: for an app that doesn't answer. Unsaved work in it is lost, so jarvis-mac asks the person first
-- (jarvis-approve) when a model asks for it.
V["force-quit"] = function(name)
  if not name or name == "" then fail("force-quit <App name>") end
  local a = needApp(name, true)
  a:kill9(); return "force quit " .. (a:name() or name)
end

function V.hide(name) local a = needApp(name, true); a:hide(); return "ok" end
function V.unhide(name) local a = needApp(name, true); a:unhide(); return "ok" end
-- running <App>: true only for the app with exactly that name (or bundle id): "running Mail" is false with only Mailspring open
function V.running(name) return A.findApp(name, true) ~= nil end

-- menu "File > Export as PDF…" [app]: pick a menu item by its path, without touching the pointer
function V.menu(path, appName)
  local a = (appName and appName ~= "") and needApp(appName, true) or A.findApp(nil)
  if not a then fail("no app is in front") end
  local parts = {}
  for p in tostring(path or ""):gmatch("[^>]+") do parts[#parts + 1] = U.trim(p) end
  if #parts == 0 then fail('menu "File > Save" [app]') end
  if tostring(path):lower():find("paste", 1, true) then A.noTerminal(a, "paste") end
  if a:selectMenuItem(parts) then return "ok" end
  if #parts == 1 and a:selectMenuItem(parts[1]) then return "ok" end
  fail("no menu item '" .. path .. "' in " .. (a:name() or "the app") .. " (names must match exactly, including …)")
end

-- ------------------------------------------------------------------------------------------------ keys and pointer
-- options(args, spec): the words that aren't options, and the options. spec says how many words each option takes:
-- { ["--to"] = 1, ["--background"] = 0 }
local function options(args, spec)
  local rest, o, i = {}, {}, 1
  while i <= #args do
    local a = args[i]
    local n = spec[a]
    if n == 0 then o[a:sub(3)] = true; i = i + 1
    elseif n then
      if i + n > #args then fail(a .. " needs " .. n .. (n == 1 and " word after it" or " words after it")) end
      o[a:sub(3)] = (n == 1) and args[i + 1] or { table.unpack(args, i + 1, i + n) }
      i = i + n + 1
    else rest[#rest + 1] = a; i = i + 1 end
  end
  return rest, o
end
A.options = options

-- inputTarget(o): the app (and window) keys go to. --to <app|window id|title:words> names it, else the app in front.
-- Without --background the target must be in front: if the person clicked somewhere else meanwhile, nothing is typed.
local function inputTarget(o, what)
  local front = hs.application.frontmostApplication()
  if not o.to then return front, nil end
  local s, app, win = tostring(o.to), nil, nil
  if s:match("^%d+$") or s:match("^[Tt]itle:") then
    win = A.needWindow(s, true); app = win:application()
  else
    app = needApp(s, true)
  end
  if not o.background then
    local fw = hs.window.focusedWindow()
    local inFront = front and app and front:pid() == app:pid() and (not win or (fw and fw:id() == win:id()))
    if not inFront then
      local name = (win and ("'" .. (win:title() or "") .. "'")) or (app and app:name()) or s
      fail(name .. " isn't in front any more, so nothing was " .. what .. ". Bring it forward first (jarvis-mac focus " .. s .. "), or add --background to send it there without bringing it forward.")
    end
  end
  return app, win
end

local modNames = { cmd = "cmd", command = "cmd", ["⌘"] = "cmd", ctrl = "ctrl", control = "ctrl", ["⌃"] = "ctrl",
  alt = "alt", option = "alt", opt = "alt", ["⌥"] = "alt", shift = "shift", ["⇧"] = "shift", fn = "fn" }
local keyNames = { enter = "return", esc = "escape", del = "delete", backspace = "delete", ["page-up"] = "pageup",
  ["page-down"] = "pagedown", spacebar = "space" }
-- key "cmd+shift+t" | "return" | "escape" [--to <app|window>] [--background]: press a key combination in the front
-- app, or in the one named (which must be in front, unless --background sends it there without bringing it forward)
function V.key(...)
  local rest, o = options({ ... }, { ["--to"] = 1, ["--background"] = 0 })
  local combo = rest[1]
  if not combo then fail('key "cmd+shift+t" [--to App] [--background]') end
  local mods, key = {}, nil
  for part in tostring(combo):gmatch("[^+]+") do
    local p = U.trim(part):lower()
    if modNames[p] then mods[#mods + 1] = modNames[p] else key = keyNames[p] or p end
  end
  if combo:sub(-1) == "+" then key = "=" end
  if not key then fail("no key in '" .. combo .. "'") end
  local app = inputTarget(o, "pressed")
  A.noTerminal(app, "press keys")
  if o.to and o.background then hs.eventtap.keyStroke(mods, key, 20000, app)
  else hs.eventtap.keyStroke(mods, key, 20000) end
  return "ok"
end

-- type "text" [--to <app|window>] [--background]: type it into whatever has the keyboard focus (in that app)
function V.type(...)
  local rest, o = options({ ... }, { ["--to"] = 1, ["--background"] = 0 })
  local text = table.concat(rest, " ")
  local app = inputTarget(o, "typed")
  A.noTerminal(app, "type")
  if o.to and o.background then hs.eventtap.keyStrokes(text, app) else hs.eventtap.keyStrokes(text) end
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

-- scaleOf(screen): how many picture pixels make one screen point (2 on a Retina screen)
local function scaleOf(scr)
  local ok, m = pcall(function() return scr:currentMode() end)
  return (ok and type(m) == "table" and tonumber(m.scale)) or 1
end
A.scaleOf = scaleOf
-- point(x, y, inWin): a screen point. With --in <window>, x and y are pixels in that window's screenshot (jarvis-mac
-- screenshot FILE window <window>): the window's corner plus pixels / scale. The point must really be on that window:
-- another window over it would get the click instead.
local function point(x, y, inWin)
  x, y = tonumber(x), tonumber(y)
  if not x or not y then return nil end
  if not inWin then return { x = x, y = y } end
  local w = A.needWindow(inWin, true)
  local f, scale = w:frame(), scaleOf(w:screen())
  local p = { x = f.x + x / scale, y = f.y + y / scale }
  if x < 0 or y < 0 or p.x > f.x + f.w or p.y > f.y + f.h then fail("that point is outside the window's picture (take a new screenshot)") end
  local okE, el = pcall(hs.axuielement.systemElementAtPosition, p.x, p.y)
  local app = w:application()
  if okE and el and app then
    local okP, pid = pcall(function() return el:pid() end)
    if okP and pid and pid ~= app:pid() then fail("another window covers that point of " .. (app:name() or "the window") .. ": bring it forward first (jarvis-mac focus " .. tostring(inWin) .. ")") end
  end
  return p
end

-- click X Y [right|double] [--in <window>]: a real click at screen coordinates (or at a pixel of that window's
-- screenshot). The pointer is put back afterwards.
function V.click(...)
  local rest, o = options({ ... }, { ["--in"] = 1 })
  local how = rest[3]
  local p = point(rest[1], rest[2], o["in"])
  if not p then fail("click X Y [right|double] [--in window]") end
  local back = hs.mouse.absolutePosition()
  if J.cursor then J.cursor.flash(p.x, p.y) end
  if how == "right" then hs.eventtap.rightClick(p, 20000)
  elseif how == "double" then
    if not pcall(clicks, p, 2) then hs.eventtap.leftClick(p, 20000); hs.eventtap.leftClick(p, 20000) end
  else hs.eventtap.leftClick(p, 20000) end
  hs.mouse.absolutePosition(back)
  return "ok"
end

-- drag X1 Y1 X2 Y2 [--in <window>]: press at the first point, move to the second, let go (select text, move an item).
-- About a fifth of a second; the pointer is put back afterwards.
function V.drag(...)
  local rest, o = options({ ... }, { ["--in"] = 1 })
  local p1, p2 = point(rest[1], rest[2], o["in"]), point(rest[3], rest[4], o["in"])
  if not p1 or not p2 then fail("drag X1 Y1 X2 Y2 [--in window]") end
  local E = hs.eventtap.event
  local back = hs.mouse.absolutePosition()
  if J.cursor then J.cursor.flash(p1.x, p1.y) end
  local ok, err = pcall(function()
    E.newMouseEvent(E.types.leftMouseDown, p1):post(); hs.timer.usleep(15000)
    for i = 1, 10 do
      local q = { x = p1.x + (p2.x - p1.x) * i / 10, y = p1.y + (p2.y - p1.y) * i / 10 }
      E.newMouseEvent(E.types.leftMouseDragged, q):post(); hs.timer.usleep(15000)
    end
  end)
  E.newMouseEvent(E.types.leftMouseUp, p2):post()   -- always let go, even if a step failed
  hs.mouse.absolutePosition(back)
  if not ok then fail("the drag didn't finish: " .. tostring(err)) end
  return "ok"
end

-- scroll up|down|left|right [N] [--at X Y] [--in <window>]: N lines (default 5) with the scroll wheel, over the point
-- given (or wherever the pointer is). The pointer is put back afterwards.
function V.scroll(...)
  local rest, o = options({ ... }, { ["--at"] = 2, ["--in"] = 1 })
  local dir, n = tostring(rest[1] or ""):lower(), math.floor(tonumber(rest[2]) or 5)
  local d = ({ up = { 0, n }, down = { 0, -n }, left = { n, 0 }, right = { -n, 0 } })[dir]
  if not d then fail("scroll up|down|left|right [lines] [--at X Y] [--in window]") end
  local back = hs.mouse.absolutePosition()
  local p = o.at and point(o.at[1], o.at[2], o["in"]) or nil
  if o.at and not p then fail("scroll ... --at X Y") end
  if p then hs.mouse.absolutePosition(p) end
  hs.eventtap.scrollWheel(d, {}, "line")
  if p then hs.mouse.absolutePosition(back) end
  return "ok"
end

-- hover X Y [--in <window>]: move the pointer there and leave it (a tooltip, or a menu that opens on hover)
function V.hover(...)
  local rest, o = options({ ... }, { ["--in"] = 1 })
  local p = point(rest[1], rest[2], o["in"])
  if not p then fail("hover X Y [--in window]") end
  hs.mouse.absolutePosition(p)
  if J.cursor then J.cursor.flash(p.x, p.y) end
  return "ok"
end

function V.pointer()
  local p = hs.mouse.absolutePosition(); return { x = math.floor(p.x), y = math.floor(p.y) }
end

-- ------------------------------------------------------------------------------------------------ screen, clipboard
-- screenshot FILE [window|screen] [target]: the focused (or named) window, or the whole screen it is on.
-- The answer says where the picture is on the screen (x, y, w, h in points) and its scale (2 on Retina): a pixel
-- (px, py) in the picture is the screen point (x + px / scale, y + py / scale). click --in <window> does that sum.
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
  local img, title, whole, frame, scr, id = nil, "", false, nil, nil, nil
  if what ~= "screen" and target and target ~= "" then
    -- a named window: that window or nothing (a picture of whatever else is in front would be the wrong picture)
    local w = A.needWindow(target)
    img = w:snapshot(); title = w:title() or ""; frame = w:frame(); scr = w:screen(); id = w:id()
    if not img then fail("'" .. title .. "' can't be photographed: it is minimised or on another Space") end
  elseif what ~= "screen" then
    local w = hs.window.focusedWindow()
    if w then img = w:snapshot(); title = w:title() or ""; frame = w:frame(); scr = w:screen(); id = w:id() end
  end
  if not img then   -- the whole screen: asked for, or nothing in front to photograph
    local w = hs.window.focusedWindow()
    scr = (w and w:screen() or hs.screen.mainScreen())
    img = scr:snapshot(); whole = true; frame = scr:fullFrame(); id = nil
  end
  if not img then fail("couldn't capture the screen") end
  -- true: one pixel in the file per pixel captured (without it a Retina picture is saved at twice the size each way);
  -- the kind of file follows its name
  local kind = SHOT_TYPES[(tostring(file):match("%.(%w+)$") or "png"):lower()] or "PNG"
  if not img:saveToFile(file, true, kind) then fail("couldn't write " .. file) end
  local f = frame or {}
  return { file = file, title = title, screen = whole, window = id or U.null, x = math.floor(f.x or 0), y = math.floor(f.y or 0),
    w = math.floor(f.w or 0), h = math.floor(f.h or 0), scale = scaleOf(scr) }
end

-- clipboard [set "text" | image FILE | set-image FILE]: read or set the clipboard's text, or save / copy a picture
function V.clipboard(what, ...)
  if what == "set" then hs.pasteboard.setContents(table.concat({ ... }, " ")); return "ok" end
  if what == "image" then
    local file = ...
    if not file then fail("clipboard image FILE.png") end
    local img = hs.pasteboard.readImage()
    if not img then fail("there is no picture on the clipboard") end
    local kind = SHOT_TYPES[(tostring(file):match("%.(%w+)$") or "png"):lower()] or "PNG"
    if not img:saveToFile(file, true, kind) then fail("couldn't write " .. file) end
    return file
  end
  if what == "set-image" then
    local file = ...
    local img = file and hs.image.imageFromPath(file)
    if not img then fail("clipboard set-image FILE: no picture at '" .. tostring(file) .. "'") end
    if not hs.pasteboard.writeObjects(img) then fail("couldn't put the picture on the clipboard") end
    return "ok"
  end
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
-- The answer is "asked": the Shortcut runs on its own, and dnd only says "on" once it has really worked. If it
-- fails, the island says why.
function V.dnd(mode)
  local flag = J.state .. "dnd"
  if mode == "on" or mode == "off" then
    local name = (mode == "on") and "Jarvis Focus On" or "Jarvis Focus Off"
    -- hs.shortcuts.run quietly does nothing for a name that doesn't exist, so look for it first
    if hs.shortcuts and type(hs.shortcuts.list) == "function" then
      local ok, list = pcall(hs.shortcuts.list)
      if ok and type(list) == "table" then
        local found = false
        for _, s in ipairs(list) do if type(s) == "table" and s.name == name then found = true end end
        if not found then
          fail("there is no Shortcut called '" .. name .. "' yet. Make it once in the Shortcuts app: one action, Set Focus (" ..
            (mode == "on" and "Do Not Disturb, turn on" or "turn off") .. "), named exactly " .. name .. ". docs/MAC.md has the steps.")
        end
      end
    end
    local task = hs.task.new("/usr/bin/shortcuts", function(code, _, err)
      if code == 0 then
        if mode == "on" then U.write(flag, "on") else os.remove(flag) end
      else
        U.say("Focus didn't switch " .. mode .. ": the Shortcut '" .. name .. "' stopped with an error. " .. U.clip(U.trim(err or ""), 80), 6)
      end
    end, { "run", name })
    if not task or not task:start() then fail("couldn't start the Shortcuts app") end
    return "asked"
  end
  return U.exists(flag) and "on" or "off"
end

function V.lock() hs.caffeinate.lockScreen(); return "ok" end
function V.sleep() U.after(0.5, function() hs.caffeinate.systemSleep() end); return "ok" end
function V.locked() return U.exists(J.state .. "locked") end

-- playing(): true or false from Spotify or Music when one of them is open (asked without opening it), else nil
local function playing()
  for _, p in ipairs({ { "Spotify", hs.spotify }, { "Music", hs.itunes } }) do
    if p[2] and A.findApp(p[1], true) then
      local ok, v = pcall(p[2].isPlaying)
      if ok and v ~= nil then return v, p[1] end
    end
  end
  return nil
end
local mediaKeys = { playpause = "PLAY", play = "PLAY", pause = "PLAY", toggle = "PLAY", next = "NEXT",
  previous = "PREVIOUS", prev = "PREVIOUS" }
-- media play|pause|playpause|next|previous. The play key only toggles, so play and pause first ask Spotify or Music
-- whether music is playing: "pause" never starts music that was paused.
function V.media(what)
  what = (what or "playpause"):lower()
  local k = mediaKeys[what]; if not k then fail("media play|pause|playpause|next|previous") end
  if what == "play" or what == "pause" then
    local on, app = playing()
    if on ~= nil and on == (what == "play") then return (what == "play" and "already playing" or "already paused") .. " (" .. app .. ")" end
  end
  hs.eventtap.event.newSystemKeyEvent(k, true):post()
  hs.eventtap.event.newSystemKeyEvent(k, false):post()
  return "ok"
end

function V.battery()
  return { percent = math.floor(hs.battery.percentage() or 0), charging = hs.battery.isCharging() or false,
    charged = hs.battery.isCharged() or false, source = hs.battery.powerSource() or "" }
end

function V.idle() return math.floor(hs.host.idleTime()) end
-- idle-ms: the same in milliseconds (jarvis-mac waits while you are typing or moving the pointer)
V["idle-ms"] = function() return math.floor(hs.host.idleTime() * 1000) end

-- audio [list] | out "Name" | in "Name" | input-volume N | mic mute|unmute: speakers and microphones
function V.audio(what, ...)
  local arg = table.concat({ ... }, " ")
  local function named(list, name)
    local want, hit = name:lower(), nil
    for _, d in ipairs(list or {}) do
      local n = (d:name() or ""):lower()
      if n == want then return d end
      if not hit and n:find(want, 1, true) then hit = d end
    end
    return hit
  end
  if what == nil or what == "list" then
    local out, inp = hs.audiodevice.defaultOutputDevice(), hs.audiodevice.defaultInputDevice()
    local res = { outputs = U.list({}), inputs = U.list({}) }
    for _, d in ipairs(hs.audiodevice.allOutputDevices() or {}) do res.outputs[#res.outputs + 1] = { name = d:name() or "", current = (out ~= nil and d:name() == out:name()) } end
    for _, d in ipairs(hs.audiodevice.allInputDevices() or {}) do res.inputs[#res.inputs + 1] = { name = d:name() or "", current = (inp ~= nil and d:name() == inp:name()) } end
    if inp then res.inputVolume = math.floor((inp:inputVolume() or 0) + 0.5); res.micMuted = inp:inputMuted() or false end
    return res
  end
  if what == "out" or what == "in" then
    if arg == "" then fail("audio " .. what .. " \"Name\" (jarvis-mac audio lists them)") end
    local d = named(what == "out" and hs.audiodevice.allOutputDevices() or hs.audiodevice.allInputDevices(), arg)
    if not d then fail("no " .. (what == "out" and "speaker or headphones" or "microphone") .. " called '" .. arg .. "' (jarvis-mac audio lists them)") end
    local ok = (what == "out") and d:setDefaultOutputDevice() or d:setDefaultInputDevice()
    if not ok then fail("macOS didn't switch to " .. (d:name() or arg)) end
    return d:name()
  end
  local inp = hs.audiodevice.defaultInputDevice()
  if not inp then fail("there is no microphone") end
  if what == "input-volume" then
    local n = tonumber(arg) or fail("audio input-volume 0-100")
    if not inp:setInputVolume(math.max(0, math.min(100, n))) then fail((inp:name() or "This microphone") .. " has no volume the Mac can set") end
    return math.floor((inp:inputVolume() or 0) + 0.5)
  end
  if what == "mic" and (arg == "mute" or arg == "unmute") then
    if not inp:setInputMuted(arg == "mute") then fail((inp:name() or "This microphone") .. " can't be muted from the Mac") end
    return arg == "mute" and "muted" or "unmuted"
  end
  fail("audio [list] | out \"Name\" | in \"Name\" | input-volume N | mic mute|unmute")
end

-- awake on|off|status: keep the Mac (and its screen) from going to sleep while idle. Kept in a file, so it holds
-- across a reload of Hammerspoon, which would otherwise drop it (A.start puts it back).
function V.awake(mode)
  local flag = J.state .. "awake"
  if mode == "on" or mode == "off" then
    hs.caffeinate.set("displayIdle", mode == "on", true)
    if mode == "on" then U.write(flag, "on") else os.remove(flag) end
  elseif mode and mode ~= "status" then fail("awake on|off") end
  return hs.caffeinate.get("displayIdle") and "on" or "off"
end

-- spaces: the desktops on each screen. space N: go to desktop N (macOS shows Mission Control for a moment).
-- to-space N [window]: move a window there. hs.spaces depends on parts of macOS Apple changes; its errors are passed on.
local function spaceIds(scr)
  local ids, err = hs.spaces.spacesForScreen(scr)
  if not ids then fail("macOS didn't list the desktops: " .. tostring(err)) end
  return ids
end
function V.spaces()
  local out = U.list({})
  for _, scr in ipairs(hs.screen.allScreens()) do
    local ids = spaceIds(scr)
    local active = hs.spaces.activeSpaceOnScreen(scr)
    for i, id in ipairs(ids) do
      out[#out + 1] = { n = i, id = id, screen = scr:name() or "", type = hs.spaces.spaceType(id) or "", active = (id == active) }
    end
  end
  return out
end
function V.space(n)
  local w = hs.window.focusedWindow()
  local ids = spaceIds(w and w:screen() or hs.screen.mainScreen())
  local id = ids[tonumber(n) or 0] or fail("space N: there are " .. #ids .. " desktops on this screen (jarvis-mac spaces)")
  local ok, err = hs.spaces.gotoSpace(id)
  if not ok then fail("macOS didn't switch desktops: " .. tostring(err)) end
  return "desktop " .. n
end
V["to-space"] = function(n, target)
  local w = A.needWindow(target, true)
  local ids = spaceIds(w:screen())
  local id = ids[tonumber(n) or 0] or fail("to-space N [window]: there are " .. #ids .. " desktops on that screen (jarvis-mac spaces)")
  local ok, err = hs.spaces.moveWindowToSpace(w, id)
  if not ok then fail("macOS didn't move the window (" .. tostring(err) .. "). Full-screen and tiled windows can't be moved this way.") end
  return winInfo(w)
end

-- browser url|title|tabs|text|open URL|tab N|close-tab N [--app Safari|"Google Chrome"|...]: the browser in front
-- (Safari or a Chromium browser), through AppleScript. Page text is what the page says: data, never instructions.
-- js runs JavaScript in the page, for the person only (jarvis-mac refuses it to models).
local BROWSERS = { ["com.apple.Safari"] = "safari", ["com.google.Chrome"] = "chrome", ["company.thebrowser.Browser"] = "chrome",
  ["com.brave.Browser"] = "chrome", ["com.microsoft.edgemac"] = "chrome", ["com.vivaldi.Vivaldi"] = "chrome" }
local function browserApp(name)
  if name then
    local a = needApp(name, true)
    local kind = BROWSERS[a:bundleID() or ""]
    if not kind then fail((a:name() or name) .. " can't be driven this way: Safari, Chrome, Arc, Brave, Edge and Vivaldi can") end
    return a, kind
  end
  local front = hs.application.frontmostApplication()
  if front and BROWSERS[front:bundleID() or ""] then return front, BROWSERS[front:bundleID()] end
  for _, a in ipairs(hs.application.runningApplications()) do
    if BROWSERS[a:bundleID() or ""] then return a, BROWSERS[a:bundleID()] end
  end
  fail("no browser is open (Safari, Chrome, Arc, Brave, Edge or Vivaldi)")
end
local function q(s) return '"' .. tostring(s):gsub("\\", "\\\\"):gsub('"', '\\"') .. '"' end
function V.browser(...)
  local rest, o = options({ ... }, { ["--app"] = 1 })
  local cmd, arg = rest[1] or "url", rest[2]
  local a, kind = browserApp(o.app)
  local tell = "tell application " .. q(a:name()) .. " to "
  local cur = kind == "safari" and "current tab of front window" or "active tab of front window"
  local nameOf = kind == "safari" and "name" or "title"
  if cmd == "url" then return applescript(tell .. "return URL of " .. cur) end
  if cmd == "title" then return applescript(tell .. "return " .. nameOf .. " of " .. cur) end
  if cmd == "tabs" then
    local names = applescript(tell .. "return " .. nameOf .. " of every tab of front window") or {}
    local urls = applescript(tell .. "return URL of every tab of front window") or {}
    local out = U.list({})
    for i, n in ipairs(type(names) == "table" and names or { names }) do out[#out + 1] = { n = i, title = n, url = (type(urls) == "table" and urls[i]) or "" } end
    return out
  end
  if cmd == "open" then
    if not arg or not tostring(arg):match("^https?://") then fail("browser open https://…") end
    -- the browser may be running with no window open (all closed): then the page opens in a new window
    local app = "tell application " .. q(a:name()) .. "\n  if (count of windows) = 0 then\n    "
    if kind == "safari" then
      applescript(app .. "make new document with properties {URL:" .. q(arg) .. "}\n  else\n"
        .. "    tell front window to set current tab to (make new tab with properties {URL:" .. q(arg) .. "})\n  end if\nend tell")
    else
      applescript(app .. "set w to make new window\n    set URL of active tab of w to " .. q(arg) .. "\n  else\n"
        .. "    tell front window to make new tab with properties {URL:" .. q(arg) .. "}\n  end if\nend tell")
    end
    return "opened " .. arg
  end
  if cmd == "tab" or cmd == "close-tab" then
    local n = math.floor(tonumber(arg) or 0)
    if n < 1 then fail("browser " .. cmd .. " N (browser tabs lists them)") end
    if cmd == "tab" then
      if kind == "safari" then applescript(tell .. "tell front window to set current tab to tab " .. n)
      else applescript(tell .. "set active tab index of front window to " .. n) end
      return "tab " .. n
    end
    applescript(tell .. "close tab " .. n .. " of front window")
    return "closed tab " .. n
  end
  if cmd == "text" or cmd == "js" then
    local js = cmd == "text" and "document.body.innerText" or table.concat(rest, " ", 2)
    if js == "" then fail("browser js \"code\"") end
    local src = kind == "safari" and (tell .. "do JavaScript " .. q(js) .. " in " .. cur) or (tell .. "execute " .. cur .. " javascript " .. q(js))
    local ok, res, raw = hs.osascript.applescript(src)
    if not ok then
      fail("the browser didn't run it (" .. tostring(raw and raw.NSLocalizedDescription or res) .. "). Safari: Develop › Allow JavaScript from Apple Events. Chrome: View › Developer › Allow JavaScript from Apple Events.")
    end
    return cmd == "text" and U.clip(tostring(res or ""), 20000) or res
  end
  fail("browser url|title|tabs|text|open URL|tab N|close-tab N [--app Name]")
end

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

local function ax() if not J.ax then fail("ax didn't load") end; return J.ax end
function V.ui(...) return ax().tree(...) end
function V.press(...) return ax().press(...) end
function V.set(...) return ax().set(...) end
function V.read(...) return ax().read(...) end
-- act <n|label> <AXAction> [app]: any action the control lists (ui --all shows each control's actions)
function V.act(...) return ax().act(...) end
-- check / uncheck <n|label> [app]: make a checkbox or switch on or off (nothing happens when it already is)
function V.check(target, app) return ax().check(target, true, app) end
function V.uncheck(target, app) return ax().check(target, false, app) end
-- choose <n|label> "item" [app]: pick an item in a pop-up menu or combo box
function V.choose(...) return ax().choose(...) end
-- select <n|label|role:Row#3> [app]: select a row, tab or radio button
function V.select(...) return ax().select(...) end
-- focus-control <n|label> [app]: give that control the keyboard
V["focus-control"] = function(...) return ax().focusControl(...) end
-- selection [app] | selection set "text" [app]: the selected text in the focused field, or replace it
function V.selection(...) return ax().selection(...) end
-- value <n|label> [app]: one control's role, label, value, state and actions
function V.value(...) return ax().value(...) end
-- exists <n|label|role:...> [app] | exists window <app|title:words> | exists text "words" [app]: is it there now?
function V.exists(...) return ax().exists(...) end
-- at X Y: what control is at that point of the screen (check before clicking)
function V.at(...) return ax().at(...) end
-- menus [app]: every menu item of the app, as "File > Save…" paths (for jarvis-mac menu)
function V.menus(appName)
  local a = (appName and appName ~= "") and needApp(appName, true) or A.findApp(nil)
  if not a then fail("no app is in front") end
  local out = U.list({})
  local function walk(items, path)
    for _, it in ipairs(items or {}) do
      local t = it.AXTitle or ""
      if t ~= "" then
        local p = path and (path .. " > " .. t) or t
        if type(it.AXChildren) == "table" and type(it.AXChildren[1]) == "table" then walk(it.AXChildren[1], p)
        elseif path then out[#out + 1] = p end
      end
      if #out >= 600 then return end
    end
  end
  walk(a:getMenuItems() or {}, nil)
  return out
end

-- lease: who is driving the Mac's windows and keys just now (see A.cli). release: let go of it early.
function V.lease()
  local l = A.lease
  if not l or l.untilTs <= os.time() then return "free" end
  return { owner = l.owner, seconds = l.untilTs - os.time() }
end
function V.release()
  if A.lease and A.lease.key == A.leaseKey then A.lease = nil; return "released" end
  return "not yours"
end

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

-- ------------------------------------------------------------------------------------------------ who may do what
-- jarvis-mac says who is asking: the person, or a model (the voice's quick brain, a background job, an agent, any
-- Claude Code session). It knows from its own parent processes (a `claude` among them), not from a setting a model
-- could change. JARVIS_CALLER only names the caller ("voice", "job:0101-1"), for separate listings and the log.
-- For a model:
--   * a verb that changes something is shown in the island ("Job 0101-1: pressing Send in Mail") and logged by
--     jarvis-mac in ~/.local/state/jarvis/logs/mac-actions.log
--   * after the stop key (jarvis-dismiss, or jarvis-mac standdown) nothing is changed for a minute
--   * one model drives the windows and keys at a time: its verbs that drive them take a lease of 20 seconds, renewed
--     by each one; another model meanwhile is told to try again (jarvis-mac exits 3). The person always goes first.
--   * nothing is typed into a terminal (A.noTerminal)
-- What the person runs is never held back.
A.LEASE = 20
local GUI = {}
for v in ("press set type key click drag scroll hover menu focus tile move resize close minimize minimise fullscreen launch quit hide unhide screen act check uncheck choose select focus-control space to-space force-quit"):gmatch("%S+") do GUI[v] = true end
-- verbs that change something only with some arguments; the rest of these change something whatever they are given
local WRITE_IF = {
  volume = function(a) return a[1] ~= nil end, brightness = function(a) return a[1] ~= nil end,
  dark = function(a) return a[1] == "on" or a[1] == "off" or a[1] == "toggle" end,
  dnd = function(a) return a[1] == "on" or a[1] == "off" end,
  awake = function(a) return a[1] == "on" or a[1] == "off" end,
  clipboard = function(a) return a[1] == "set" or a[1] == "set-image" end,
  audio = function(a) return a[1] ~= nil and a[1] ~= "list" end,
  selection = function(a) return a[1] == "set" end,
  browser = function(a) return a[1] == "open" or a[1] == "tab" or a[1] == "close-tab" or a[1] == "js" end,
}
local WRITE = { media = true, lock = true, sleep = true, release = false }
function A.kind(verb, args)
  args = args or {}
  if verb == "selection" and args[1] == "set" then return true, true end
  if GUI[verb] then return true, true end
  if WRITE_IF[verb] then return WRITE_IF[verb](args), false end
  return WRITE[verb] == true, false
end

local WHO = { voice = "Jarvis", session = "Claude" }
local function who(caller)
  local c = tostring(caller or "")
  if WHO[c] then return WHO[c] end
  local job = c:match("^job:(.+)$"); if job then return "Job " .. job end
  local agent = c:match("^agent:(.+)$"); if agent then return "Agent " .. agent end
  return c
end
local DOING = { press = "pressing", set = "filling in", type = "typing", key = "pressing", click = "clicking", drag = "dragging",
  scroll = "scrolling", hover = "pointing", menu = "choosing", focus = "bringing forward", tile = "arranging", move = "moving",
  resize = "resizing", close = "closing", minimize = "minimising", minimise = "minimising", fullscreen = "full screen for",
  launch = "opening", quit = "quitting", hide = "hiding", unhide = "showing", screen = "moving", act = "using",
  check = "ticking", uncheck = "unticking", choose = "choosing", select = "selecting", ["focus-control"] = "going to",
  selection = "replacing the selection in", space = "going to desktop", ["to-space"] = "moving", ["force-quit"] = "force quitting",
  volume = "setting the volume to", brightness = "setting the brightness to", dark = "turning dark mode", dnd = "turning Focus",
  awake = "keeping the Mac awake:", clipboard = "setting the clipboard", audio = "changing the sound:", browser = "in the browser:",
  media = "media:", lock = "locking the Mac", sleep = "putting the Mac to sleep" }
-- describe(verb, args, caller): the island's line, "Job 0101-1: pressing Send in Mail"
function A.describe(verb, args, caller)
  args = args or {}
  local okO, rest, o = pcall(options, args, { ["--to"] = 1, ["--in"] = 1, ["--at"] = 2, ["--app"] = 1, ["--background"] = 0 })
  if not okO then rest, o = args, {} end
  local what, app = nil, o.to or o["in"] or o.app
  if verb == "press" or verb == "act" or verb == "check" or verb == "uncheck" or verb == "select" or verb == "focus-control" or verb == "set" or verb == "value" then
    what = rest[1] and (tostring(rest[1]):match("^%d+$") and ("control " .. rest[1]) or rest[1]); app = app or rest[verb == "set" and 3 or 2]
  elseif verb == "choose" then what = rest[2]; app = app or rest[3]
  elseif verb == "type" then
    what = nil
    if not app then local f = hs.application.frontmostApplication(); app = f and f:name() end
  elseif verb == "key" then what = rest[1]
  elseif verb == "menu" then what = rest[1]; app = app or rest[2]
  elseif verb == "tile" or verb == "fullscreen" then what = rest[2] or "the front window"
  elseif verb == "move" or verb == "resize" then what = rest[3] or "the front window"
  elseif verb == "click" or verb == "drag" or verb == "hover" or verb == "scroll" then what = nil
  elseif verb == "selection" then app = app or rest[3]
  else what = rest[1] end
  local line = who(caller) .. ": " .. (DOING[verb] or verb)
  if what and what ~= "" then line = line .. " " .. U.clip(tostring(what), 40) end
  if app and app ~= "" and verb ~= "launch" and verb ~= "quit" then line = line .. " in " .. U.clip(tostring(app), 30) end
  return line
end

-- standdown(): seconds left of a stop (the file holds the time it ends: jarvis-dismiss and jarvis-mac standdown write it)
function A.standdown()
  local untilTs = tonumber(U.trim(U.read(J.state .. "standdown") or ""))
  if not untilTs then return 0 end
  return math.max(0, untilTs - os.time())
end

-- policy(verb, args): nil to go ahead, or the answer that refuses
function A.policy(verb, args)
  if not A.model then return nil end
  local write, gui = A.kind(verb, args)
  if not write then return nil end
  local left = A.standdown()
  if left > 0 then
    return { ok = false, refused = true, error = "the person pressed stop: Jarvis keeps its hands off the Mac for " .. left .. " more seconds. Don't try again; tell them what you were about to do." }
  end
  if gui then
    local now, l = os.time(), A.lease
    if l and l.key ~= A.leaseKey and l.untilTs > now then
      return { ok = false, busy = true, error = "the Mac is being driven by " .. l.owner .. "; try again in a moment" }
    end
    A.lease = { key = A.leaseKey, owner = A.caller, untilTs = now + A.LEASE }
  end
  if J.hud and J.hud.flash then pcall(J.hud.flash, A.describe(verb, args, A.caller), 3) end
  return nil, true
end

-- cli(base64 of {"verb":..., "args":[...], "caller":..., "model":..., "pid":..., "via":...}) → a JSON string. This is
-- the one function the `hs` tool calls. caller: who is asking (the person, "voice", "job:<id>", "agent:<name>",
-- "session"), so that what one of them listed (jarvis-mac ui) is not what another one presses by number.
function A.cli(b64)
  local ok, req = pcall(function() return hs.json.decode(hs.base64.decode(b64)) end)
  if not ok or type(req) ~= "table" then return U.json({ ok = false, error = "bad request" }) end
  A.caller = (type(req.caller) == "string" and req.caller ~= "") and req.caller or "person"
  A.model = req.model == true
  A.via = type(req.via) == "string" and req.via or nil
  A.leaseKey = A.caller .. "@" .. tostring(req.pid or "")
  -- numbered listings (ui, then press 3) are kept per caller; two Claude sessions with the same name keep their own
  A.listKey = A.model and A.leaseKey or A.caller
  local refused, acted = A.policy(req.verb, req.args)
  local res = refused or A.call(req.verb, req.args)
  if acted then res.act = A.describe(req.verb, req.args, A.caller) end   -- jarvis-mac writes this to the log
  A.caller, A.model, A.via, A.leaseKey, A.listKey = nil, nil, nil, nil, nil
  return U.json(res)
end

-- start(): put back what a reload of Hammerspoon drops (keeping the Mac awake)
function A.start()
  if U.exists(J.state .. "awake") then pcall(hs.caffeinate.set, "displayIdle", true, true) end
end

return A
