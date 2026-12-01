-- Notifications, with buttons. The notify-send stand-in (~/.local/share/jarvis/mac/shims/notify-send) calls
-- `jarvis-mac notify <json>`; a click writes ~/.local/state/jarvis/notify/<id>.result, which the waiting script reads.
-- The same pending notifications are listed in the "Needs you" tray, so a banner that slid away can still be answered.
-- macOS only shows a notification's buttons when Hammerspoon's notifications stay on screen (System Settings ›
-- Notifications › Hammerspoon › Alerts; Persistent on macOS 15). With the other style nothing is lost: the tray has
-- the buttons.
local J = require("jarvis")
local U = J.util
local N = { shown = {} }
N.dir = J.state .. "notify/"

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
  local attrs = { title = (p.title and p.title ~= "") and p.title or (p.app or "Jarvis"), informativeText = p.body or "",
    autoWithdraw = true, hasActionButton = false }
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
    if #actions == 0 then return end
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
