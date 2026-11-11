-- Windows-style maximise on floating workspaces.
--
-- Hyprland's own "maximised" is a fullscreen mode. A maximised window stays
-- drawn under every other floating window, even when you click it and it's the
-- active one (e.g. Gmail active, yet a terminal still drawn over it).
-- So on floating workspaces a maximised window is just a normal floating window
-- sized to fill the screen. Clicking it brings it to the front like any other
-- window, and a second maximise (Super+Up, Super+Down, a double-click on the
-- title bar, the □ button) puts it back where it was.
--
-- Every way in goes through Hyprland's maximise, so we catch that event and
-- swap it for a resize. The bash side (window-down) calls winmax_toggle().

local BAR = 22 -- slim Omarchy title bar (looknfeel.lua)
local GAP = 1  -- what Hyprland's maximise left around the window here
-- Window classes drawn without the slim title bar (Lua patterns). Add your own web apps here.
local NO_BAR = { "^chrome%-discord%.com__" }

hl._winmax = hl._winmax or {} -- address -> { x, y, w, h } before maximising

local function has_bar(window)
  for _, p in ipairs(NO_BAR) do
    if tostring(window.class or ""):match(p) then return false end
  end
  return true
end

local function on_floating_workspace(window)
  for _, t in ipairs(window.tags or {}) do
    if tostring(t):match("^omarchy%-floating%-workspace") then return true end
  end
  return false
end

local function fill(window)
  local m = window.monitor
  local r = m.reserved or {}
  local bar = has_bar(window) and BAR or 0
  local W = math.floor(m.width / m.scale)
  local H = math.floor(m.height / m.scale)
  local x = m.x + (r.left or 0) + GAP
  local y = m.y + (r.top or 0) + GAP + bar
  local w = W - (r.left or 0) - (r.right or 0) - 2 * GAP
  local h = H - (r.top or 0) - (r.bottom or 0) - 2 * GAP - bar
  hl.dispatch(hl.dsp.window.resize({ x = w, y = h, relative = false, window = window }))
  hl.dispatch(hl.dsp.window.move({ x = x, y = y, relative = false, window = window }))
end

function winmax_toggle(address)
  local window = address and hl.get_window("address:" .. address) or hl.get_active_window()
  if not window then return end
  local saved = hl._winmax[window.address]
  if saved then
    hl._winmax[window.address] = nil
    hl.dispatch(hl.dsp.window.resize({ x = saved.w, y = saved.h, relative = false, window = window }))
    hl.dispatch(hl.dsp.window.move({ x = saved.x, y = saved.y, relative = false, window = window }))
  else
    hl._winmax[window.address] = { x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y }
    fill(window)
  end
  hl.dispatch(hl.dsp.window.bring_to_top({ window = window }))
end

function winmax_is_max(address)
  return hl._winmax[address] ~= nil
end

if not hl._winmax_hooked then
  hl._winmax_hooked = true
  hl.on("window.fullscreen", function(window)
    if (window.fullscreen or 0) ~= 1 or not window.floating or not on_floating_workspace(window) then return end
    local address = window.address
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = window }))
    -- Let Hyprland put the window back to its own size first, then do ours.
    hl.timer(function() winmax_toggle(address) end, { type = "oneshot", timeout = 60 })
  end)
  hl.on("window.destroy", function(window)
    if window and window.address then hl._winmax[window.address] = nil end
  end)
end
