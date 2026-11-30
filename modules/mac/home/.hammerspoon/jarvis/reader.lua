-- A reading window for briefs, reports and anything Markdown (mdview renders the page; this shows it).
-- The window follows the file: when mdview re-renders the page, it reloads.
local J = require("jarvis")
local U = J.util
local R = { open_ = {} }

function R.open(file, title)
  if not file or not U.exists(file) then error({ jarvis = "reader: no such file " .. tostring(file) }, 0) end
  local old = R.open_[file]
  if old then
    local ok = pcall(function() old.view:reload(); old.view:show(); old.view:bringToFront(true) end)
    if ok then hs.focus(); return "focused" end
    R.open_[file] = nil
  end
  local s = (hs.window.focusedWindow() and hs.window.focusedWindow():screen() or hs.screen.mainScreen()):frame()
  local w, h = math.min(940, s.w - 80), math.floor(s.h * 0.86)
  local view = hs.webview.new({ x = s.x + (s.w - w) / 2, y = s.y + (s.h - h) / 2, w = w, h = h })
  U.opt(view, "windowStyle", { "titled", "closable", "resizable", "miniaturizable" })
  U.opt(view, "windowTitle", title or "Jarvis")
  U.opt(view, "allowTextEntry", true)
  U.opt(view, "allowNewWindows", false)
  U.opt(view, "deleteOnClose", true)
  U.opt(view, "closeOnEscape", true)
  view:url("file://" .. file:gsub(" ", "%%20"))
  local entry = { view = view }
  U.opt(view, "windowCallback", function(action)
    if action == "closing" then
      if entry.watch then entry.watch:stop() end
      R.open_[file] = nil
    end
  end)
  entry.watch = hs.pathwatcher.new(file, function() pcall(function() view:reload() end) end)
  entry.watch:start()
  R.open_[file] = entry
  view:show(); U.opt(view, "bringToFront", true); pcall(hs.focus)
  return "opened"
end

return R
