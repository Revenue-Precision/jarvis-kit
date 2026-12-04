-- A reading window for briefs, reports and anything Markdown (mdview renders the page; this shows it).
-- An ordinary Mac window: it comes to the front when it opens and goes behind other windows like any other.
-- The window follows the file: when mdview re-renders the page, it reloads. esc or ⌘W closes it.
-- The page draws its own bar under the traffic lights (the report's short name, what it is and when, Copy and Show in
-- Finder), in the same centred column as the text: Hammerspoon can't make a title bar transparent, so the window's
-- own title is hidden instead. There is no Open in Chat: Jarvis Chat can't be opened with a file yet.
local J = require("jarvis")
local U = J.util
local R = { open_ = {} }

-- A file path as a URL: every byte that isn't plainly safe is escaped ("#", "?", "%", spaces, accents)
local function fileURL(path)
  return "file://" .. (path:gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", c:byte()) end))
end

-- Bring it forward the way an app does. (bringToFront() is not that: it pins a window above everything, for good.)
local function raise(view)
  view:show()
  pcall(hs.focus)
  pcall(function() local w = view:hswindow(); if w then w:focus() end end)
end

function R.open(file, title)
  if not file or not U.exists(file) then error({ jarvis = "reader: no such file " .. tostring(file) }, 0) end
  local old = R.open_[file]
  if old then
    local ok = pcall(function() old.view:reload(); raise(old.view) end)
    if ok then return "focused" end
    R.open_[file] = nil
  end
  local s = (hs.window.focusedWindow() and hs.window.focusedWindow():screen() or hs.screen.mainScreen()):frame()
  local w, h = math.min(940, s.w - 80), math.floor(s.h * 0.86)
  -- the Markdown file the page was made from (mdview writes it into the page), for Copy and Show in Finder
  local source = (U.read(file) or ""):match('<meta name="jarvis%-source" content="([^"]*)">')
  if source then source = source:gsub("&quot;", '"'):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&") end
  local uc = hs.webview.usercontent.new("jarvis")
  uc:setCallback(function(msg)
    local b = msg and msg.body
    if type(b) ~= "table" then return end
    if b.copy and source and U.exists(source) then hs.pasteboard.setContents(U.read(source) or "")
    elseif type(b.copyText) == "string" then hs.pasteboard.setContents(b.copyText)
    elseif b.reveal and source and U.exists(source) then U.run("/usr/bin/open", { "-R", source }) end
  end)
  local view = hs.webview.new({ x = s.x + (s.w - w) / 2, y = s.y + (s.h - h) / 2, w = w, h = h }, { developerExtrasEnabled = false }, uc)
  U.opt(view, "windowStyle", { "titled", "closable", "resizable", "miniaturizable" })
  U.opt(view, "windowTitle", title or "Jarvis")   -- in the Window menu and Mission Control; the page shows its own
  U.opt(view, "titleVisibility", "hidden")
  U.opt(view, "allowTextEntry", true)
  U.opt(view, "allowNewWindows", false)
  U.opt(view, "deleteOnClose", true)
  U.opt(view, "closeOnEscape", true)
  U.opt(view, "shadow", true)
  U.opt(view, "darkMode", U.dark())
  view:url(fileURL(file))
  local entry = { view = view }
  U.opt(view, "windowCallback", function(action)
    if action == "closing" then
      if entry.watch then entry.watch:stop() end
      R.open_[file] = nil
    end
  end)
  -- mdview replaces the page (write, then rename), so watch its folder and look for its name
  local dir, base = file:match("^(.*)/([^/]+)$")
  entry.watch = hs.pathwatcher.new(dir or file, function(paths)
    for _, p in ipairs(paths or {}) do
      if not base or p:sub(-#base) == base then pcall(function() view:reload() end); return end
    end
  end)
  entry.watch:start()
  R.open_[file] = entry
  raise(view)
  return "opened"
end

return R
