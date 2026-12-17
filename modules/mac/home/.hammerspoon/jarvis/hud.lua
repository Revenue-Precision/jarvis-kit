-- The Jarvis HUD on a Mac.
--
-- The island grows out of the notch: pure black, its top edge flush with the screen, the menu bar's height, round
-- bottom corners and the notch's own inverted corners where it meets the menu bar. On a screen without a notch it is a
-- dark capsule just under the menu bar. The band either side of the notch (the wings) holds small symbols; words drop
-- into a row under the notch.
--   Listening   a live level on the left, the time on the right, your words as you say them (the word still forming
--               is fainter, with a caret)
--   Working     a spinner, a stop button (the same as ⌃⌥. Stop Talking), what Jarvis is doing, with a slow shimmer
--   Answer      a waveform while Jarvis speaks and a tick when it is done; the answer in up to two balanced lines
--   Quiet       at most two chips: what needs you (orange, the only colour) and the next meeting, focus time, jobs,
--               For you or cards the agent loop is building.
--               It hides when nothing needs you and no meeting is near, and in a full-screen app. On a notch the chips
--               sit in the menu bar, either side of the notch; when the menu bar has something there already (the
--               menus of the app in front, or a menu bar icon, Jarvis's own included) the island keeps to the notch's
--               width and grows down out of it, the chips in a row under the notch, so it never lies on anything in
--               the menu bar that you might want to click
-- Click it: what needs you (or, when nothing does, what Jarvis said). Right-click: stop talking. Only the island itself
-- takes clicks: the picture (with the room round it for its shadow) is one canvas that lets every click through, and a
-- second one, exactly the island's size and drawn with nothing, listens for them (see "the clicks" below). A capsule
-- and everything round it start under the menu bar, so no part of Jarvis is over the menu bar on a screen with no notch.
--
-- Modes (jarvis-theme island|overlay|on|off, kept in ~/.config/jarvis/hud-mode):
--   island   (default)  only the island
--   overlay             the island plus the full-screen rings while Jarvis is active (clicks pass through)
--   theme               the rings live behind your windows all the time
--
-- It follows the Mac's Accessibility › Display switches: Reduce Motion stills the level, the waveform and the shimmer
-- (the spinner keeps turning, as macOS's own do); Increase Contrast and Reduce Transparency give it a clear edge.
--
-- It reads the same files the Omarchy HUD does: ~/.local/state/jarvis/hud.json  {state, text, ts}  written by
-- jarvis-hud, and `jarvis-hud info` for the quiet chips.
local J = require("jarvis")
local U = J.util
local H = { state = "idle", text = "", ts = 0, info = {}, needs = 0, mode = "island", visible = false, phase = 0, n = 0, shown = "" }

-- the rings' colours (overlay and theme modes); the island itself keeps colour for the accent and for what needs you
local COLORS = {
  listening = { red = 0.04, green = 0.52, blue = 1.00 },   -- blue
  thinking = { red = 1.00, green = 0.84, blue = 0.04 },    -- yellow
  speaking = { red = 0.19, green = 0.82, blue = 0.35 },    -- green
  needs = { red = 1.00, green = 0.62, blue = 0.04 },       -- orange
  idle = { red = 0.60, green = 0.78, blue = 1.00 },        -- a calm light blue
}
local function rgba(c, a) return { red = c.red, green = c.green, blue = c.blue, alpha = a } end
local function grey(w, a) return { red = w, green = w, blue = w, alpha = a } end
local WHITE, SOFT, CHIP, FAINT, TEXT = grey(1, 1), grey(1, 0.6), grey(1, 0.75), grey(1, 0.5), grey(1, 0.96)
local ORANGE = { red = 1.00, green = 0.62, blue = 0.27, alpha = 1 }   -- warningText on dark: #FF9F45
local GREEN = { red = 0.19, green = 0.82, blue = 0.35, alpha = 1 }
local M, C = 14, 10                 -- the room around the island for its shadow; the inverted corners' radius
local DROP = 26                     -- the row the quiet island grows down by, under the notch, when the menu bar is busy
local MENU_W = 24                   -- hud.menu: the room the J takes in the quiet island
local WING, QUIET_WING = 16, 52     -- the wings' inset; how far the quiet island reaches past the notch on each side
local GAP = 6                       -- a capsule sits 6 under the menu bar

-- the 20-unit symbols of the design, as paths (SF Symbols can't be had by name from Hammerspoon's canvas)
local SYMBOLS = {
  hand = {{{7.20,10.00},{7.20,5.00},{8.40,3.80,7.20,4.34,7.74,3.80},{9.60,5.00,9.06,3.80,9.60,4.34},{9.60,9.20},{9.60,3.80},{10.80,2.60,9.60,3.14,10.14,2.60},{12.00,3.80,11.46,2.60,12.00,3.14},{12.00,9.20},{12.00,5.20},{13.20,4.00,12.00,4.54,12.54,4.00},{14.40,5.20,13.86,4.00,14.40,4.54},{14.40,12.00},{9.40,17.00,14.40,14.76,12.16,17.00},{9.00,17.00},{5.10,15.10,7.48,17.00,6.05,16.30},{3.20,12.40},{3.37,10.73,2.81,11.86,2.88,11.11},{5.00,10.80,3.84,10.36,4.53,10.38},{7.20,12.70}}},
  calendar = {{closed=true,{5.60,4.40},{14.40,4.40},{17.00,7.00,15.84,4.40,17.00,5.56},{17.00,14.40},{14.40,17.00,17.00,15.84,15.84,17.00},{5.60,17.00},{3.00,14.40,4.16,17.00,3.00,15.84},{3.00,7.00},{5.60,4.40,3.00,5.56,4.16,4.40}},{{3.20,8.40},{16.80,8.40}},{{7.00,2.80},{7.00,5.80}},{{13.00,2.80},{13.00,5.80}}},
  bolt = {{closed=true,{11.20,2.60},{4.60,11.20},{9.70,11.20},{8.70,17.40},{15.40,8.80},{10.30,8.80}}},
  timer = {{closed=true,{10.00,4.80},{16.20,11.00,13.42,4.80,16.20,7.58},{10.00,17.20,16.20,14.42,13.42,17.20},{3.80,11.00,6.58,17.20,3.80,14.42},{10.00,4.80,3.80,7.58,6.58,4.80}},{{10.00,11.00},{10.00,7.80}},{{8.00,2.80},{12.00,2.80}},{{15.00,5.60},{16.20,4.40}}},
  mic = {{closed=true,{10.00,2.60},{12.60,5.20,11.44,2.60,12.60,3.76},{12.60,9.20},{10.00,11.80,12.60,10.64,11.44,11.80},{7.40,9.20,8.56,11.80,7.40,10.64},{7.40,5.20},{10.00,2.60,7.40,3.76,8.56,2.60}},{{4.80,9.60},{10.00,14.80,4.80,12.47,7.13,14.80},{15.20,9.60,12.87,14.80,15.20,12.47}},{{10.00,14.80},{10.00,17.40}}},
  check = {{{4.60,10.40},{8.20,14.00},{15.40,6.20}}},
  tray = {{closed=true,{3.00,11.40},{5.20,4.00},{14.80,4.00},{17.00,11.40},{17.00,16.00},{3.00,16.00}},
          {{3.20,11.40},{6.80,11.40},{7.80,13.20},{12.20,13.20},{13.20,11.40},{16.80,11.40}}},
  muted = {{closed=true,{3.60,8.00},{6.20,8.00},{9.80,4.90},{9.80,15.10},{6.20,12.00},{3.60,12.00}},{{12.60,8.00},{16.60,12.00}},{{16.60,8.00},{12.60,12.00}}},
}

local function readMode()
  local m = U.trim(U.read(J.config .. "hud-mode") or "")
  if m == "theme" or m == "overlay" then return m end
  return "island"
end

-- The system accent colour (System Settings › Appearance), for the level, the spinner and the caret
local function accent()
  if H.accentColor and os.time() - (H.accentAt or 0) < 60 then return H.accentColor end
  local ok, c = pcall(function() return hs.drawing.color.lists()["System"]["controlAccentColor"] end)
  H.accentColor = (ok and type(c) == "table" and c.red) and { red = c.red, green = c.green, blue = c.blue, alpha = 1 }
    or { red = 0.24, green = 0.65, blue = 1.00, alpha = 1 }   -- #3DA5FF, the accent as it reads on black
  H.accentAt = os.time()
  return H.accentColor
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

-- While the window in front is full screen (a film, a presentation), the island keeps the quiet chips to itself and
-- only appears when Jarvis is actually doing something.
local function fullScreen()
  local ok, full = pcall(function() local w = hs.window.focusedWindow(); return w and w:isFullScreen() end)
  return ok and full == true
end

-- the next meeting from `jarvis-hud info` ("Pricing review in 12m"): minutes away, and its start as 11:00
local function meeting()
  local m = tostring((H.info or {}).meeting or "")
  local mins = tonumber(m:match("in (%d+) ?m") or m:match("in (%d+) ?min"))
  if not mins then return nil end
  return mins, os.date("%H:%M", os.time() + mins * 60), m
end

-- the quiet chips, most important first: { sym, text, color, word (for the words a screen reader or a test reads) }
local function chips()
  local i, out = H.info or {}, {}
  if J.cfg.hud.chips == false then i = {} end
  if (H.needs or 0) > 0 then out[#out + 1] = { sym = "hand", text = tostring(H.needs), color = ORANGE, needs = true,
    word = H.needs .. (H.needs == 1 and " needs you" or " need you") } end
  local mins, at, full = meeting()
  if mins and mins <= 15 then out[#out + 1] = { sym = "calendar", text = at, color = CHIP, word = (full:gsub("(%d+) ?m$", "%1 min")), soon = true } end
  if (tonumber(i.focus) or 0) > 0 then out[#out + 1] = { sym = "timer", text = i.focus .. " min", color = CHIP, word = "Focus " .. i.focus .. " min", focus = true } end
  if (tonumber(i.agents) or 0) > 0 then out[#out + 1] = { sym = "bolt", text = tostring(i.agents), color = CHIP,
    word = i.agents .. (i.agents == 1 and " job running" or " jobs running") } end
  -- For you (jarvis-human: steps only you can do) and cards the agent loop is building. Like jobs, neither wakes the
  -- island on its own: they show when it is out anyway.
  if (tonumber(i.forYou) or 0) > 0 then out[#out + 1] = { sym = "tray", text = tostring(i.forYou), color = CHIP,
    word = i.forYou .. " for you" } end
  local lp = type(i.loop) == "table" and i.loop or {}
  if (tonumber(lp.building) or 0) > 0 then out[#out + 1] = { sym = "bolt", text = tostring(lp.building), color = CHIP,
    word = lp.building .. (lp.building == 1 and " card building" or " cards building") } end
  if i.muted == true then out[#out + 1] = { sym = "muted", text = "", color = CHIP, word = "Muted" } end
  return out
end

-- ------------------------------------------------------------------------------------------------ the shape
local function screen()
  local scr = hs.screen.primaryScreen()
  if not scr then return nil end
  local full, usable = scr:fullFrame(), scr:frame()
  local bar = math.max(22, (usable.y - full.y) > 0 and (usable.y - full.y) or 24)
  -- macOS usually gives a notched screen a taller menu bar (it fills the notch's height), but not always (some Macs
  -- keep a 29 pt bar). A notched built-in screen is also taller for its width than 16:10 when the picture uses the
  -- notch's strip (1440 x 932, 1512 x 982); a 16:10 size leaves the strip black and has no notch to grow out of.
  -- hud.notch in mac.lua (true or false) says otherwise; hud.notchWidth sets the notch's width in points.
  local notched = J.cfg.hud.notch
  if notched == nil or notched == "auto" then
    local builtIn = false
    pcall(function() builtIn = tostring(scr:name() or ""):find("Built%-in") ~= nil end)
    notched = bar >= 32 or (builtIn and full.w > 0 and full.h / full.w >= 0.64)
  end
  local nw = tonumber(J.cfg.hud.notchWidth) or 190
  return { full = full, bar = bar, notched = notched, notch = notched and nw or 0 }
end

-- the island's outline as one closed path: square top flush with the screen, inverted corners into the menu bar,
-- round bottom corners. (A rounded rectangle can't be square on top and round below.)
local K = 0.5523
local function outline(x0, w, h, r)
  local x1, cr = x0 + w, C
  r = math.min(r, h / 2)
  return {
    { x = x0 - cr, y = 0 }, { x = x1 + cr, y = 0 },
    { x = x1, y = cr, c1x = x1 + cr - K * cr, c1y = 0, c2x = x1, c2y = cr - K * cr },
    { x = x1, y = h - r },
    { x = x1 - r, y = h, c1x = x1, c1y = h - r + K * r, c2x = x1 - r + K * r, c2y = h },
    { x = x0 + r, y = h },
    { x = x0, y = h - r, c1x = x0 + r - K * r, c1y = h, c2x = x0, c2y = h - r + K * r },
    { x = x0, y = cr },
    { x = x0 - cr, y = 0, c1x = x0, c1y = cr - K * cr, c2x = x0 - cr + K * cr, c2y = 0 },
  }
end

-- a symbol at (x, y), size s points, in a colour: one segments element per stroke of the symbol
local function symbol(els, name, x, y, s, col, width)
  local k = s / 20
  for _, path in ipairs(SYMBOLS[name] or {}) do
    local co = {}
    for _, p in ipairs(path) do
      local pt = { x = x + p[1] * k, y = y + p[2] * k }
      if p[3] then pt.c1x, pt.c1y, pt.c2x, pt.c2y = x + p[3] * k, y + p[4] * k, x + p[5] * k, y + p[6] * k end
      co[#co + 1] = pt
    end
    els[#els + 1] = { type = "segments", action = "stroke", closed = path.closed == true, coordinates = co, strokeColor = col,
      strokeWidth = width or 1.5, strokeCapStyle = "round", strokeJoinStyle = "round" }
  end
end

local function font(bold) local f = U.fonts(); return bold and f.bold or f.regular end

-- The words in the system font. A Hammerspoon without styled text gets them plain.
local function styled(runs, size, align, wrap)
  local ok, text = pcall(function()
    local out
    for _, r in ipairs(runs) do
      local piece = hs.styledtext.new(r[1], { font = { name = font(r.bold), size = size }, color = r[2],
        paragraphStyle = { alignment = align or "center", lineBreak = wrap or "truncateTail" } })
      out = out and (out .. piece) or piece
    end
    return out
  end)
  if ok and text then return text end
  local s = ""; for _, r in ipairs(runs) do s = s .. r[1] end
  return s
end

local function width(text, size, bold)
  local probe = styled({ { text, WHITE, bold = bold } }, size)
  local ok, s = pcall(function() return H.pill:minimumTextSize(probe) end)
  if ok and type(s) == "table" and tonumber(s.w) then return s.w end
  return (utf8.len(text) or #text) * size * 0.52
end

-- An answer in at most two lines at the reading width, broken at the space nearest the middle so the lines are even
-- and no word sits alone. Longer than two full lines: the first line is filled and the second ends in "…" (the whole
-- answer is in Needs You and in the chat).
local function lines(text, size, maxw)
  if width(text, size) <= maxw then return { text } end
  local best, bestw
  for pos in text:gmatch("() ") do
    local a, b = text:sub(1, pos - 1), text:sub(pos + 1)
    local w = math.max(width(a, size), width(b, size))
    if not bestw or w <= bestw then best, bestw = { a, b }, w end   -- on a tie, the longer first line
  end
  if not best then return { text } end
  if bestw <= maxw then return best end
  -- too long for two even lines: fill the first, the rest goes on the second (cut at its end)
  local first, rest = "", text
  for word in text:gmatch("%S+") do
    local try = first == "" and word or (first .. " " .. word)
    if width(try, size) > maxw and first ~= "" then break end
    first = try
  end
  rest = U.trim(text:sub(#first + 1))
  if width(rest, size) > maxw then   -- cut the second line at a word, and say so
    while rest:find(" ") and width(rest .. "…", size) > maxw do rest = rest:gsub("%s+%S+$", "") end
    rest = rest:gsub("[%s,;:.]+$", "") .. "…"
  end
  return { first, rest }
end

-- ------------------------------------------------------------------------------------------------ the menu bar's own
-- iconsReach(scr): is a menu bar icon where the quiet island's right wing would be (the wing and its corner)?
--   Jarvis's own icon first. macOS puts a new icon to the left of the ones already there, so on a full menu bar it is
--   the one nearest the notch. Its frame comes from Hammerspoon in one cheap call; only its place across the screen is
--   used (hs.menubar:frame() works its y out from the screen you are working on, which need not be this one).
--   Then every other icon. Each is a small window at the menu bar's status level, and the window server lists all
--   windows in one call (hs.window.list): no Accessibility and nothing asked of the apps themselves, so an app that is
--   busy can't hold Hammerspoon up. That list is kept for 10 seconds, and read again when the app in front changes.
-- An older Hammerspoon without one of these calls simply sees fewer icons. A mistake in either direction is small:
-- seeing an icon that isn't there only means the capsule instead of the wings.
local function iconsReach(scr)
  local f = scr.full
  local from = f.x + (f.w + scr.notch) / 2    -- the notch's right edge
  local to = from + QUIET_WING + C
  local function under(x, w) return type(x) == "number" and type(w) == "number" and w > 0 and x < to and x + w > from end
  local own = false
  pcall(function()
    local item = J.menubar and J.menubar.item
    local fr = item and item:frame()          -- nil while the icon is out of the menu bar
    own = (fr and under(fr.x, fr.w)) == true
  end)
  if own then return true end
  local now = os.time()
  if not H.icons or math.abs(now - (H.iconsAt or 0)) > 10 then
    local icons = {}
    pcall(function()
      local status = hs.canvas.windowLevels.status
      for _, w in ipairs(hs.window.list(true) or {}) do
        local b = w.kCGWindowBounds
        -- an icon's window: at the status level, in this screen's menu bar, no taller than it, and not something as
        -- wide as the bar itself
        if w.kCGWindowLayer == status and type(b) == "table" and type(b.X) == "number" and type(b.Y) == "number"
          and type(b.Width) == "number" and type(b.Height) == "number"
          and b.Y >= f.y - 1 and b.Y < f.y + scr.bar and b.Height <= scr.bar + 2 and b.Width < f.w / 2 then
          icons[#icons + 1] = { x = b.X, w = b.Width }
        end
      end
    end)
    H.icons, H.iconsAt = icons, now
  end
  for _, i in ipairs(H.icons) do if under(i.x, i.w) then return true end end
  return false
end

-- ------------------------------------------------------------------------------------------------ what to show
-- view(): what the island shows now: { kind, words (plain, as read aloud), left, right, rows, w, h, capsule }
local function view(scr)
  local line = note()
  local active = H.active() and not (line and H.state == "thinking")
  local quiet = chips()
  local maxw = math.max(300, math.min(1200, tonumber(J.cfg.hud.width) or 460))
  local minw = scr.notch + 2 * 64
  if active and H.state == "listening" then
    local words = (H.text ~= "" and H.text) or "Listening…"
    return { kind = "listening", words = words, w = math.min(maxw, math.max(420, minw)), rows = 1, size = 14 }
  elseif active and H.state == "thinking" then
    -- your own words go in quotation marks; a status line from Jarvis ("Looking at Safari…") does not
    local words = (H.text == "" and "Thinking…") or (H.text:sub(-3) == "…" and H.text) or ("“" .. H.text .. "”")
    words = words:gsub("%s+", " ")
    local w = math.max(340, minw, math.min(maxw, math.ceil(width(words, 13, true)) + 48))
    return { kind = "working", words = words, w = math.min(w, maxw), rows = 1, size = 13 }
  end
  local said = (active and H.state == "speaking") and U.trim(H.text) or ""
  if said == "" then said = line or "" end
  if said ~= "" then
    local words = said:gsub("%s+", " ")
    local ls = lines(words, 14, math.min(420, maxw - 40))
    local wide = 0
    for _, l in ipairs(ls) do wide = math.max(wide, width(l, 14)) end
    local speaking = active and H.state == "speaking" and U.trim(H.text) ~= ""
    return { kind = speaking and "speaking" or "said", words = words, lines = ls,
      w = math.min(maxw, math.max(minw, 300, math.ceil(wide) + 48)), rows = #ls, size = 14, chips = quiet }
  end
  -- quiet: only when something needs you, a meeting is near or focus time is running, and never over a full-screen app
  local show = false
  for _, c in ipairs(quiet) do if c.needs or c.soon or c.focus then show = true end end
  local menu = J.cfg.hud.menu == true
  if menu then show = true end
  if not show or fullScreen() then return nil end
  local left, right
  if quiet[1] and quiet[1].needs then left, right = quiet[1], quiet[2] else right = quiet[1] end
  local words = {}
  for _, c in ipairs(quiet) do words[#words + 1] = c.word end
  -- On a notch the chips go in the wings, which are in the menu bar. When the menu bar has something there (menus on
  -- the left, icons on the right) the quiet island leaves the menu bar to it: it stays the notch's own width and grows
  -- down out of it, the chips in a row under the notch (the drop). It still reads as the notch, nothing in the menu bar
  -- is covered, and it never comes loose as a capsule under the menu bar. (It used to be that capsule.)
  -- hud.wings (mac.lua, or "jarvis-mac setting set hud.wings on|auto|off"):
  --   on (the default)  always the wings, spread across the menu bar either side of the notch. It never moves; a menu
  --                     or icon right next to the notch is under it while it shows
  --   auto              the wings while the menu bar is clear there, the drop when menus or an icon reach it
  --   off               always the drop: under the notch, nothing in the menu bar covered
  local mode = J.cfg.hud.wings
  local wings = scr.notched and mode ~= false and (mode ~= "auto" or (not H.menusReach and not iconsReach(scr)))
  local drop = scr.notched and not wings
  -- hud.inBar (mac.lua, off by default): on a screen without a notch the quiet island is a small pill inside the
  -- menu bar, just as wide as its chips, instead of the capsule under the menu bar. Listening and answers still drop
  -- under the menu bar: they need the room for words.
  local inBar = not scr.notched and J.cfg.hud.inBar == true
  local w = wings and (scr.notch + 2 * (QUIET_WING + (menu and MENU_W or 0))) or (168 + (menu and MENU_W or 0))
  if drop then w = scr.notch end
  if inBar then
    local function cw(c) return c and (14 + ((c.text or "") ~= "" and (4 + width(c.text, 12, true)) or 0)) or 0 end
    w = math.ceil(10 + (menu and MENU_W or 0) + cw(left) + ((left and right) and 12 or 0) + cw(right) + 10)
  end
  return { kind = "quiet", words = table.concat(words, " · "), left = left, right = right, menu = menu,
    w = w, rows = 0, capsule = not wings and not drop, drop = drop, inBar = inBar }
end

-- ------------------------------------------------------------------------------------------------ the island
-- frameFor(scr, w, h, notched) → the picture's canvas, and where the island lies in it (x0, top).
--   On a notch: from the very top of the screen (the island is the notch, grown), with room for the inverted corners
--   and the shadow either side and below.
--   A capsule: the canvas starts where the menu bar ends, the capsule 6 under that, with room for its shadow either
--   side and below. Nothing of it is over the menu bar: before, this canvas too began at the top of the screen, and
--   the see-through strip of it above the capsule stopped clicks on the menu bar icons under it.
local function frameFor(scr, w, h, notched, inBar)
  local f = scr.full
  if inBar then return { x = f.x + (f.w - w) / 2 - M, y = f.y + (scr.bar - h) / 2, w = w + 2 * M, h = h + M + 8 }, M, 0 end
  if notched then return { x = f.x + (f.w - w) / 2 - C - M, y = f.y, w = w + 2 * (C + M), h = h + M + 8 }, C + M, 0 end
  return { x = f.x + (f.w - w) / 2 - M, y = f.y + scr.bar, w = w + 2 * M, h = GAP + h + M + 8 }, M, GAP
end

-- ------------------------------------------------------------------------------------------------ the clicks
-- A canvas that listens for the mouse takes every click inside its frame, on the parts where nothing is drawn too:
-- Hammerspoon then switches the window's ignoresMouseEvents off, and from that moment macOS no longer lets clicks
-- through where the window is clear. The picture needs room round the island (shadow, corners), and at the top of the
-- screen that room is the menu bar: with the callback on the picture's canvas, a menu bar icon next to the island or
-- above a capsule could not be clicked, Jarvis's own among them.
-- So the picture (H.pill) never listens: every click goes through it. A second canvas (H.hit) lies exactly over the
-- island, no wider and no taller, draws nothing, and holds the island's shape and the stop button's. Only a mouse
-- button going down on one of those does anything; a click beside the island goes to whatever is there.
local HOT = { island = true, stop = true, menu = true }   -- the ids of the shapes that take clicks
local function clicked(_, event, id)
  if event ~= "mouseDown" or not HOT[id] then return end
  local b = hs.eventtap.checkMouseButtons() or {}
  if b.right then U.run("say-stop")
  elseif id == "stop" then U.run("jarvis-dismiss")
  elseif id == "menu" then H.popMenu()   -- the stop button: what ⌃⌥. Stop Talking does
  elseif (H.needs or 0) > 0 and J.tray then J.tray.toggle()
  else U.run("jarvis-said") end
end

-- hud.menu: the J in the island opens the same menu as the menu bar icon, for when macOS hides that icon (a full
-- menu bar on a notched screen drops the icons that don't fit, and Jarvis's is the first to go)
function H.popMenu()
  local B = J.menubar
  if not (B and B.menu) then return end
  pcall(function()
    local m = hs.menubar.new(false)
    m:setMenu(B.menu())
    local p = hs.mouse.absolutePosition()
    m:popupMenu({ x = p.x, y = p.y + 6 }, true)
    m:delete()
  end)
end

-- a shape of the picture as the click canvas holds it: moved to that canvas's own corner, and filled with nothing
local function ghost(e, dx, dy)
  local g = { id = e.id, type = e.type, action = "fill", fillColor = grey(0, 0), trackMouseDown = true }
  if e.frame then g.frame = { x = e.frame.x + dx, y = e.frame.y + dy, w = e.frame.w, h = e.frame.h } end
  if e.roundedRectRadii then g.roundedRectRadii = e.roundedRectRadii end
  if e.center then g.center, g.radius = { x = e.center.x + dx, y = e.center.y + dy }, e.radius end
  if e.coordinates then
    g.closed, g.coordinates = e.closed, {}
    for i, p in ipairs(e.coordinates) do
      local q = {}
      for k, n in pairs(p) do q[k] = n + (k:sub(-1) == "x" and dx or dy) end   -- x, c1x, c2x across; y, c1y, c2y down
      g.coordinates[i] = q
    end
  end
  return g
end

local function canvas(frame)   -- above everything, in every Space and over full-screen apps, and never bringing Hammerspoon forward
  local c = hs.canvas.new(frame)
  U.opt(c, "level", hs.canvas.windowLevels.overlay)
  U.opt(c, "behavior", { "canJoinAllSpaces", "stationary", "fullScreenAuxiliary" })
  U.opt(c, "clickActivating", false)
  return c
end

local function build()   -- the picture
  local scr = screen() or { full = { x = 0, y = 0, w = 1512, h = 982 }, bar = 24, notched = false, notch = 0 }
  return canvas((frameFor(scr, 240, 32, scr.notched)))
end

local function buildHit()   -- the clicks; render() gives it the island's place and shapes
  local c = canvas({ x = 0, y = 0, w = 1, h = 1 })
  U.opt(c, "mouseCallback", clicked)
  return c
end

-- the moving parts, laid out by place() and moved by tick(): their element numbers
local live = {}

local function place(v, scr)
  local look = U.display()
  local still = look.ReduceMotion == true
  local solid = look.IncreaseContrast == true or look.ReduceTransparency == true
  local notched = scr.notched and not v.capsule          -- out of the notch, or a capsule under the menu bar
  local band = notched and scr.bar or 32                 -- the wings' band: the menu bar's height, or the capsule's
  if v.inBar then band = math.max(18, scr.bar - 6) end    -- hud.inBar: a pill inside the menu bar
  local rowTop = band + (v.kind == "working" and 3 or 4)
  local rowH = v.rows > 0 and (v.rows * (v.size == 13 and 18 or 20)) or 0
  local h = v.rows > 0 and (band + 4 + rowH + (v.rows > 1 and 8 or 10)) or band
  if v.drop then h = band + DROP end                    -- the notch, grown down by one row for the chips
  local w = v.w
  local frame, x0, top = frameFor(scr, w, h, notched, v.inBar)   -- the canvas on the screen; the island's corner in it
  local els = {}
  -- 1: the island; 2: its edge (only with Increase Contrast, or round a capsule); 3: the words
  -- (the shapes with the ids "island" and "stop" are the ones that take clicks: render() copies them to the click canvas)
  if notched then
    els[1] = { id = "island", type = "segments", action = "fill", closed = true, coordinates = outline(x0, w, h, (v.rows > 0 or v.drop) and 18 or 14),
      fillColor = grey(0, 1), withShadow = true, shadow = { blurRadius = 9, color = grey(0, 0.32), offset = { h = -3, w = 0 } } }
    els[2] = { type = "segments", action = "stroke", closed = true, coordinates = outline(x0, w, h, (v.rows > 0 or v.drop) and 18 or 14),
      strokeColor = grey(1, solid and 0.75 or 0), strokeWidth = 1 }
  else
    local r = math.min(16, h / 2)
    els[1] = { id = "island", type = "rectangle", action = "fill", frame = { x = x0, y = top, w = w, h = h }, roundedRectRadii = { xRadius = r, yRadius = r },
      fillColor = grey(0, solid and 1 or 0.94), withShadow = true, shadow = { blurRadius = 14, color = grey(0, 0.28), offset = { h = -4, w = 0 } } }
    els[2] = { type = "rectangle", action = "stroke", frame = { x = x0 + 0.5, y = top + 0.5, w = w - 1, h = h - 1 }, roundedRectRadii = { xRadius = r - 0.5, yRadius = r - 0.5 },
      strokeColor = grey(1, solid and 0.75 or 0.14), strokeWidth = 1 }
  end
  local midY = top + band / 2
  local acc = accent()
  els[3] = { id = "words", type = "text", text = "", frame = { x = x0 + 20, y = top + rowTop, w = w - 40, h = math.max(1, rowH) } }
  live = {}
  local L, R = x0 + WING, x0 + w - WING
  if v.kind == "listening" then
    -- the words as they come, the last one (still forming) fainter, then a caret in the accent
    local text = v.words
    local done, forming = text:match("^(.*%s)(%S+)$")
    if not done or text == "Listening…" then done, forming = text, "" end
    els[3].text = styled({ { done, WHITE, bold = true }, { forming, FAINT, bold = true } }, 14, "center", "truncateHead")
    local tw = math.min(w - 52, width(text, 14, true))
    els[#els + 1] = { id = "caret", type = "rectangle", action = "fill", fillColor = { red = acc.red, green = acc.green, blue = acc.blue, alpha = 1 },
      frame = { x = x0 + w / 2 + tw / 2 + 2, y = top + rowTop + 2, w = 2, h = 16 }, roundedRectRadii = { xRadius = 1, yRadius = 1 } }
    if still then symbol(els, "mic", L, midY - 7.5, 15, acc, 1.5)
    else
      live.meter = {}
      local hs7 = { 5, 9, 14, 8, 12, 6, 10 }
      for i = 1, 7 do
        els[#els + 1] = { type = "rectangle", action = "fill", fillColor = acc, roundedRectRadii = { xRadius = 1.5, yRadius = 1.5 },
          frame = { x = L + (i - 1) * 5, y = midY - hs7[i] / 2, w = 3, h = hs7[i] } }
        live.meter[i] = #els
      end
    end
    local secs = math.max(0, os.time() - (H.since or os.time()))
    els[#els + 1] = { id = "elapsed", type = "text", text = styled({ { string.format("%d:%02d", secs // 60, secs % 60), SOFT, bold = true } }, 13, "right"),
      frame = { x = R - 60, y = midY - 8.5, w = 60, h = 18 } }
    live.elapsed = #els
  elseif v.kind == "working" then
    els[3].text = styled({ { v.words, WHITE, bold = true } }, 13)
    live.words = 3
    -- the spinner: an accent arc on a faint ring, turned by tick() (it keeps turning with Reduce Motion, as macOS's do)
    els[#els + 1] = { type = "circle", action = "stroke", center = { x = L + 7, y = midY }, radius = 6, strokeColor = grey(1, 0.18), strokeWidth = 2 }
    els[#els + 1] = { type = "arc", action = "stroke", center = { x = L + 7, y = midY }, radius = 6, startAngle = 0, endAngle = 180, arcRadii = false,
      strokeColor = acc, strokeWidth = 2, strokeCapStyle = "round" }
    live.spin = #els
    els[#els + 1] = { id = "stop", type = "circle", action = "fill", center = { x = R - 10, y = midY }, radius = 10, fillColor = grey(1, 0.14) }
    els[#els + 1] = { type = "rectangle", action = "fill", frame = { x = R - 13.5, y = midY - 3.5, w = 7, h = 7 },
      roundedRectRadii = { xRadius = 1.5, yRadius = 1.5 }, fillColor = WHITE }
  elseif v.kind == "speaking" or v.kind == "said" then
    els[3].text = styled({ { table.concat(v.lines, "\n"), WHITE } }, 14, "center", "wordWrap")
    if #v.lines > 1 then   -- each line its own: the second is cut at its end, never wrapped to a third
      els[3].frame.h = 20
      els[3].text = styled({ { v.lines[1], WHITE } }, 14)
      els[#els + 1] = { id = "words2", type = "text", text = styled({ { v.lines[2], WHITE } }, 14),
        frame = { x = x0 + 20, y = top + rowTop + 20, w = w - 40, h = 20 } }
    end
    if v.kind == "speaking" then
      live.wave = {}
      local hs6 = { 4, 8, 12, 7, 10, 5 }
      for i = 1, 6 do
        els[#els + 1] = { type = "rectangle", action = "fill", fillColor = WHITE, roundedRectRadii = { xRadius = 1.5, yRadius = 1.5 },
          frame = { x = L + (i - 1) * 5, y = midY - hs6[i] / 2, w = 3, h = hs6[i] } }
        live.wave[i] = #els
      end
      if still then live.wave = nil end
    else
      symbol(els, "check", R - 14, midY - 7, 14, GREEN, 1.8)   -- said and done
    end
  else   -- quiet: the chips in the wings
    local mx = 0   -- hud.menu: the J goes first, and the left chip after it
    local function menuJ(x, y)
      els[#els + 1] = { type = "text", text = styled({ { "J", CHIP, bold = true } }, 13, "center", "clip"),
        frame = { x = x, y = y - 9, w = 16, h = 18 } }
      els[#els + 1] = { id = "menu", type = "rectangle", action = "fill", fillColor = grey(0, 0),
        frame = { x = x - 4, y = y - 11, w = 24, h = 22 } }
    end
    local function chip(c, right)
      local tw = c.text ~= "" and width(c.text, 12, true) or 0
      local cw = 14 + (tw > 0 and (4 + tw) or 0)
      local x = right and (x0 + w - 12 - cw) or (x0 + 12)
      if not notched then x = right and (x0 + w - 14 - cw) or (x0 + 14) end
      if v.inBar then x = right and (x0 + w - 10 - cw) or (x0 + 10) end
      if not right then x = x + mx end
      symbol(els, c.sym, x, midY - 7, 14, c.color, 1.5)
      if tw > 0 then
        els[#els + 1] = { type = "text", text = styled({ { c.text, c.color, bold = true } }, 12, "left", "clip"),
          frame = { x = x + 18, y = midY - 8, w = tw + 4, h = 16 } }
      end
    end
    if v.drop then   -- under the notch: the chips side by side in the middle of the row below it
      local function cw(c) return c and (14 + ((c.text or "") ~= "" and (4 + width(c.text, 12, true)) or 0)) or 0 end
      local total = cw(v.left) + ((v.left and v.right) and 14 or 0) + cw(v.right) + (v.menu and MENU_W or 0)
      local x, y = x0 + (w - total) / 2, top + band + DROP / 2 - 2
      if v.menu then menuJ(x, y); x = x + MENU_W end
      for _, c in ipairs({ v.left or false, v.right or false }) do
        if c then
          symbol(els, c.sym, x, y - 7, 14, c.color, 1.5)
          if (c.text or "") ~= "" then
            els[#els + 1] = { type = "text", text = styled({ { c.text, c.color, bold = true } }, 12, "left", "clip"),
              frame = { x = x + 18, y = y - 8, w = width(c.text, 12, true) + 4, h = 16 } }
          end
          x = x + cw(c) + 14
        end
      end
    else
      if v.menu then
        local lx = (v.inBar and 10) or (notched and 12) or 14
        menuJ(x0 + lx, midY); mx = MENU_W
      end
      if v.left then chip(v.left, false) end
      if v.right then chip(v.right, true) end
    end
  end
  -- the picture's canvas, and the island's own rectangle on the screen (what the click canvas covers)
  return els, frame, { x = frame.x + x0, y = frame.y + top, w = w, h = h }
end

-- away(): take the island off the screen at once, the picture and the canvas that takes its clicks
function H.away()
  if H.pill then H.pill:hide() end
  if H.hit then H.hit:hide() end
  H.visible = false
end

function H.render()
  if not J.cfg.hud.island then return end
  if not H.pill then H.pill = build() end
  if not H.hit then H.hit = buildHit() end
  local scr = screen()
  local v = scr and view(scr) or nil
  local still = U.display().ReduceMotion == true
  if v then
    local els, frame, body = place(v, scr)
    H.pill:frame(frame)
    for i, e in ipairs(els) do H.pill[i] = e end
    for i = H.n, #els + 1, -1 do H.pill[i] = nil end   -- the elements of the last look that this one doesn't have
    H.n = #els
    -- the clicks: the island's own rectangle, with its shape and the stop button's where they are in the picture
    H.hit:frame(body)
    local n = 0
    for _, e in ipairs(els) do
      if HOT[e.id] then n = n + 1; H.hit[n] = ghost(e, frame.x - body.x, frame.y - body.y) end
    end
    for i = (H.hot or 0), n + 1, -1 do H.hit[i] = nil end
    H.hot = n
    H.kind, H.shown = v.kind, v.words or ""
    -- It fades in and goes at once. A fade-out that was still running when the island was wanted again would hide
    -- it after it had been shown; alpha(1) undoes any half-finished fade.
    if not H.visible then U.opt(H.pill, "alpha", 1); H.pill:show(still and 0 or 0.18); H.hit:show(); H.visible = true end
  else
    H.kind, H.shown = nil, ""
    if H.visible then H.away() end
  end
  -- the level, the waveform, the shimmer and the spinner move while Jarvis is doing something; a quiet island costs
  -- nothing. With Reduce Motion only the spinner turns.
  local moving = v and ((v.kind == "working") or (not still and (v.kind == "listening" or v.kind == "speaking")))
  if moving or (H.reactor and H.reactorShown and not still) then
    if not H.pulse then H.pulse = U.every(1 / 30, function() H.tick() end) end
  elseif H.pulse then
    H.pulse:stop(); H.pulse = nil
  end
  H.renderReactor()
end

-- one frame of motion: only the moving elements change, nothing is rebuilt
function H.tick()
  H.phase = H.phase + 0.12
  local p, still = H.pill, U.display().ReduceMotion == true
  if p and H.visible then
    if live.meter then
      for i, n in ipairs(live.meter) do
        local f = p[n] and p[n].frame
        if f then
          local hgt = 4 + 11 * math.abs(math.sin(H.phase * (1.3 + i * 0.37) + i))
          p[n].frame = { x = f.x, y = f.y + f.h / 2 - hgt / 2, w = 3, h = hgt }
        end
      end
    end
    if live.wave then
      for i, n in ipairs(live.wave) do
        local f = p[n] and p[n].frame
        if f then
          local hgt = 3 + 10 * (0.5 + 0.5 * math.sin(H.phase * 1.6 + i * 0.9))
          p[n].frame = { x = f.x, y = f.y + f.h / 2 - hgt / 2, w = 3, h = hgt }
        end
      end
    end
    if live.spin and p[live.spin] then
      local a = (H.phase * 60) % 360
      p[live.spin].startAngle = a; p[live.spin].endAngle = a + 180
    end
    -- the shimmer: a band of full white moving slowly across fainter words (every third frame)
    if live.words and not still and math.floor(H.phase / 0.12) % 3 == 0 and H.kind == "working" then
      local text = H.shown
      local n = utf8.len(text) or #text
      if n and n > 0 and n < 200 then
        local at = (H.phase * 6) % (n + 12) - 6
        local runs, i = {}, 0
        for _, code in utf8.codes(text) do
          local d = math.abs(i - at)
          local a = 0.55 + 0.45 * math.max(0, 1 - d / 5)
          runs[#runs + 1] = { utf8.char(code), grey(1, a), bold = true }
          i = i + 1
        end
        p[live.words].text = styled(runs, 13)
      end
    end
    if live.elapsed and p[live.elapsed] and math.floor(H.phase / 0.12) % 15 == 0 then
      local secs = math.max(0, os.time() - (H.since or os.time()))
      p[live.elapsed].text = styled({ { string.format("%d:%02d", secs // 60, secs % 60), SOFT, bold = true } }, 13, "right")
    end
  end
  if H.reactor and H.reactorShown then H.reactorTick() end
end

-- saying(): what the island says right now, as plain words ("" when it is hidden)
function H.saying() return H.visible and H.shown or "" end

-- While the app in front has so many menus that they reach under the quiet island's left wing (the wing and its
-- corner), the island leaves the menu bar: view() then draws it as the capsule under the notch. Read once when the app
-- in front changes (one Accessibility read), never on a timer. The icons on the right are looked at again then too.
function H.checkMenus()
  local reach = false
  pcall(function()
    local app = hs.application.frontmostApplication()
    local scr = screen()
    if not (app and scr and scr.notched) then return end
    local bar = hs.axuielement.applicationElement(app):attributeValue("AXMenuBar")
    local edge = 0
    for _, item in ipairs((bar and bar:attributeValue("AXChildren")) or {}) do
      local f = item:attributeValue("AXFrame")
      if f and f.x and f.w and f.x < scr.full.x + scr.full.w / 2 then edge = math.max(edge, f.x + f.w) end
    end
    local left = scr.full.x + (scr.full.w - scr.notch) / 2 - QUIET_WING - C
    reach = edge > left
  end)
  local changed = reach ~= (H.menusReach == true)
  H.menusReach, H.icons = reach, nil
  if changed or H.kind == "quiet" then H.render() end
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
  if state == "listening" and H.state ~= "listening" then H.since = os.time() end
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
  local was = H.state
  H.state = st.state or "idle"; H.text = st.text or ""; H.ts = math.floor(tonumber(st.ts) or 0)
  if H.state == "listening" and (was ~= "listening" or not H.since) then H.since = os.time() end   -- the listening clock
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
  -- (kept under its own name: as H.tick it replaced the function of that name above, and every frame of the level,
  -- the waveform, the shimmer and the spinner then failed instead of moving)
  H.staleTimer = U.every(5, function() if H.state ~= "idle" or H.note then H.render() end end)
  H.infoTimer = U.every(20, H.pollInfo)
  H.screenWatcher = hs.screen.watcher.new(function()
    dropReactor()   -- the screens changed: draw the rings again for the new one
    H.icons = nil   -- ...and look again at where the menu bar's icons are
    H.render()
  end)
  H.screenWatcher:start()
  -- the app in front changed: do its menus reach under the quiet island? (one Accessibility read, not a timer)
  pcall(function()
    H.appWatcher = hs.application.watcher.new(function(_, event)
      if event == hs.application.watcher.activated then H.checkMenus() end
    end)
    H.appWatcher:start()
  end)
  -- moving to or from a full-screen Space decides whether the quiet line shows
  pcall(function()
    H.spaceWatcher = hs.spaces.watcher.new(function() H.render() end)
    H.spaceWatcher:start()
  end)
  H.readState(); H.pollInfo()
end

return H
