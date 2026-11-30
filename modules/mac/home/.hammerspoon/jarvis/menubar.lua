-- The Jarvis menu in the menu bar: the Mac's version of the Omarchy bar panel. It reads the same things
-- (`jarvis-ctl status`, agents.json, the jobs folder) and runs the same commands, so the menu and Jarvis Chat agree.
local J = require("jarvis")
local U = J.util
local B = { status = {}, sessions = {}, routines = {}, count = 0 }

local function run(name, ...)
  local args = { ... }
  return function() U.run(name, args, function() B.refresh() end) end
end

local function set(key) return function()
  local on = B.status[key]
  B.status[key] = not on
  U.run("jarvis-ctl", { "set", key, on and "off" or "on" }, function() B.refresh() end)
end end

local function agents()
  local list, cfg = {}, U.readJSON(J.config .. "agents.json") or {}
  local names = {}
  for name in pairs(cfg) do if name ~= "jarvis" then names[#names + 1] = name end end
  table.sort(names)
  for _, name in ipairs(names) do
    local a = cfg[name]
    list[#list + 1] = { title = (a.title or name) .. (a.session and "" or "  (not set up yet)"), fn = run("jarvis-agent", "open", name) }
  end
  return list
end

local function jobs()
  local dir, rows = J.share .. "jobs", {}
  local ok, iter, state = pcall(hs.fs.dir, dir)
  if not ok or not iter then return rows end
  local ids = {}
  for name in iter, state do if name:sub(1, 1) ~= "." then ids[#ids + 1] = name end end
  table.sort(ids, function(a, b) return a > b end)
  for i = 1, math.min(8, #ids) do
    local j = U.readJSON(dir .. "/" .. ids[i] .. "/job.json")
    if j then
      local mark = (j.status == "running" and "⏳ ") or (j.status == "failed" and "✗ ") or "✓ "
      local id = ids[i]
      rows[#rows + 1] = { title = mark .. tostring(j.task or id):gsub("%s+", " "):sub(1, 60),
        fn = function() U.run("jarvis-jobs", { "open", id }) end }
    end
  end
  return rows
end

local DOT = { ["needs-you"] = "🟠 ", working = "🔵 ", done = "⚪️ ", idle = "⚪️ " }
local function sessions()
  local rows = {}
  for _, s in ipairs(B.sessions or {}) do
    local id = s.id
    rows[#rows + 1] = { title = (DOT[s.state] or "⚪️ ") .. tostring(s.title or s.folder or id):sub(1, 48) ..
      (s.ago and ("   " .. s.ago) or ""), fn = function() U.run("jarvis-sessions", { "open", id }) end }
  end
  return rows
end

local function routines()
  local rows = {}
  for _, r in ipairs(B.routines or {}) do
    local id = r.id
    rows[#rows + 1] = { title = (r.paused and "⏸ " or "") .. tostring(r.name or id) .. "   " .. tostring(r.when or ""), menu = {
      { title = "Run now", fn = run("jarvis-routine", "run", id) },
      { title = r.paused and "Resume" or "Pause", fn = run("jarvis-routine", r.paused and "resume" or "pause", id) },
      { title = "Delete", fn = run("jarvis-routine", "rm", id) },
    } }
  end
  if #rows > 0 then rows[#rows + 1] = { title = "-" } end
  rows[#rows + 1] = { title = "New routine…", fn = function()
    local btn, text = hs.dialog.textPrompt("New routine", 'Say it in one sentence, e.g. "chase late invoices every Monday at 9".', "", "Add", "Cancel")
    if btn == "Add" and U.trim(text) ~= "" then
      U.run("jarvis-routine", { "add", text }, function(code, out, err)
        hs.alert.show(U.trim(code == 0 and out or (err ~= "" and err or out)), 5); B.refresh()
      end)
    end
  end }
  return rows
end

local function sub(title, rows, empty)
  if #rows == 0 then rows = { { title = empty, disabled = true } } end
  return { title = title, menu = rows }
end

function B.menu()
  local s = B.status or {}
  local paused = U.exists(J.state .. "paused")
  local line = paused and "paused" or ((s.speaking and "speaking") or (s.focus and s.focus ~= "" and s.focus) or "standing by")
  local mode = (J.hud and J.hud.mode) or "island"
  local function hud(m) return { title = (m == "theme" and "Behind the windows") or (m == "overlay" and "Island + full overlay") or "Island only",
    checked = (mode == m), fn = function() U.run("jarvis-theme", { m }, function() if J.hud then J.hud.reload() end end) end } end
  local items = {
    { title = "Jarvis: " .. line .. ((s.agents or 0) > 0 and ("  ·  " .. s.agents .. " job(s) running") or ""), disabled = true },
    { title = "Needs you" .. (B.count > 0 and ("  (" .. B.count .. ")") or ""), fn = function() if J.tray then J.tray.toggle() end end },
    { title = "Type to Jarvis…", fn = function() if J.prompt then J.prompt.toggle() end end },
    { title = "Open Jarvis", fn = run("jarvis") },
    { title = "-" },
    sub("Sessions", sessions(), "No Claude Code sessions yet"),
    sub("Agents", agents(), "No agents yet (ask Jarvis to add one)"),
    sub("Jobs", jobs(), "No jobs yet"),
    { title = "Routines", menu = routines() },
    { title = "-" },
    { title = "Focus 25 minutes", fn = run("jarvis-focus", "start", "25") },
    { title = "Focus 60 minutes", fn = run("jarvis-focus", "start", "60") },
    { title = "End focus", fn = run("jarvis-focus", "stop"), disabled = not (s.focus and s.focus ~= "") },
    { title = "Where was I?", fn = run("jarvis-whereami") },
    { title = "Look at this window", fn = run("jarvis-look") },
    { title = "Morning brief", fn = run("jarvis-brief", "today") },
    { title = "Day wrap", fn = run("jarvis-brief", "eod") },
    { title = "-" },
    { title = "Voice replies", checked = s.voice == true, fn = set("voice") },
    { title = "Wake word (“Hey Jarvis”)", checked = s.wake == true, fn = set("wake") },
    { title = "Hand gestures (experimental)", checked = s.gestures == true, fn = set("gestures") },
    { title = "Task nudges", checked = s.nudges == true, fn = set("nudges") },
    { title = "HUD", menu = { hud("island"), hud("overlay"), hud("theme") } },
    { title = "-" },
    paused and { title = "Resume Jarvis", fn = run("jarvis-ctl", "resume") }
      or { title = "Pause Jarvis (no new Claude calls)", fn = run("jarvis-ctl", "pause", "paused from the menu") },
    { title = "Stop talking", fn = run("jarvis-dismiss") },
    { title = "-" },
    { title = "Check everything (doctor)", fn = function() U.run("jarvis-term", { "run", "Jarvis doctor", J.home, J.bin .. "jarvis-kit", "doctor" }) end },
    { title = "Mac guide", fn = function() U.run("jarvis", { "mac" }) end },
    { title = "Reload Jarvis", fn = function() hs.reload() end },
  }
  if #J.errors > 0 then
    table.insert(items, 2, { title = "⚠ " .. #J.errors .. " part(s) didn't load: see doctor", disabled = true })
  end
  B.refresh()   -- the menu shows what we knew; this brings it up to date for the next look
  return items
end

function B.setCount(n)
  B.count = n or 0
  if B.item then B.item:setTitle(B.count > 0 and ("J·" .. B.count) or "J") end
end

function B.refresh()
  U.runJSON("jarvis-ctl", { "status" }, function(v) if type(v) == "table" then B.status = v end end)
  U.runJSON("jarvis-sessions", { "--json" }, function(v) if type(v) == "table" then B.sessions = v end end)
  U.runJSON("jarvis-routine", { "list", "--json" }, function(v) if type(v) == "table" then B.routines = v end end)
end

function B.start()
  B.item = hs.menubar.new()
  if not B.item then error("couldn't add the menu bar item") end
  B.item:setTitle("J")
  U.opt(B.item, "setTooltip", "Jarvis")
  B.item:setMenu(B.menu)
  B.timer = hs.timer.doEvery(120, B.refresh)
  B.refresh()
end

return B
