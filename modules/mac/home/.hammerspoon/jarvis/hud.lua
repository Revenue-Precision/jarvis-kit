-- The Jarvis HUD on a Mac.
--
-- The island: a pill just under the notch / menu bar. It shows what Jarvis is doing (listening, thinking, speaking,
-- with the words), and small chips for what's going on around you: jobs running, the next meeting, focus time left,
-- how many things need you. Click it: what needs you (or, when nothing does, what Jarvis said). Right-click: stop
-- talking.
--
-- Modes (jarvis-theme island|overlay|on|off, kept in ~/.config/jarvis/hud-mode):
--   island   (default)  only the pill
--   overlay             the pill plus the full-screen reactor while Jarvis is active (click-through)
--   theme               the reactor lives behind your windows all the time
--
-- It reads the same files the Omarchy HUD does: ~/.local/state/jarvis/hud.json  {state, text, ts}  written by
-- jarvis-hud, and `jarvis-hud info` for the chips.
local J = require("jarvis")
local U = J.util
local H = { state = "idle", text = "", ts = 0, info = {}, needs = 0, mode = "island", visible = false, phase = 0 }

local COLORS = {
  listening = { red = 0.35, green = 0.77, blue = 1.00 },
  thinking = { red = 0.95, green = 0.72, blue = 0.29 },
  speaking = { red = 0.43, green = 0.88, blue = 0.60 },
  idle = { red = 0.37, green = 0.85, blue = 1.00 },
  needs = { red = 1.00, green = 0.62, blue = 0.30 },
}
local function rgba(c, a) return { red = c.red, green = c.green, blue = c.blue, alpha = a } end
local TEXT = { red = 0.92, green = 0.96, blue = 1, alpha = 1 }
local BG = { red = 0.035, green = 0.05, blue = 0.075, alpha = 0.93 }
local PILL_H = 34

local function readMode()
  local m = U.trim(U.read(J.config .. "hud-mode") or "")
  if m == "theme" or m == "overlay" then return m end
  return "island"
end

-- ------------------------------------------------------------------------------------------------ state
local function stale()
  return H.state ~= "idle" and H.state ~= "speaking" and (os.time() - (H.ts or 0)) > 45
end
function H.active() return H.state ~= "idle" and not stale() end

local function chips()
  local i, out = H.info or {}, {}
  if (H.needs or 0) > 0 then out[#out + 1] = "● " .. H.needs .. (H.needs == 1 and " needs you" or " need you") end
  if (i.agents or 0) > 0 then out[#out + 1] = "⏳ " .. i.agents .. (i.agents == 1 and " job" or " jobs") end
  if i.meeting and i.meeting ~= "" then out[#out + 1] = "📅 " .. i.meeting end
  if (i.focus or 0) > 0 then out[#out + 1] = "🎯 " .. i.focus .. "m" end
  return out
end

local function line()
  local words = ""
  if H.active() then
    if H.state == "listening" then words = (H.text ~= "" and H.text) or "Listening…"
    elseif H.state == "thinking" then words = (H.text ~= "" and ("“" .. H.text .. "”")) or "Thinking…"
    else words = H.text end
  end
  local c = table.concat(chips(), "   ")
  if words ~= "" and c ~= "" then return words .. "    " .. c end
  return (words ~= "" and words) or c
end

-- ------------------------------------------------------------------------------------------------ the island
local function pillFrame(width)
  local scr = hs.screen.primaryScreen()
  local full, usable = scr:fullFrame(), scr:frame()
  local top = usable.y + 6            -- just under the menu bar (and so under the notch)
  return { x = full.x + (full.w - width) / 2, y = top, w = width, h = PILL_H }
end

local function build()
  local c = hs.canvas.new(pillFrame(240))
  U.opt(c, "level", hs.canvas.windowLevels.overlay)
  U.opt(c, "behavior", { "canJoinAllSpaces", "stationary" })
  U.opt(c, "clickActivating", false)
  c[1] = { type = "rectangle", action = "strokeAndFill", roundedRectRadii = { xRadius = PILL_H / 2, yRadius = PILL_H / 2 },
    fillColor = BG, strokeColor = rgba(COLORS.idle, 0.3), strokeWidth = 1, frame = { x = 0.5, y = 0.5, w = 239, h = PILL_H - 1 } }
  c[2] = { type = "circle", action = "fill", center = { x = 19, y = PILL_H / 2 }, radius = 10, fillColor = rgba(COLORS.idle, 0.25) }
  c[3] = { type = "circle", action = "fill", center = { x = 19, y = PILL_H / 2 }, radius = 5.5, fillColor = rgba(COLORS.idle, 1) }
  c[4] = { type = "text", text = "", textColor = TEXT, textSize = 13, textLineBreak = "truncateTail",
    frame = { x = 36, y = 8, w = 190, h = 20 } }
  U.opt(c, "canvasMouseEvents", true, false, false, false)
  U.opt(c, "mouseCallback", function(_, event)
    if event ~= "mouseDown" then return end
    local b = hs.eventtap.checkMouseButtons() or {}
    if b.right then U.run("say-stop")
    elseif (H.needs or 0) > 0 and J.tray then J.tray.toggle()
    else U.run("jarvis-said") end
  end)
  return c
end

local function textWidth(s)
  local ok, size = pcall(hs.drawing.getTextDrawingSize, s, { size = 13 })
  if ok and size and size.w then return size.w end
  return #s * 7.2
end

local function color()
  if H.active() then return COLORS[H.state] or COLORS.idle end
  if (H.needs or 0) > 0 then return COLORS.needs end
  if (H.info.agents or 0) > 0 then return COLORS.thinking end
  return COLORS.idle
end

function H.render()
  if not J.cfg.hud.island then return end
  if not H.pill then H.pill = build() end
  local s = line()
  local show = s ~= ""
  if show then
    local maxw = J.cfg.hud.width or 620
    local w = math.max(120, math.min(maxw, math.floor(textWidth(s)) + 56))
    local col = color()
    H.pill:frame(pillFrame(w))
    H.pill[1].frame = { x = 0.5, y = 0.5, w = w - 1, h = PILL_H - 1 }
    H.pill[1].strokeColor = rgba(col, H.active() and 0.75 or 0.35)
    H.pill[2].fillColor = rgba(col, 0.25)
    H.pill[3].fillColor = rgba(col, 1)
    H.pill[4].frame = { x = 36, y = 8, w = w - 50, h = 20 }
    H.pill[4].text = s
    if not H.visible then H.pill:show(0.18); H.visible = true end
  elseif H.visible then
    H.pill:hide(0.26); H.visible = false
  end
  -- the orb breathes while Jarvis is doing something; a still pill costs nothing
  if show and H.active() then
    if not H.pulse then
      H.pulse = hs.timer.doEvery(0.06, function()
        H.phase = H.phase + (H.state == "listening" and 0.27 or 0.17)
        local k = (math.sin(H.phase) + 1) / 2
        if H.pill then H.pill[2].radius = 8 + 5 * k; H.pill[2].fillColor = rgba(color(), 0.12 + 0.2 * (1 - k)) end
        if H.reactor then H.reactorTick() end
      end)
    end
  elseif H.pulse then
    H.pulse:stop(); H.pulse = nil
    if H.pill then H.pill[2].radius = 10 end
  end
  H.renderReactor()
end

-- ------------------------------------------------------------------------------------------------ the reactor
-- Rings around a core, the words underneath. Drawn only in overlay / theme mode. No mouse callback: clicks pass
-- through to whatever is underneath.
local function arc(cx, cy, r, a0, a1, col, width)
  return { type = "arc", action = "stroke", center = { x = cx, y = cy }, radius = r, startAngle = a0, endAngle = a1,
    strokeColor = col, strokeWidth = width, arcRadii = false, strokeCapStyle = "round" }
end

local function buildReactor()
  local f = hs.screen.primaryScreen():fullFrame()
  local c = hs.canvas.new(f)
  U.opt(c, "behavior", { "canJoinAllSpaces", "stationary" })
  U.opt(c, "clickActivating", false)
  local cx, cy = f.w / 2, f.h / 2 - 20
  local col = COLORS.idle
  c[1] = { type = "rectangle", action = "fill", fillColor = { red = 0.01, green = 0.03, blue = 0.05, alpha = 0.6 } }
  c[2] = { type = "circle", action = "stroke", center = { x = cx, y = cy }, radius = 220, strokeColor = rgba(col, 0.25), strokeWidth = 1 }
  c[3] = arc(cx, cy, 200, 0, 86, rgba(col, 0.9), 3)
  c[4] = arc(cx, cy, 200, 120, 206, rgba(col, 0.9), 3)
  c[5] = arc(cx, cy, 200, 240, 326, rgba(col, 0.9), 3)
  c[6] = arc(cx, cy, 150, 20, 150, rgba(col, 0.75), 7)
  c[7] = arc(cx, cy, 150, 200, 330, rgba(col, 0.75), 7)
  c[8] = { type = "circle", action = "strokeAndFill", center = { x = cx, y = cy }, radius = 60,
    fillColor = rgba(col, 0.1), strokeColor = rgba(col, 0.8), strokeWidth = 2 }
  c[9] = { type = "circle", action = "fill", center = { x = cx, y = cy }, radius = 13, fillColor = rgba(col, 1) }
  c[10] = { type = "text", text = "", textColor = rgba(col, 0.9), textSize = 13, textAlignment = "center",
    textFont = "Menlo", frame = { x = cx - 300, y = cy + 250, w = 600, h = 22 } }
  c[11] = { type = "text", text = "", textColor = TEXT, textSize = 21, textAlignment = "center", textFont = "Menlo",
    frame = { x = cx - 450, y = cy + 284, w = 900, h = 120 } }
  return c
end

local LABEL = { listening = "◉  LISTENING", thinking = "◌  PROCESSING", speaking = "▶  RESPONDING", idle = "·  STANDING BY  ·" }

function H.reactorTick()
  local c = H.reactor; if not c then return end
  local speed = (H.state == "thinking") and 3.2 or 1.2
  H.spin = ((H.spin or 0) + speed) % 360
  local a = H.spin
  c[3].startAngle = a; c[3].endAngle = a + 86
  c[4].startAngle = a + 120; c[4].endAngle = a + 206
  c[5].startAngle = a + 240; c[5].endAngle = a + 326
  c[6].startAngle = 20 - a * 1.6; c[6].endAngle = 150 - a * 1.6
  c[7].startAngle = 200 - a * 1.6; c[7].endAngle = 330 - a * 1.6
  c[8].radius = 60 + 3 * math.sin(H.phase)
end

function H.renderReactor()
  local want = (H.mode == "theme") or (H.mode == "overlay" and H.active())
  if not want then
    if H.reactor and H.reactorShown then H.reactor:hide(0.35); H.reactorShown = false end
    return
  end
  if not H.reactor then H.reactor = buildReactor() end
  local c = H.reactor
  local theme = (H.mode == "theme")
  U.opt(c, "level", theme and hs.canvas.windowLevels.desktop or hs.canvas.windowLevels.overlay)
  c[1].fillColor = { red = 0.01, green = 0.03, blue = 0.05, alpha = theme and 0.88 or 0.62 }
  local st = H.active() and H.state or "idle"
  local col = COLORS[st] or COLORS.idle
  for i = 3, 5 do c[i].strokeColor = rgba(col, 0.9) end
  for i = 6, 7 do c[i].strokeColor = rgba(col, 0.75) end
  c[8].fillColor = rgba(col, 0.1); c[8].strokeColor = rgba(col, 0.8); c[9].fillColor = rgba(col, 1)
  c[10].text = "J . A . R . V . I . S .      " .. LABEL[st]; c[10].textColor = rgba(col, 0.9)
  c[11].text = (st == "speaking" or st == "thinking") and H.text or ""
  if not H.reactorShown then c:show(0.22); H.reactorShown = true end
end

-- ------------------------------------------------------------------------------------------------ inputs
function H.readState()
  local st = U.readJSON(J.state .. "hud.json") or {}
  H.state = st.state or "idle"; H.text = st.text or ""; H.ts = math.floor(tonumber(st.ts) or 0)
  H.render()
end

function H.pollInfo()
  U.runJSON("jarvis-hud", { "info" }, function(v)
    if type(v) == "table" then H.info = v; H.render() end
  end)
end

function H.setNeeds(n)
  if n ~= H.needs then H.needs = n or 0; H.render() end
end

function H.reload(mode)
  if mode == "island" or mode == "overlay" or mode == "theme" then U.write(J.config .. "hud-mode", mode .. "\n") end
  H.mode = readMode()
  H.render()
end

function H.start()
  H.mode = readMode()
  -- jarvis-hud replaces hud.json (write + rename), so watch the folder rather than the file
  H.watcher = hs.pathwatcher.new(J.state, function(paths)
    for _, p in ipairs(paths or {}) do
      if p:sub(-8) == "hud.json" then H.readState(); return end
    end
  end)
  H.watcher:start()
  H.modeWatcher = hs.pathwatcher.new(J.config, function(paths)
    for _, p in ipairs(paths or {}) do if p:find("hud%-mode") then H.reload() end end
  end)
  H.modeWatcher:start()
  -- a listening/thinking state nobody cleared goes stale after 45 s; the chips refresh on their own, slowly
  H.tick = hs.timer.doEvery(5, function() if H.state ~= "idle" then H.render() end end)
  H.infoTimer = hs.timer.doEvery(20, H.pollInfo)
  H.screenWatcher = hs.screen.watcher.new(function()
    if H.reactor then H.reactor:delete(); H.reactor = nil; H.reactorShown = false end
    H.render()
  end)
  H.screenWatcher:start()
  H.readState(); H.pollInfo()
end

return H
