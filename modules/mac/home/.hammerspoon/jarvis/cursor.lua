-- Jarvis's own pointer: a ring that shows, for a moment, where Jarvis is pressing or clicking, so you can see what
-- it's doing without it grabbing your mouse. Switch off with ghostCursor = false in ~/.config/jarvis/mac.lua.
local J = require("jarvis")
local C = {}

function C.flash(x, y)
  if not J.cfg.ghostCursor then return end
  local ok = pcall(function()
    if C.canvas then C.canvas:delete(); C.canvas = nil end
    local r = 22
    local c = hs.canvas.new({ x = x - r, y = y - r, w = r * 2, h = r * 2 })
    c:level(hs.canvas.windowLevels.overlay)
    c:behavior({ "canJoinAllSpaces", "stationary" })
    c[1] = { type = "circle", action = "strokeAndFill", center = { x = r, y = r }, radius = r - 3,
      fillColor = { red = 0.37, green = 0.85, blue = 1, alpha = 0.18 },
      strokeColor = { red = 0.37, green = 0.85, blue = 1, alpha = 0.95 }, strokeWidth = 2.5 }
    c[2] = { type = "circle", action = "fill", center = { x = r, y = r }, radius = 3,
      fillColor = { red = 0.9, green = 0.98, blue = 1, alpha = 1 } }
    c:show()
    C.canvas = c
    if C.timer then C.timer:stop() end
    C.timer = hs.timer.doAfter(0.7, function()
      if C.canvas then C.canvas:hide(0.25); local old = C.canvas; C.canvas = nil
        hs.timer.doAfter(0.4, function() old:delete() end) end
    end)
  end)
  return ok
end

return C
