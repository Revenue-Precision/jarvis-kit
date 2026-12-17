-- Notifications, with buttons. The notify-send stand-in (~/.local/share/jarvis/mac/shims/notify-send) calls
-- `jarvis-mac notify <json>`; a click writes ~/.local/state/jarvis/notify/<id>.result, which the waiting script reads.
-- The same pending notifications are listed in the "Needs you" tray, so a banner that slid away can still be answered.
-- macOS only shows a notification's buttons when Hammerspoon's notifications stay on screen (System Settings ›
-- Notifications › Hammerspoon › Alerts; Persistent on macOS 15). With the other style nothing is lost: the tray has
-- the buttons.
-- The words: a title of at most 40 characters that starts with what happened ("Report ready: Inbox triage", never
-- "Jarvis: ..."; the sender is Hammerspoon, a macOS limit), a body of at most two lines, the agent or app as the
-- subtitle. One banner per agent: a new one without buttons replaces that agent's last one. Nothing is sent about
-- what is already on screen (the island is saying it, or the app it is about is in front).
local J = require("jarvis")
local U = J.util
local N = { shown = {}, last = {} }
N.dir = J.state .. "notify/"

-- clip(text, n): at most n characters, cut at a word, with "…"
local function clip(text, n)
  text = U.trim((tostring(text or ""):gsub("%s+", " ")))
  if (utf8.len(text) or #text) <= n then return text end
  local cut = text:sub(1, (utf8.offset(text, n) or (n + 1)) - 1)
  cut = cut:gsub("%s+%S*$", "")
  return (cut:gsub("[%s,;:.%-]+$", "")) .. "…"
end
N.clip = clip

-- the title in Mac words: what happened first, no "Jarvis:" in front of it
function N.title(p)
  local t = U.trim(tostring(p.title or ""))
  t = t:gsub("^[Jj]arvis%s*[:%-–—]%s*", "")
  if t == "" then t = (p.app and p.app ~= "" and p.app ~= "notify-send") and p.app or "Jarvis" end
  return clip((t:gsub("^%l", string.upper)), 40)
end

local QUIET_APPS = { [""] = true, Jarvis = true, ["notify-send"] = true }
local function onScreen(p, title, body)
  if J.hud and J.hud.saying then
    local said = J.hud.saying() or ""
    if said ~= "" and (said == title or said == body or said == U.trim(tostring(p.title or ""))) then return true end
  end
  local ok, front = pcall(function() local a = hs.application.frontmostApplication(); return a and a:name() end)
  return ok and front ~= nil and p.app ~= nil and not QUIET_APPS[p.app] and front == p.app
end

function N.answer(id, key)
  U.write(N.dir .. tostring(id) .. ".result", tostring(key))
  local n = N.shown[tostring(id)]
  if n then pcall(function() n:withdraw() end); N.shown[tostring(id)] = nil end
  if J.tray then J.tray.refresh() end
end

function N.send(p)
  hs.fs.mkdir(N.dir)
  local id = tostring(p.id or os.time())
  local actions = p.actions or {}
  local old = N.shown[id]
  if old then pcall(function() old:withdraw() end) end
  local title, body = N.title(p), clip(p.body or "", 120)   -- two lines of a banner
  local group = tostring(p.group or p.app or "Jarvis")
  -- the same thing on screen already: no banner (one with buttons always goes: it waits for an answer)
  if #actions == 0 and onScreen(p, title, body) then return id end
  if #actions == 0 then   -- one banner per agent or app: the last one without buttons makes way
    local prev = N.last[group]
    if prev and prev ~= id and N.shown[prev] then pcall(function() N.shown[prev]:withdraw() end); N.shown[prev] = nil end
    N.last[group] = id
  end
  local attrs = { title = title, informativeText = body, autoWithdraw = true, hasActionButton = false }
  if p.app and not QUIET_APPS[p.app] and p.app ~= title then attrs.subTitle = clip(p.app, 40) end
  local sticky = (p.timeout == 0) or p.urgency == "critical"
  if not sticky then attrs.withdrawAfter = math.max(2, math.floor(((p.timeout or 6000) + 500) / 1000)) else attrs.withdrawAfter = 0 end
  if p.urgency == "critical" then attrs.alwaysPresent = true end
  if #actions > 0 then
    attrs.hasActionButton = true
    attrs.actionButtonTitle = actions[1].label
    if #actions > 1 then
      local more = {}
      for i = 2, #actions do more[#more + 1] = actions[i].label end
      attrs.additionalActions = more
      attrs.alwaysShowAdditionalActions = true   -- a menu of the other answers, instead of click-and-hold on the first
      attrs.otherButtonTitle = "Later"
    end
    attrs.alwaysPresent = true
  end
  local n = hs.notify.new(function(note)
    if #actions == 0 then   -- nothing to answer here: a click takes you to what is waiting (an approval's banner has no buttons)
      if J.tray and (J.tray.count or 0) > 0 and not J.tray.shown and J.tray.toggle then pcall(J.tray.toggle) end
      return
    end
    local kind = note:activationType()
    local types = hs.notify.activationTypes
    local key
    if kind == types.additionalActionClicked then
      local chosen = note:additionalActivationAction()
      for _, a in ipairs(actions) do if a.label == chosen then key = a.key end end
    elseif kind == types.actionButtonClicked then
      key = actions[1].key
    elseif kind == types.contentsClicked then
      key = actions[1].key
      for _, a in ipairs(actions) do if a.key == "default" then key = "default" end end
    end
    if key then N.answer(id, key) end
  end, attrs)
  if not n then error("couldn't create the notification") end
  n:send()
  N.shown[id] = n
  if #actions > 0 and J.tray then J.tray.refresh() end
  return id
end

return N
