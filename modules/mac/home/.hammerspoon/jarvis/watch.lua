-- What Jarvis needs to know about the Mac as you use it. Nothing here leaves the machine.
--   locked      ~/.local/state/jarvis/locked exists while the screen is locked (jarvis-locked reads it: the morning
--               brief waits for the first unlock, "where was I?" runs when you come back)
--   activity    ~/.local/state/jarvis/activity.tsv  "epoch <tab> app <tab> window title"  for "where was I?" and the
--               task nudges (jarvis-nudge follows this file)
--   timeline    ~/.local/share/jarvis/self/timeline/DATE.jsonl, only with the self module (the weekly report)
--   mic-in-use  ~/.local/state/jarvis/mic-in-use exists while some app has the microphone open (a call): the
--               meeting guard keeps Jarvis quiet
local J = require("jarvis")
local U = J.util
local W = { last = "", idle = false }
local ACTIVITY = J.state .. "activity.tsv"

local function timelineOn()
  local t = J.cfg.timeline
  if t == true then return true end
  if t == false then return false end
  return U.exists(J.bin .. "jarvis-self-report")
end

local function timeline(ev, cls, title)
  if not timelineOn() then return end
  local dir = J.share .. "self/timeline"
  if not W.madeDir then hs.fs.mkdir(J.share .. "self"); hs.fs.mkdir(dir); W.madeDir = true end
  U.append(dir .. "/" .. os.date("%Y-%m-%d") .. ".jsonl",
    U.json({ ts = os.time(), ev = ev, cls = cls or "", title = title or "", ws = "", addr = "", via = "" }) .. "\n")
end

local function record(win, ev)
  if not win then return end
  local app = win:application()
  local cls = app and (app:name() or "") or ""
  local title = (win:title() or ""):gsub("[\t\n\r]", " ")
  title = title:gsub("^[^%w%(%[]+", "")   -- leading spinner / status glyphs, as on Omarchy
  local key = cls .. "\t" .. title
  if key == W.last then return end
  W.last = key
  U.append(ACTIVITY, os.time() .. "\t" .. key .. "\n")
  timeline(ev or "focus", cls, title)
end

local function trimActivity()   -- keep about two days
  local s = U.read(ACTIVITY); if not s or #s < 2000000 then return end
  local cutoff, keep = os.time() - 2 * 86400, {}
  for line in s:gmatch("[^\n]+") do
    local ts = tonumber(line:match("^(%d+)\t"))
    if ts and ts > cutoff then keep[#keep + 1] = line end
  end
  U.write(ACTIVITY, table.concat(keep, "\n") .. "\n")
end

local function micInUse()
  local d = hs.audiodevice.defaultInputDevice()
  if not d then return false end
  local ok, used = pcall(function() return d:inUse() end)
  return ok and used == true
end

-- Jarvis's own recording (hold-to-talk, the wake word) also opens the microphone: that isn't a call.
local function jarvisListening()
  -- hold-to-talk leaves rec.pid while it records; a recording is short, so an old file is a leftover, not a recording
  local rec = J.home .. "/.local/state/voice-command/rec.pid"
  if U.exists(rec) then
    local ok, changed = pcall(hs.fs.attributes, rec, "modification")
    if not ok or type(changed) ~= "number" or os.time() - changed < 120 then return true end
  end
  -- the wake word listens all the time while it runs: W.wake is whether it is running, looked up every 20 s
  return W.wake == true
end
local function lookForWake()
  local en = U.read(J.state .. "mac/units-enabled") or ""
  if not en:find("jarvis%-wake%.service") then W.wake = false; return end
  U.run("/usr/bin/pgrep", { "-f", "jarvis-wake/wake.py" }, function(code) W.wake = (code == 0) end)
end

-- Is the lock screen up right now? macOS says so in the session's properties. The lock and unlock events are the
-- main signal; this covers what they can't tell (waking without a password, a screen saver ending at the lock screen).
local function sessionLocked()
  local ok, p = pcall(hs.caffeinate.sessionProperties)
  return ok and type(p) == "table" and p.CGSSessionScreenIsLocked == true
end
local LOCKED = J.state .. "locked"
local function lock()
  if not U.exists(LOCKED) then timeline("idle_start", "loginwindow", "locked") end
  U.write(LOCKED, tostring(os.time()))
end
local function unlock()
  if U.exists(LOCKED) then os.remove(LOCKED); timeline("idle_end", "loginwindow", "") end
end

-- The microphone: a flag file other scripts can test (the meeting guard keeps Jarvis quiet during a call)
local function micFlag()
  local flag = J.state .. "mic-in-use"
  if micInUse() and not jarvisListening() then
    if not U.exists(flag) then U.write(flag, tostring(os.time())) end
  elseif U.exists(flag) then os.remove(flag) end
end
-- macOS says the moment an app starts or stops using the microphone; the 20-second look below is only the backstop
local function watchMic()
  if W.mic then pcall(function() W.mic:watcherStop() end) end
  W.mic = hs.audiodevice.defaultInputDevice()
  if W.mic then
    W.mic:watcherCallback(function(_, event) if event == "gone" then micFlag() end end)
    W.mic:watcherStart()
  end
end

function W.start()
  if sessionLocked() then lock() else os.remove(LOCKED) end
  W.caffeinate = hs.caffeinate.watcher.new(function(ev)
    local c = hs.caffeinate.watcher
    if ev == c.screensDidLock or ev == c.screensaverDidStart or ev == c.systemWillSleep then lock()
    elseif ev == c.screensDidUnlock then unlock()
    elseif ev == c.screensaverDidStop or ev == c.systemDidWake or ev == c.screensDidWake then
      -- no password was asked for: nothing else will say it's unlocked. Look in a moment.
      W.lockCheck = U.after(3, function() if not sessionLocked() then unlock() end end)
    end
  end)
  W.caffeinate:start()

  W.filter = hs.window.filter.new()
  U.opt(W.filter, "setDefaultFilter", {})   -- every app's windows, not only the usual ones
  W.filter:subscribe(hs.window.filter.windowFocused, function(win) record(win, "focus") end)
  W.filter:subscribe(hs.window.filter.windowTitleChanged, function(win)
    if win == hs.window.focusedWindow() then record(win, "title") end
  end)
  record(hs.window.focusedWindow(), "focus")

  pcall(function()
    hs.audiodevice.watcher.setCallback(function(event) if event == "dIn " then watchMic(); micFlag() end end)   -- a new input device
    hs.audiodevice.watcher.start()
    watchMic()
  end)
  lookForWake()
  W.timer = U.every(20, function()
    lookForWake()
    micFlag()
    -- idle: two minutes without keyboard or pointer (for the self module's timeline)
    local idle = hs.host.idleTime() >= 120
    if idle ~= W.idle then
      W.idle = idle
      timeline(idle and "idle_start" or "idle_end", "", "")
    end
  end)
  W.daily = U.every(3600, trimActivity)
end

return W
