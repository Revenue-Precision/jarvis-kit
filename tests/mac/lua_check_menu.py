#!/usr/bin/env python3
"""The Jarvis menu's ways into jobs, agents, sessions, settings and the Mac itself, under the mock `hs` (see lua_check.py).

  lua_check_menu.py <HOME of a pretend-Mac install>

Jobs: New Job…, and for each job what can be done with it (follow or stop a running one, read or retry a finished one).
Agents: Show All Agents… (jarvis agents) and a line for what your scheduled agents wait on you for; a product agent:
open, or give it a task. Sessions: open, or send a message. Settings: the switches jarvis-mac setting keeps,
answered at once. This Mac: keep awake, hands off, what Jarvis did, check this Mac. Stop Everything Now."""
import json, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import luaenv
except ImportError:
    print("SKIP lua: the lupa package isn't installed (pip install lupa)"); sys.exit(0)

HOME = os.path.abspath(sys.argv[1])
passed = failed = 0


def check(name, ok, detail=""):
    global passed, failed
    if ok:
        passed += 1; print(f"  PASS {name}")
    else:
        failed += 1; print(f"  FAIL {name}" + (f"  ({detail})" if detail else ""))


# a running job, a failed one and a finished one; one agent
JOBS = os.path.join(HOME, ".local/share/jarvis/jobs")
for jid, status, task in (("1201-090000-1", "done", "Summarise the board"), ("1201-091000-2", "failed", "Chase the invoices"),
                          ("1201-092000-3", "running", "Research standing desks")):
    os.makedirs(os.path.join(JOBS, jid), exist_ok=True)
    json.dump({"id": jid, "task": task, "status": status}, open(os.path.join(JOBS, jid, "job.json"), "w"))
json.dump({"site": {"title": "Acme site", "repo": "~/Work/site", "session": "abc"}}, open(os.path.join(HOME, ".config/jarvis/agents.json"), "w"))

print("Lua (menu): load")
os.environ["JARVIS_MOCK_LISTDIRS"] = "1"   # the mock lists real folders (the jobs folder) only when asked to
env = luaenv.boot(HOME)
lua, lupa, MOCK, J, err, to_lua, from_lua = env.lua, env.lupa, env.MOCK, env.J, env.error, env.to_lua, env.from_lua
check("~/.hammerspoon/jarvis loads with the new menu", J is not None and not (from_lua(J.errors) or []), err or str(from_lua(J.errors)))
if J is None:
    print(f"RESULT: {passed} passed, {failed} failed"); sys.exit(1)


def calls(name):
    return [from_lua(c.args) for c in MOCK.calls.values() if c.name == name]


def ran(script):
    return [c for c in calls("task") if str(c[0]).endswith("/" + script)]


def menu():
    return from_lua(J.menubar.menu())


def item(items, title):
    for m in items:
        if m.get("title", "").startswith(title):
            return m
    return None


print("Lua (menu): jobs")
top = menu()
jobs = item(top, "Jobs")["menu"]
check("Jobs starts with New Job…", jobs[0]["title"] == "New Job…" and callable(jobs[0]["fn"]), str([j.get("title") for j in jobs[:3]]))
running = item(jobs, "Research standing desks"); failedrow = item(jobs, "Chase the invoices"); donerow = item(jobs, "Summarise the board")
check("a running job can be followed or stopped", running and [m["title"] for m in running["menu"]] == ["Show Progress", "Stop This Job"], str(running))
check("a failed job can be read or tried again", failedrow and [m["title"] for m in failedrow["menu"]] == ["Read the Report", "Try Again"], str(failedrow))
check("a finished job can be read (nothing to retry)", donerow and [m["title"] for m in donerow["menu"]] == ["Read the Report"], str(donerow))
n0 = len(ran("jarvis-jobs")); running["menu"][1]["fn"]()
check("Stop This Job runs jarvis-jobs stop with that job", ran("jarvis-jobs")[n0:] and ran("jarvis-jobs")[-1][1:3] == ["stop", "1201-092000-3"], str(ran("jarvis-jobs")[n0:]))
n0 = len(ran("jarvis-jobs")); failedrow["menu"][1]["fn"]()
check("Try Again runs jarvis-jobs retry with that job", ran("jarvis-jobs")[n0:] and ran("jarvis-jobs")[-1][1:3] == ["retry", "1201-091000-2"])
lua.execute('hs.dialog.textPrompt = function() return "Start", "  find the cheapest flights to Lisbon  " end')
n0 = len(ran("jarvis-do")); jobs[0]["fn"]()
check("New Job… hands what you typed to jarvis-do, from the menu", ran("jarvis-do")[n0:] and ran("jarvis-do")[-1][1:] == ["--source", "menu", "find the cheapest flights to Lisbon"], str(ran("jarvis-do")[n0:]))
lua.execute('hs.dialog.textPrompt = function() return "Cancel", "" end')
n0 = len(ran("jarvis-do")); jobs[0]["fn"]()
check("...and Cancel starts nothing", len(ran("jarvis-do")) == n0)

print("Lua (menu): agents and sessions")
arows = item(top, "Agents")["menu"]
check("Agents starts with Show All Agents…, which runs jarvis agents", arows[0]["title"] == "Show All Agents…" and callable(arows[0]["fn"]), str([a.get("title") for a in arows]))
n0 = len(ran("jarvis")); arows[0]["fn"]()
check("...jarvis agents opens Jarvis Chat on the Agents tab", ran("jarvis")[n0:] and ran("jarvis")[-1][1:] == ["agents"], str(ran("jarvis")[n0:]))
listed = os.path.join(HOME, ".local/state/jarvis/agents-list.md")
check("...and with no Jarvis Chat on this Mac, the list opens in the reading window (the menu never does nothing)",
      os.path.isfile(listed) and open(listed).read().startswith("# Your Agents"), listed)
launcher = os.path.join(HOME, ".local/bin/jarvis"); kept = open(launcher).read()
open(launcher, "w").write("#!/bin/sh\necho 'Your agents list is not installed yet. Run: jarvis update' >&2\nexit 1\n")
lua.execute('MENU_SAID = nil; MENU_SAY0 = require("jarvis").util.say; require("jarvis").util.say = function(t) MENU_SAID = t end')
arows[0]["fn"]()
said = lua.eval("MENU_SAID")
check("...and when that fails, the island says why", said == "Your agents list is not installed yet. Run: jarvis update", str(said))
lua.execute('require("jarvis").util.say = MENU_SAY0')
open(launcher, "w").write(kept)
check("nothing waiting: no line for it", not any("from Your Agents" in a.get("title", "") or "for Your Agents" in a.get("title", "") for a in arows))
stub = os.path.join(HOME, ".local/bin/jarvis-agents"); made = not os.path.exists(stub)
if made:   # before the kit has it: a stand-in, so the refresh has something to run
    open(stub, "w").write("#!/bin/sh\necho '{\"items\": []}'\n"); os.chmod(stub, 0o755)
n0 = len(ran("jarvis-agents")); J.menubar.refresh()
check("the menu's refresh asks jarvis-agents what waits", ran("jarvis-agents")[n0:] and ran("jarvis-agents")[-1][1:] == ["suggestions", "--json"], str(ran("jarvis-agents")[n0:]))
if made:
    os.remove(stub)
J.menubar.agentsWaiting = to_lua({"items": [{"id": "a", "kind": "question", "status": "pending"}, {"id": "b", "kind": "question"},
                                           {"id": "c", "kind": "improve", "status": "pending"}, {"id": "d", "kind": "note", "status": "failed"},
                                           {"id": "e", "kind": "question", "status": "applying"}]})
arows = item(menu(), "Agents")["menu"]
check("what waits gets a line each: 2 questions, 1 suggestion (applying and failed ones don't count)",
      [a.get("title") for a in arows[:3]] == ["Show All Agents…", "2 Questions from Your Agents", "1 Suggestion for Your Agents"] and all(callable(a.get("fn")) for a in arows[:3]),
      str([a.get("title") for a in arows]))
agent = item(arows, "Acme site")
check("an agent can be opened or given a task", agent and [m["title"] for m in agent["menu"]] == ["Open Session", "Give It a Task…"], str(agent))
lua.execute('hs.dialog.textPrompt = function() return "Start", "fix the footer link" end')
n0 = len(ran("jarvis-agent")); agent["menu"][1]["fn"]()
check("Give It a Task… runs jarvis-agent run with that agent and the task", ran("jarvis-agent")[n0:] and ran("jarvis-agent")[-1][1:] == ["run", "site", "fix the footer link"], str(ran("jarvis-agent")[n0:]))
lua.execute('hs.dialog.textPrompt = function() return "Cancel", "" end')
J.menubar.sessions = to_lua([{"id": "s1", "title": "Billing agent", "state": "working", "live": True, "ago": "now"},
                              {"id": "s2", "title": "Old chat", "state": "closed", "live": False, "ago": "2d"}])
sess = item(menu(), "Sessions")["menu"]
live, closed = item(sess, "Billing agent"), item(sess, "Old chat")
check("a live session can be opened or sent a message", live and [m["title"] for m in live["menu"]][1:] == ["Open", "Send a Message…"], str(live))
check("...its state and age are the submenu's first line, not glued to its name", live["title"] == "Billing agent" and live["menu"][0]["title"] == "Working · now"
      and live["menu"][0].get("disabled") is True, str(live))
check("a closed one opens again with a click", closed and callable(closed.get("fn")) and not closed.get("menu"), str(closed))
J.menubar.sessions = to_lua([{"id": "s1", "title": "Billing agent", "state": "needs-you", "live": True}])
waiting = item(item(menu(), "Sessions")["menu"], "Billing agent")
check("...but not while it waits on a question (that is answered in Needs You)", waiting["menu"][2].get("disabled") is True)

print("Lua (menu): status dots in Jarvis's colours")
B = J.menubar
running_job = os.path.join(JOBS, "1201-092000-3", "job.json")   # (Stop This Job above stopped it: running again)
json.dump({"id": "1201-092000-3", "task": "Research standing desks", "status": "running"}, open(running_job, "w"))
SESS = [{"id": "s1", "title": "Waits", "state": "needs-you", "live": True}, {"id": "s2", "title": "Works", "state": "working", "live": True},
        {"id": "s3", "title": "Done turn", "state": "done", "live": True}, {"id": "s4", "title": "Quiet", "state": "idle", "live": False}]
B.sessions = to_lua(SESS)
lua.execute("""
MENU_DOTNAMES = function(t)   -- each status-dot image swapped for the name of its colour (compared as Lua values)
  local B = require("jarvis").menubar
  for _, m in ipairs(t) do
    if m.image then local n = "picture"; for c, img in pairs(B.dots or {}) do if img == m.image then n = c end end; m.image = n end
    if type(m.menu) == "table" then MENU_DOTNAMES(m.menu) end
  end
  return t
end""")
named = lambda: from_lua(lua.eval("MENU_DOTNAMES")(J.menubar.menu()))   # noqa: E731
name_of = lambda img: img   # noqa: E731
top = named()
sess = item(top, "Sessions")["menu"]
check("sessions: orange waits for you, the accent works, green finished, a grey ring idle (not macOS's green = working)",
      [name_of(item(sess, t).get("image")) for t in ("Waits", "Works", "Done turn", "Quiet")] == ["orange", "accent", "green", "grey"],
      str([name_of(item(sess, t).get("image")) for t in ("Waits", "Works", "Done turn", "Quiet")]))
jobs = item(top, "Jobs")["menu"]
check("jobs: the accent while running, red failed, green finished",
      [name_of(item(jobs, t).get("image")) for t in ("Research standing desks", "Chase the invoices", "Summarise the board")] == ["accent", "red", "green"],
      str([name_of(item(jobs, t).get("image")) for t in ("Research standing desks", "Chase the invoices", "Summarise the board")]))
hexes = from_lua(B.dotHex) or {}
dark = bool(lua.eval('require("jarvis").util.dark()'))
want = {"accent": "#0091ff" if dark else "#0088ff", "orange": "#ff9230" if dark else "#ff8d28", "red": "#ff4245" if dark else "#ff383c", "green": "#30d158" if dark else "#34c759"}
check("...the colours are the app's own (accent #0088FF/#0091FF without a system accent, orange, red, green)", all(hexes.get(k) == v for k, v in want.items()), str(hexes))
dotcv = [c for c in MOCK.canvases.values() if c._frame and c._frame.w == 12 and c._frame.h == 12 and c[1] is not None]
shapes = [(c[1].type, c[1].action, c[1].radius) for c in dotcv]
check("...each an 8-point circle drawn with hs.canvas (the idle one a ring), made into an image and the canvas let go",
      ("circle", "fill", 4) in shapes and any(s[0] == "circle" and s[1] == "stroke" for s in shapes) and all(c._deleted for c in dotcv), str(shapes))
n0 = len(dotcv)
menu()
check("...made once and kept: opening the menu again draws none", len([c for c in MOCK.canvases.values() if c._frame and c._frame.w == 12 and c._frame.h == 12]) == n0)
lua.execute('MENU_ACCENT0 = require("jarvis").tray.accent; MENU_OLDACCENT = require("jarvis").menubar.dots.accent; require("jarvis").tray.accent = function() return "#a550a7" end')
B.sessions = to_lua(SESS)   # (opening the menu refreshes the list from jarvis-sessions)
top = named()
fresh = lua.eval('require("jarvis").menubar.dots.accent ~= MENU_OLDACCENT')
check("...the working dot follows the Mac's accent colour (purple here), drawn again when it changes",
      (from_lua(B.dotHex) or {}).get("accent") == "#a550a7" and item(item(top, "Sessions")["menu"], "Works").get("image") == "accent" and fresh, str(from_lua(B.dotHex)))
lua.execute('require("jarvis").tray.accent = MENU_ACCENT0')

print("Lua (menu): settings and the Mac")
top = menu()
settings = item(top, "Settings")["menu"]
for want in ("Island", "Island Details", "Show Where Jarvis Clicks", "Window Snapping with ⌃⌥ Arrows", "Hold a Key to Talk", "Mac Voice",
             "Answer Permissions in Needs You", "…for Background Jobs Too"):
    check(f"Settings has: {want}", item(settings, want) is not None)
adv = item(settings, "Advanced")["menu"]
check("Settings › Advanced: Reset All Settings…, Edit Settings, Reload Jarvis", [m["title"] for m in adv] == ["Reset All Settings…", "Edit Settings", "Reload Jarvis"], str(adv))
chips = item(settings, "Island Details")
before = bool(J.cfg.hud.chips)
chips["fn"]()
check("Island Details switches the island's details at once (through jarvis-mac setting)", bool(J.cfg.hud.chips) != before, str(J.cfg.hud.chips))
item(item(menu(), "Settings")["menu"], "Island Details")["fn"]()
check("...and back", bool(J.cfg.hud.chips) == before)
hold = item(settings, "Hold a Key to Talk")["menu"]
check("Hold a Key to Talk offers the right-hand keys and fn, with Off ticked", [m["title"] for m in hold] == ["Off", "Right Option", "Right Command", "Right Control", "fn"] and hold[0].get("checked") is True, str(hold))
voices = item(settings, "Mac Voice")["menu"]
check("Mac Voice lists the Mac's voices, Mac Default first", voices[0]["title"] == "Mac Default" and len(voices) >= 3, str([v.get("title") for v in voices]))
mac = item(top, "This Mac")["menu"]
check("This Mac: keep awake, hands off, what Jarvis did, check this Mac", [m["title"] for m in mac] == ["Keep Mac Awake", "Hands Off the Mac for a Minute", "What Jarvis Did on the Mac", "Check This Mac…"], str([m.get("title") for m in mac]))
n0 = len(ran("jarvis-mac")); mac[1]["fn"]()
check("Hands Off runs jarvis-mac standdown 60", ran("jarvis-mac")[n0:] and ran("jarvis-mac")[-1][1:] == ["standdown", "60"], str(ran("jarvis-mac")[n0:]))
stop = item(item(top, "Stop")["menu"], "Stop Everything Now")
n0 = len(ran("jarvis-ctl")); MOCK.alertAnswer = None; stop["fn"]()
check("Stop Everything Now… asks first, and Cancel stops nothing", MOCK.alerted == "Stop everything now?" and not any(c[1:3] == ["pause", "--stop"] for c in ran("jarvis-ctl")[n0:]))
MOCK.alertAnswer = "Stop Everything"; stop["fn"]()
check("...and then pauses Jarvis and stops the running jobs", any(c[1:3] == ["pause", "--stop"] for c in ran("jarvis-ctl")[n0:]), str(ran("jarvis-ctl")[n0:]))
MOCK.alertAnswer = None
J.menubar.routines = to_lua([{"id": "r1", "name": "Chase late invoices", "when": "mondays 9:00"}, {"id": "r2", "name": "Morning brief", "when": "weekdays 8:30", "paused": True}])
rts = item(menu(), "Routines")["menu"]
r1, r2 = item(rts, "Chase late invoices"), item(rts, "Morning brief")
check("a routine's name stands alone; when it runs (and Paused) is its submenu's first line",
      r1["title"] == "Chase late invoices" and r1["menu"][0]["title"] == "Mondays 9:00" and r2["menu"][0]["title"] == "Weekdays 8:30 · Paused", str(r1) + str(r2))
n0 = len(ran("jarvis-routine")); item(r1["menu"], "Delete")["fn"]()
check("Delete… asks first: Cancel deletes nothing", MOCK.alerted.startswith("Delete “Chase late invoices”") and not [c for c in ran("jarvis-routine")[n0:] if c[1] == "rm"])
MOCK.alertAnswer = "Delete"; item(r1["menu"], "Delete")["fn"](); MOCK.alertAnswer = None
check("...Delete deletes that routine", [c[1:] for c in ran("jarvis-routine")[n0:] if c[1] == "rm"] == [["rm", "r1"]], str(ran("jarvis-routine")[n0:]))
J.menubar.templates = to_lua({"templates": [
    {"key": "slack-to-tasks", "name": "Slack to tasks", "state": "off", "type": "calendar"},
    {"key": "day-wrap", "name": "Day wrap", "state": "on", "type": "unit"},
    {"key": "folder-summary", "name": "Folder summariser", "state": "off", "type": "watch"}]})
rts = item(menu(), "Routines")["menu"]
tpl = item(rts, "From a Template")["menu"]
check("Routines › From a Template lists the ready-made agents, the one that is on ticked; one that needs a folder is left to Jarvis Chat",
      [(t["title"], bool(t.get("checked")), bool(t.get("disabled"))) for t in tpl] == [("Slack to tasks", False, False), ("Day wrap", True, True)], str([dict(t) for t in tpl]))
check("...above New Routine…, which stays last", [r["title"] for r in rts][-2:] == ["From a Template", "New Routine…"], str([r.get("title") for r in rts]))
n0 = len(ran("jarvis-routine")); tpl[0]["fn"]()
check("...choosing one switches it on with one command, no question asked", [c[1:] for c in ran("jarvis-routine")[n0:] if c[1] == "add"] == [["add", "--template", "slack-to-tasks", "--no-check"]], str(ran("jarvis-routine")[n0:]))
J.menubar.templates = to_lua({})
check("...and with no templates (an older kit) the submenu is not there", not [r for r in item(menu(), "Routines")["menu"] if r.get("title") == "From a Template"])
quit_ = item(top, "Quit Jarvis")
quit_["fn"]()
check("Quit Jarvis asks first", MOCK.alerted == "Quit Jarvis?")


def every(items):
    out = []
    for m in items:
        out.append(m)
        if isinstance(m.get("menu"), list):
            out += every(m["menu"])
    return out


allm = every(menu())
check("every entry is something to click, a submenu, a note or a line", all(m.get("title") == "-" or callable(m.get("fn")) or m.get("menu") or m.get("disabled") is not None for m in allm),
      str([m.get("title") for m in allm if not (m.get("title") == "-" or callable(m.get("fn")) or m.get("menu") or m.get("disabled") is not None)][:5]))
print(f"RESULT: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
