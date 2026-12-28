-- The Jarvis menu in the menu bar: the Mac's version of the Omarchy bar panel. It reads the same things
-- (`jarvis-ctl status`, agents.json, the jobs folder) and runs the same commands, so the menu and Jarvis Chat agree.
-- The icon is Jarvis's mark (a dot inside two open rings), drawn here as a template image so macOS tints it for a light
-- or dark menu bar. When something needs you a small dot is cut into its top right corner: one colour, like Apple's own
-- menu extras (the island carries the orange), and the item never changes width. How many is in the menu.
local J = require("jarvis")
local U = J.util
local B = { status = {}, sessions = {}, routines = {}, templates = {}, count = 0 }
local ask, confirm, toggle, holdKeys, voices, thisMac   -- defined further down

local function run(name, ...)
  local args = { ... }
  return function() U.run(name, args, function() B.refresh() end) end
end

-- The wake word and hand gestures each need a download the installer doesn't make. When one is switched on without
-- it, the switch would simply fall back to off: say why, and what to do.
local NEEDS = { wake = { "The wake word", "jarvis-kit setup-wake" }, gestures = { "Hand gestures", "jarvis-kit setup-gestures" } }
local function set(key) return function()
  local on = B.status[key]
  B.status[key] = not on
  U.run("jarvis-ctl", { "set", key, on and "off" or "on" }, function()
    if on or not NEEDS[key] then B.refresh(); return end
    U.after(2, function()   -- give it a moment to start, or to give up
      U.runJSON("jarvis-ctl", { "status" }, function(v)
        if type(v) ~= "table" then B.refresh(); return end
        B.status = v; B.paint()
        if v[key] ~= true then
          U.say(NEEDS[key][1] .. " didn't start. It needs a download first. In Terminal, run: " .. NEEDS[key][2], 8)
        end
      end)
    end)
  end)
end end

-- ------------------------------------------------------------------------------------------------ the icon
-- Black on clear, 22 points square: macOS draws a template image in whatever colour the menu bar needs. The mark is
-- 17 points across in 1.6-point strokes, like the SF Symbols beside it.
local function icon(paused, dot)
  local ok, img = pcall(function()
    local K = { red = 0, green = 0, blue = 0, alpha = 1 }
    local c = hs.canvas.new({ x = 0, y = 0, w = 22, h = 22 })
    local function ring(a0, a1)
      return { type = "arc", action = "stroke", center = { x = 11, y = 11 }, radius = 5.8, startAngle = a0, endAngle = a1, arcRadii = false,
        strokeColor = K, strokeWidth = 1.6, strokeCapStyle = "round" }
    end
    c[1] = ring(25, 155)    -- the right ring
    c[2] = ring(205, 335)   -- the left ring
    if paused then          -- two bars, like a pause button, in place of the dot
      c[3] = { type = "segments", action = "stroke", strokeColor = K, strokeWidth = 1.6, strokeCapStyle = "round",
        coordinates = { { x = 9.6, y = 8.8 }, { x = 9.6, y = 13.2 } } }
      c[4] = { type = "segments", action = "stroke", strokeColor = K, strokeWidth = 1.6, strokeCapStyle = "round",
        coordinates = { { x = 12.4, y = 8.8 }, { x = 12.4, y = 13.2 } } }
    else
      c[3] = { type = "circle", action = "fill", center = { x = 11, y = 11 }, radius = 1.8, fillColor = K }
    end
    if dot then             -- something needs you: a 6-point dot, cut clear of the ring around it
      c[#c + 1] = { type = "circle", action = "fill", center = { x = 18, y = 4 }, radius = 4.6, fillColor = { red = 0, green = 0, blue = 0, alpha = 0 },
        compositeRule = "clear" }
      c[#c + 1] = { type = "circle", action = "fill", center = { x = 18, y = 4 }, radius = 3, fillColor = K }
    end
    local image = c:imageFromCanvas()
    c:delete()
    return image
  end)
  return ok and img or nil
end

local function paint()
  if not B.item then return end
  local paused = U.exists(J.state .. "paused")
  local n = B.count or 0
  if B.hasIcon == nil or B.paused ~= paused or B.dotted ~= (n > 0) then
    local img = icon(paused, n > 0)
    B.hasIcon = (img ~= nil) and (B.item:setIcon(img, true) ~= nil)
    B.paused, B.dotted = paused, n > 0
  end
  -- with the icon there is no title: the item keeps its width; without it (an older Hammerspoon), a plain J stands in
  if B.hasIcon then B.item:setTitle("")
  else B.item:setTitle(n > 0 and ("J " .. n) or "J") end
  U.opt(B.item, "setTooltip", "Jarvis" .. (paused and " (paused)" or "") .. (n > 0 and (": " .. n .. (n == 1 and " thing needs you" or " things need you")) or ""))
end
B.paint = paint

-- Status dots for sessions and jobs, in the colours Jarvis uses everywhere (the island, Needs You, Jarvis Chat):
-- the accent (blue unless the Mac's accent colour is another) for working, orange for needs you, red for failed,
-- green for done, and a grey ring for idle or stopped. Each is an 8-point circle drawn once with hs.canvas and kept.
-- (macOS's own status images would say green = working and yellow = waiting, which reads as "done" here.)
local function hex(h) h = h:gsub("#", "")
  return { red = tonumber(h:sub(1, 2), 16) / 255, green = tonumber(h:sub(3, 4), 16) / 255, blue = tonumber(h:sub(5, 6), 16) / 255, alpha = 1 }
end
B.DOT_COLOURS = {   -- light and dark menus, as tokens.css has them
  accent = { "#0088ff", "#0091ff" }, orange = { "#ff8d28", "#ff9230" }, red = { "#ff383c", "#ff4245" },
  green = { "#34c759", "#30d158" }, grey = { "#8e8e93", "#98989d" } }
function B.dotColour(name)
  local dark = U.dark() == true
  if name == "accent" then   -- the system accent colour, the way the tray reads it
    local sys = J.tray and J.tray.accent and J.tray.accent()
    if sys then return sys end
  end
  local c = B.DOT_COLOURS[name] or B.DOT_COLOURS.grey
  return dark and c[2] or c[1]
end
local function dot(name)
  B.dots, B.dotHex = B.dots or {}, B.dotHex or {}
  local want = B.dotColour(name)
  if B.dots[name] == nil or B.dotHex[name] ~= want then   -- made again only when the colour changes (accent, dark mode)
    local ok, img = pcall(function()
      local c = hs.canvas.new({ x = 0, y = 0, w = 12, h = 12 })
      if name == "grey" then   -- idle: a ring, not a filled dot
        c[1] = { type = "circle", action = "stroke", center = { x = 6, y = 6 }, radius = 3.4, strokeColor = hex(want), strokeWidth = 1.2 }
      else
        c[1] = { type = "circle", action = "fill", center = { x = 6, y = 6 }, radius = 4, fillColor = hex(want) }
      end
      local image = c:imageFromCanvas()
      c:delete()
      return image
    end)
    B.dots[name], B.dotHex[name] = (ok and img) or false, want
  end
  return B.dots[name] or nil
end
B.dot = dot

-- ------------------------------------------------------------------------------------------------ the lists
-- Your scheduled agents (jarvis-agents) are in Jarvis Chat's Agents tab: Show All Agents… opens it (`jarvis agents`;
-- without the app, the list in the reading window), and a line says when they wait on you. If none of that worked,
-- the island says why: the menu never does nothing. Below them, the product agents of agents.json.
local function waiting()
  local q, s = 0, 0
  local items = type(B.agentsWaiting) == "table" and B.agentsWaiting.items or nil
  for _, it in ipairs(type(items) == "table" and items or {}) do
    if type(it) == "table" and (it.status == nil or it.status == "pending") then
      if it.kind == "question" then q = q + 1 else s = s + 1 end
    end
  end
  return q, s
end
local function showAgents()
  U.run("jarvis", { "agents" }, function(code, out, err)
    if code ~= 0 then
      local why = U.trim((err or "") ~= "" and err or (out or ""))
      U.say(why ~= "" and why or "Your agents couldn't be shown. In Terminal, run: jarvis doctor", 8)
    end
    B.refresh()
  end)
end
local function agents()
  local list, cfg = {}, U.readJSON(J.config .. "agents.json") or {}
  list[1] = { title = "Show All Agents…", fn = showAgents, tooltip = "Your scheduled agents, in Jarvis Chat's Agents tab" }
  local q, s = waiting()
  if q > 0 then list[#list + 1] = { title = q .. (q == 1 and " Question" or " Questions") .. " from Your Agents", fn = showAgents,
    tooltip = "Answer them in Jarvis Chat's Agents tab" } end
  if s > 0 then list[#list + 1] = { title = s .. (s == 1 and " Suggestion" or " Suggestions") .. " for Your Agents", fn = showAgents,
    tooltip = "Approve or skip them in Jarvis Chat's Agents tab" } end
  local names = {}
  for name in pairs(cfg) do if name ~= "jarvis" then names[#names + 1] = name end end
  table.sort(names)
  if #names > 0 then list[#list + 1] = { title = "-" } end
  for _, name in ipairs(names) do
    local a = cfg[name]
    local title = a.title or name
    list[#list + 1] = { title = title .. (a.session and "" or " (not set up yet)"), menu = {
      { title = "Open Session", fn = run("jarvis-agent", "open", name) },
      { title = "Give It a Task…", fn = function()
        local btn, text = ask(title .. " agent", "What should it do? It works on a branch and opens a pull request.", "Start")
        if btn then U.run("jarvis-agent", { "run", name, text }, function(_, out, err) U.say(U.trim(out ~= "" and out or (err ~= "" and err or "Started.")), 6); B.refresh() end) end
      end },
    } }
  end
  return list
end

-- what each job is doing, in the reading window
local function progress(id)
  U.run("jarvis-jobs", { "log", id, "40" }, function(_, out, err)
    local f = J.state .. "job-progress.md"
    U.write(f, "# What the job is doing\n\n```\n" .. U.trim(out ~= "" and out or err) .. "\n```\n")
    U.run("mdview", { f, "Job progress" })
  end)
end
local JOB = { running = { "accent", "Running" }, failed = { "red", "Failed" }, lost = { "red", "Stopped before it finished" }, stopped = { "grey", "Stopped" },
  skipped = { "grey", "Skipped: Jarvis was paused" }, done = { "green", "Finished" } }
local function jobs()
  local dir, rows = J.share .. "jobs", {}
  rows[1] = { title = "New Job…", fn = function()
    local btn, text = ask("New Job", "What should Jarvis do? It works in the background and reports back.", "Start")
    if btn then U.run("jarvis-do", { "--source", "menu", text }, function() B.refresh() end); U.say("On it. I'll report back.", 4) end
  end }
  rows[2] = { title = "-" }
  local ok, iter, state = pcall(hs.fs.dir, dir)
  if not ok or not iter then rows[3] = { title = "No Jobs Yet", disabled = true }; return rows end
  local ids = {}
  for name in iter, state do if name:sub(1, 1) ~= "." then ids[#ids + 1] = name end end
  table.sort(ids, function(a, b) return a > b end)
  for i = 1, math.min(8, #ids) do
    local j = U.readJSON(dir .. "/" .. ids[i] .. "/job.json")
    if j then
      local id = ids[i]
      local look = JOB[j.status] or JOB.done
      local items
      if j.status == "running" then
        items = { { title = "Show Progress", fn = function() progress(id) end },
          { title = "Stop This Job", fn = function()
            U.run("jarvis-jobs", { "stop", id }, function(_, out, err) U.say(U.trim(out ~= "" and out or err), 5); B.refresh() end)
          end } }
      else
        items = { { title = "Read the Report", fn = function() U.run("jarvis-jobs", { "open", id }) end } }
        if j.status ~= "done" then
          items[#items + 1] = { title = "Try Again", fn = function()
            U.run("jarvis-jobs", { "retry", id }, function(_, out, err) U.say(U.trim(out ~= "" and out or err), 5); B.refresh() end)
          end }
        end
      end
      rows[#rows + 1] = { title = U.clip((tostring(j.task or id):gsub("%s+", " ")), 60), image = dot(look[1]), tooltip = look[2], menu = items }
    end
  end
  if #rows == 2 then rows[3] = { title = "No Jobs Yet", disabled = true } end
  return rows
end

local SESSION = { ["needs-you"] = { "orange", "Waiting for you" }, working = { "accent", "Working" }, done = { "green", "Finished" }, idle = { "grey", "Idle" } }
local function sessions()
  local rows = {}
  for _, s in ipairs(B.sessions or {}) do
    local id = s.id
    local look = SESSION[s.state] or SESSION.idle
    local row = { title = U.clip(s.title or s.folder or id, 48), image = dot(look[1]), tooltip = look[2] .. (s.ago and (" · " .. s.ago) or "") }
    if s.live then
      row.menu = { { title = look[2] .. (s.ago and (" · " .. s.ago) or ""), disabled = true },
        { title = "Open", fn = function() U.run("jarvis-sessions", { "open", id }) end },
        { title = "Send a Message…", disabled = s.state == "needs-you", fn = function()
          local btn, text = ask(U.clip(s.title or "Session", 40), "What should it be told? It arrives as your next message there.", "Send")
          if btn then U.run("jarvis-sessions", { "send", id, text }, function(_, out, err) U.say(U.trim(out ~= "" and out or err), 6) end) end
        end } }
    else
      row.tooltip = look[2] .. (s.ago and (", " .. s.ago) or "") .. ". Click to open it again."
      row.fn = function() U.run("jarvis-sessions", { "open", id }) end
    end
    rows[#rows + 1] = row
  end
  return rows
end

local function routines()
  local rows = {}
  for _, r in ipairs(B.routines or {}) do
    local id = r.id
    local when = (r.when and r.when ~= "") and tostring(r.when):gsub("^%l", string.upper) or nil
    local status = table.concat({ when, r.paused and "Paused" or nil }, " · ")
    local name = tostring(r.name or id)
    local items = {}
    if status ~= "" then items[#items + 1] = { title = status, disabled = true } end
    items[#items + 1] = { title = "Run Now", fn = run("jarvis-routine", "run", id) }
    items[#items + 1] = { title = r.paused and "Resume" or "Pause", fn = run("jarvis-routine", r.paused and "resume" or "pause", id) }
    items[#items + 1] = { title = "-" }
    items[#items + 1] = { title = "Delete…", fn = function()   -- it can't be undone: ask first
      if confirm("Delete “" .. U.clip(name, 40) .. "”?", "You can't undo this.", "Delete") then U.run("jarvis-routine", { "rm", id }, function() B.refresh() end) end
    end }
    rows[#rows + 1] = { title = name, menu = items }
  end
  if #rows > 0 then rows[#rows + 1] = { title = "-" } end
  -- ready-made agents (jarvis-routine templates): one click switches one on at its usual times. One that is on is
  -- ticked. One that watches a folder needs the folder first: Jarvis Chat's New Agent asks for it.
  local temps = {}
  for _, t in ipairs((B.templates or {}).templates or {}) do
    if t.type ~= "watch" then
      local key, on = t.key, t.state == "on"
      temps[#temps + 1] = { title = tostring(t.name or key), checked = on, disabled = on, fn = function()
        U.run("jarvis-routine", { "add", "--template", key, "--no-check" }, function(code, out, err)
          U.say(U.trim(out ~= "" and out or err), 6); B.refresh()
        end)
      end }
    end
  end
  if #temps > 0 then rows[#rows + 1] = { title = "From a Template", menu = temps } end
  rows[#rows + 1] = { title = "New Routine…", fn = function()
    pcall(hs.focus)   -- Hammerspoon has no Dock icon: without this the question opens behind the app in front
    local btn, text = hs.dialog.textPrompt("New Routine", "Say it in one sentence. For example: chase late invoices every Monday at 9.", "", "Add", "Cancel")
    if btn == "Add" and U.trim(text) ~= "" then
      U.run("jarvis-routine", { "add", text }, function(code, out, err)
        U.say(U.trim(code == 0 and out or (err ~= "" and err or out)), 6); B.refresh()
      end)
    end
  end }
  return rows
end

-- confirm(question, detail, button) → true when the person chose the button (Cancel is the default)
confirm = function(question, detail, button)
  pcall(hs.focus)
  local ok, choice = pcall(hs.dialog.blockAlert, question, detail or "", "Cancel", button, "warning")
  return ok and choice == button
end

-- ask(title, question, button) → true, the text (or nil when cancelled or empty)
ask = function(title, question, button)
  pcall(hs.focus)
  local btn, text = hs.dialog.textPrompt(title, question, "", button, "Cancel")
  if btn == button and U.trim(text) ~= "" then return true, U.trim(text) end
  return nil
end

local function sub(title, rows, empty)
  if #rows == 0 then rows = { { title = empty, disabled = true } } end
  return { title = title, menu = rows }
end

-- the keys as they are right now: click one to do what it does
local function shortcuts()
  local rows, K = {}, J.keys
  if not K then return { { title = "The keys didn't load", disabled = true } } end
  local ACT = {
    prompt = function() if J.prompt then J.prompt.toggle() end end, tray = function() if J.tray then J.tray.toggle() end end,
    look = run("jarvis-look"), stop = run("jarvis-dismiss"), mute = run("say-toggle"), privacy = run("jarvis-privacy"), chat = run("jarvis"),
  }
  for _, b in ipairs(K.list()) do
    rows[#rows + 1] = { title = b.keys .. "   " .. b.label .. (b.shared and ("  (" .. b.shared .. " uses it too)") or ""),
      fn = ACT[b.name] or (b.run and function() U.run("/bin/sh", { "-c", b.run }) end),
      disabled = ACT[b.name] == nil and not b.run, tooltip = b.spoken }
  end
  local held = K.holdName ~= nil   -- the hold key is listed with the others only when it works
  for _, s in ipairs(K.skipped) do if s.name == "hold" then held = false end end
  if held then rows[#rows + 1] = { title = K.holdName .. "   Hold to talk", disabled = true } end
  if #K.skipped > 0 then
    rows[#rows + 1] = { title = "-" }
    for _, s in ipairs(K.skipped) do   -- what has no key, and under it why
      rows[#rows + 1] = { title = s.label .. ": no key", disabled = true }
      rows[#rows + 1] = { title = tostring(s.why or ""), disabled = true, indent = 1 }
    end
  end
  rows[#rows + 1] = { title = "-" }
  rows[#rows + 1] = { title = "Change the Keys in Settings", fn = B.settings }
  return rows
end

-- ------------------------------------------------------------------------------------------------ settings, the Mac
-- jarvis-mac setting, from the menu. A setting your own mac.lua sets can only be changed there: shown, not clickable.
local function setting(name) local r = J.api and J.api.call("setting", { "get", name }) or {}; return r.ok and r.result end
local function yours(name) return U.getPath ~= nil and U.user ~= nil and U.getPath(U.user, name) ~= nil end
local function change(name, value)
  local r = J.api.call("setting", { "set", name, value })
  U.say(r.ok and tostring(r.result) or r.error, 5)
end
toggle = function(title, name)
  local on = setting(name); on = (on == true or on == "on")
  return { title = title, checked = on, disabled = yours(name), tooltip = yours(name) and "Set in your mac.lua" or nil,
    fn = function() change(name, on and "off" or "on") end }
end
holdKeys = function()
  local now = J.cfg.holdKey or false
  local rows = {}
  for _, k in ipairs({ { false, "Off" }, { "rightalt", "Right Option" }, { "rightcmd", "Right Command" }, { "rightctrl", "Right Control" }, { "fn", "fn" } }) do
    rows[#rows + 1] = { title = k[2], checked = (now == k[1]), disabled = yours("holdKey"), fn = function() change("holdKey", k[1] or "off") end }
  end
  return rows
end
voices = function()
  local r = J.api and J.api.call("setting", { "voices" }) or {}
  local now = setting("voice")
  local rows = { { title = "Mac Default", checked = (now == nil or now == U.null or now == ""), fn = function() change("voice", "default") end }, { title = "-" } }
  for _, v in ipairs((r.ok and r.result) or {}) do
    local name = type(v) == "table" and (v.name or v[1]) or v
    if type(name) == "string" then rows[#rows + 1] = { title = name, checked = (now == name), fn = function() change("voice", name) end } end
  end
  if #rows == 2 then rows[3] = { title = "No other voices found", disabled = true } end
  return rows
end
thisMac = function()
  local awake = U.exists(J.state .. "awake")
  local off = J.api and J.api.standdown and J.api.standdown() > 0
  return {
    { title = "Keep Mac Awake", checked = awake, fn = run("jarvis-mac", "awake", awake and "off" or "on") },
    { title = off and "Let Jarvis Use the Mac Again" or "Hands Off the Mac for a Minute", fn = run("jarvis-mac", "standdown", off and "off" or "60"),
      tooltip = "While it is on, no Claude session or job may press, type or click on this Mac" },
    { title = "What Jarvis Did on the Mac", fn = function() U.run("/usr/bin/open", { "-a", "Console", J.state .. "logs/mac-actions.log" }) end,
      tooltip = "Every change a Claude session or job made on this Mac, with the time" },
    { title = "Check This Mac…", fn = function() U.run("jarvis-term", { "run", "Jarvis self-test", J.home, J.bin .. "jarvis-mac", "selftest" }) end,
      tooltip = "Tries each thing Jarvis can do here, harmlessly, and says what works" },
  }
end

-- Settings live in one small file. It opens in your text editor; the lines explain themselves.
function B.settings()
  local path = J.config .. "mac.lua"
  local task = hs.task.new("/usr/bin/open", nil, { "-t", path })
  if task then task:start() end
end

-- ------------------------------------------------------------------------------------------------ the menu
function B.menu()
  local s = B.status or {}
  local paused = U.exists(J.state .. "paused")
  local focus = (s.focus and s.focus ~= "") and s.focus or nil
  local line = (paused and "Jarvis is paused") or (s.speaking and "Jarvis is speaking") or focus or "Jarvis is standing by"
  if (s.agents or 0) > 0 then line = line .. " · " .. s.agents .. (s.agents == 1 and " job running" or " jobs running") end
  local mode = (J.hud and J.hud.mode) or "island"
  local function hud(m) return { title = (m == "theme" and "Rings Behind the Windows") or (m == "overlay" and "Island and Full-Screen Rings") or "Island Only",
    checked = (mode == m), fn = function() U.run("jarvis-theme", { m }, function() if J.hud then J.hud.reload() end end) end } end
  local key = function(name) return J.keys and J.keys.text(name) or nil end
  local function tip(name, text) local k = key(name); return k and (text .. " (" .. k .. ")") or text end
  -- "Open Jarvis Chat" opens the app when it is built; without it the same command opens Jarvis in a terminal window
  local chat = U.exists("/Applications/Jarvis Chat.app/Contents/Info.plist") or U.exists(J.home .. "/Applications/Jarvis Chat.app/Contents/Info.plist")
  local doctor = function() U.run("jarvis-term", { "run", "Jarvis doctor", J.home, J.bin .. "jarvis-kit", "doctor" }) end
  local items = {
    { title = line, disabled = true },
  }
  if B.count > 0 then items[#items + 1] = { title = B.count .. (B.count == 1 and " thing needs you" or " things need you"), disabled = true } end
  local rest = {
    { title = "-" },
    { title = "Needs You…", fn = function() if J.tray then J.tray.toggle() end end, tooltip = tip("tray", "Everything waiting for your yes") },
    { title = "Type to Jarvis…", fn = function() if J.prompt then J.prompt.toggle() end end, tooltip = tip("prompt", "Ask for something in a line") },
    { title = chat and "Open Jarvis Chat" or "Open Jarvis", fn = run("jarvis"),
      tooltip = tip("chat", chat and "The main window" or "Jarvis in a terminal window. Build the Jarvis Chat app with: jarvis apps") },
    { title = "-" },
    sub("Sessions", sessions(), "No Claude Code Sessions Yet"),
    sub("Agents", agents(), "No Agents Yet"),
    sub("Jobs", jobs(), "No Jobs Yet"),
    { title = "Routines", menu = routines() },
    { title = "-" },
    { title = "Today", menu = {
      { title = "Focus", menu = {
        { title = "For 25 Minutes", fn = run("jarvis-focus", "start", "25") },
        { title = "For 60 Minutes", fn = run("jarvis-focus", "start", "60") },
        { title = "-" },
        { title = "End Focus", fn = run("jarvis-focus", "stop"), disabled = not focus },
      } },
      { title = "Where Was I?", fn = run("jarvis-whereami") },
      { title = "Look at This Window", fn = run("jarvis-look"), tooltip = tip("look", "Jarvis reads the window in front and tells you about it") },
      { title = "-" },
      { title = "Morning Brief", fn = run("jarvis-brief", "today") },
      { title = "Day Wrap", fn = run("jarvis-brief", "eod") },
    } },
    { title = "-" },
    paused and { title = "Resume Jarvis", fn = run("jarvis-ctl", "resume") }
      or { title = "Pause Jarvis", fn = run("jarvis-ctl", "pause", "paused from the menu"), tooltip = "Jarvis stops asking Claude until you resume" },
    { title = "Voice Replies", checked = s.voice == true, fn = set("voice"), tooltip = tip("mute", "Jarvis answers out loud") },
    { title = "Wake Word (“Hey Jarvis”, Experimental)", checked = s.wake == true, fn = set("wake") },
    { title = "Task Nudges", checked = s.nudges == true, fn = set("nudges") },
    { title = "-" },
    -- one place to stop, with the difference in the names
    { title = "Stop", menu = {
      { title = "Stop Talking", fn = run("jarvis-dismiss"), tooltip = tip("stop", "Jarvis goes quiet at once, and keeps its hands off the Mac for a minute") },
      { title = "Stop Everything Now…", fn = function()
        if confirm("Stop everything now?", "Jarvis pauses, and the jobs that are running stop (their repositories are put back).", "Stop Everything") then
          U.run("jarvis-ctl", { "pause", "--stop", "stopped from the menu" }, function() B.refresh() end)
        end
      end, tooltip = "Pause Jarvis and stop the jobs that are running (their repositories are put back)" },
    } },
    { title = "This Mac", menu = thisMac() },
    { title = "-" },
    { title = "Set Up Jarvis…", fn = function() if J.welcome then J.welcome.show() end end, tooltip = "What macOS has to allow, and four things to try" },
    { title = "Settings", menu = {
      { title = "Keyboard Shortcuts", menu = shortcuts() },
      { title = "Display", menu = { hud("island"), hud("overlay"), hud("theme") } },
      { title = "Hand Gestures (Experimental)", checked = s.gestures == true, fn = set("gestures") },
      { title = "-" },
      toggle("Island", "hud.island"),
      toggle("Island Details", "hud.chips"),
      toggle("Show Where Jarvis Clicks", "ghostCursor"),
      toggle("Window Snapping with ⌃⌥ Arrows", "windows"),
      { title = "Hold a Key to Talk", menu = holdKeys() },
      { title = "Mac Voice", menu = voices() },
      { title = "-" },
      { title = "Answer Permissions in Needs You", checked = s.trayPermissions ~= false,
        fn = run("jarvis-ctl", "set", "tray-permissions", s.trayPermissions ~= false and "off" or "on"),
        tooltip = "A Claude Code session that asks to run something shows it in Needs You, with Allow Once and Deny" },
      { title = "…for Background Jobs Too", checked = s.trayPermissionsJobs == true, indent = 1,
        fn = run("jarvis-ctl", "set", "tray-permissions-jobs", s.trayPermissionsJobs == true and "off" or "on"),
        tooltip = "A background job waits for your answer instead of being refused" },
      { title = "-" },
      { title = "Advanced", menu = {
        { title = "Reset All Settings…", fn = function()
          if confirm("Reset all settings?", "Jarvis goes back to its own settings. Your mac.lua stays as it is.", "Reset") then
            local r = J.api.call("setting", { "reset", "all" }); U.say(r.ok and tostring(r.result) or r.error, 5)
          end
        end, tooltip = "Back to Jarvis's own settings (your mac.lua stays as it is)" },
        { title = "Edit Settings", fn = B.settings, tooltip = "~/.config/jarvis/mac.lua, in your text editor" },
        { title = "Reload Jarvis", fn = function() hs.reload() end, tooltip = "After you change a setting" },
      } },
    } },
    { title = "Help", menu = {
      { title = "Your First 10 Minutes", fn = function() U.run("jarvis", { "tips" }) end, tooltip = "What to say on day one" },
      { title = "Jarvis Guide", fn = function() U.run("jarvis", { "mac" }) end, tooltip = "Keys, settings, and what to do when something is off" },
      { title = "-" },
      { title = "Check Jarvis", fn = doctor, tooltip = "What works, and how to fix what doesn't" },
    } },
    { title = "-" },
    { title = "About Jarvis", fn = function() B.about() end },
    { title = "Quit Jarvis", fn = function()
      if confirm("Quit Jarvis?", "The keys, the island and this menu stop until Hammerspoon opens again. Jobs that are running carry on.", "Quit") then
        pcall(function() (hs.application.get("org.hammerspoon.Hammerspoon") or hs.application.get("Hammerspoon")):kill() end)
      end
    end },
  }
  for _, it in ipairs(rest) do items[#items + 1] = it end
  if #J.errors > 0 then
    table.insert(items, 2, { title = (#J.errors == 1 and "1 part of Jarvis didn't load" or (#J.errors .. " parts of Jarvis didn't load")) .. ": choose Check Jarvis",
      image = dot("red"), fn = doctor })
  end
  B.refresh()   -- the menu shows what we knew; this brings it up to date for the next look
  return items
end

-- About Jarvis: what it is, and which kit this is
function B.about()
  U.run("jarvis-kit", { "version" }, function(_, out)
    local v = U.trim(out or ""):match("[%w%.%-]+$") or ""
    pcall(hs.focus)
    pcall(hs.dialog.blockAlert, "Jarvis" .. (v ~= "" and (" " .. v) or ""),
      "A voice and keyboard assistant around Claude Code, on your Mac. It runs inside Hammerspoon.", "OK")
  end)
end

function B.setCount(n)
  B.count = n or 0
  paint()
end

function B.refresh()
  U.runJSON("jarvis-ctl", { "status" }, function(v) if type(v) == "table" then B.status = v end; paint() end)
  U.runJSON("jarvis-sessions", { "--json" }, function(v) if type(v) == "table" then B.sessions = v end end)
  U.runJSON("jarvis-routine", { "list", "--json" }, function(v) if type(v) == "table" then B.routines = v end end)
  U.runJSON("jarvis-routine", { "templates", "--json" }, function(v) if type(v) == "table" then B.templates = v end end)
  U.runJSON("jarvis-agents", { "suggestions", "--json" }, function(v) if type(v) == "table" then B.agentsWaiting = v end end)
end

function B.start()
  B.item = hs.menubar.new(true, "jarvis")   -- the name lets macOS remember where you ⌘-dragged it in the menu bar
  if not B.item then error("couldn't add the menu bar item") end
  paint()
  B.item:setMenu(B.menu)
  B.timer = U.every(120, B.refresh)
  B.refresh()
end

return B
