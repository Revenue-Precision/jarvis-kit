-- Type to Jarvis: Control+Option+J opens a box, Enter sends what you typed to jarvis-ask (the same brain as the
-- voice). The answer shows in the island and as a notification, and is spoken unless Jarvis is muted.
local J = require("jarvis")
local U = J.util
local P = { history = {} }
local HIST = J.state .. "prompt-history"

local function loadHistory()
  P.history = {}
  for line in (U.read(HIST) or ""):gmatch("[^\n]+") do P.history[#P.history + 1] = line end
end

local function remember(text)
  local keep = { text }
  for _, h in ipairs(P.history) do if h ~= text and #keep < 30 then keep[#keep + 1] = h end end
  P.history = keep
  U.write(HIST, table.concat(keep, "\n") .. "\n")
end

local function choices(query)
  local out = {}
  query = U.trim(query)
  if query ~= "" then out[#out + 1] = { text = query, subText = "Ask Jarvis  ⏎", ask = query } end
  local q = query:lower()
  for _, h in ipairs(P.history) do
    if h ~= query and (q == "" or h:lower():find(q, 1, true)) and #out < 9 then out[#out + 1] = { text = h, subText = "Asked before", ask = h } end
  end
  if #out == 0 then
    out[1] = { text = "Type what you need", subText = 'e.g. "open Safari" · "focus for 25 minutes" · "what needs me?" · "research X and report back"', ask = "" }
  end
  return out
end

function P.ask(text)
  text = U.trim(text)
  if text == "" then return end
  remember(text)
  U.run("jarvis-ask", { text }, function(_, out)
    local reply = U.trim(out)
    if reply ~= "" and reply ~= "On it." then hs.alert.show(reply, 4) end
  end)
end

function P.toggle()
  if P.chooser and P.chooser:isVisible() then P.chooser:hide(); return end
  loadHistory()
  if not P.chooser then
    P.chooser = hs.chooser.new(function(choice) if choice and choice.ask then P.ask(choice.ask) end end)
    U.opt(P.chooser, "placeholderText", "Ask Jarvis…")
    U.opt(P.chooser, "searchSubText", false)
    P.chooser:queryChangedCallback(function(q) P.chooser:choices(choices(q or "")) end)
    U.opt(P.chooser, "rows", 6)
  end
  U.opt(P.chooser, "query", "")
  P.chooser:choices(choices(""))
  P.chooser:show()
end

return P
