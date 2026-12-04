-- App control that doesn't take over your mouse: Jarvis reads an app's controls through macOS Accessibility and
-- presses buttons, ticks boxes and fills fields directly. Your pointer and keyboard stay yours.
--   jarvis-mac ui [app] [--all]        the controls of the front (or named) window, each with a number
--   jarvis-mac press <number|"Title"> [app]
--   jarvis-mac set <number|"Label"> "text" [app]
--   jarvis-mac read [app]              the text in the window (labels, fields, the page), top to bottom
--   jarvis-mac act / check / uncheck / choose / select / focus-control / value / selection / exists / at
--                                      the rest of what a control can do, and reading it back (jarvis-mac help)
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
      if every then   -- what jarvis-mac act can do with it
        local okA, names = pcall(function() return el:actionNames() end)
        if okA and type(names) == "table" and #names > 0 then it.actions = U.list(names) end
      end
      out.controls[#out.controls + 1] = it
    end
    if #items >= 400 then b.cut = true; return false end
    return true
  end, 0, b)
  if b.cut then out.truncated = true end   -- too big to list in 3 s: name the control instead (jarvis-mac press "Label")
  -- each caller (the person, the voice, each job and agent) has its own numbers: one listing never answers for another
  X.lists[(J.api and (J.api.listKey or J.api.caller)) or "person"] = { items = items, win = win and win:id() or nil, app = name, at = os.time() }
  X.last = items
  return out
end

-- An element by its number from the last `ui`, or by (part of) its label in the front or named window, or by its role:
--   role:Row#3           the third row          role:CheckBox:Wi-Fi   the checkbox whose label has "Wi-Fi"
--   role:TextField#2     the second text field  (the AX in front of a role may be left out)
local AGE = 300   -- a listing older than this (seconds) is not trusted for numbers: the window has likely changed
local function find(target, appName, wantRoles)
  local n = tostring(target or ""):match("^%d+$") and tonumber(target)
  if n then
    local list = X.lists[(J.api and (J.api.listKey or J.api.caller)) or "person"]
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
  local roleName, rest = tostring(target):match("^[Rr]ole:%s*([%w]+)(.*)$")
  if roleName then
    if not roleName:match("^AX") then roleName = "AX" .. roleName end
    local nth = tonumber(rest:match("#(%d+)%s*$")) or 1
    local want = U.trim((rest:gsub("#%d+%s*$", "")):gsub("^:", "")):lower()
    local top, seen, hit = root(appName, true), 0, nil
    local b = budget(6000)
    walk(top, function(el, _, all)
      if attr(el, "AXRole", all) == roleName and (want == "" or label(el, all):lower():find(want, 1, true)) then
        seen = seen + 1
        if seen == nth then hit = el; return false end
      end
      return hit == nil
    end, 0, b)
    if not hit then fail("no " .. roleName:gsub("^AX", "") .. (want ~= "" and (" labelled '" .. want .. "'") or "") .. " number " .. nth .. " (found " .. seen .. "; jarvis-mac ui --all lists what's there)") end
    return hit
  end
  local top = root(appName, true)
  local exact, partial
  local b = budget(6000)
  walk(top, function(el, _, all)
    local role = attr(el, "AXRole", all) or ""
    if ((wantRoles and wantRoles[role]) or (not wantRoles and interactive[role])) and attr(el, "AXEnabled", all) ~= false then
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
  if J.api and J.api.noTerminal then J.api.noTerminal(front, "type") end   -- a model never types into a terminal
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

-- ------------------------------------------------------------------------------------------------ more than press
local function actionsOf(el)
  local ok, names = pcall(function() return el:actionNames() end)
  return (ok and type(names) == "table") and names or {}
end
local function has(list, name) for _, x in ipairs(list) do if x == name then return true end end; return false end
local function roleOf(el) return ((attr(el, "AXRole") or ""):gsub("^AX", "")) end
local function flash(el) local x, y = centre(el); if x and J.cursor then J.cursor.flash(x, y) end end

-- act <n|label> <AXAction> [app]: one of the actions the control lists (ui --all shows them: AXPress, AXIncrement,
-- AXShowMenu, AXPick, AXConfirm, AXCancel, AXRaise, AXScrollToVisible ...)
function X.act(target, action, appName)
  if not hs.accessibilityState() then fail(NEED) end
  if not action or action == "" then fail('act <number|"Label"> <AXAction> [app]') end
  if not action:match("^AX") then action = "AX" .. action end
  local el = find(target, appName)
  local names = actionsOf(el)
  if not has(names, action) then
    fail("'" .. label(el) .. "' has no " .. action .. " (it has: " .. (#names > 0 and table.concat(names, ", ") or "none") .. ")")
  end
  flash(el)
  local sent, res = pcall(function() return el:performAction(action) end)
  if not sent or res == nil then fail("macOS couldn't send " .. action .. " to '" .. label(el) .. "'") end
  return { done = action, label = label(el), role = roleOf(el), confirmed = (res ~= false) }
end

-- check(target, on, app): make a checkbox or switch on (or off). Nothing happens when it already is; afterwards its
-- state is read back, so "it's on" is never a guess.
local TOGGLES = { AXCheckBox = true, AXSwitch = true, AXToggle = true, AXRadioButton = true, AXMenuItem = true }
local function isOn(el)
  local v = attr(el, "AXValue")
  return v == 1 or v == true or v == "1"
end
function X.check(target, on, appName)
  if not hs.accessibilityState() then fail(NEED) end
  local el = find(target, appName, TOGGLES)   -- a number or role: picks the control itself
  local name = label(el)
  if not TOGGLES[attr(el, "AXRole") or ""] then fail("'" .. name .. "' is a " .. roleOf(el) .. ", not a checkbox or switch") end
  if isOn(el) == on then return { label = name, checked = on, changed = false } end
  flash(el)
  pcall(function() return el:performAction("AXPress") end)
  if isOn(el) ~= on then fail("pressed '" .. name .. "' but it is still " .. (on and "off" or "on") .. " (look again with jarvis-mac value)") end
  return { label = name, checked = on, changed = true }
end

-- choose <n|label> "item" [app]: pick an item in a pop-up menu (or type it into a combo box)
local POPUPS = { AXPopUpButton = true, AXComboBox = true, AXMenuButton = true }
function X.choose(target, item, appName)
  if not hs.accessibilityState() then fail(NEED) end
  if not item or item == "" then fail('choose <number|"Label"> "item" [app]') end
  local el = find(target, appName, POPUPS)   -- a number or role: picks the control itself
  local role = attr(el, "AXRole") or ""
  flash(el)
  if role == "AXComboBox" then
    pcall(function() el:setAttributeValue("AXValue", item) end)
    if has(actionsOf(el), "AXConfirm") then pcall(function() el:performAction("AXConfirm") end) end
    if attr(el, "AXValue") ~= item then fail("'" .. label(el) .. "' didn't take '" .. item .. "'") end
    return { label = label(el), chose = item }
  end
  local names = actionsOf(el)
  local opened = false
  for _, a in ipairs({ "AXShowMenu", "AXPress" }) do
    if not opened and has(names, a) then
      local ok, res = pcall(function() return el:performAction(a) end)
      opened = ok and res ~= nil
    end
  end
  if not opened then fail("'" .. label(el) .. "' didn't open its menu") end
  -- the menu is the control's child (AXMenu > AXMenuItem); the exact title wins, else the one that contains it
  local want, exact, partial, titles = item:lower(), nil, nil, {}
  walk(el, function(e, depth, all)
    if attr(e, "AXRole", all) == "AXMenuItem" then
      local t = attr(e, "AXTitle", all) or ""
      if t ~= "" then titles[#titles + 1] = t end
      if t:lower() == want then exact = e; return false end
      if not partial and t ~= "" and t:lower():find(want, 1, true) then partial = e end
    end
    return depth < 4 and exact == nil
  end, 0, budget(400))
  local hit = exact or partial
  if not hit then
    local okP, pid = pcall(function() return el:pid() end)
    local app = okP and hs.application.applicationForPID(pid) or nil
    if app then hs.eventtap.keyStroke({}, "escape", 20000, app) end   -- close the menu again, in that app only
    fail("no item '" .. item .. "' in '" .. label(el) .. "'" .. (#titles > 0 and (" (it has: " .. U.clip(table.concat(titles, ", "), 300) .. ")") or ""))
  end
  pcall(function() return hit:performAction("AXPress") end)
  return { label = label(el), chose = attr(hit, "AXTitle") or item }
end

-- select <n|label|role:Row#3> [app]: select a table row, or a tab / radio button / segment
local SELECTABLE = { AXRow = true, AXTab = true, AXRadioButton = true, AXCell = true, AXOutlineRow = true }
function X.select(target, appName)
  if not hs.accessibilityState() then fail(NEED) end
  local el = find(target, appName, SELECTABLE)   -- a number or role: picks the control itself
  local role = attr(el, "AXRole") or ""
  flash(el)
  if role == "AXRow" or role == "AXOutlineRow" or role == "AXCell" then
    pcall(function() el:setAttributeValue("AXSelected", true) end)
    if attr(el, "AXSelected") ~= true then
      local parent = attr(el, "AXParent")
      if parent then pcall(function() parent:setAttributeValue("AXSelectedRows", { el }) end) end
    end
    if attr(el, "AXSelected") ~= true then fail("the app didn't select '" .. label(el) .. "'") end
    return { selected = label(el), role = roleOf(el) }
  end
  if has(actionsOf(el), "AXPress") then pcall(function() return el:performAction("AXPress") end) end
  if not (attr(el, "AXSelected") == true or isOn(el)) then fail("pressed '" .. label(el) .. "' but it isn't selected (look again with jarvis-mac value)") end
  return { selected = label(el), role = roleOf(el) }
end

-- focus-control <n|label> [app]: give that control the keyboard
function X.focusControl(target, appName)
  if not hs.accessibilityState() then fail(NEED) end
  local el = find(target, appName)
  flash(el)
  pcall(function() el:setAttributeValue("AXFocused", true) end)
  if attr(el, "AXFocused") ~= true then fail("'" .. label(el) .. "' didn't take the keyboard (its window may need to be in front: jarvis-mac focus)") end
  return { focused = label(el), role = roleOf(el) }
end

-- value <n|label> [app]: one control, read back
function X.value(target, appName)
  if not hs.accessibilityState() then fail(NEED) end
  local el = find(target, appName)
  local v = attr(el, "AXValue")
  return { label = label(el), role = roleOf(el), value = (type(v) == "table") and U.null or (v == nil and U.null or v),
    enabled = attr(el, "AXEnabled") ~= false, focused = attr(el, "AXFocused") == true, selected = attr(el, "AXSelected") == true,
    actions = U.list(actionsOf(el)) }
end

-- selection [app] | selection set "text" [app]: the text selected in the focused field of the app (in front, or named),
-- or put new text in its place. When the field won't take it directly and the app is in front, it is pasted (the
-- clipboard is put back half a second later).
function X.selection(...)
  if not hs.accessibilityState() then fail(NEED) end
  local args = { ... }
  local setting = args[1] == "set"
  local text, appName = nil, nil
  if setting then text, appName = args[2], args[3] else appName = args[1] end
  if setting and text == nil then fail('selection set "text" [app]') end
  local app = (appName and appName ~= "") and J.api.needApp(appName, true) or hs.application.frontmostApplication()
  if not app then fail("nothing is in front") end
  local el = attr(ax.applicationElement(app), "AXFocusedUIElement")
  if not el then fail((app:name() or "The app") .. " has no field with the keyboard just now") end
  if not setting then
    local sel = attr(el, "AXSelectedText")
    return { text = type(sel) == "string" and sel or "", app = app:name() or "", role = roleOf(el) }
  end
  J.api.noTerminal(app, "paste")
  local before = attr(el, "AXValue")
  pcall(function() el:setAttributeValue("AXSelectedText", text) end)
  local after = attr(el, "AXValue")
  if type(after) == "string" and after ~= before and after:find(text, 1, true) then return { replaced = true, how = "accessibility" } end
  local front = hs.application.frontmostApplication()
  if not (front and front:pid() == app:pid()) then fail((app:name() or "The app") .. " refused the text and isn't in front, so it wasn't pasted either") end
  local saved = hs.pasteboard.readAllData()
  hs.pasteboard.setContents(text)
  hs.eventtap.keyStroke({ "cmd" }, "v", 20000, app)
  U.after(0.5, function() if saved then hs.pasteboard.writeAllData(saved) end end)
  return { replaced = true, how = "pasted" }
end

-- exists <n|label|role:...> [app] | exists window <app|title:words> | exists text "words" [app]: is it there right now?
-- Answers at once; jarvis-mac wait asks again and again (the waiting happens there, never in Hammerspoon).
function X.exists(what, a2, a3)
  if what == "window" then
    local w = J.api.findWindow(a2, true)
    if not w then return { found = false } end
    local app = w:application()
    return { found = true, id = w:id(), title = w:title() or "", app = app and app:name() or "" }
  end
  if what == "text" then
    local ok, body = pcall(X.read, a3)
    local found = ok and type(body) == "string" and a2 ~= nil and body:lower():find(tostring(a2):lower(), 1, true) ~= nil
    return { found = found and true or false }
  end
  if not hs.accessibilityState() then fail(NEED) end
  local ok, el = pcall(find, what, a2)
  if not ok then return { found = false, why = type(el) == "table" and el.jarvis or tostring(el) } end
  return { found = true, label = label(el), role = roleOf(el) }
end

-- at X Y: the control at that point of the screen, and whose it is (check before you click there)
function X.at(x, y)
  if not hs.accessibilityState() then fail(NEED) end
  x, y = tonumber(x), tonumber(y)
  if not x or not y then fail("at X Y") end
  local ok, el = pcall(ax.systemElementAtPosition, x, y)
  if not ok or not el then fail("nothing there that macOS can describe") end
  local okP, pid = pcall(function() return el:pid() end)
  local app = okP and hs.application.applicationForPID(pid) or nil
  return { role = roleOf(el), label = label(el), value = short(attr(el, "AXValue"), 60) or "", app = app and app:name() or "",
    actions = U.list(actionsOf(el)) }
end

return X
