-- "Welcome to Jarvis": the set-up window. It opens by itself the first time Jarvis loads, and again whenever macOS
-- hasn't allowed Accessibility (without it Jarvis can't move a window or press a button). Later: Jarvis menu ›
-- Set Up Jarvis…, or `jarvis-mac welcome`.
--
-- It shows the three things macOS has to allow, each with a button and a tick that appears the moment it is allowed;
-- whether Claude is signed in, the speech model is there and which voice Jarvis has; and four things to try with the
-- keys as they are set on this Mac. Nothing in it needs Terminal.
-- The page is web/welcome.html; this file answers its buttons and keeps its ticks up to date.
-- welcome = false in ~/.config/jarvis/mac.lua stops it opening by itself.
local J = require("jarvis")
local U = J.util
local W = { ready = {}, asked = {}, busy = nil }
local FLAG = J.state .. "welcomed"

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

function W.state()
  local shown = (J.keys and J.keys.shown) or function() return nil end
  local look = U.display()
  local r = W.ready or {}
  return {
    name = U.kitEnv().JARVIS_USER_NAME or "",
    keys = { talk = shown("talk") or U.null, prompt = shown("prompt") or U.null, tray = shown("tray") or U.null, stop = shown("stop") or U.null },
    permissions = permissions(),
    asked = { accessibility = W.asked.accessibility == true, microphone = W.asked.microphone == true, screenRecording = W.asked.screenRecording == true },
    claude = r.claude or "unknown",
    stt = r.stt == true,
    voice = r.voice or "mac",
    busy = W.busy or U.null,
    dark = U.dark(),
    contrast = look.IncreaseContrast == true,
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

-- What only a script can tell: is Claude Code signed in, is the speech model there, which voice.
function W.refresh()
  U.runJSON("jarvis-mac", { "ready" }, function(v)
    if type(v) == "table" then W.ready = v end
    push()
  end)
  push()
end

local function openPane(which)
  local url = PANES[which]
  if url then pcall(hs.urlevent.openURL, url) end
end

-- The first click brings up macOS's own question (it asks only once). After that, or when macOS has already been
-- told no, the switch can only be flipped in System Settings, so the next click opens the right page there.
local function ask(which)
  local fn = STATE[which]
  if type(fn) ~= "function" then openPane(which); return end
  if W.asked[which] then openPane(which)
  else
    W.asked[which] = true
    local ok, allowed = pcall(fn, true)
    if not ok then openPane(which) end
    if ok and allowed == true then W.asked[which] = nil end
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
  end
end

function W.done()
  U.write(FLAG, os.date("%Y-%m-%d %H:%M") .. "\n")
  W.close()
end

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
    elseif b.open == "guide" then U.run("jarvis", { "mac" })
    elseif b.done then W.done()
    elseif b.close then W.close()
    elseif b.height and W.view then
      -- the window is as tall as the page, up to what the screen has room for (then it scrolls)
      local want = frame(math.floor(tonumber(b.height) or 640) + 28)
      local now = W.view:frame()
      if math.abs(want.h - now.h) > 2 then W.view:frame({ x = now.x, y = math.min(now.y, want.y), w = now.w, h = want.h }) end
    end
  end)
  local v = hs.webview.new(frame(700), { developerExtrasEnabled = false }, uc)
  U.opt(v, "windowStyle", { "titled", "closable", "miniaturizable" })
  U.opt(v, "windowTitle", "Jarvis")
  U.opt(v, "allowTextEntry", true)
  U.opt(v, "allowNewWindows", false)
  U.opt(v, "deleteOnClose", true)
  U.opt(v, "darkMode", U.dark())
  U.opt(v, "windowCallback", function(action)
    if action == "closing" then
      W.view = nil
      if W.timer then W.timer:stop(); W.timer = nil end
    end
  end)
  U.opt(v, "shadow", true)
  v:html(html)
  v:show(); pcall(hs.focus)   -- an ordinary window: in front now, behind other windows when you click them
  W.view = v
  W.timer = U.every(2, push)   -- the ticks follow System Settings while the window is open
  W.refresh()
  return "shown"
end

function W.start()
  -- macOS tells Hammerspoon the moment Accessibility changes. When it has just been allowed, Hammerspoon has to start
  -- afresh before it may watch keys and windows (its own documentation says so), so Jarvis restarts it: nobody should
  -- have to know that. This window comes back by itself, with the tick. A function your own Hammerspoon setup put
  -- there keeps running.
  local had = hs.accessibilityState() == true
  local before = hs.accessibilityStateCallback
  hs.accessibilityStateCallback = function(...)
    if type(before) == "function" then pcall(before, ...) end
    local now = hs.accessibilityState() == true
    push()
    if now and not had then
      U.say("Accessibility is allowed. One moment while Hammerspoon restarts…", 3)
      W.restart = U.after(1.5, function() if type(hs.relaunch) == "function" then hs.relaunch() else hs.reload() end end)
    end
    had = now
  end
  if J.cfg.welcome == false then return end
  local first = not U.exists(FLAG)
  if first or not had then
    W.opener = U.after(1.5, function() W.opener = nil; pcall(W.show) end)
  end
end

return W
