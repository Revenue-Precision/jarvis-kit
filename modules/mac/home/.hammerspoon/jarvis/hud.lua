-- The Jarvis HUD on a Mac.
--
-- The island: a small black capsule just under the notch (or the middle of the menu bar). It shows what Jarvis is
-- doing (listening, thinking, speaking, with the words) and, when something is going on around you, a quiet line:
-- how many things need you, jobs running, the next meeting, focus time left. Nothing to show, no island.
-- Click it: what needs you (or, when nothing does, what Jarvis said). Right-click: stop talking.
--
-- Modes (jarvis-theme island|overlay|on|off, kept in ~/.config/jarvis/hud-mode):
--   island   (default)  only the island
--   overlay             the island plus the full-screen rings while Jarvis is active (clicks pass through)
--   theme               the rings live behind your windows all the time
--
-- It follows the Mac's Accessibility › Display switches: Reduce Motion stills the animation, Increase Contrast and
-- Reduce Transparency make the island solid with a clear edge.
--
-- It reads the same files the Omarchy HUD does: ~/.local/state/jarvis/hud.json  {state, text, ts}  written by
-- jarvis-hud, and `jarvis-hud info` for the quiet line.
local J = require("jarvis")
local U = J.util
local H = { state = "idle", text = "", ts = 0, info = {}, needs = 0, mode = "island", visible = false, phase = 0 }

-- macOS's own colours for dark surfaces: the island is always dark, like the notch above it
local COLORS = {
  listening = { red = 0.04, green = 0.52, blue = 1.00 },   -- blue
  thinking = { red = 1.00, green = 0.84, blue = 0.04 },    -- yellow
  speaking = { red = 0.19, green = 0.82, blue = 0.35 },    -- green
  needs = { red = 1.00, green = 0.62, blue = 0.04 },       -- orange
  idle = { red = 0.60, green = 0.78, blue = 1.00 },        -- a calm light blue
}
local function rgba(c, a) return { red = c.red, green = c.green, blue = c.blue, alpha = a } end
local function grey(w, a) return { red = w, green = w, blue = w, alpha = a } end
local TEXT, SOFT, FAINT = grey(1, 0.96), grey(1, 0.66), grey(1, 0.34)
local PILL_H, M = 32, 12            -- the island's height; the room around it for its shadow
local TEXT_X, TEXT_PAD, SIZE = 34, 16, 13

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

local function note()   -- a short line Jarvis left with flash(), until it runs out
  if H.note and os.time() < H.note.untilTs then return H.note.text end
  H.note = nil
  return nil
end

local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- the quiet line: what is going on around you
local function chips()
  local i, out = H.info or {}, {}
  if J.cfg.hud.chips == false then i = {} end
  if (H.needs or 0) > 0 then out[#out + 1] = { text = plural(H.needs, "needs you", "need you"), color = rgba(COLORS.needs, 1), bold = true } end
  if (i.agents or 0) > 0 then out[#out + 1] = { text = plural(i.agents, "job running", "jobs running"), color = SOFT } end
  if i.meeting and i.meeting ~= "" then out[#out + 1] = { text = (tostring(i.meeting):gsub("(%d+)m$", "%1 min")), color = SOFT } end
  if (i.focus or 0) > 0 then out[#out + 1] = { text = "Focus " .. i.focus .. " min", color = SOFT } end
  return out
end

-- While the window in front is full screen (a film, a presentation), the island keeps the quiet line to itself
-- and only appears when Jarvis is actually doing something.
local function fullScreen()
  local ok, full = pcall(function() local w = hs.window.focusedWindow(); return w and w:isFullScreen() end)
  return ok and full == true
end

-- parts(): what the island says now, as pieces { text, color, bold }
local function parts()
  local out, words = {}, ""
  local line = note()
  -- A short line that arrives while Jarvis is "thinking" is newer than the thinking (the answer, when nothing will be
  -- spoken: muted, in a call, in focus time; or "Still working on the last command."): show it.
  if H.active() and not (line and H.state == "thinking") then
    if H.state == "listening" then words = (H.text ~= "" and H.text) or "Listening…"
    elseif H.state == "thinking" then
      -- your own words go in quotation marks; a status line from Jarvis ("Looking at Safari…") does not
      words = (H.text == "" and "Thinking…") or (H.text:sub(-3) == "…" and H.text) or ("“" .. H.text .. "”")
    else words = H.text end
  else
    words = line or ""
  end
  words = words:gsub("%s+", " ")
  if words ~= "" then out[#out + 1] = { text = words, color = TEXT } end
  if words ~= "" or not fullScreen() then
    for _, c in ipairs(chips()) do
      if #out > 0 then out[#out + 1] = { text = "  ·  ", color = FAINT } end
      out[#out + 1] = c
    end
  end
  return out
end

local function plain(list)
  local s = ""
  for _, p in ipairs(list) do s = s .. p.text end
  return s
end

-- The words in the system font, each piece in its colour. A Hammerspoon without styled text gets them plain.
local function styled(list)
  local ok, text = pcall(function()
    local f, out = U.fonts(), nil
    for _, p in ipairs(list) do
      local piece = hs.styledtext.new(p.text, { font = { name = p.bold and f.bold or f.regular, size = SIZE }, color = p.color,
        paragraphStyle = { lineBreak = "truncateTail" } })
      out = out and (out .. piece) or piece
    end
    return out
  end)
  if ok and text then return text end
  return plain(list)
end

local function color()
  if H.active() then return COLORS[H.state] or COLORS.idle end
  if (H.needs or 0) > 0 then return COLORS.needs end
  if (H.info.agents or 0) > 0 and J.cfg.hud.chips ~= false then return COLORS.thinking end
  return COLORS.idle
end

-- ------------------------------------------------------------------------------------------------ the island
local function pillFrame(width)   -- the canvas: the island plus room for its shadow
  local scr = hs.screen.primaryScreen()
  if not scr then return { x = 0, y = 0, w = width + 2 * M, h = PILL_H + 2 + M } end   -- no screen attached just now
  local full, usable = scr:fullFrame(), scr:frame()
  local top = usable.y + 5            -- just under the menu bar (and so under the notch)
  return { x = full.x + (full.w - width) / 2 - M, y = top - 2, w = width + 2 * M, h = PILL_H + 2 + M }
end

local function body(width)
  return { x = M + 0.5, y = 2.5, w = width - 1, h = PILL_H - 1 }
end

local function build()
  local c = hs.canvas.new(pillFrame(240))
  U.opt(c, "level", hs.canvas.windowLevels.overlay)
  U.opt(c, "behavior", { "canJoinAllSpaces", "stationary", "fullScreenAuxiliary" })   -- every Space, full-screen apps too
  U.opt(c, "clickActivating", false)
  local r = PILL_H / 2
  c[1] = { id = "island", type = "rectangle", action = "fill", roundedRectRadii = { xRadius = r, yRadius = r },
    fillColor = grey(0, 0.9), frame = body(240), trackMouseDown = true,
    withShadow = true, shadow = { blurRadius = 9, color = grey(0, 0.32), offset = { h = -3, w = 0 } } }
  c[2] = { type = "rectangle", action = "stroke", roundedRectRadii = { xRadius = r, yRadius = r },
    strokeColor = grey(1, 0.14), strokeWidth = 1, frame = body(240) }
  c[3] = { type = "circle", action = "fill", center = { x = M + 17, y = 2 + PILL_H / 2 }, radius = 9, fillColor = rgba(COLORS.idle, 0.22) }
  c[4] = { type = "circle", action = "fill", center = { x = M + 17, y = 2 + PILL_H / 2 }, radius = 4.5, fillColor = rgba(COLORS.idle, 1) }
  c[5] = { type = "text", text = "", textColor = TEXT, textSize = SIZE, textLineBreak = "truncateTail",
    frame = { x = M + TEXT_X, y = 2 + 7.5, w = 190, h = 19 } }
  U.opt(c, "mouseCallback", function(_, event)
    if event ~= "mouseDown" then return end
    local b = hs.eventtap.checkMouseButtons() or {}
    if b.right then U.run("say-stop")
    elseif (H.needs or 0) > 0 and J.tray then J.tray.toggle()
    else U.run("jarvis-said") end
  end)
  return c
end

local function textWidth(text, list)
  local ok, size = pcall(function() return H.pill:minimumTextSize(text) end)
  if ok and type(size) == "table" and tonumber(size.w) then return size.w end
  return (utf8.len(plain(list)) or #plain(list)) * 7
end

function H.render()
  if not J.cfg.hud.island then return end
  if not H.pill then H.pill = build() end
  local list = parts()
  local show = #list > 0
  local look = U.display()
  local still = look.ReduceMotion == true
  if show then
    local text = styled(list)
    local maxw = J.cfg.hud.width or 620
    local w = math.max(96, math.min(maxw, math.ceil(textWidth(text, list)) + TEXT_X + TEXT_PAD))
    local col, on = color(), H.active()
    local solid = look.IncreaseContrast == true or look.ReduceTransparency == true
    H.pill:frame(pillFrame(w))
    H.pill[1].frame = body(w)
    H.pill[1].fillColor = grey(0, solid and 1 or 0.9)
    H.pill[2].frame = body(w)
    H.pill[2].strokeColor = (look.IncreaseContrast == true and grey(1, 0.75)) or (on and rgba(col, 0.6)) or grey(1, 0.14)
    H.pill[3].fillColor = rgba(col, 0.22)
    H.pill[4].fillColor = rgba(col, 1)
    H.pill[5].frame = { x = M + TEXT_X, y = 2 + 7.5, w = w - TEXT_X - TEXT_PAD + 6, h = 19 }
    H.pill[5].text = text
    -- It fades in and goes at once. A fade-out that was still running when the island was wanted again would hide
    -- it after it had been shown; alpha(1) undoes any half-finished fade.
    if not H.visible then U.opt(H.pill, "alpha", 1); H.pill:show(still and 0 or 0.18); H.visible = true end
  elseif H.visible then
    H.pill:hide(); H.visible = false
  end
  -- the dot breathes while Jarvis is doing something; a still island costs nothing
  if show and H.active() and not still then
    if not H.pulse then
      H.pulse = U.every(0.06, function()
        H.phase = H.phase + (H.state == "listening" and 0.27 or 0.17)
        local k = (math.sin(H.phase) + 1) / 2
        if H.pill then H.pill[3].radius = 7 + 4.5 * k; H.pill[3].fillColor = rgba(color(), 0.1 + 0.2 * (1 - k)) end
        if H.reactor and H.reactorShown then H.reactorTick() end
      end)
    end
  elseif H.pulse then
    H.pulse:stop(); H.pulse = nil
    if H.pill then H.pill[3].radius = 9 end
  end
  H.renderReactor()
end

-- flash(text, seconds): a short line from Jarvis in the island ("Muted.", an answer while the voice is off).
-- Whatever Jarvis does next (listening, speaking) replaces it. Returns false when there is no island to show it in.
function H.flash(text, seconds)
  if not J.cfg.hud.island then return false end
  text = U.trim(text)
  if text == "" then return true end
  seconds = math.max(2, math.min(30, tonumber(seconds) or 4))
  H.note = { text = text, untilTs = os.time() + seconds }
  if H.noteTimer then H.noteTimer:stop() end
  H.noteTimer = U.after(seconds + 0.2, function() H.noteTimer = nil; H.render() end)
  H.render()
  return true
end

-- show(state, text): put the island in a state at once, from inside Hammerspoon (a key was pressed). The script's own
-- hud.json arrives a moment later and takes over.
function H.show(state, text)
  H.state, H.text, H.ts = state, text or "", os.time()
  H.note = nil
  H.render()
end

-- ------------------------------------------------------------------------------------------------ the rings
-- Rings around a core, the words underneath. Drawn only in overlay / theme mode. Nothing here tracks the mouse:
-- clicks pass through to whatever is underneath.
-- Three canvases: the dimming (the size of the screen, drawn once), the rings (a small square, the only part the
-- animation redraws) and the words. One canvas the size of the screen would repaint every pixel 16 times a second.
local RING = 520                    -- the side of the rings' square
local function arc(r, a0, a1, col, width)
  return { type = "arc", action = "stroke", center = { x = RING / 2, y = RING / 2 }, radius = r, startAngle = a0, endAngle = a1,
    strokeColor = col, strokeWidth = width, arcRadii = false, strokeCapStyle = "round" }
end

local LABEL = { listening = "LISTENING", thinking = "THINKING", speaking = "SPEAKING", idle = "STANDING BY" }
local function label(st, col)
  local words = "JARVIS   ·   " .. LABEL[st]
  local ok, text = pcall(function()
    return hs.styledtext.new(words, { font = { name = U.fonts().bold, size = 12 }, color = rgba(col, 0.95), kerning = 2.4,
      paragraphStyle = { alignment = "center" } })
  end)
  return (ok and text) or words
end

local SHADOW = { blurRadius = 6, color = grey(0, 0.85), offset = { h = -1, w = 0 } }   -- keeps the words readable over a light window
local function buildReactor()
  local scr = hs.screen.primaryScreen()
  if not scr then return nil end
  local f = scr:fullFrame()
  local cx, cy = f.x + f.w / 2, f.y + f.h / 2 - 20
  local col = COLORS.idle
  local function canvas(frame)
    local c = hs.canvas.new(frame)
    U.opt(c, "behavior", { "canJoinAllSpaces", "stationary", "fullScreenAuxiliary" })
    U.opt(c, "clickActivating", false)
    return c
  end
  local dim = canvas(f)
  dim[1] = { type = "rectangle", action = "fill", fillColor = grey(0, 0.45) }
  local c = canvas({ x = cx - RING / 2, y = cy - RING / 2, w = RING, h = RING })
  local m = RING / 2
  c[1] = { type = "circle", action = "stroke", center = { x = m, y = m }, radius = 220, strokeColor = rgba(col, 0.22), strokeWidth = 1 }
  c[2] = arc(200, 0, 86, rgba(col, 0.9), 3)
  c[3] = arc(200, 120, 206, rgba(col, 0.9), 3)
  c[4] = arc(200, 240, 326, rgba(col, 0.9), 3)
  c[5] = arc(150, 20, 150, rgba(col, 0.7), 6)
  c[6] = arc(150, 200, 330, rgba(col, 0.7), 6)
  c[7] = { type = "circle", action = "strokeAndFill", center = { x = m, y = m }, radius = 60,
    fillColor = rgba(col, 0.1), strokeColor = rgba(col, 0.8), strokeWidth = 2 }
  c[8] = { type = "circle", action = "fill", center = { x = m, y = m }, radius = 13, fillColor = rgba(col, 1) }
  local words = canvas({ x = cx - 450, y = cy + 246, w = 900, h = 170 })
  words[1] = { type = "text", text = "", textColor = rgba(col, 0.95), textSize = 12, textAlignment = "center",
    frame = { x = 150, y = 6, w = 600, h = 20 }, withShadow = true, shadow = SHADOW }
  words[2] = { type = "text", text = "", textColor = TEXT, textSize = 22, textAlignment = "center",
    frame = { x = 0, y = 40, w = 900, h = 124 }, withShadow = true, shadow = SHADOW }
  H.dim, H.words = dim, words
  return c
end

local function dropReactor()
  for _, name in ipairs({ "reactor", "dim", "words" }) do
    if H[name] then pcall(function() H[name]:delete() end); H[name] = nil end
  end
  H.reactorShown = false
end

function H.reactorTick()
  local c = H.reactor; if not c then return end
  local speed = (H.state == "thinking") and 3.2 or 1.2
  H.spin = ((H.spin or 0) + speed) % 360
  local a = H.spin
  c[2].startAngle = a; c[2].endAngle = a + 86
  c[3].startAngle = a + 120; c[3].endAngle = a + 206
  c[4].startAngle = a + 240; c[4].endAngle = a + 326
  c[5].startAngle = 20 - a * 1.6; c[5].endAngle = 150 - a * 1.6
  c[6].startAngle = 200 - a * 1.6; c[6].endAngle = 330 - a * 1.6
  c[7].radius = 60 + 3 * math.sin(H.phase)
end

function H.renderReactor()
  local want = (H.mode == "theme") or (H.mode == "overlay" and H.active())
  local still = U.display().ReduceMotion == true
  if not want then
    if H.reactorShown then
      for _, name in ipairs({ "reactor", "dim", "words" }) do if H[name] then H[name]:hide() end end
      H.reactorShown = false
    end
    return
  end
  if not H.reactor then H.reactor = buildReactor() end
  local c = H.reactor
  if not c then return end
  local theme = (H.mode == "theme")
  local level = theme and hs.canvas.windowLevels.desktop or hs.canvas.windowLevels.overlay
  for _, name in ipairs({ "dim", "reactor", "words" }) do U.opt(H[name], "level", level) end
  -- over your windows the screen is only dimmed, so you can still read what is underneath; behind them it is a backdrop
  H.dim[1].fillColor = grey(0, theme and 0.86 or 0.45)
  local st = H.active() and H.state or "idle"
  local col = COLORS[st] or COLORS.idle
  c[1].strokeColor = rgba(col, 0.22)
  for i = 2, 4 do c[i].strokeColor = rgba(col, 0.9) end
  for i = 5, 6 do c[i].strokeColor = rgba(col, 0.7) end
  c[7].fillColor = rgba(col, 0.1); c[7].strokeColor = rgba(col, 0.8); c[8].fillColor = rgba(col, 1)
  H.words[1].text = label(st, col); H.words[1].textColor = rgba(col, 0.95)
  H.words[2].text = (st == "speaking" or st == "thinking") and H.text or ""
  if not H.reactorShown then
    for _, name in ipairs({ "dim", "reactor", "words" }) do U.opt(H[name], "alpha", 1); H[name]:show(still and 0 or 0.22) end
    H.reactorShown = true
    -- within one level the canvas shown last is in front: put the island back above the dimming
    if H.pill and H.visible and not theme then U.opt(H.pill, "orderAbove") end
  end
end

-- ------------------------------------------------------------------------------------------------ inputs
function H.readState()
  local st = U.readJSON(J.state .. "hud.json") or {}
  H.state = st.state or "idle"; H.text = st.text or ""; H.ts = math.floor(tonumber(st.ts) or 0)
  -- Jarvis moved on: the short line has been said. (Unless what it is now speaking IS that line: then it stays up
  -- for its few seconds after the voice has finished, so a short answer isn't gone before you've read it.)
  if H.state ~= "idle" and not (H.note and H.text == H.note.text) then H.note = nil end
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
  -- a listening/thinking state nobody cleared goes stale after 45 s; the quiet line refreshes on its own, slowly
  H.tick = U.every(5, function() if H.state ~= "idle" or H.note then H.render() end end)
  H.infoTimer = U.every(20, H.pollInfo)
  H.screenWatcher = hs.screen.watcher.new(function()
    dropReactor()   -- the screens changed: draw the rings again for the new one
    H.render()
  end)
  H.screenWatcher:start()
  -- moving to or from a full-screen Space decides whether the quiet line shows
  pcall(function()
    H.spaceWatcher = hs.spaces.watcher.new(function() H.render() end)
    H.spaceWatcher:start()
  end)
  H.readState(); H.pollInfo()
end

return H
