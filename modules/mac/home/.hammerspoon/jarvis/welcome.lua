-- "Welcome to Jarvis": the set-up window. It opens by itself the first time Jarvis loads, and again whenever macOS
-- hasn't allowed Accessibility (without it Jarvis can't move a window or press a button). Later: Jarvis menu ›
-- Set Up Jarvis…, `jarvis setup`, or `jarvis-mac welcome`.
--
-- It shows the three things macOS has to allow, each with a button and a tick that appears the moment it is allowed;
-- whether Claude is signed in, the speech model is there and which voice Jarvis has; and four things to try with the
-- keys as they are set on this Mac. Nothing in it needs Terminal.
-- The page is web/welcome.html; this file answers its buttons and keeps its ticks up to date.
-- welcome = false in ~/.config/jarvis/mac.lua stops it opening by itself.
local J = require("jarvis")
local U = J.util
local W = { ready = {}, asked = {}, busy = nil }
local FLAG = J.state .. "welcomed"            -- it has been shown once: after that it only opens when asked for
local AGAIN = J.state .. "welcome-again"      -- written just before Jarvis restarts Hammerspoon: open once more, with the tick
local ASKED = J.state .. "welcome-asked.json" -- which permissions macOS has already been asked for (it only asks once)

-- Where each switch lives in System Settings (the same addresses work on macOS 13, 14 and 15).
local PANES = {
  accessibility = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
  microphone = "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone",
  screenRecording = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture",
}
local STATE = { accessibility = hs.accessibilityState, microphone = hs.microphoneState, screenRecording = hs.screenRecordingState }

local function permissions()
  local r = J.api and J.api.call("permissions", {}) or {}
  return (r.ok and type(r.result) == "table") and r.result or {}
end

-- A first install asks once whether its person wants news about Jarvis (jarvis-hello): "ask" until they send an
-- address or say no. Only where the installer wrote JARVIS_HELLO=1 in kit.env: installs from before are never asked.
local HELLO = J.state .. "hello"
local function hello()
  if W.hello then return W.hello end   -- sending | sent | failed | invalid, while this window is open
  local env = U.kitEnv()
  if env.JARVIS_HELLO ~= "1" or U.exists(HELLO) then return "off" end
  return "ask"
end

function W.state()
  local shown = (J.keys and J.keys.shown) or function() return nil end
  local look = U.display()
  local r = W.ready or {}
  local p = permissions()
  local function asked(which) return W.asked[which] == true and p[which] ~= true end   -- what is allowed needs no asking
  return {
    name = U.kitEnv().JARVIS_USER_NAME or "",
    keys = { talk = shown("talk") or U.null, prompt = shown("prompt") or U.null, tray = shown("tray") or U.null, stop = shown("stop") or U.null },
    permissions = p,
    asked = { accessibility = asked("accessibility"), microphone = asked("microphone"), screenRecording = asked("screenRecording") },
    claude = r.claude or "unknown",
    stt = r.stt == true,
    voice = r.voice or "mac",
    busy = W.busy or U.null,
    hello = hello(),
    dark = U.dark(),
    contrast = look.IncreaseContrast == true,
    still = look.ReduceMotion == true,
    accent = (J.tray and J.tray.accent and J.tray.accent()) or U.null,   -- the system accent colour, "#rrggbb"
  }
end

local function page()
  local tpl = U.read(J.dir .. "web/welcome.html")
  if not tpl then return nil end
  local data = U.json(W.state())
  return (tpl:gsub("/%*DATA%*/null", function() return (data:gsub("</", "<\\/")) end, 1))
end

local function push()   -- hand the open page what is true now
  if W.view then pcall(function() W.view:evaluateJavaScript("update(" .. U.json(W.state()) .. ")") end) end
end

-- What only a script can tell: is Claude Code signed in, is the speech model there, which voice. It is asked when the
-- window opens, when it gets the keyboard back (you have been in Terminal or the browser), and now and then while
-- something is still to do.
function W.refresh()
  if W.checking then push(); return end
  W.checking = true
  local started = U.runJSON("jarvis-mac", { "ready" }, function(v)
    W.checking = false
    if type(v) == "table" then W.ready = v end
    push()
  end)
  if not started then W.checking = false end
  push()
end

local function openPane(which)
  local url = PANES[which]
  if url then pcall(hs.urlevent.openURL, url) end
end

-- The first click brings up macOS's own question. macOS asks only once, ever, so what has been asked is remembered
-- across restarts: after that (or when macOS was told no) the switch can only be flipped in System Settings, and the
-- button opens the right list there.
local function remember() U.write(ASKED, U.json(W.asked)) end
local function ask(which)
  local fn = STATE[which]
  if type(fn) ~= "function" then openPane(which); return end
  if W.asked[which] then openPane(which)
  else
    W.asked[which] = true
    local ok, allowed = pcall(fn, true)
    if not ok then openPane(which) end
    if ok and allowed == true then W.asked[which] = nil end
    remember()
  end
  push()
  U.after(1.5, push)
end

local function background(what, script, args)   -- a download: say so on the page, tick it when it's done
  if W.busy then return end
  W.busy = what; push()
  local started = U.run(script, args, function(code, out, err)
    W.busy = nil
    if code ~= 0 then U.say("That download didn't finish. " .. U.trim((err ~= "" and err or out)):sub(-140), 8) end
    W.refresh()
  end)
  if not started then W.busy = nil; push() end
end

local function run(what)
  if what == "setup-stt" then background(what, "jarvis-kit", { "setup-stt" })
  elseif what == "setup-voice" then background(what, "jarvis-kit", { "setup-voice" })
  elseif what == "claude-login" then
    -- signing in is Claude's own flow, in a terminal window: it opens the browser and comes back
    U.run("jarvis-term", { "run", "Sign in to Claude", J.home, J.bin .. "jarvis-claude-login" })
    W.watch = os.time() + 600   -- keep looking for the tick for ten minutes
  end
end

local function seen() if not U.exists(FLAG) then U.write(FLAG, os.date("%Y-%m-%d %H:%M") .. "\n") end end

function W.done() seen(); W.close() end

function W.close()
  if W.timer then W.timer:stop(); W.timer = nil end
  if W.view then local v = W.view; W.view = nil; pcall(function() v:delete() end) end
end

local function frame(h)
  local s = hs.screen.mainScreen():frame()
  local w = 640
  h = math.max(360, math.min(s.h - 40, h))
  return { x = s.x + (s.w - w) / 2, y = s.y + math.max(12, (s.h - h) / 3), w = w, h = h }
end

-- When Accessibility has just been allowed, Hammerspoon has to start afresh before it may watch keys and windows (its
-- own documentation says so), so Jarvis restarts it: nobody should have to know that. Hammerspoon stops everything it
-- started when it quits, so the restart waits for a download that is running.
local had = false   -- was Accessibility allowed the last time we looked
local function restart()
  if W.busy then W.restart = U.after(3, restart); return end
  if type(hs.relaunch) == "function" then hs.relaunch() else hs.reload() end
end
function W.axChanged()
  local now = hs.accessibilityState() == true
  if now and not had and not W.restart then
    if W.view then U.write(AGAIN, "1\n") end   -- this window comes back after the restart, with the tick
    U.say(W.busy and "Accessibility is allowed. Hammerspoon restarts when the download has finished."
      or "Accessibility is allowed. One moment while Hammerspoon restarts…", 4)
    W.restart = U.after(1.5, restart)
  end
  had = now
end

function W.show()
  if W.view then
    pcall(function() W.view:show() end); pcall(hs.focus); W.refresh(); return "shown"
  end
  local html = page()
  if not html then error({ jarvis = "welcome.html is missing" }, 0) end
  local uc = hs.webview.usercontent.new("jarvis")
  uc:setCallback(function(msg)
    local b = msg and msg.body
    if type(b) ~= "table" then return end
    if b.ask then ask(b.ask)
    elseif b.run then run(b.run)
    elseif b.try == "prompt" then if J.prompt then J.prompt.toggle() end
    elseif b.try == "tray" then if J.tray then J.tray.toggle() end
    elseif b.open == "guide" then U.run("jarvis", { "tips" })   -- what to say on day one
    elseif type(b.hello) == "string" then
      -- the address they typed, and only because they pressed Send
      W.hello = "sending"; push()
      local started = U.run("jarvis-hello", { "send", b.hello }, function(code)
        W.hello = code == 0 and "sent" or (code == 2 and "invalid" or "failed"); push()
      end)
      if not started then W.hello = "failed"; push() end
    elseif b.hello == false then
      U.run("jarvis-hello", { "skip" }, function() W.hello = nil; push() end)
    elseif b.done then W.done()
    elseif b.close then W.close()
    elseif b.height and W.view then
      -- the window is as tall as its content, up to what the screen has room for (then the page scrolls, with its
      -- buttons kept in view); the 28 is the title bar
      local want = frame(math.floor(tonumber(b.height) or 640) + 28)
      local now = W.view:frame()
      if math.abs(want.h - now.h) > 2 then W.view:frame({ x = now.x, y = math.min(now.y, want.y), w = now.w, h = want.h }) end
    end
  end)
  local v = hs.webview.new(frame(700), { developerExtrasEnabled = false }, uc)
  U.opt(v, "windowStyle", { "titled", "closable", "miniaturizable" })
  U.opt(v, "windowTitle", "Jarvis")
  U.opt(v, "titleVisibility", "hidden")   -- the traffic lights only: the page says what this window is
  U.opt(v, "allowTextEntry", true)
  U.opt(v, "allowNewWindows", false)
  U.opt(v, "deleteOnClose", true)
  U.opt(v, "darkMode", U.dark())
  U.opt(v, "windowCallback", function(action, _, state)
    if action == "closing" then
      W.view = nil
      if W.timer then W.timer:stop(); W.timer = nil end
    elseif action == "focusChange" and state == true then
      W.refresh()   -- back from Terminal or the browser: has Claude been signed in?
    end
  end)
  U.opt(v, "shadow", true)
  v:html(html)
  v:show(); pcall(hs.focus)   -- an ordinary window: in front now, behind other windows when you click them
  W.view = v
  -- the ticks follow System Settings while the window is open; Claude and the downloads are looked up less often
  local n = 0
  W.timer = U.every(2, function()
    n = n + 1
    W.axChanged()
    local waiting = (W.watch and os.time() <= W.watch) or W.ready.claude ~= "ok" or W.ready.stt ~= true
    if (W.ready or {}).claude == "ok" then W.watch = nil end
    if n % (W.watch and 5 or 10) == 0 and waiting and not W.busy then W.refresh() else push() end
  end)
  W.refresh()
  return "shown"
end

function W.start()
  local saved = U.readJSON(ASKED)
  if type(saved) == "table" then W.asked = saved end
  had = hs.accessibilityState() == true
  -- macOS tells Hammerspoon when Accessibility changes (for any app, so axChanged looks for itself, and looks again a
  -- moment later in case macOS answers late). A function your own Hammerspoon setup put there keeps running.
  local before = hs.accessibilityStateCallback
  hs.accessibilityStateCallback = function(...)
    if type(before) == "function" then pcall(before, ...) end
    push(); W.axChanged(); U.after(2, W.axChanged)
  end
  if J.cfg.welcome == false then return end
  local again = U.exists(AGAIN)
  if again then os.remove(AGAIN) end
  local first = not U.exists(FLAG)
  if first or again or not had then
    W.opener = U.after(1.5, function()
      W.opener = nil
      -- without Accessibility Hammerspoon opens its own Preferences window for the same reason: one window is enough
      if not had and type(hs.closePreferences) == "function" then pcall(hs.closePreferences) end
      if pcall(W.show) then seen() end   -- shown once: closing it any way you like counts
    end)
  end
end

return W
