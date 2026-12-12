#!/usr/bin/env python3
"""Checks for controlling the Mac (jarvis-mac's verbs in api.lua and ax.lua) under the mock Hammerspoon: the exact
app name for what changes things, who may do what (a model or the person), the lease, stand-down, typing into the
right app, coordinates from a screenshot, and the Accessibility verbs beyond press.

  lua_check_control.py <HOME of a pretend-Mac install>

Prints PASS/FAIL lines and exits 1 on any failure (tests/mac.sh runs it on a fresh install)."""
import base64, json, os, sys, time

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


env = luaenv.boot(HOME)
lua, MOCK, J = env.lua, env.MOCK, env.J
to_lua, from_lua = env.to_lua, env.from_lua
print("Control: load")
check("~/.hammerspoon/jarvis loads with the control additions to the mock", J is not None, env.error)
if J is None:
    print(f"RESULT: {passed} passed, {failed} failed"); sys.exit(1)
errors = from_lua(J.errors) or []
check("every part loaded and started (no errors)", not errors, "; ".join(map(str, errors)))
ST = os.path.join(HOME, ".local/state/jarvis")
os.makedirs(ST, exist_ok=True)


def cli(verb, *args, caller=None, model=False, pid=None, via=None):
    body = {"verb": verb, "args": [str(a) for a in args]}
    if caller: body["caller"] = caller
    if model: body.update(model=True, pid=pid or 4242)
    if via: body["via"] = via
    req = base64.b64encode(json.dumps(body).encode()).decode()
    return json.loads(J.api.cli(req))


def job(verb, *args, n="0101-1", pid=4242, via=None):
    return cli(verb, *args, caller=f"job:{n}", model=True, pid=pid, via=via)


def calls(name):
    return [from_lua(c.args) for c in MOCK.calls.values() if c.name == name]


def count(name):
    return len(calls(name))


def island():
    note = J.hud.note
    return note.text if note else ""


raw = lua.eval("rawget")


def run_timers(since=0):   # every one-off timer started since then that hasn't fired yet fires now
    for t in list(MOCK.timers.values())[since:]:
        if raw(t, "after") is not None and raw(t, "fn") and not raw(t, "_ran"):
            lua.eval("rawset")(t, "_ran", True)
            t.fn()


print("Control: an app's exact name for what changes things")
lua.execute('local M = require("mock_hs"); table.insert(M.running, M.app("Xcode", "com.apple.dt.Xcode", 601)); table.insert(M.running, M.app("Mailspring", "com.getmailspring.Mailspring", 603))')
r = cli("quit", "Code")
check("quit Code with only Xcode open quits nothing", not r["ok"] and ["Xcode"] not in calls("kill"), str(r))
check("...and names the app it might have meant", "Xcode" in r.get("error", "") and "exact name" in r.get("error", ""), r.get("error"))
check("running Mail is false when only Mailspring is open", cli("running", "Mail")["result"] is False)
mailwin = MOCK.win(31, MOCK.running[len(MOCK.running)], "Inbox")
MOCK.wins = to_lua(list(MOCK.wins.values()) + [mailwin])
r = cli("close", "Mail")
check("close Mail doesn't close Mailspring's window", not r["ok"] and [31] not in calls("close"), str(r))
r = cli("hide", "Mailsp")
check("hide takes the exact name too", not r["ok"] and ["Mailspring"] not in calls("hide"), str(r))
check("press in a partly named app is refused", not cli("press", "Send", "Mailsp")["ok"])
check("menu in a partly named app is refused", not cli("menu", "File > New", "Xco")["ok"])
r = cli("focus", "Mailsp")
check("focus may still take part of a name", r["ok"] and r["result"]["id"] == 31, str(r))
check("quit with the exact name works", cli("quit", "Mailspring")["ok"] and ["Mailspring"] in calls("kill"))
check("force-quit takes the exact name and kills it outright", cli("force-quit", "Xcode")["ok"] and ["Xcode"] in calls("kill9") and not cli("force-quit", "Xco")["ok"])
lua.execute('local M = require("mock_hs"); table.remove(M.running); table.remove(M.running)')
MOCK.wins = to_lua(list(MOCK.wins.values())[:2]); MOCK.focused = MOCK.wins[1]

print("Control: Focus, music, lock, tiling")
r = cli("dnd", "on")
check("dnd on without the Shortcut says how to make it, and doesn't claim Focus is on", not r["ok"] and "Shortcuts app" in r["error"] and cli("dnd")["result"] == "off", str(r))
MOCK.shortcuts = to_lua([{"name": "Jarvis Focus On"}, {"name": "Jarvis Focus Off"}])
MOCK.fakeTask["/usr/bin/shortcuts"] = 1
r = cli("dnd", "on")
check("a Shortcut that fails: the answer is 'asked', dnd stays off, and the island says why", r.get("result") == "asked" and cli("dnd")["result"] == "off" and "didn't switch" in island(), f"{r} {island()}")
MOCK.fakeTask["/usr/bin/shortcuts"] = 0
check("a Shortcut that works: dnd then says on", cli("dnd", "on")["result"] == "asked" and cli("dnd")["result"] == "on" and ["/usr/bin/shortcuts", "run", "Jarvis Focus On"] in calls("task"))
cli("dnd", "off")
check("...and off again", cli("dnd")["result"] == "off")
lua.execute('local M = require("mock_hs"); table.insert(M.running, M.app("Spotify", "com.spotify.client", 610))')
MOCK.playing.Spotify = False
k0 = count("mediakey")
r = cli("media", "pause")
check("media pause with the music already paused presses nothing (it would start it)", r["ok"] and "already paused" in r["result"] and count("mediakey") == k0, str(r))
check("media play with the music paused presses play", cli("media", "play")["ok"] and count("mediakey") == k0 + 2)
MOCK.playing.Spotify = True
check("media play while playing presses nothing", "already playing" in cli("media", "play")["result"] and count("mediakey") == k0 + 2)
check("media pause while playing presses it", cli("media", "pause")["ok"] and count("mediakey") == k0 + 4)
lua.execute('local M = require("mock_hs"); table.remove(M.running)')
check("with no player open, pause sends the key (nothing to ask)", cli("media", "pause")["ok"] and count("mediakey") == k0 + 6)
full = {"on": True}
lua.execute('local M = require("mock_hs"); M.fullState = true; M.wins[1].isFullScreen = function() return M.fullState end')
m0, t0 = count("moveToUnit"), len(MOCK.timers)
r = cli("tile", "left")
check("tile of a full-screen window leaves full screen and says the tiling comes in a moment", r["ok"] and r["result"].get("pending") and [11, False] in calls("fullscreen") and count("moveToUnit") == m0, str(r))
MOCK.fullState = False; run_timers(t0)
check("...and tiles it once full screen has ended", count("moveToUnit") == m0 + 1, str(calls("moveToUnit")[-1:]))
lua.execute('local M = require("mock_hs"); M.wins[1].isFullScreen = function() return false end')

print("Control: who may do what")
r = job("press", "Send")
check("a model's press works, and the island says who is doing what", r["ok"] and island() == "Job 0101-1: pressing Send", island())
check("...and the reply carries the line for jarvis-mac's log", r.get("act") == "Job 0101-1: pressing Send", str(r))
J.hud.note = None
r = cli("press", "Send")
check("the person's own press says nothing in the island, and isn't logged", r["ok"] and island() == "" and "act" not in r, str(r))
J.api.lease = None
cli("ui", caller="session", model=True, pid=7001)
r = cli("press", "2", caller="session", model=True, pid=7002)
check("two Claude sessions keep their own numbered listings, even under the same name", not r["ok"] and "no listing" in r.get("error", ""), str(r))
J.api.lease = None
r = cli("menu", "File > Export as PDF…", "Safari", caller="voice", model=True, pid=77)
check("the voice's line reads 'Jarvis: choosing File > Export as PDF… in Safari'", r["ok"] and island() == "Jarvis: choosing File > Export as PDF… in Safari", island())
r = job("press", "Send", n="0202-1", pid=5555)
check("a second model while the first holds the lease is told to try again (busy)", not r["ok"] and r.get("busy") is True and "being driven by voice" in r["error"], str(r))
check("...the person is never held back", cli("press", "Send")["ok"])
check("...a model only reading is never held back", job("ui", n="0202-1", pid=5555)["ok"] and job("read", n="0202-1", pid=5555)["ok"])
check("lease says who drives", cli("lease")["result"]["owner"] == "voice")
J.api.lease.untilTs = int(time.time()) - 1
check("once the lease has run out, the other model may go", job("press", "Send", n="0202-1", pid=5555)["ok"])
check("release lets go of it early (only for its holder)", cli("release", caller="voice", model=True, pid=77)["result"] == "not yours" and job("release", n="0202-1", pid=5555)["result"] == "released" and cli("lease")["result"] == "free")
check("the same name from another Claude process doesn't share the lease", job("press", "Send", pid=1) and not job("press", "Send", pid=2)["ok"])
J.api.lease = None
open(os.path.join(ST, "standdown"), "w").write(str(int(time.time()) + 60))
r = job("press", "Send")
check("after the stop key, a model's change is refused and it is told not to try again", not r["ok"] and r.get("refused") and "Don't try again" in r["error"], str(r))
check("...reading still works", job("read")["ok"])
check("...and the person still can", cli("press", "Send")["ok"])
open(os.path.join(ST, "standdown"), "w").write(str(int(time.time()) - 5))
check("once the minute is over, it may go on", job("press", "Send")["ok"])
J.api.lease = None

print("Control: never into a terminal, for a model")
lua.execute('local M = require("mock_hs"); M.term = M.app("Terminal", "com.apple.Terminal", 620); table.insert(M.running, M.term); M.front = M.term')
s0 = count("keyStrokes")
r = job("type", "rm -rf ~/Documents")
check("a model can't type into Terminal", not r["ok"] and "run as a command" in r["error"], str(r))
check("...nothing was typed", count("keyStrokes") == s0)
k0 = count("keyStroke")
check("...nor press keys there", not job("key", "return")["ok"] and count("keyStroke") == k0)
check("...nor paste from the menu", not job("menu", "Edit > Paste", "Terminal")["ok"])
check("the person can", cli("type", "ls")["ok"] and count("keyStrokes") == s0 + 1)
check("jarvis-sessions send (one checked Claude session) can, for a model", job("type", "hello", via="jarvis-sessions")["ok"])
MOCK.ax.to.refuses = to_lua(["AXValue"]); MOCK.ax.to.attrs.AXFocused = True
J.api.lease = None
r = job("set", "To", "rm -rf ~")
check("set's typing fallback doesn't type into a terminal for a model", not r["ok"] and count("keyStrokes") == s0 + 2, str(r))
MOCK.ax.to.refuses = None
lua.execute('local M = require("mock_hs"); M.front = nil; table.remove(M.running)')
J.api.lease = None

print("Control: typing into the app named, and only there")
s0 = count("keyStrokes")
r = cli("type", "hello", "--to", "Notes")
check("type --to Notes while Safari is in front types nothing", not r["ok"] and "isn't in front" in r["error"] and count("keyStrokes") == s0, str(r))
check("type --to Safari (in front) types", cli("type", "hello", "--to", "Safari")["ok"] and calls("keyStrokes")[-1] == ["hello"])
r = cli("type", "in the back", "--to", "Notes", "--background")
check("--background sends it to that app without bringing it forward", r["ok"] and ["Notes", "in the back"] in calls("keyTo"), str(r))
check("key --to with --background goes to that app", cli("key", "cmd+s", "--to", "Notes", "--background")["ok"] and ["Notes", "s"] in calls("keyTo"))
check("type --to a window id checks that window is the one in front", not cli("type", "x", "--to", "12")["ok"] and cli("type", "x", "--to", "11")["ok"])
check("type --to an app that isn't open says so", "isn't running" in cli("type", "x", "--to", "Pages").get("error", ""))

print("Control: coordinates from a screenshot, and the pointer")
r = cli("screenshot", os.path.join(HOME, "w.png"), "window", "Safari")
check("screenshot answers the window's frame and the scale", r["ok"] and {k: r["result"][k] for k in ("x", "y", "w", "h", "scale", "window")} == {"x": 10, "y": 50, "w": 800, "h": 600, "scale": 2, "window": 11}, str(r))
r = cli("screenshot", os.path.join(HOME, "s.png"), "screen")
check("a whole-screen picture says it starts at the screen's corner", r["ok"] and r["result"]["screen"] is True and r["result"]["x"] == 0 and r["result"]["w"] == 1512, str(r))
r = cli("click", "100", "40", "--in", "Safari")
check("click --in: a pixel in the window's picture is clicked at the right screen point (Retina: half)", r["ok"] and calls("leftClick")[-1] == [60, 70], str(calls("leftClick")[-1:]))
MOCK.atPid = 502
r = cli("click", "100", "40", "--in", "Safari")
check("...but not when another window covers that point", not r["ok"] and "covers" in r["error"], str(r))
MOCK.atPid = 501
check("...nor outside the picture", not cli("click", "5000", "40", "--in", "Safari")["ok"])
d0 = count("mouseEvent")
r = cli("drag", "10", "10", "50", "60")
ev = calls("mouseEvent")[d0:]
check("drag: down, ten moves, up, and the pointer goes back", r["ok"] and ev[0][0] == 1 and [e[0] for e in ev[1:-1]] == [6] * 10 and ev[-1][:3] == [2, 50, 60] and calls("mouseTo")[-1] == [100, 100], str(ev[:2]))
check("scroll down 3 lines over a point, pointer back", cli("scroll", "down", "3", "--at", "200", "300")["ok"] and calls("scroll")[-1] == [0, -3, "line"] and calls("mouseTo")[-2:] == [[200, 300], [100, 100]])
check("scroll with a bad direction says how", "up|down" in cli("scroll", "sideways").get("error", ""))
check("hover moves the pointer and leaves it there", cli("hover", "30", "40")["ok"] and calls("mouseTo")[-1] == [30, 40])
r = cli("at", "60", "70")
check("at X Y says what is there and whose it is", r["ok"] and r["result"]["role"] == "Button" and r["result"]["app"] == "Safari", str(r))

print("Control: Accessibility beyond press")
wifi = MOCK.addControl(MOCK.control("AXCheckBox", to_lua({"AXTitle": "Wi-Fi", "AXValue": 0}), None, to_lua(["AXPress"]), True))
fmt = MOCK.addControl(MOCK.control("AXPopUpButton", to_lua({"AXTitle": "Format", "AXValue": "PNG"}),
                                   to_lua([MOCK.control("AXMenu", to_lua({}), to_lua([MOCK.control("AXMenuItem", to_lua({"AXTitle": "PNG"}), None, to_lua(["AXPress"])),
                                                                               MOCK.control("AXMenuItem", to_lua({"AXTitle": "PDF"}), None, to_lua(["AXPress"]))]))]),
                                   to_lua(["AXPress", "AXShowMenu"])))
rows = [MOCK.addControl(MOCK.control("AXRow", to_lua({"AXSelected": False}))) for _ in range(3)]
r = cli("ui", "--all")
names = {c["label"]: c for c in r["result"]["controls"]}
check("ui --all lists each control's actions (for act)", names.get("Send", {}).get("actions") == ["AXPress"], str(names.get("Send")))
r = cli("check", "Wi-Fi")
check("check turns a checkbox on and reads it back", r["ok"] and r["result"] == {"label": "Wi-Fi", "checked": True, "changed": True} and wifi.attrs.AXValue == 1, str(r))
p0 = wifi.pressed
check("check when it is already on does nothing", cli("check", "Wi-Fi")["result"]["changed"] is False and wifi.pressed == p0)
check("uncheck turns it off", cli("uncheck", "Wi-Fi")["ok"] and wifi.attrs.AXValue == 0)
check("check on a button is refused (it isn't a checkbox)", "not a checkbox" in cli("check", "role:Button:Send").get("error", ""))
r = cli("choose", "Format", "pdf")
check("choose opens the pop-up and presses the item", r["ok"] and r["result"]["chose"] == "PDF" and ["PDF", "AXPress"] in calls("axpress"), str(r))
r = cli("choose", "Format", "TIFF")
check("choose an item that isn't there lists what is, and closes the menu", not r["ok"] and "PNG, PDF" in r["error"] and calls("keyStroke")[-1] == ["", "escape"], str(r))
r = cli("select", "role:Row#2")
check("select role:Row#2 selects the second row", r["ok"] and rows[1].attrs.AXSelected is True and rows[0].attrs.AXSelected is False, str(r))
check("role:Row#9 that isn't there says how many there are", "found 3" in cli("select", "role:Row#9").get("error", ""))
r = cli("act", "Send", "AXPress")
check("act performs a listed action", r["ok"] and r["result"]["done"] == "AXPress", str(r))
r = cli("act", "Send", "AXIncrement")
check("act with an action the control doesn't have lists the ones it has", not r["ok"] and "AXPress" in r["error"], str(r))
r = cli("focus-control", "To")
check("focus-control gives a field the keyboard", r["ok"] and MOCK.ax.to.attrs.AXFocused is True, str(r))
r = cli("value", "Wi-Fi")
check("value reads one control back", r["ok"] and r["result"]["role"] == "CheckBox" and r["result"]["value"] == 0, str(r))
MOCK.ax.to.attrs.AXSelectedText = "world"; MOCK.ax.to.attrs.AXValue = "hello world"
r = cli("selection")
check("selection reads the selected text in the focused field", r["ok"] and r["result"]["text"] == "world", str(r))
orig_set = None
lua.execute('local M = require("mock_hs"); local e = M.ax.to; e.setAttributeValue = function(self, n, v) if n == "AXSelectedText" then self.attrs.AXValue = "hello " .. v; return self end; self.attrs[n] = v; return self end')
r = cli("selection", "set", "there")
check("selection set replaces it in place", r["ok"] and r["result"]["how"] == "accessibility" and MOCK.ax.to.attrs.AXValue == "hello there", str(r))
check("exists finds a control by label", cli("exists", "Send")["result"]["found"] is True)
check("exists says false for one that isn't there", cli("exists", "Nothing like it")["result"]["found"] is False)
check("exists window by app, and by title", cli("exists", "window", "Notes")["result"]["found"] is True and cli("exists", "window", "title:Nope")["result"]["found"] is False)
check("exists text in the window", cli("exists", "text", "quote for acme")["result"]["found"] is True)
r = cli("menus", "Safari")
check("menus lists every item as a path (separators left out)", r["ok"] and r["result"] == ["File > New", "File > Save…", "Edit > Paste"], str(r))

print("Control: the system")
r = cli("awake", "on")
check("awake on keeps the Mac awake and remembers it in a file", r["result"] == "on" and MOCK.awake is True and os.path.exists(os.path.join(ST, "awake")))
MOCK.awake = False; J.api.start()
check("...which is put back after a reload of Hammerspoon", MOCK.awake is True)
check("awake off", cli("awake", "off")["result"] == "off" and not os.path.exists(os.path.join(ST, "awake")))
r = cli("audio")
check("audio lists speakers and microphones, with the current ones", r["ok"] and [o["name"] for o in r["result"]["outputs"]] == ["MacBook Pro Speakers", "AirPods Pro"] and r["result"]["inputVolume"] == 50, str(r))
check("audio out picks a device by (part of) its name", cli("audio", "out", "airpods")["result"] == "AirPods Pro" and ["AirPods Pro"] in calls("audioOut"))
check("audio out with no such device says so", "jarvis-mac audio lists" in cli("audio", "out", "Bose").get("error", ""))
check("mic mute and input volume", cli("audio", "mic", "mute")["result"] == "muted" and MOCK.micMuted is True and cli("audio", "input-volume", "70")["result"] == 70)
r = cli("spaces")
check("spaces lists the desktops, with the one in use", r["ok"] and [(s["n"], s["active"]) for s in r["result"]] == [(1, True), (2, False)], str(r))
check("space 2 goes there", cli("space", "2")["ok"] and [3] in calls("gotoSpace"))
MOCK.spaceRefuses = True
r = cli("to-space", "2", "Notes")
check("to-space passes macOS's refusal on, instead of claiming it moved", not r["ok"] and "not allowed" in r["error"], str(r))
img = os.path.join(HOME, "pic.png"); open(img, "w").write("png")
check("clipboard set-image and image round trip", cli("clipboard", "set-image", img)["ok"] and cli("clipboard", "image", os.path.join(HOME, "out.png")).get("result") == os.path.join(HOME, "out.png"))
check("clipboard set-image of a file that isn't there says so", "no picture" in cli("clipboard", "set-image", os.path.join(HOME, "none.png")).get("error", ""))
MOCK.clipImage = None
check("clipboard image with no picture says so", "no picture" in cli("clipboard", "image", os.path.join(HOME, "x.png")).get("error", ""))
a0 = count("applescript")
r = cli("browser", "url")
src = calls("applescript")[-1][0] if count("applescript") > a0 else ""
check("browser url asks Safari for the current tab's address", r["ok"] and 'tell application "Safari"' in src and "URL of current tab of front window" in src, src)
r = cli("browser", "open", "https://example.com/a\"b")
src = calls("applescript")[-1][0]
check("browser open quotes the address for AppleScript", r["ok"] and 'URL:"https://example.com/a\\"b"' in src, src)
check("browser open opens a window when the browser has none (instead of failing on front window)", "if (count of windows) = 0 then" in src and "make new document" in src, src)
check("browser open refuses something that isn't a web address", not cli("browser", "open", "file:///etc/passwd")["ok"])

print(f"RESULT: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
