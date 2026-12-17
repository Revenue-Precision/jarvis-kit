-- "Needs you": one list, dropping from the notch, of everything that is waiting on you.
--   Claude Code sessions stopped on a permission or a question (a permission can be answered here: Allow Once / Deny) ·
--   an agent's decision · something Jarvis wants your OK for before it sends, buys or deletes · finished, failed or stopped
--   jobs you haven't read (Try Again) · pull requests to review · notifications with buttons you haven't answered.
-- Each row has its buttons (Approve / Reject, Open session, Read report, ...). The list comes from
-- `jarvis-needs list --json`, and a click runs `jarvis-needs act <id> <key>`: the tray itself decides nothing.
-- Key: ⌃⌥N (keys.lua). Also: click the island, or Needs You in the Jarvis menu. Inside it: ↑ ↓ choose a row, Return
-- opens it (its session, report or pull request), ⌘Return does its main button (Allow Once, Approve: never a plain
-- Return), esc or a click anywhere else puts it away. Two sections: Waiting on you, then Updates.
-- It follows the Mac: light or dark, the system accent colour, Increase Contrast, Reduce Motion (web/tray.html).
local J = require("jarvis")
local U = J.util
local T = { items = {}, count = 0, shown = false }
local W, SIDE, TOP, BOTTOM = 452, 16, 2, 26   -- the window, and the clear margin the page leaves around the panel for its shadow

local function room()   -- how tall the tray may get on this screen
  local usable = hs.screen.primaryScreen():frame()
  return math.max(260, math.min(760, math.floor(usable.h - 90)))
end

local function position(h)
  local scr = hs.screen.primaryScreen()
  local full, usable = scr:fullFrame(), scr:frame()
  return { x = full.x + (full.w - W) / 2, y = usable.y + 44, w = W, h = h }   -- just under the island
end

function T.act(id, key)
  -- The click shows at once: the item leaves the list now. If it turns out to be still waiting (the answer didn't
  -- take), the refresh after the command brings it back. Opening a session that asks permission answers nothing.
  if not (tostring(id):match("^permission:") and key == "open") then
    local left = {}
    for _, it in ipairs(T.items) do if it.id ~= id then left[#left + 1] = it end end
    if #left ~= #T.items then
      T.items = left; T.count = math.max(0, (T.count or 1) - 1)
      if J.hud and J.hud.setNeeds then J.hud.setNeeds(T.count) end
      if J.menubar and J.menubar.setCount then J.menubar.setCount(T.count) end
      if T.redraw then T.redraw() end
    end
  end
  U.run("jarvis-needs", { "act", tostring(id), tostring(key or "default") }, function(code, out, err)
    if code ~= 0 then U.say("That didn't work: " .. U.trim(err ~= "" and err or out), 5) end
    T.refresh()
  end)
end

-- ------------------------------------------------------------------------------------------------ the panel
local function page()
  local tpl = U.read(J.dir .. "web/tray.html")
  if not tpl then return nil end
  -- function replacement: the JSON is put in as it is (no % patterns), and "</" can't end the script block early
  return (tpl:gsub("/%*DATA%*/null", function() return (T.data():gsub("</", "<\\/")) end, 1))
end

-- The system accent colour (System Settings › Appearance) as "#rrggbb", or nil when Hammerspoon can't say
function T.accent()
  local ok, hex = pcall(function()
    local c = hs.drawing.color.lists()["System"]["controlAccentColor"]
    local function h(v) return string.format("%02x", math.floor(math.max(0, math.min(1, tonumber(v) or 0)) * 255 + 0.5)) end
    return "#" .. h(c.red) .. h(c.green) .. h(c.blue)
  end)
  return ok and hex or nil
end

-- what the page is given: the list, and how this Mac is set to look
function T.data()
  local look = U.display()
  return U.json({ count = T.count, items = U.list(T.items), dark = U.dark(), contrast = look.IncreaseContrast == true,
    still = look.ReduceMotion == true, maxh = room(), accent = T.accent() or U.null })
end

-- the list changed while the tray is open: hand the page the new one (it keeps your place); reload it if that fails
local function push()
  if not (T.shown and T.view) then return end
  local ok = pcall(function() T.view:evaluateJavaScript("update(" .. T.data() .. ")") end)
  if not ok then local html = page(); if html then T.view:html(html) end end
end
T.redraw = push

local function ensureView()
  if T.view then return T.view end
  local uc = hs.webview.usercontent.new("jarvis")
  uc:setCallback(function(msg)
    local b = msg and msg.body
    if type(b) ~= "table" then return end
    if b.close then T.hide()
    elseif b.chat then T.hide(); U.run("jarvis", {})   -- the ⋯ menu's Open Jarvis Chat (a terminal window without the app)
    elseif b.height then
      local h = math.max(90, math.min(room(), math.floor(tonumber(b.height) or 200)))
      if T.view then T.view:frame(position(h)) end
    elseif b.act then
      T.act(b.act, b.key)
      if b.hide then T.hide() end
    end
  end)
  local v = hs.webview.new(position(260), { developerExtrasEnabled = false }, uc)
  U.opt(v, "windowStyle", { "borderless", "nonactivating" })
  U.opt(v, "level", hs.canvas.windowLevels.popUpMenu)
  U.opt(v, "behaviorAsLabels", { "canJoinAllSpaces", "stationary", "fullScreenAuxiliary" })   -- full-screen apps too
  U.opt(v, "transparent", true)
  U.opt(v, "allowTextEntry", true)   -- lets it take the keyboard while it's open (arrows, Return, esc)
  U.opt(v, "shadow", false)          -- the page draws the panel's shadow, so it follows the rounded corners
  U.opt(v, "deleteOnClose", false)
  T.view = v
  return v
end

local function showPanel()
  local html = page()
  if not html then error("tray.html is missing") end
  local v = ensureView()
  U.opt(v, "darkMode", U.dark())
  v:html(html)
  v:show()   -- takes the keyboard while it is open; its level (a pop-up menu's) keeps it above the windows
  T.shown = true
  -- a click anywhere else, or Escape, puts it away
  if not T.outside then
    T.outside = hs.eventtap.new({ hs.eventtap.event.types.leftMouseDown }, function()
      pcall(function()   -- a tap whose function fails swallows the click
        if not T.shown or not T.view then return end
        local p, f = hs.mouse.absolutePosition(), T.view:frame()
        if p.x < f.x + SIDE or p.x > f.x + f.w - SIDE or p.y < f.y + TOP or p.y > f.y + f.h - BOTTOM then T.hide() end
      end)
      return false
    end)
  end
  T.outside:start()
  if not T.escape then T.escape = hs.hotkey.new({}, "escape", function() T.hide() end) end
  T.escape:enable()
end

function T.hide()
  if T.view then T.view:hide() end
  if T.outside then T.outside:stop() end
  if T.escape then T.escape:disable() end
  T.shown = false
end

-- ------------------------------------------------------------------------------------------------ the fallback
-- If the panel can't be made (an older Hammerspoon), the same list in a plain chooser.
-- The line under a row's title: its detail, or for a pull request without one, "acme-site #41 · checks: passing"
-- from its repo, number and checks fields
function T.subline(it)
  local d = tostring(it.detail or ""):gsub("%s+", " ")
  if d == "" and it.kind == "pr" then
    local where = U.trim(tostring(it.repo or "") .. ((it.number and it.number ~= "") and (" #" .. tostring(it.number)) or ""))
    local checks = (it.checks and it.checks ~= "") and ("checks: " .. tostring(it.checks)) or ""
    d = (where ~= "" and checks ~= "") and (where .. " · " .. checks) or (where .. checks)
  end
  return d
end
local function showChooser()
  local choices = {}
  for _, it in ipairs(T.items) do
    local acts = {}
    for _, a in ipairs(it.actions or {}) do acts[#acts + 1] = a.label end
    choices[#choices + 1] = { text = it.title or "", subText = U.clip(T.subline(it), 140) ..
      (#acts > 0 and ("   [" .. table.concat(acts, " / ") .. "]") or ""), id = it.id }
  end
  if #choices == 0 then U.say("Nothing needs you.", 3); return end
  T.chooser = hs.chooser.new(function(choice)
    if not choice then return end
    local item
    for _, it in ipairs(T.items) do if it.id == choice.id then item = it end end
    if not item then return end
    local acts = item.actions or {}
    if #acts <= 1 then T.act(item.id, acts[1] and acts[1].key or "default"); return end
    local sub = {}
    for _, a in ipairs(acts) do sub[#sub + 1] = { text = a.label, subText = item.title, key = a.key } end
    T.chooser2 = hs.chooser.new(function(c) if c then T.act(item.id, c.key) end end)
    T.chooser2:choices(sub); T.chooser2:placeholderText(item.title or "Choose"); T.chooser2:show()
  end)
  T.chooser:choices(choices); T.chooser:placeholderText("Needs You (" .. #choices .. ")"); T.chooser:show()
end

function T.toggle()
  if T.shown then T.hide(); return end
  local function open()
    if J.cfg.tray.webview then
      local ok, err = pcall(showPanel)
      if ok then return end
      print("Jarvis tray: panel unavailable, using the list (" .. tostring(err) .. ")")
      J.cfg.tray.webview = false
    end
    showChooser()
  end
  T.refresh(open)
end

-- ------------------------------------------------------------------------------------------------ the data
function T.refresh(done)
  U.runJSON("jarvis-needs", { "list", "--json" }, function(v)
    if type(v) == "table" then
      T.items = v.items or {}; T.count = v.count or #T.items
      if J.hud and J.hud.setNeeds then J.hud.setNeeds(T.count) end
      if J.menubar and J.menubar.setCount then J.menubar.setCount(T.count) end
      push()
    end
    if done then done() end
  end)
end

function T.start()
  for _, d in ipairs({ "notify", "sessions", "needs", "permissions" }) do hs.fs.mkdir(J.state .. d) end
  local pending
  local function soon()   -- several files change at once: one refresh, a moment later
    if pending then return end
    pending = U.after(0.6, function() pending = nil; T.refresh() end)
  end
  T.watchers = {}
  for _, d in ipairs({ "notify", "sessions", "needs", "permissions" }) do   -- permissions: jarvis-permission-hook
    local w = hs.pathwatcher.new(J.state .. d, soon); w:start(); T.watchers[#T.watchers + 1] = w
  end
  T.timer = U.every(60, T.refresh)   -- jobs and pull requests have no file to watch
  T.refresh()
end

return T
