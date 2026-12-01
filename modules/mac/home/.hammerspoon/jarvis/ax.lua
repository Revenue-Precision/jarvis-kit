-- App control that doesn't take over your mouse: Jarvis reads an app's controls through macOS Accessibility and
-- presses buttons, ticks boxes and fills fields directly. Your pointer and keyboard stay yours.
--   jarvis-mac ui [app] [--all]        the controls of the front (or named) window, each with a number
--   jarvis-mac press <number|"Title"> [app]
--   jarvis-mac set <number|"Label"> "text" [app]
--   jarvis-mac read [app]              the text in the window (labels, fields, the page), top to bottom
-- Numbers come from the last `ui` call. Apps that draw their own controls (some games, canvases) show little here:
-- for those, fall back to `jarvis-mac click X Y` and `jarvis-mac type`.
-- Reading a window asks the app one question per control, on Hammerspoon's only thread, so every listing has a time
-- limit (3 s) as well as a size limit; "truncated": true in the answer means the window was too big to list in time.
local J = require("jarvis")
local U = J.util
local X = { last = {}, lists = {} }

local function fail(msg) error({ jarvis = msg }, 0) end
local ax = hs.axuielement
local NEED = "macOS hasn't allowed Accessibility for Hammerspoon yet. Jarvis menu › Set Up Jarvis… (or: jarvis-mac welcome)"
local LIMIT = 3     -- seconds one listing may take
pcall(function() ax.systemWideElement():setTimeout(2) end)   -- an app that doesn't answer costs 2 s a question, not 6

local interactive = {
  AXButton = true, AXTextField = true, AXTextArea = true, AXCheckBox = true, AXRadioButton = true, AXPopUpButton = true,
  AXMenuButton = true, AXLink = true, AXSlider = true, AXComboBox = true, AXSearchField = true, AXTabGroup = false,
  AXDisclosureTriangle = true, AXIncrementor = true, AXSwitch = true, AXToggle = true, AXSecureTextField = true,
  AXMenuItem = true, AXCell = false, AXRow = false, AXTab = true, AXSegmentedControl = false, AXColorWell = true,
}

-- attr(el, name, all): one attribute. `all` is everything the element answered in one go (see walk), when we have it.
local function attr(el, name, all)
  if type(all) == "table" then return all[name] end
  local ok, v = pcall(function() return el:attributeValue(name) end)
  if ok then return v end
  return nil
end

local function label(el, all)
  for _, a in ipairs({ "AXTitle", "AXDescription", "AXPlaceholderValue", "AXHelp", "AXIdentifier" }) do
    local v = attr(el, a, all)
    if type(v) == "string" and v ~= "" then return v end
  end
  local t = attr(el, "AXTitleUIElement", all)
  if t then local v = attr(t, "AXValue"); if type(v) == "string" and v ~= "" then return v end end
  return ""
end

local function short(v, n)
  if v == nil then return nil end
  if type(v) == "table" then return nil end
  return U.clip((tostring(v):gsub("%s+", " ")), n or 80)
end

-- root(appName, strict): the window to work in. strict (press, set): a name is only ever an app, or title:<words>.
local function root(appName, strict)
  local win
  if appName and appName ~= "" then
    win = J.api.needWindow(appName, strict)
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

-- walk(el, visit, 0, budget(n)): depth-first over the Accessibility tree, capped in size and in time so a huge page
-- can't hold Hammerspoon. Each element is asked for all its attributes at once (two round trips to the app, not ten);
-- visit(el, depth, all) gets that table, or nil on a Hammerspoon without allAttributeValues.
local function budget(n) return { left = n, deadline = hs.timer.secondsSinceEpoch() + LIMIT } end
local function walk(el, visit, depth, b)
  if b.left <= 0 or depth > 40 or hs.timer.secondsSinceEpoch() > b.deadline then b.cut = true; return end
  b.left = b.left - 1
  local ok, all = pcall(function() return el:allAttributeValues() end)
  if not ok or type(all) ~= "table" then all = nil end
  if visit(el, depth, all) == false then return end
  local kids = attr(el, "AXChildren", all)
  if type(kids) == "table" then
    for _, k in ipairs(kids) do walk(k, visit, depth + 1, b) end
  end
end

function X.tree(...)
  if not hs.accessibilityState() then fail(NEED) end
  local appName, every
  for _, a in ipairs({ ... }) do if a == "--all" then every = true else appName = a end end
  local top, name, win = root(appName)
  local out, items = { app = name, title = win and win:title() or "", controls = U.list({}) }, {}
  local b = budget(6000)
  walk(top, function(el, _, all)
    local role = attr(el, "AXRole", all) or ""
    local lab = label(el, all)
    local show = interactive[role] or (every and role ~= "" and (lab ~= "" or role == "AXStaticText"))
    if show and attr(el, "AXEnabled", all) ~= false then
      items[#items + 1] = el
      local it = { n = #items, role = (role:gsub("^AX", "")), label = lab }
      local val = short(attr(el, "AXValue", all), 60)
      if val and val ~= "" then it.value = val end
      if attr(el, "AXFocused", all) == true then it.focused = true end
      out.controls[#out.controls + 1] = it
    end
    if #items >= 400 then b.cut = true; return false end
    return true
  end, 0, b)
  if b.cut then out.truncated = true end   -- too big to list in 3 s: name the control instead (jarvis-mac press "Label")
  -- each caller (the person, the voice, each job and agent) has its own numbers: one listing never answers for another
  X.lists[(J.api and J.api.caller) or "person"] = { items = items, win = win and win:id() or nil, app = name, at = os.time() }
  X.last = items
  return out
end

-- An element by its number from the last `ui`, or by (part of) its label in the front or named window.
local AGE = 300   -- a listing older than this (seconds) is not trusted for numbers: the window has likely changed
local function find(target, appName, wantRoles)
  local n = tostring(target or ""):match("^%d+$") and tonumber(target)
  if n then
    local list = X.lists[(J.api and J.api.caller) or "person"]
    if not list then fail("no listing to take control " .. n .. " from: run jarvis-mac ui" .. (appName and (" " .. appName) or "") .. " first") end
    if appName and appName ~= "" then   -- the number must come from the listing of the app (or window) named now
      local w = J.api.findWindow(appName, true)
      if not w or w:id() ~= list.win then
        fail("the numbers come from the listing of " .. ((list.app ~= "" and list.app) or "another window") .. ": run jarvis-mac ui " .. appName .. " first")
      end
    end
    if os.time() - (list.at or 0) > AGE then fail("that listing is more than " .. (AGE // 60) .. " minutes old: run jarvis-mac ui again") end
    local el = list.items[n]
    if not el then fail("no control " .. n .. " (run jarvis-mac ui again: the numbers come from the last listing)") end
    local okV, valid = pcall(function() return el:isValid() end)
    if okV and valid == false then fail("control " .. n .. " has gone (the window changed): run jarvis-mac ui again") end
    return el
  end
  local t = tostring(target or ""):lower()
  if t == "" then fail("which control? Give its number from jarvis-mac ui, or its label") end
  local top = root(appName, true)
  local exact, partial
  local b = budget(6000)
  walk(top, function(el, _, all)
    local role = attr(el, "AXRole", all) or ""
    if interactive[role] and (not wantRoles or wantRoles[role]) and attr(el, "AXEnabled", all) ~= false then
      local lab = label(el, all):lower()
      if lab == t then exact = el; return false end
      if not partial and lab ~= "" and lab:find(t, 1, true) then partial = el end
    end
    return exact == nil
  end, 0, b)
  local el = exact or partial
  if not el then
    fail("no control labelled '" .. target .. "'" .. (b.cut and " in the part of the window Jarvis could read in " .. LIMIT .. " s" or "") .. " (jarvis-mac ui lists what's there)")
  end
  return el
end

local function centre(el)
  local p, s = attr(el, "AXPosition"), attr(el, "AXSize")
  if type(p) == "table" and type(s) == "table" and p.x and s.w then return p.x + s.w / 2, p.y + s.h / 2 end
  return nil
end

function X.press(target, appName)
  if not hs.accessibilityState() then fail(NEED) end
  local el = find(target, appName)
  local x, y = centre(el)
  if x and J.cursor then J.cursor.flash(x, y) end
  local role = ((attr(el, "AXRole") or ""):gsub("^AX", ""))
  local actions = {}
  local ok, names = pcall(function() return el:actionNames() end)
  if ok and type(names) == "table" then for _, a in ipairs(names) do actions[a] = true end end
  for _, a in ipairs({ "AXPress", "AXConfirm", "AXPick", "AXShowMenu", "AXOpen" }) do
    if actions[a] then
      -- performAction doesn't raise. It answers the element (the app took it), false (sent, but the app didn't confirm
      -- in time: a button that opens a sheet or dialog does this) or nil (it couldn't be sent at all).
      local sent, res = pcall(function() return el:performAction(a) end)
      if sent and res ~= nil then
        return { pressed = label(el), role = role, how = "accessibility", confirmed = (res ~= false) }
      end
    end
  end
  if x then   -- nothing could be sent: a real click, then the pointer goes back where it was
    local back = hs.mouse.absolutePosition()
    hs.eventtap.leftClick({ x = x, y = y }); hs.mouse.absolutePosition(back)
    return { pressed = label(el), role = role, how = "click", confirmed = true }
  end
  fail("that control can't be pressed")
end

local fields = { AXTextField = true, AXTextArea = true, AXComboBox = true, AXSearchField = true, AXSecureTextField = true }
function X.set(target, text, appName)
  if not hs.accessibilityState() then fail(NEED) end
  if text == nil then fail('set <number|"Label"> "text" [app]') end
  local el = find(target, appName, tonumber(target) and nil or fields)
  local x, y = centre(el)
  if x and J.cursor then J.cursor.flash(x, y) end
  pcall(function() el:setAttributeValue("AXFocused", true) end)
  pcall(function() el:setAttributeValue("AXValue", text) end)
  if attr(el, "AXValue") == text then return { set = label(el), how = "accessibility" } end
  -- The field refused a direct value (web forms often do). Typing goes to whatever has the keyboard, so only type
  -- when that really is this field, in the app in front: otherwise Select All would land on what you're working on.
  local front = hs.application.frontmostApplication()
  local okPid, pid = pcall(function() return el:pid() end)
  if not (front and okPid and pid == front:pid() and attr(el, "AXFocused") == true) then
    fail("couldn't fill '" .. label(el) .. "': it refused the text and it doesn't have the keyboard. Bring its window to the front (jarvis-mac focus), press the field (jarvis-mac press), then: jarvis-mac type \"...\"")
  end
  hs.eventtap.keyStroke({ "cmd" }, "a", 20000); hs.eventtap.keyStrokes(text)
  return { set = label(el), how = "typed" }
end

function X.read(appName)
  if not hs.accessibilityState() then fail(NEED) end
  local top = root(appName)
  local lines, seen, size = {}, {}, 0
  walk(top, function(el, _, all)
    local role = attr(el, "AXRole", all) or ""
    local v = (role == "AXStaticText" or fields[role] or role == "AXHeading" or role == "AXLink") and (attr(el, "AXValue", all) or attr(el, "AXTitle", all)) or nil
    if type(v) == "string" then
      v = U.trim(v)
      if v ~= "" and not seen[v] then seen[v] = true; lines[#lines + 1] = v; size = size + #v end
    end
    return size < 20000
  end, 0, budget(8000))
  return table.concat(lines, "\n")
end

return X
