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
  local en = U.read(J.state .. "mac/units-enabled") or ""
  return en:find("jarvis%-wake%.service") ~= nil and not U.exists(J.state .. "privacy")
end

function W.start()
  os.remove(J.state .. "locked")
  W.caffeinate = hs.caffeinate.watcher.new(function(ev)
    local c = hs.caffeinate.watcher
    if ev == c.screensDidLock or ev == c.screensaverDidStart or ev == c.systemWillSleep then
      U.write(J.state .. "locked", tostring(os.time()))
      timeline("idle_start", "loginwindow", "locked")
    elseif ev == c.screensDidUnlock or ev == c.screensaverDidStop then
      os.remove(J.state .. "locked")
      timeline("idle_end", "loginwindow", "")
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

  W.timer = hs.timer.doEvery(20, function()
    -- the microphone: a flag file other scripts can test
    local flag = J.state .. "mic-in-use"
    if micInUse() and not jarvisListening() then
      if not U.exists(flag) then U.write(flag, tostring(os.time())) end
    elseif U.exists(flag) then os.remove(flag) end
    -- idle: two minutes without keyboard or pointer (for the self module's timeline)
    local idle = hs.host.idleTime() >= 120
    if idle ~= W.idle then
      W.idle = idle
      timeline(idle and "idle_start" or "idle_end", "", "")
    end
  end)
  W.daily = hs.timer.doEvery(3600, trimActivity)
end

return W
