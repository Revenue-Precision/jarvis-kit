#!/usr/bin/env python3
"""Run Jarvis's Hammerspoon Lua (an installed ~/.hammerspoon/jarvis) under plain Lua 5.4 against a mock `hs`
(mock_hs.lua), and check it does what it should. Needs the lupa Python package (pip install lupa); tests/mac.sh skips
this file when it's missing.

  lua_check.py <HOME of a pretend-Mac install>

Prints PASS/FAIL lines like the shell tests and exits 1 on any failure. This is not a Mac: it proves the Lua loads,
its logic is right and it calls sensible Hammerspoon functions; what the screen then shows is checked on a real Mac."""
import base64, json, os, subprocess, sys, time

try:
    import lupa.lua54 as lupa
except ImportError:
    try:
        import lupa
    except ImportError:
        print("SKIP lua: the lupa package isn't installed (pip install lupa)"); sys.exit(0)

HOME = os.path.abspath(sys.argv[1])
HERE = os.path.dirname(os.path.abspath(__file__))
os.environ["HOME"] = HOME
os.environ["JARVIS_OS_OVERRIDE"] = "Darwin"
passed = failed = 0


def check(name, ok, detail=""):
    global passed, failed
    if ok:
        passed += 1; print(f"  PASS {name}")
    else:
        failed += 1; print(f"  FAIL {name}" + (f"  ({detail})" if detail else ""))


lua = lupa.LuaRuntime(unpack_returned_tuples=True)
G = lua.globals()


def to_lua(v):
    if isinstance(v, dict):
        t = lua.table()
        for k, x in v.items():
            t[k] = to_lua(x)
        return t
    if isinstance(v, list):
        t = lua.table()
        for i, x in enumerate(v):
            t[i + 1] = to_lua(x)
        return t
    return v


def from_lua(v):
    if lupa.lua_type(v) == "table":
        marked = "__array" in v
        keys = [k for k in v.keys() if k != "__array"]
        if marked and not keys:
            return []
        if keys and all(isinstance(k, int) for k in keys):
            return [from_lua(v[i]) for i in range(1, len(keys) + 1)]
        return {str(k): from_lua(v[k]) for k in keys if k != "__array"}
    return v


def py_run(path, args):
    argv = [path] + [str(args[i]) for i in range(1, len(args) + 1)]
    try:
        r = subprocess.run(argv, capture_output=True, text=True, timeout=60)
        return r.returncode, r.stdout, r.stderr
    except Exception as e:
        return 127, "", str(e)


def json_decode(s):
    return to_lua(json.loads(s))   # raises on bad JSON, like hs.json.decode


G.PY_RUN = py_run
G.PY_JSON_DECODE = json_decode
G.PY_JSON_ENCODE = lambda t: json.dumps(from_lua(t))
G.PY_MTIME = lambda p: int(os.path.getmtime(p)) if os.path.exists(p) else None
G.PY_B64 = lambda s: base64.b64decode(s).decode()
lua.execute(f'package.path = "{HOME}/.hammerspoon/?.lua;{HOME}/.hammerspoon/?/init.lua;{HERE}/?.lua;" .. package.path')
lua.execute('os.getenv_real = os.getenv; os.getenv = function(k) if k == "HOME" then return "%s" end; return os.getenv_real(k) end' % HOME)
MOCK = lua.eval('(require("mock_hs"))')

print("Lua: load")
try:
    J = lua.eval('(require("jarvis"))')
    err = ""
except Exception as e:   # noqa: BLE001
    J, err = None, str(e)
check("~/.hammerspoon/jarvis loads under Lua 5.4", J is not None, err)
if J is None:
    print(f"RESULT: {passed} passed, {failed} failed"); sys.exit(1)
errors = from_lua(J.errors) or []
check("every part loaded and started (no errors)", not errors, "; ".join(map(str, errors)))
for part in ("api", "ax", "cursor", "notify", "reader", "hud", "tray", "prompt", "menubar", "keys", "watch"):
    check(f"part: {part}", bool(J.loaded[part]))


def cli(verb, *args):
    req = base64.b64encode(json.dumps({"verb": verb, "args": list(args)}).encode()).decode()
    return json.loads(J.api.cli(req))


def calls(name):
    return [from_lua(c.args) for c in MOCK.calls.values() if c.name == name]


check("Hammerspoon is set to start at login", MOCK.autoLaunch is True)

print("Lua: jarvis-mac verbs")
check("ping", cli("ping") == {"ok": True, "result": "pong"})
r = cli("windows")
check("windows lists the open windows as JSON", r["ok"] and [w["app"] for w in r["result"]] == ["Safari", "Notes"] and r["result"][0]["title"] == "Invoices — Acme", str(r))
check("active is the focused window", cli("active")["result"]["id"] == 11)
check("focus by app name", cli("focus", "Notes")["result"]["id"] == 12 and [12] in calls("focus"))
check("focus by part of a title", cli("focus", "acme")["result"]["id"] == 11)
check("focus an app that isn't open launches it", cli("focus", "Calendar")["ok"] and ["Calendar"] in calls("launch"))
check("tile left = the left half", cli("tile", "left")["ok"] and [11, 0, 0, 0.5, 1] in calls("moveToUnit"), str(calls("moveToUnit")))
check("tile with a bad place says what's allowed", "left, right" in cli("tile", "sideways").get("error", ""))
check("menu picks the item by path", cli("menu", "File > Export as PDF…")["ok"] and ["Safari", "File>Export as PDF…"] in calls("menu"))
check("menu that doesn't exist is an error, not a silent ok", not cli("menu", "Nope > Nothing")["ok"])
check("volume +10 from 40 → 50", cli("volume", "+10")["result"] == {"volume": 50, "muted": False}, str(cli("volume")))
check("volume mute", cli("volume", "mute")["result"]["muted"] is True)
check("key combo is parsed", cli("key", "cmd+shift+t")["ok"] and ["cmd+shift", "t"] in calls("keyStroke"), str(calls("keyStroke")))
check("media next posts the key down and up", cli("media", "next")["ok"] and len([c for c in calls("mediakey") if c[0] == "NEXT"]) == 2)
check("click puts the pointer back", cli("click", "5", "6")["ok"] and [5, 6] in calls("leftClick") and [100, 100] in calls("mouseTo"))
check("battery", cli("battery")["result"]["percent"] == 81)
p = cli("permissions")["result"]
check("permissions reports each one", p["accessibility"] is True and p["microphone"] is False and p["camera"] is True, str(p))
check("an unknown verb is a clear error", "unknown verb" in cli("frobnicate").get("error", ""))
check("a broken request doesn't throw", json.loads(J.api.cli("%%%"))["ok"] is False)
shot = os.path.join(HOME, "shot.png")
check("screenshot writes the file", cli("screenshot", shot)["ok"] and os.path.exists(shot))

print("Lua: app control through Accessibility")
ui = cli("ui")["result"]
labels = [(c["n"], c["role"], c["label"]) for c in ui["controls"]]
check("ui lists the controls that can be used (not the disabled one)", labels == [(1, "TextField", "To"), (2, "Button", "Send")], str(labels))
r = cli("press", "Send")
check("press by label uses the press action, not the pointer", r["ok"] and r["result"]["how"] == "accessibility" and ["Send", "AXPress"] in calls("axpress") and len(calls("leftClick")) == 1, str(r))
check("press by number", cli("press", "2")["ok"] and len(calls("axpress")) == 2)
check("press something that isn't there says so", "no control" in cli("press", "Delete everything").get("error", ""))
r = cli("set", "To", "sam@example.com")
check("set fills the field", r["ok"] and MOCK.ax.to.attrs.AXValue == "sam@example.com", str(r))
check("read returns the window's text", "Quote for Acme" in cli("read")["result"])

print("Lua: island")
ST = os.path.join(HOME, ".local/state/jarvis")
os.makedirs(ST, exist_ok=True)


def hud(state, text=""):
    json.dump({"state": state, "text": text, "ts": time.time()}, open(os.path.join(ST, "hud.json"), "w"))
    J.hud.readState()


hud("speaking", "Your brief is ready.")
pill = J.hud.pill
check("speaking: the island shows with the words", pill is not None and pill._shown and "Your brief is ready." in pill[4].text, str(pill[4].text if pill else ""))
check("the orb breathes while active", J.hud.pulse is not None)
hud("idle")
check("idle with nothing going on: the island goes away, the timer stops", not pill._shown and J.hud.pulse is None)
J.hud.setNeeds(2)
check("things need you: the island says so", pill._shown and "2 need you" in pill[4].text, str(pill[4].text))
json.dump({"state": "listening", "text": "", "ts": time.time() - 120}, open(os.path.join(ST, "hud.json"), "w"))
J.hud.readState()
check("a listening state nobody cleared goes stale", "Listening" not in pill[4].text)
J.hud.setNeeds(0)
J.hud.reload("overlay"); hud("thinking", "open safari")
check("overlay mode draws the reactor while active", J.hud.reactor is not None and J.hud.reactorShown)
hud("idle")
check("...and puts it away after", not J.hud.reactorShown)
J.hud.reload("island")
MOCK.buttons = to_lua({"right": True}); n0 = len(calls("task"))
pill._mouse(pill, "mouseDown")
check("right-click on the island stops Jarvis talking", any(c[0].endswith("/say-stop") for c in calls("task")[n0:]))
MOCK.buttons = to_lua({"left": True})

print("Lua: keys")
d = from_lua(J["keys"].describe())
names = sorted(b["name"] for b in d["bound"])
check("the Jarvis keys are bound", names == ["look", "mute", "privacy", "prompt", "stop", "talk", "tray"], str(names))
talk = [h for h in MOCK.hotkeys.values() if h.key == "v"][0]
check("talk is Control+Option+V, hold to talk", from_lua(talk.mods) == ["ctrl", "alt"] and talk.released is not None)
n0 = len(calls("task")); talk.pressed(); talk.released()
ran = [c for c in calls("task")[n0:] if c[0].endswith("/voice-command")]
check("press starts recording, release sends it", [c[1] for c in ran] == ["start", "stop"], str(ran))
look = [h for h in MOCK.hotkeys.values() if h.key == "j" and "shift" in from_lua(h.mods)]
check("look-at-this adds Shift", len(look) == 1)

print("Lua: menu bar")
menu = from_lua(J.menubar.menu())
titles = [m.get("title", "") for m in menu]
check("the menu builds", len(menu) > 20 and titles[0].startswith("Jarvis:"), str(titles[:3]))
for want in ("Needs you", "Type to Jarvis…", "Sessions", "Agents", "Jobs", "Routines", "Focus 25 minutes", "Voice replies", "HUD", "Reload Jarvis"):
    check(f"menu has: {want}", any(t.startswith(want) for t in titles))
check("every entry is something to click, a submenu, a note or a line",
      all(m.get("title") == "-" or callable(m.get("fn")) or m.get("menu") or m.get("disabled") for m in menu))

print("Lua: Needs-you tray")
os.makedirs(os.path.join(ST, "needs"), exist_ok=True)
json.dump({"_since": 0}, open(os.path.join(ST, "needs/seen.json"), "w"))
subprocess.run([os.path.join(HOME, ".local/bin/jarvis-needs"), "add", "--kind", "decision", "--title", "Price the Team plan at 40 or 45?",
                "--detail", "The pricing agent stopped: your call."], capture_output=True)
J.tray.refresh()
check("the tray reads jarvis-needs", J.tray.count == 1 and J.tray["items"][1].kind == "decision", f"count={J.tray.count}")
check("...and the island and menu bar show the count", J.hud.needs == 1 and J.menubar.count == 1)
J.tray.toggle()
html = MOCK.webview._html if MOCK.webview else ""
check("the panel opens with the item in it", J.tray.shown and "Price the Team plan" in (html or "") and "/*DATA*/" not in (html or ""))
item_id = J.tray["items"][1].id
MOCK.usercontent.fn(to_lua({"body": {"act": item_id, "key": "dismiss"}}))
check("a button in the panel runs jarvis-needs act, and the item goes", J.tray.count == 0, f"count={J.tray.count}")
J.tray.hide()

print("Lua: notifications with buttons")
nid = J.notify.send(to_lua({"id": 77, "title": "Focus over", "body": "How did it go?", "timeout": 0,
                            "actions": [{"key": "done", "label": "Done ✓"}, {"key": "again", "label": "Another 25 min"}]}))
note = list(MOCK.notes.values())[-1]
check("buttons become the notification's actions", note.attrs.actionButtonTitle == "Done ✓" and from_lua(note.attrs.additionalActions) == ["Another 25 min"])
note.kind = 4; note.chosen = "Another 25 min"; note.fn(note)
res = os.path.join(ST, "notify/77.result")
check("clicking one writes its key for the waiting script", os.path.exists(res) and open(res).read() == "again")

print("Lua: watching the Mac")
MOCK.caffeinate.fn(1)
check("locking the screen sets the locked flag", os.path.exists(os.path.join(ST, "locked")))
check("...which jarvis-locked reads", subprocess.run([os.path.join(HOME, ".local/bin/jarvis-locked")]).returncode == 0)
MOCK.caffeinate.fn(2)
check("unlocking clears it", not os.path.exists(os.path.join(ST, "locked")))
MOCK.focused = MOCK.wins[2]; MOCK.filter.subs["windowFocused"](MOCK.wins[2])
act = open(os.path.join(ST, "activity.tsv")).read().splitlines()
check("window focus is recorded for 'where was I?'", act[-1].split("\t")[1:] == ["Notes", "Shopping list"], str(act[-2:]))
rec = os.path.join(HOME, ".local/state/voice-command/rec.pid")
os.makedirs(os.path.dirname(rec), exist_ok=True); open(rec, "w").write("1")
MOCK.micInUse = True
def tick():
    for t in MOCK.timers.values():
        if t.every == 20 and t.fn:
            t.fn()
tick()
check("Jarvis's own recording isn't mistaken for a call", not os.path.exists(os.path.join(ST, "mic-in-use")))
os.utime(rec, (time.time() - 600, time.time() - 600))
tick()
check("an app using the microphone sets the mic flag (meeting guard)", os.path.exists(os.path.join(ST, "mic-in-use")))

print("Lua: type to Jarvis")
J.prompt.toggle()
check("the box opens", MOCK.chooser is not None and MOCK.chooser._show)

print(f"RESULT: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
