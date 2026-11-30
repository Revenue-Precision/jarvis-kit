-- "Needs you": one list, dropping from the notch, of everything that is waiting on you.
--   Claude Code sessions stopped on a permission or a question · an agent's decision · something Jarvis wants your
--   OK for before it sends, buys or deletes · finished or failed jobs you haven't read · pull requests to review ·
--   notifications with buttons you haven't answered.
-- Each row has its buttons (Approve / Reject, Open session, Read report, ...). The list comes from
-- `jarvis-needs list --json`, and a click runs `jarvis-needs act <id> <key>`: the tray itself decides nothing.
-- Key: Control+Option+N (keys.lua). Also: click the island, or "Needs you" in the menu bar.
local J = require("jarvis")
local U = J.util
local T = { items = {}, count = 0, shown = false }
local W, MAXH = 460, 600

local function position(h)
  local scr = hs.screen.primaryScreen()
  local full, usable = scr:fullFrame(), scr:frame()
  return { x = full.x + (full.w - W) / 2, y = usable.y + 46, w = W, h = h }
end

function T.act(id, key)
  U.run("jarvis-needs", { "act", tostring(id), tostring(key or "default") }, function(code, out, err)
    if code ~= 0 then hs.alert.show("Jarvis: " .. U.trim(err ~= "" and err or out), 4) end
    T.refresh()
  end)
end

-- ------------------------------------------------------------------------------------------------ the panel
local function page()
  local tpl = U.read(J.dir .. "web/tray.html")
  if not tpl then return nil end
  local data = U.json({ count = T.count, items = U.list(T.items) })
  -- function replacement: the JSON is put in as it is (no % patterns), and "</" can't end the script block early
  return (tpl:gsub("/%*DATA%*/null", function() return (data:gsub("</", "<\\/")) end, 1))
end

local function ensureView()
  if T.view then return T.view end
  local uc = hs.webview.usercontent.new("jarvis")
  uc:setCallback(function(msg)
    local b = msg and msg.body
    if type(b) ~= "table" then return end
    if b.close then T.hide()
    elseif b.height then
      local h = math.max(90, math.min(MAXH, math.floor(tonumber(b.height) or 200)))
      if T.view then T.view:frame(position(h)) end
    elseif b.act then
      T.act(b.act, b.key)
      if b.hide then T.hide() end
    end
  end)
  local v = hs.webview.new(position(260), { developerExtrasEnabled = false }, uc)
  U.opt(v, "windowStyle", { "borderless", "nonactivating" })
  U.opt(v, "level", hs.drawing.windowLevels.popUpMenu)
  U.opt(v, "behaviorAsLabels", { "canJoinAllSpaces", "stationary" })
  U.opt(v, "transparent", true)
  U.opt(v, "allowTextEntry", true)
  U.opt(v, "shadow", true)
  U.opt(v, "deleteOnClose", false)
  T.view = v
  return v
end

local function showPanel()
  local html = page()
  if not html then error("tray.html is missing") end
  local v = ensureView()
  v:html(html)
  v:show(); U.opt(v, "bringToFront", true)
  T.shown = true
  -- a click anywhere else, or Escape, puts it away
  if not T.outside then
    T.outside = hs.eventtap.new({ hs.eventtap.event.types.leftMouseDown }, function()
      if not T.shown or not T.view then return false end
      local p, f = hs.mouse.absolutePosition(), T.view:frame()
      if p.x < f.x or p.x > f.x + f.w or p.y < f.y or p.y > f.y + f.h then T.hide() end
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
local function showChooser()
  local choices = {}
  for _, it in ipairs(T.items) do
    local acts = {}
    for _, a in ipairs(it.actions or {}) do acts[#acts + 1] = a.label end
    choices[#choices + 1] = { text = it.title or "", subText = ((it.detail or ""):gsub("%s+", " ")):sub(1, 140) ..
      (#acts > 0 and ("   [" .. table.concat(acts, " / ") .. "]") or ""), id = it.id }
  end
  if #choices == 0 then hs.alert.show("Nothing needs you.", 2); return end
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
  T.chooser:choices(choices); T.chooser:placeholderText("Needs you (" .. #choices .. ")"); T.chooser:show()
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
      if T.shown and T.view then
        local html = page(); if html then T.view:html(html) end
      end
    end
    if done then done() end
  end)
end

function T.start()
  for _, d in ipairs({ "notify", "sessions", "needs" }) do hs.fs.mkdir(J.state .. d) end
  local pending
  local function soon()   -- several files change at once: one refresh, a moment later
    if pending then return end
    pending = hs.timer.doAfter(0.6, function() pending = nil; T.refresh() end)
  end
  T.watchers = {}
  for _, d in ipairs({ "notify", "sessions", "needs" }) do
    local w = hs.pathwatcher.new(J.state .. d, soon); w:start(); T.watchers[#T.watchers + 1] = w
  end
  T.timer = hs.timer.doEvery(60, T.refresh)   -- jobs and pull requests have no file to watch
  T.refresh()
end

return T
