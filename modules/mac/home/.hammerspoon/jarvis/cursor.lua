-- Jarvis's own pointer: a ring that shows, for a moment, where Jarvis is pressing or clicking, so you can see what
-- it's doing without it grabbing your mouse. Switch off with ghostCursor = false in ~/.config/jarvis/mac.lua.
local J = require("jarvis")
local U = J.util
local C = {}

function C.flash(x, y)
  if not J.cfg.ghostCursor then return end
  local ok = pcall(function()
    if C.canvas then C.canvas:delete(); C.canvas = nil end
    local r = 22
    local blue = { red = 0.04, green = 0.52, blue = 1 }      -- macOS's own blue, the colour of the island when it listens
    local c = hs.canvas.new({ x = x - r, y = y - r, w = r * 2, h = r * 2 })
    c:level(hs.canvas.windowLevels.overlay)
    c:behavior({ "canJoinAllSpaces", "stationary", "fullScreenAuxiliary" })   -- full-screen apps too
    c[1] = { type = "circle", action = "strokeAndFill", center = { x = r, y = r }, radius = r - 3,
      fillColor = { red = blue.red, green = blue.green, blue = blue.blue, alpha = 0.16 },
      strokeColor = { red = blue.red, green = blue.green, blue = blue.blue, alpha = 0.95 }, strokeWidth = 2.5 }
    c[2] = { type = "circle", action = "fill", center = { x = r, y = r }, radius = 3,
      fillColor = { red = 1, green = 1, blue = 1, alpha = 1 } }
    c:show()
    C.canvas = c
    if C.timer then C.timer:stop() end
    C.timer = U.after(0.9, function()   -- gone at once: a fade that is still running would also hide the next ring
      if C.canvas == c then C.canvas = nil end
      pcall(function() c:delete() end)
    end)
  end)
  return ok
end

return C
