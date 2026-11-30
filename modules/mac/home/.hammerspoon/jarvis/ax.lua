-- App control that doesn't take over your mouse: Jarvis reads an app's controls through macOS Accessibility and
-- presses buttons, ticks boxes and fills fields directly. Your pointer and keyboard stay yours.
--   jarvis-mac ui [app] [--all]        the controls of the front (or named) window, each with a number
--   jarvis-mac press <number|"Title"> [app]
--   jarvis-mac set <number|"Label"> "text" [app]
--   jarvis-mac read [app]              the text in the window (labels, fields, the page), top to bottom
-- Numbers come from the last `ui` call. Apps that draw their own controls (some games, canvases) show little here:
-- for those, fall back to `jarvis-mac click X Y` and `jarvis-mac type`.
local J = require("jarvis")
local U = J.util
local X = { last = {} }

local function fail(msg) error({ jarvis = msg }, 0) end
local ax = hs.axuielement

local interactive = {
  AXButton = true, AXTextField = true, AXTextArea = true, AXCheckBox = true, AXRadioButton = true, AXPopUpButton = true,
  AXMenuButton = true, AXLink = true, AXSlider = true, AXComboBox = true, AXSearchField = true, AXTabGroup = false,
  AXDisclosureTriangle = true, AXIncrementor = true, AXSwitch = true, AXToggle = true, AXSecureTextField = true,
  AXMenuItem = true, AXCell = false, AXRow = false, AXTab = true, AXSegmentedControl = false, AXColorWell = true,
}

local function attr(el, name)
  local ok, v = pcall(function() return el:attributeValue(name) end)
  if ok then return v end
  return nil
end

local function label(el)
  for _, a in ipairs({ "AXTitle", "AXDescription", "AXPlaceholderValue", "AXHelp", "AXIdentifier" }) do
    local v = attr(el, a)
    if type(v) == "string" and v ~= "" then return v end
  end
  local t = attr(el, "AXTitleUIElement")
  if t then local v = attr(t, "AXValue"); if type(v) == "string" and v ~= "" then return v end end
  return ""
end

local function short(v, n)
  if v == nil then return nil end
  if type(v) == "table" then return nil end
  local s = tostring(v):gsub("%s+", " ")
  if #s > (n or 80) then s = s:sub(1, n or 80) .. "…" end
  return s
end

local function root(appName)
  local win
  if appName and appName ~= "" then
    win = J.api.findWindow(appName)
    if not win then fail("no window matches '" .. appName .. "'") end
  else
    win = hs.window.focusedWindow()
  end
  if not win then
    local app = hs.application.frontmostApplication()
    if not app then fail("nothing is in front") end
    return ax.applicationElement(app), app:name()
  end
  local app = win:application()
  return ax.windowElement(win), (app and app:name() or ""), win
end

-- walk(el, visit): depth-first over the Accessibility tree, capped so a huge page can't hang Hammerspoon
local function walk(el, visit, depth, budget)
  if budget.left <= 0 or depth > 40 then return end
  budget.left = budget.left - 1
  if visit(el, depth) == false then return end
  local kids = attr(el, "AXChildren")
  if type(kids) == "table" then
    for _, k in ipairs(kids) do walk(k, visit, depth + 1, budget) end
  end
end

function X.tree(...)
  if not hs.accessibilityState() then fail("allow Hammerspoon under Accessibility in System Settings (jarvis-mac permissions ask)") end
  local appName, all
  for _, a in ipairs({ ... }) do if a == "--all" then all = true else appName = a end end
  local top, name, win = root(appName)
  local out, items = { app = name, title = win and win:title() or "", controls = U.list({}) }, {}
  walk(top, function(el)
    local role = attr(el, "AXRole") or ""
    local lab = label(el)
    local show = interactive[role] or (all and role ~= "" and (lab ~= "" or role == "AXStaticText"))
    if show and attr(el, "AXEnabled") ~= false then
      items[#items + 1] = el
      local it = { n = #items, role = role:gsub("^AX", ""), label = lab }
      local val = short(attr(el, "AXValue"), 60)
      if val and val ~= "" then it.value = val end
      if attr(el, "AXFocused") == true then it.focused = true end
      out.controls[#out.controls + 1] = it
    end
    return #items < 400
  end, 0, { left = 6000 })
  X.last = items
  return out
end

-- An element by its number from the last `ui`, or by (part of) its label in the front or named window.
local function find(target, appName, wantRoles)
  local n = tonumber(target)
  if n then
    local el = X.last[n]
    if not el then fail("no control " .. n .. " (run jarvis-mac ui again: the numbers come from the last listing)") end
    return el
  end
  local t = tostring(target or ""):lower()
  if t == "" then fail("which control? Give its number from jarvis-mac ui, or its label") end
  local top = root(appName)
  local exact, partial
  walk(top, function(el)
    local role = attr(el, "AXRole") or ""
    if interactive[role] and (not wantRoles or wantRoles[role]) and attr(el, "AXEnabled") ~= false then
      local lab = label(el):lower()
      if lab == t then exact = el; return false end
      if not partial and lab ~= "" and lab:find(t, 1, true) then partial = el end
    end
    return exact == nil
  end, 0, { left = 6000 })
  local el = exact or partial
  if not el then fail("no control labelled '" .. target .. "' (jarvis-mac ui lists what's there)") end
  return el
end

local function centre(el)
  local p, s = attr(el, "AXPosition"), attr(el, "AXSize")
  if type(p) == "table" and type(s) == "table" and p.x and s.w then return p.x + s.w / 2, p.y + s.h / 2 end
  return nil
end

function X.press(target, appName)
  if not hs.accessibilityState() then fail("allow Hammerspoon under Accessibility in System Settings") end
  local el = find(target, appName)
  local x, y = centre(el)
  if x and J.cursor then J.cursor.flash(x, y) end
  local actions = {}
  local ok, names = pcall(function() return el:actionNames() end)
  if ok and type(names) == "table" then for _, a in ipairs(names) do actions[a] = true end end
  for _, a in ipairs({ "AXPress", "AXConfirm", "AXPick", "AXShowMenu", "AXOpen" }) do
    if actions[a] then
      local done = pcall(function() el:performAction(a) end)
      if done then return { pressed = label(el), role = (attr(el, "AXRole") or ""):gsub("^AX", ""), how = "accessibility" } end
    end
  end
  if x then   -- no press action: a real click, then the pointer goes back where it was
    local back = hs.mouse.absolutePosition()
    hs.eventtap.leftClick({ x = x, y = y }); hs.mouse.absolutePosition(back)
    return { pressed = label(el), role = (attr(el, "AXRole") or ""):gsub("^AX", ""), how = "click" }
  end
  fail("that control can't be pressed")
end

local fields = { AXTextField = true, AXTextArea = true, AXComboBox = true, AXSearchField = true, AXSecureTextField = true }
function X.set(target, text, appName)
  if not hs.accessibilityState() then fail("allow Hammerspoon under Accessibility in System Settings") end
  if text == nil then fail('set <number|"Label"> "text" [app]') end
  local el = find(target, appName, tonumber(target) and nil or fields)
  local x, y = centre(el)
  if x and J.cursor then J.cursor.flash(x, y) end
  pcall(function() el:setAttributeValue("AXFocused", true) end)
  local ok = pcall(function() el:setAttributeValue("AXValue", text) end)
  local now = attr(el, "AXValue")
  if ok and now == text then return { set = label(el), how = "accessibility" } end
  -- the field refused a direct value (web forms often do): focus it, select all, type
  hs.eventtap.keyStroke({ "cmd" }, "a", 20000); hs.eventtap.keyStrokes(text)
  return { set = label(el), how = "typed" }
end

function X.read(appName)
  if not hs.accessibilityState() then fail("allow Hammerspoon under Accessibility in System Settings") end
  local top = root(appName)
  local lines, seen, size = {}, {}, 0
  walk(top, function(el)
    local role = attr(el, "AXRole") or ""
    local v = (role == "AXStaticText" or fields[role] or role == "AXHeading" or role == "AXLink") and (attr(el, "AXValue") or attr(el, "AXTitle")) or nil
    if type(v) == "string" then
      v = U.trim(v)
      if v ~= "" and not seen[v] then seen[v] = true; lines[#lines + 1] = v; size = size + #v end
    end
    return size < 20000
  end, 0, { left = 8000 })
  return table.concat(lines, "\n")
end

return X
