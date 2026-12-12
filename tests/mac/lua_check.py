#!/usr/bin/env python3
"""Run Jarvis's Hammerspoon Lua (an installed ~/.hammerspoon/jarvis) under plain Lua 5.4 against a mock `hs`
(mock_hs.lua), and check it does what it should. Needs the lupa Python package (pip install lupa); tests/mac.sh skips
this file when it's missing.

  lua_check.py <HOME of a pretend-Mac install>

Prints PASS/FAIL lines like the shell tests and exits 1 on any failure. This is not a Mac: it proves the Lua loads,
its logic is right and it calls sensible Hammerspoon functions; what the screen then shows is checked on a real Mac."""
import base64, json, os, shutil, subprocess, sys, time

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


print("Lua: load")
env = luaenv.boot(HOME)
lua, lupa, MOCK, J, err = env.lua, env.lupa, env.MOCK, env.J, env.error
to_lua, from_lua = env.to_lua, env.from_lua
check("~/.hammerspoon/jarvis loads under Lua 5.4", J is not None, err)
if J is None:
    print(f"RESULT: {passed} passed, {failed} failed"); sys.exit(1)
errors = from_lua(J.errors) or []
check("every part loaded and started (no errors)", not errors, "; ".join(map(str, errors)))
for part in ("api", "ax", "cursor", "notify", "reader", "hud", "tray", "prompt", "menubar", "keys", "watch", "welcome"):
    check(f"part: {part}", bool(J.loaded[part]))


def cli(verb, *args, caller=None):
    body = {"verb": verb, "args": list(args)}
    if caller: body["caller"] = caller
    req = base64.b64encode(json.dumps(body).encode()).decode()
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

print("Lua: acting on the right window, and only there")
gmail = MOCK.win(13, MOCK.running[1], "Inbox (3) - Gmail")   # a Safari tab whose title contains "mail"
MOCK.wins = to_lua(list(MOCK.wins.values()) + [gmail])
n0 = len(calls("axpress"))
r = cli("press", "Send", "Mail")
check("an app that isn't open is not matched by another app's window title: press Send in Mail with Mail closed refuses",
      not r["ok"] and "isn't open" in r.get("error", "") and len(calls("axpress")) == n0, str(r))
r = cli("close", "Mail")
check("...and so does closing it (Gmail's Safari window stays open)", not r["ok"] and [13] not in calls("close"), str(r))
check("a window by its title is still there when asked for in so many words (title:)", cli("close", "title:Gmail")["ok"] and [13] in calls("close"))
check("moving a window may still go by its title (nothing is pressed or lost)", cli("tile", "left", "Gmail")["ok"] and [13, 0, 0, 0.5, 1] in calls("moveToUnit"))
check("an app's name means its own window, even when another window is in front", cli("tile", "right", "Notes")["ok"] and [12, 0.5, 0, 0.5, 1] in calls("moveToUnit"))
cal = MOCK.app("Calendar", "com.apple.iCal", 503); MOCK.running = to_lua(list(MOCK.running.values()) + [cal])
r = cli("tile", "left", "Calendar")
check("an app that is open with no window says so", not r["ok"] and "has no window" in r.get("error", ""), str(r))
MOCK.running = to_lua(list(MOCK.running.values())[:2]); MOCK.wins = to_lua(list(MOCK.wins.values())[:2])
r = cli("screenshot", os.path.join(HOME, "nope.png"), "window", "Numbers")
check("a screenshot of a window that isn't there fails (it used to save the whole screen and say ok)", not r["ok"] and not os.path.exists(os.path.join(HOME, "nope.png")), str(r))
cli("ui")                                     # the person lists the Safari window
r = cli("press", "2", "Notes")
check("a number from one app's listing is not pressed in another app", not r["ok"] and "listing of Safari" in r.get("error", ""), str(r))
r = cli("press", "2", caller="job:0101-1")
check("each caller has its own numbers: a job that listed nothing can't press the person's control 2", not r["ok"] and "no listing" in r.get("error", ""), str(r))
cli("ui", caller="job:0101-1")
check("...and once it has listed, its own numbers work", cli("press", "2", caller="job:0101-1")["ok"])
J.ax.lists["person"].at = J.ax.lists["person"].at - 400
r = cli("press", "2")
check("a listing more than five minutes old is not trusted for numbers", not r["ok"] and "minutes old" in r.get("error", ""), str(r))
cli("ui"); MOCK.ax.send.gone = True
r = cli("press", "2")
check("a control that has gone since the listing is not pressed", not r["ok"] and "has gone" in r.get("error", ""), str(r))
MOCK.ax.send.gone = False

print("Lua: island")
ST = os.path.join(HOME, ".local/state/jarvis")
os.makedirs(ST, exist_ok=True)


def hud(state, text=""):
    json.dump({"state": state, "text": text, "ts": time.time()}, open(os.path.join(ST, "hud.json"), "w"))
    J.hud.readState()


hud("speaking", "Your brief is ready.")
pill = J.hud.pill
words = lambda: str(J.hud.saying() or "")


def els():
    """the island's canvas elements, in order"""
    out, i = [], 1
    while pill[i] is not None:
        out.append(pill[i]); i += 1
    return out


def kinds(t):
    return [e for e in els() if e.type == t]


# The island is two canvases: the picture (pill), which lets every click through, and one exactly the island's size
# that takes its clicks (hit). MOCK.click is a click at a point of the screen, as macOS and Hammerspoon deal with it.
hit = J.hud.hit
same = lua.eval("function(a, b) return rawequal(a, b) end")
BAR = 38   # the mock screen's menu bar (and notch) height; the screen is 1512 wide with a 190-point notch: 661 to 851


def click(x, y, button=None):
    """(what took the click, the id it reported): ("hit", "island"), ("hit", None) for a click the click canvas took
    and did nothing with, (None, None) for one that went through to what is under Jarvis (the menu bar, a window)."""
    took, cid = MOCK.click(x, y, button)
    name = None if took is None else "hit" if same(took, hit) else "pill" if same(took, pill) else "other"
    return name, cid


def over_bar():
    """which of the island's two canvases lie over any part of the menu bar, drawn there or not"""
    return [n for n, c in (("pill", pill), ("hit", hit)) if c._shown and c._frame.y < BAR]


def frame(c):
    return tuple(float(c._frame[k]) for k in ("x", "y", "w", "h"))


toggled = []                      # clicks that opened Needs You: the tray's own toggle is put back further down
tray_toggle = J.tray.toggle
J.tray.toggle = lambda *a: toggled.append(1)


def plain_mac_text(s):
    """No emoji and no Linux-desktop glyphs: letters, digits, punctuation, and the few signs a Mac itself uses."""
    return all(ord(ch) < 0x2000 or ch in "…“”‘’·›—–⌃⌥⇧⌘↩⎋⇥⌫←→↑↓" for ch in s)


check("speaking: the island shows with the words", pill is not None and pill._shown and "Your brief is ready." in words(), words())
check("...and its waveform moves while Jarvis speaks", J.hud.pulse is not None and J.hud.kind == "speaking")
check("it grows out of the notch: flush with the top of the screen, one black shape with the notch's inverted corners",
      pill._frame.y == 0 and pill[1].type == "segments" and pill[1].fillColor.alpha == 1 and pill[1].fillColor.red == 0
      and pill[1].coordinates[1].y == 0 and pill[1].coordinates[1].x < pill[1].coordinates[4].x - 300)
check("...with no coloured outline round it, ever", pill[2].strokeColor.alpha == 0)
check("...and never wider than 460", pill._frame.w - 2 * (10 + 14) <= 460, str(pill._frame.w))
hud("speaking", "The billing agent has opened a pull request for the VAT fix, the tests pass, and it is waiting for you to review it before it goes any further than that.")
rows = [e for e in kinds("text") if e.id in ("words", "words2")]
check("a long answer: two lines at the reading width, the second cut at its end, never a third", len(rows) == 2
      and all(e.frame.w <= 420 for e in rows) and pill._frame.w - 48 <= 460 and "\n" not in str(rows[1].text), str([str(e.text) for e in rows]))
hud("speaking", "Safari is on the left. Your next meeting is the pricing review at eleven.")
rows = [str(e.text) for e in kinds("text") if e.id in ("words", "words2")]
check("...broken near the middle so the two lines are even", len(rows) == 2 and abs(len(rows[0]) - len(rows[1])) <= 12, str(rows))
check("the island shows in every Space, full-screen apps too",
      any(c[1] == "behavior" and "fullScreenAuxiliary" in (from_lua(c[2]) or []) for c in pill._calls.values()))
hud("idle")
check("idle with nothing going on: the island goes away, the timer stops", not pill._shown and J.hud.pulse is None)
J.hud.setNeeds(2)
check("things need you: the island says so", pill._shown and "2 need you" in words(), words())
check("...as a quiet island: the notch and 52 points each side, no row under it, an orange hand and the count",
      J.hud.kind == "quiet" and pill._frame.w - 48 == 190 + 104 and any(e.strokeColor is not None and e.strokeColor.green < 0.7 and e.strokeColor.red == 1 for e in kinds("segments")[2:])
      and [str(e.text) for e in kinds("text") if str(e.text)] == ["2"], str([str(e.text) for e in kinds("text")]))
check("its clicks are taken by a canvas exactly the island's size: the notch, the two wings, the menu bar's height",
      hit._shown and frame(hit) == (609, 0, 294, BAR) and frame(pill) == (585, 0, 342, 60), f"{frame(hit)} {frame(pill)}")
check("...the picture, with the room round the island for its corners and shadow, takes none: a click there goes through",
      [click(590, 19), click(605, 30), click(920, 10), click(756, 50), click(900, 45)] == [(None, None)] * 5)
n0 = len(calls("task"))
check("a click on a wing opens Needs You", click(880, 19) == ("hit", "island") and toggled == [1] and len(calls("task")) == n0, str(toggled))
hit._mouse(hit, "mouseDown", "_canvas_", 5, 5); hit._mouse(hit, "mouseUp", "island", 5, 5)
check("...and nothing but a button going down on the island's own shape does (not a click the canvas reports for its bare ground)",
      toggled == [1] and len(calls("task")) == n0)
del toggled[:]
J.hud.info = to_lua({"agents": 1, "meeting": "Pricing review in 12m", "focus": 18}); J.hud.render()
check("the quiet line is words, not emoji", plain_mac_text(words()) and "1 job running" in words() and "Pricing review in 12 min" in words() and "Focus 18 min" in words(), words())
import time as _t
check("...but at most two chips: what needs you, and the next meeting (as its time)",
      [str(e.text) for e in kinds("text") if str(e.text)] == ["2", _t.strftime("%H:%M", _t.localtime(_t.time() + 12 * 60))], str([str(e.text) for e in kinds("text")]))
J.hud.setNeeds(0); J.hud.info = to_lua({"agents": 2}); J.hud.render()
check("only jobs running: the island stays out of the way", not pill._shown)
J.hud.info = to_lua({"agents": 1, "meeting": "Pricing review in 12m", "focus": 18}); J.hud.setNeeds(2)
MOCK.wins[1].isFullScreen = lambda *a: True
J.hud.render()
check("in a full-screen app the quiet line keeps to itself", not pill._shown)
hud("listening")
check("...but Jarvis listening still shows there", pill._shown and "Listening" in words(), words())
check("listening: a live level of seven bars on the left and the time on the right", len([e for e in kinds("rectangle") if e.frame.w == 3]) == 7
      and any(e.id == "elapsed" and str(e.text) == "0:00" for e in kinds("text")), str([str(e.text) for e in kinds("text")]))
bars = lambda: [round(float(e.frame.h), 3) for e in kinds("rectangle") if e.frame.w == 3]
b0 = bars(); J.hud.pulse.fn()
check("...and the level moves from frame to frame", len(bars()) == 7 and bars() != b0, f"{b0} {bars()}")
hud("listening", "put Safari on the left half")
check("...and your words as you say them, the word still forming fainter, then a caret", words() == "put Safari on the left half"
      and any(e.id == "caret" for e in els()) and [r.attrs.color.alpha for r in [e for e in kinds("text") if e.id == "words"][0].text.runs.values()] == [1, 0.5])
MOCK.wins[1].isFullScreen = lambda *a: False
hud("idle"); J.hud.info = to_lua({}); J.hud.setNeeds(0)
json.dump({"state": "listening", "text": "", "ts": time.time() - 120}, open(os.path.join(ST, "hud.json"), "w"))
J.hud.readState()
check("a listening state nobody cleared goes stale", "Listening" not in words())
check("a short line from Jarvis shows in the island", J.hud.flash("Muted.", 3) is True and pill._shown and words() == "Muted.", words())
r = cli("hud", "say", "Unmuted.", "3")
check("jarvis-mac hud say puts a line there too", r["ok"] and words() == "Unmuted.", str(r))
hud("speaking", "Done.")
check("...and what Jarvis does next replaces it", words() == "Done." and J.hud.note is None, words())
hud("idle")
hud("thinking", "focus for 25 minutes")
check("your own words show in quotation marks while Jarvis works on them", words() == "“focus for 25 minutes”", words())
J.hud.flash("Focus on. 25 minutes.", 6)
check("an answer that won't be spoken (focus time, a call, muted) still shows: it takes the place of your words", words() == "Focus on. 25 minutes.", words())
hud("idle")
check("...and stays for its few seconds once Jarvis is idle", pill._shown and words() == "Focus on. 25 minutes.", words())
hud("thinking", "Looking at Quarterly numbers…")
check("a status line from Jarvis is not put in quotation marks", words() == "Looking at Quarterly numbers…", words())
check("working: a spinner, and a stop button that does what Stop Talking does", len(kinds("arc")) == 1 and any(e.id == "stop" for e in els()))
a0 = kinds("arc")[0].startAngle; J.hud.pulse.fn(); J.hud.pulse.fn()   # two frames of the 30-a-second timer
check("...the spinner turns: a frame of the animation moves it (start() used to replace the function that draws a frame with a timer)",
      kinds("arc")[0].startAngle != a0, f"{a0} {kinds('arc')[0].startAngle}")
stop = [e for e in els() if e.id == "stop"][0]
n0 = len(calls("task")); took = click(pill._frame.x + stop.center.x, pill._frame.y + stop.center.y)
check("...clicking stop runs jarvis-dismiss", took == ("hit", "stop") and any(c[0].endswith("/jarvis-dismiss") for c in calls("task")[n0:]), str(took))
n0 = len(calls("task")); took = click(pill._frame.x + stop.center.x - 40, pill._frame.y + stop.center.y)
check("...and a click on the island beside it doesn't (with nothing needing you, it shows what Jarvis said)",
      took == ("hit", "island") and [c[0].rsplit("/", 1)[-1] for c in calls("task")[n0:]] == ["jarvis-said"] and toggled == [], str(took))
hud("idle")
MOCK.display.ReduceMotion = True
hud("speaking", "Still.")
check("Reduce Motion: the island shows without the animation", pill._shown and J.hud.pulse is None)
hud("listening")
check("...listening shows a still microphone instead of the level", pill._shown and J.hud.pulse is None and len([e for e in kinds("rectangle") if e.frame.w == 3]) == 0)
hud("thinking", "Looking at Safari…")
check("...but the spinner keeps turning, as macOS's own do", J.hud.pulse is not None and len(kinds("arc")) == 1)
MOCK.display.ReduceMotion = False
MOCK.display.IncreaseContrast = True
hud("speaking", "Clear.")
check("Increase Contrast: a solid island with a clear edge", pill[1].fillColor.alpha == 1 and pill[2].strokeColor.alpha >= 0.7)
MOCK.display.IncreaseContrast = False
J.cfg.hud.notch = False
hud("idle"); J.hud.setNeeds(2)
check("a screen without a notch: a dark capsule 32 tall, 6 under the menu bar, with a faint edge",
      pill._shown and pill[1].type == "rectangle" and pill[1].frame.h == 32 and pill._frame.y + pill[1].frame.y == 38 + 6 and abs(pill[2].strokeColor.alpha - 0.14) < 0.01)
# The report from a MacBook Air: the capsule showed "32" and Jarvis's own menu bar icon, right above the capsule's right
# end, couldn't be clicked. The canvas began at the top of the screen and took every click in its frame.
check("...no part of it is over the menu bar, drawn or clear: its canvases start where the menu bar ends",
      over_bar() == [] and frame(pill) == (658, BAR, 196, 60) and frame(hit) == (672, BAR + 6, 168, 32), f"{frame(pill)} {frame(hit)}")
check("...so a menu bar icon above the capsule can be clicked, anywhere along it",
      all(click(x, y) == (None, None) for x in (660, 680, 756, 830, 839, 850) for y in (0, 19, 37)))
check("...and a click beside the capsule, in the room for its shadow, goes to the window under it",
      [click(665, 60), click(846, 60), click(756, 41), click(756, 84), click(700, 90)] == [(None, None)] * 5)
n0 = len(calls("task"))
check("...a click in a corner the capsule's rounding leaves clear does nothing",
      click(673, 45) == ("hit", None) and click(839, 75) == ("hit", None) and toggled == [] and len(calls("task")) == n0)
check("...and a click on the capsule opens Needs You", click(830, 60) == ("hit", "island") and toggled == [1] and len(calls("task")) == n0, str(toggled))
del toggled[:]
for state, text, kind in (("listening", "put Safari on the left half", "listening"), ("thinking", "Looking at Safari…", "working"), ("speaking", "Safari is on the left.", "speaking")):
    hud(state, text)
    check(f"...{state}: the capsule grows downwards and still keeps off the menu bar",
          J.hud.kind == kind and pill[1].type == "rectangle" and over_bar() == [] and pill._frame.y == BAR and hit._frame.y == BAR + 6
          and click(756, 19) == (None, None) and click(756, 60)[0] == "hit", f"{J.hud.kind} {frame(pill)} {frame(hit)}")
    if kind == "working":
        stop = [e for e in els() if e.id == "stop"][0]
        n0 = len(calls("task")); took = click(pill._frame.x + stop.center.x, pill._frame.y + stop.center.y)
        check("...and its stop button works there too", took == ("hit", "stop") and any(c[0].endswith("/jarvis-dismiss") for c in calls("task")[n0:]), str(took))
del toggled[:]
hud("idle")
J.hud.setNeeds(0); J.cfg.hud.notch = None

# On a notch the quiet island's wings are in the menu bar. With hud.wings = "auto" it leaves the menu bar to whatever
# is there already (the default, on, always spreads there: checked after these).
J.hud.setNeeds(2)
J.cfg.hud.wings = "auto"
wings = lambda: pill._shown and J.hud.kind == "quiet" and pill[1].type == "segments" and frame(hit) == (609, 0, 294, BAR)
# the drop: the notch's own width, grown down out of it by a row for the chips (it used to be a capsule under the bar)
capsule = lambda: (pill._shown and J.hud.kind == "quiet" and pill[1].type == "segments" and pill._frame.y == 0
                   and frame(hit) == (661, 0, 190, BAR + 26) and "2 need you" in words())
icon = lambda x, w=30: to_lua({"x": x, "y": 0, "w": w, "h": BAR})
check("on a notch with the menu bar clear either side: the wings", wings() and click(880, 19) == ("hit", "island"), f"{frame(pill)} {frame(hit)}")
del toggled[:]
MOCK.menubarFrame = icon(880); J.hud.render()
check("Jarvis's own menu bar icon is where the right wing would be: the quiet island keeps to the notch and grows down out of it, still saying what needs you",
      capsule() and [str(e.text) for e in kinds("text") if str(e.text)] == ["2"], f"{J.hud.kind} {frame(pill)} {frame(hit)} {words()}")
check("...and the icon can be clicked", all(click(x, 19) == (None, None) for x in (881, 895, 909)) and toggled == [])
MOCK.menubarFrame = icon(912); J.hud.render()
check("...the wing's inverted corner counts as the wing", capsule())
MOCK.menubarFrame = icon(913); J.hud.render()
check("...an icon just clear of it leaves the wings where they are", wings())
MOCK.menubarFrame = icon(840, 30); J.hud.render()
check("...one that only just pokes out from behind the notch is under the wing too", capsule())
hud("listening")
check("while Jarvis listens the island still grows out of the notch, as before (a few seconds at a time)",
      J.hud.kind == "listening" and pill[1].type == "segments" and pill._frame.y == 0 and hit._frame.y == 0)
hud("idle")
MOCK.menubarFrame = False; J.hud.render()
check("an icon that isn't in the menu bar is in nobody's way", wings())
n_err = len(from_lua(J.errors) or [])
MOCK.menubarFrame = "missing"; J.hud.render()
check("a Hammerspoon that can't say where the icon is: the wings, and no error", wings() and len(from_lua(J.errors) or []) == n_err)
MOCK.menubarFrame = icon(1290)
# other apps' icons: the window server's list of windows (one call, kept for ten seconds)
item = lambda x, y=0, w=28, h=24, layer=25, owner="Dropbox": {"kCGWindowLayer": layer, "kCGWindowOwnerName": owner, "kCGWindowBounds": {"X": x, "Y": y, "Width": w, "Height": h}}
MOCK.cgWindows = to_lua([item(1400), item(870)]); J.hud.icons = None; J.hud.render()
check("another app's menu bar icon under the right wing: the drop too", capsule() and click(884, 12) == (None, None), f"{J.hud.kind} {frame(hit)}")
MOCK.cgWindows = to_lua([item(1000), item(860, layer=0, owner="Safari"), item(0, w=1512, h=BAR, owner="Window Server"), item(870, y=300), item(880, h=200), item(700, layer=24)])
J.hud.icons = None; J.hud.render()
check("...but not an icon clear of the wing, a window that isn't an icon's, the menu bar itself or something further down the screen", wings())
n0 = len(calls("windowList")); J.hud.render(); J.hud.render(); J.hud.render()
check("...the list of windows is kept, not read at every redraw", len(calls("windowList")) == n0)
MOCK.cgWindows = to_lua([]); J.hud.icons = None
# the menus of the app in front, on the left (one Accessibility read when the app in front changes)
tree = lua.eval("hs.axuielement.applicationElement()")
menus = lua.eval("""function(edge) return { attributeValue = function(_, name) if name == "AXChildren" then return {
  { attributeValue = function(_, n) if n == "AXFrame" then return { x = 10, y = 0, w = 40, h = 24 } end end },
  { attributeValue = function(_, n) if n == "AXFrame" then return { x = edge - 60, y = 0, w = 60, h = 24 } end end } } end end } end""")
tree.attrs.AXMenuBar = menus(640); J.hud.checkMenus()
check("the app in front has menus that reach the left wing: the same drop (the island used to hide, and say nothing)", capsule(), f"{J.hud.kind} {frame(hit)}")
tree.attrs.AXMenuBar = menus(599); n0 = len(calls("windowList")); J.hud.checkMenus()
check("...menus that stop short of it: the wings again", wings())
J.cfg.hud.wings = False; J.hud.render()
check("hud.wings off: the drop under the notch even with the menu bar clear, so it never moves", capsule(), f"{J.hud.kind} {frame(hit)}")
tree.attrs.AXMenuBar = menus(640); J.hud.checkMenus()
J.cfg.hud.wings = True; J.hud.render()
check("hud.wings on (the default): the wings across the menu bar even when the app's menus reach them", wings(), f"{J.hud.kind} {frame(hit)}")
MOCK.menubarFrame = icon(880); J.hud.render()
check("...and with a menu bar icon under the right wing too, so it never moves", wings(), f"{J.hud.kind} {frame(hit)}")
MOCK.menubarFrame = icon(1290)
check("...and the icons on the right are looked at afresh when the app in front changes", len(calls("windowList")) == n0 + 1)
tree.attrs.AXMenuBar = None; J.hud.checkMenus()
J.hud.setNeeds(0)
MOCK.display.IncreaseContrast = False
hud("idle")
J.hud.reload("overlay"); hud("thinking", "open safari")
check("overlay mode draws the rings while active", J.hud.reactor is not None and J.hud.reactorShown)
check("...with the island kept in front of the dimming", any(c[1] == "orderAbove" for c in pill._calls.values()))
check("...dimming the screen only lightly, so the windows stay readable", J.hud.dim[1].fillColor.alpha <= 0.5)
check("...and only a small square is redrawn by the animation, not the whole screen", J.hud.reactor._frame.w <= 600 and J.hud.dim._frame.w == 1512)
hud("idle")
check("...and puts them away after", not J.hud.reactorShown)
J.hud.reload("island")
hud("speaking", "one"); hud("idle"); hud("speaking", "two"); MOCK.advance()
check("idle and active again within a moment: the island stays (no fade-out left running to hide it)", pill._shown and words() == "two", words())
hud("idle")
J.hud.setNeeds(1)
n0 = len(calls("task")); took = click(880, 19, "right")
check("right-click on the island stops Jarvis talking", took == ("hit", "island") and any(c[0].endswith("/say-stop") for c in calls("task")[n0:]) and toggled == [], str(took))
J.hud.setNeeds(0)
check("when the island goes, so does the canvas that takes its clicks", not pill._shown and not hit._shown and click(880, 19) == (None, None))
J.tray.toggle = tray_toggle
J.cfg.hud.island = False
r = cli("hud", "say", "Nobody home.")
check("with the island off, hud say says so (the caller sends a notification instead)", not r["ok"] and "island" in r.get("error", ""), str(r))
J.cfg.hud.island = True

print("Lua: keys")
K = J["keys"]
d = cli("keys")["result"]   # what `jarvis-mac keys` prints
names = sorted(b["name"] for b in d["bound"])
check("the Jarvis keys are set", names == ["look", "mute", "privacy", "prompt", "stop", "talk", "tray"], str(names))
talk = [h for h in MOCK.hotkeys.values() if h.key == "v"][0]
check("talk is Control+Option+V, hold to talk", from_lua(talk.mods) == ["ctrl", "alt"] and talk.released is not None)
hud("idle")
if os.path.exists(os.path.join(ST, "hud.json")): os.remove(os.path.join(ST, "hud.json"))
J.hud.state = "idle"; J.hud.render()
n0 = len(calls("task")); talk.pressed()
check("the island says Listening the moment the key goes down", pill._shown and "Listening" in words(), words())
talk.released()
ran = [c for c in calls("task")[n0:] if c[0].endswith("/voice-command")]
check("press starts recording, release sends it", [c[1] for c in ran] == ["start", "stop"], str(ran))
# here the recorder never ran (no microphone on this machine): the island must not be left saying "Listening…"
check("when nothing could be recorded, the island says so instead of staying on Listening", "couldn't record" in words() and "Listening" not in words(), words())
hud("idle")
# a quick tap: the keys are up again before `voice-command start` has come back
MOCK.hold = "voice-command start"
n0 = len(calls("task")); talk.pressed(); talk.released()
ran = [c[1] for c in calls("task")[n0:] if c[0].endswith("/voice-command")]
check("a quick tap: stop is not sent ahead of a start that is still getting going", ran == ["start"], str(ran))
MOCK.hold = None; MOCK.release()
ran = [c[1] for c in calls("task")[n0:] if c[0].endswith("/voice-command")]
check("...it follows the moment start has come back, so no recording is left running", ran == ["start", "stop"], str(ran))
hud("idle")
# ...and when start never comes back at all, stop is sent anyway after three seconds (once)
MOCK.hold = "voice-command start"
n0 = len(calls("task")); talk.pressed(); talk.released()
[t for t in MOCK.timers.values() if isinstance(t.after, int) and not isinstance(t.after, bool) and t.after == 3 and t._stop is not True][-1].fn()
ran = [c[1] for c in calls("task")[n0:] if c[0].endswith("/voice-command")]
check("a start that never comes back doesn't hold stop back for good", ran == ["start", "stop"], str(ran))
MOCK.hold = None; MOCK.release()
ran = [c[1] for c in calls("task")[n0:] if c[0].endswith("/voice-command")]
check("...and when it does come back late, stop is not sent a second time", ran == ["start", "stop"], str(ran))
hud("idle")
keys = {b["name"]: b["keys"] for b in d["bound"]}
check("the keys are written the Mac way", keys == {"talk": "⌃⌥V", "prompt": "⌃⌥H", "look": "⌃⌥L", "tray": "⌃⌥N", "stop": "⌃⌥.", "mute": "⌃⌥⇧M", "privacy": "⌃⌥⇧P"}, str(keys))
spoken = {b["name"]: b["spoken"] for b in d["bound"]}
check("...and can be read out", spoken["talk"] == "Control-Option-V" and spoken["stop"] == "Control-Option-Period" and spoken["mute"] == "Control-Option-Shift-M", str(spoken))
RECT = {"left", "right", "up", "down", "u", "i", "j", "k", "d", "f", "g", "e", "t", "c", "return", "delete"}
ours = [h.key for h in MOCK.hotkeys.values() if from_lua(h.mods) == ["ctrl", "alt"]]
check("none of them is a key Rectangle or Magnet uses", not (set(ours) & RECT), str(ours))
shown = from_lua(K.shown("talk"))
check("shown() gives the key caps for the set-up window", shown == {"signs": ["⌃", "⌥", "V"], "text": "⌃⌥V", "spoken": "Control-Option-V"}, str(shown))


def rebind(**cfg):
    """Set the keys again with other settings (what a reload after editing mac.lua does)."""
    for k, v in cfg.items():
        if k == "keys":
            for name, spec in v.items():
                J.cfg["keys"][name] = to_lua(spec) if isinstance(spec, (dict, list)) else spec
        else:
            J.cfg[k] = to_lua(v) if isinstance(v, (dict, list)) else v
    lua.execute('local K = require("jarvis").keys; K.bound = {}; K.skipped = {}; K.holdTap = nil; K.holdName = nil')
    K.start()
    return cli("keys")["result"]


MOCK.userHotkeys = to_lua([{"idx": "⌃⌥H", "msg": "⌃⌥H"}])
d = rebind()
skipped = {x["name"]: x["why"] for x in d["skipped"]}
check("a key your own Hammerspoon setup uses is left alone, and listed", "prompt" in skipped and "Your own Hammerspoon setup already uses ⌃⌥H" in skipped["prompt"] and K.shown("prompt") is None, str(d["skipped"]))
MOCK.userHotkeys = to_lua([{"idx": "✧H", "msg": "✧H"}])
d = rebind(keys={"prompt": {"mods": ["cmd", "ctrl", "alt", "shift"], "key": "h"}})
skipped = {x["name"]: x["why"] for x in d["skipped"]}
check("...also when it is a Hyper key (all four modifiers: Hammerspoon lists those as ✧)", "Your own Hammerspoon" in skipped.get("prompt", ""), str(d))
MOCK.userHotkeys = to_lua([{"idx": "⌃⌥H", "msg": "⌃⌥H"}])
d = rebind(keys={"prompt": {"mods": ["ctrl", "alt"], "key": 4}})
skipped = {x["name"]: x["why"] for x in d["skipped"]}
check("...and when the settings give the key as a number (4 is H)", "Your own Hammerspoon setup already uses ⌃⌥H" in skipped.get("prompt", ""), str(d))
MOCK.userHotkeys = to_lua([])
MOCK.apps["com.knollsoft.Rectangle"] = "/Applications/Rectangle.app"
d = rebind(keys={"prompt": "j"})
shared = {b["name"]: b["shared"] for b in d["bound"]}
check("a key you chose that Rectangle also uses is set, with a warning", shared.get("prompt") == "Rectangle" and shared.get("talk") is None, str(shared))
MOCK.apps["com.knollsoft.Rectangle"] = None
d = rebind(keys={"prompt": "h", "chat": "taken"})
why = {x["name"]: x["why"] for x in d["skipped"]}
check("a key macOS keeps for itself is left alone, with where to look", "macOS already uses" in why.get("chat", "") and "Keyboard Shortcuts" in why.get("chat", ""), str(why))
d = rebind(keys={"chat": "busy"})
why = {x["name"]: x["why"] for x in d["skipped"]}
check("a key that can't be set for another reason says so", "Another app already uses" in why.get("chat", "") and "Edit Settings." in why.get("chat", ""), str(why))
d = rebind(keys={"chat": "nokey"})
why = {x["name"]: x["why"] for x in d["skipped"]}
check("a key name Hammerspoon doesn't know (a typing mistake in the settings) is explained", "isn't a key name Jarvis knows" in why.get("chat", ""), str(why))
check("every reason is a sentence that says what to do, with no menu name ending in dots", all(w[:1] in '"AYm' and "…" not in w.replace("Set Up Jarvis…", "") for w in why.values()), str(why))
J.cfg["keys"]["chat"] = False
d = rebind(holdKey="rightalt")
check("holdKey sets up the one-key talk", K.holdTap is not None and d["hold"] == "rightalt" and K.holdName == "Right Option")
tap = K.holdTap.fn


RIGHT_OPT, LEFT_OPT = 0x40, 0x20   # the keyboard's per-side bits (mock_hs.lua rawFlagMasks)


class Ev:
    """A key event: kind 12 = a modifier went down or up, 10 = a key went down; raw = which modifiers are down now."""
    def __init__(self, kind, code=0, raw=0): self.kind, self.code, self.raw = kind, code, raw
    def getType(self, *a): return self.kind
    def getKeyCode(self, *a): return self.code
    def getFlags(self, *a): return to_lua({"alt": bool(self.raw & (RIGHT_OPT | LEFT_OPT)), "ctrl": bool(self.raw & 0x2000)})
    def rawFlags(self, *a): return self.raw


def arm_timer():
    ts = [t for t in MOCK.timers.values() if isinstance(t.after, float) and abs(t.after - 0.22) < 0.001 and t._stop is not True]
    return ts[-1] if ts else None


n0 = len(calls("task")); tap(Ev(12, 61, RIGHT_OPT))
check("holding Right Option doesn't start the microphone at once", not [c for c in calls("task")[n0:] if c[0].endswith("/voice-command")] and arm_timer() is not None)
tap(Ev(10, 14))   # Option-E: typing an accent
check("...and typing a letter with it (Option-E) never does", K.holdArm is None and not [c for c in calls("task")[n0:] if c[0].endswith("/voice-command")])
tap(Ev(12, 61)); tap(Ev(12, 61, RIGHT_OPT)); arm_timer().fn(); tap(Ev(12, 61))
ran = [c[1] for c in calls("task")[n0:] if c[0].endswith("/voice-command")]
check("held on its own for a moment: talk, and let go to send", ran == ["start", "stop"], str(ran))
n0 = len(calls("task"))
tap(Ev(12, 58, LEFT_OPT)); tap(Ev(12, 61, LEFT_OPT | RIGHT_OPT)); arm_timer().fn(); tap(Ev(12, 61, LEFT_OPT))
ran = [c[1] for c in calls("task")[n0:] if c[0].endswith("/voice-command")]
check("letting go of Right Option stops it even while Left Option is still down", ran == ["start", "stop"], str(ran))
tap(Ev(12, 58))
hud("idle")
d = rebind(holdKey="capslock")
check("a holdKey Jarvis doesn't know is listed, not silently ignored", any(x["name"] == "hold" and "can't be the hold key" in x["why"] for x in d["skipped"]), str(d["skipped"]))
rebind(holdKey=False)

# push-to-talk (⌃⌥V) key release detection: Carbon drop recovery and self-healing
rebind()
talk_hk = [h for h in MOCK.hotkeys if getattr(h, "key", None) == "v"][-1]
n0 = len(calls("task"))
talk_hk.pressed()
check("talk keydown starts voice-command and arms eventtap", any(c[0].endswith("/voice-command") and c[1] == "start" for c in calls("task")[n0:]) and K.talkTap is not None)
K.talkTap.fn(Ev(12, 59, 0))
ran = [c[1] for c in calls("task")[n0:] if c[0].endswith("/voice-command")]
check("releasing modifiers triggers talkStop even if Carbon dropped releasedfn", ran == ["start", "stop"] and K.talkTap is None, str(ran))
hud("idle")

n0 = len(calls("task"))
talk_hk.pressed()
talk_hk.released()
ran = [c[1] for c in calls("task")[n0:] if c[0].endswith("/voice-command")]
check("standard key release triggers talkStop cleanly", ran == ["start", "stop"] and K.talkTap is None, str(ran))
hud("idle")

n0 = len(calls("task"))
talk_hk.pressed()
talk_hk.pressed()
ran = [c[1] for c in calls("task")[n0:] if c[0].endswith("/voice-command")]
check("duplicate press while talking self-heals and stops previous recording", ran == ["start", "stop"], str(ran))
hud("idle")

print("Lua: menu bar")
menu = from_lua(J.menubar.menu())
titles = [m.get("title", "") for m in menu]
def all_titles(items):
    out = []
    for m in items:
        out.append(m.get("title", ""))
        if isinstance(m.get("menu"), list):
            out += all_titles(m["menu"])
    return out


def submenu(items, title):
    return [m for m in items if m.get("title") == title][0]["menu"]


every = all_titles(menu)
check("the menu builds, with what Jarvis is doing on top", len(menu) > 15 and titles[0].startswith("Jarvis is "), str(titles[:3]))
for want in ("Needs You…", "Type to Jarvis…", "Open Jarvis", "Sessions", "Agents", "Jobs", "Routines", "Focus", "Voice Replies", "Pause Jarvis",
             "Stop Talking", "Stop Everything Now…", "Set Up Jarvis…", "Settings", "Your First 10 Minutes", "Jarvis Guide", "Check Jarvis",
             "Where Was I?", "Look at This Window", "Morning Brief", "Day Wrap", "This Mac", "About Jarvis", "Quit Jarvis"):
    check(f"menu has: {want}", any(t.startswith(want) for t in every))
check("the top level is short: the day's things fold into Today, the two ways to stop into Stop, help into Help",
      [t for t in titles if t != "-"][1:] == ["Needs You…", "Type to Jarvis…", "Open Jarvis", "Sessions", "Agents", "Jobs", "Routines", "Today",
       "Pause Jarvis", "Voice Replies", "Wake Word (“Hey Jarvis”, Experimental)", "Task Nudges", "Stop", "This Mac", "Set Up Jarvis…", "Settings", "Help",
       "About Jarvis", "Quit Jarvis"], str(titles))
check("...Today has Focus, Where Was I?, Look at This Window, Morning Brief and Day Wrap",
      [m["title"] for m in submenu(menu, "Today") if m["title"] != "-"] == ["Focus", "Where Was I?", "Look at This Window", "Morning Brief", "Day Wrap"])
check("...Stop says the difference in the names", [m["title"] for m in submenu(menu, "Stop")] == ["Stop Talking", "Stop Everything Now…"])
check("an item that asks nothing more before it acts has no dots after its name", "Check Jarvis" in every and "Check Jarvis…" not in every)
check("the status line reads plainly: one space either side of a dot", "  " not in titles[0] and "(" not in titles[0], titles[0])
check("without the Jarvis Chat app the item doesn't promise it (it opens Jarvis in a terminal window)", "Open Jarvis" in titles and "Open Jarvis Chat" not in titles, str(titles[:6]))
app = os.path.join(HOME, "Applications", "Jarvis Chat.app", "Contents")
os.makedirs(app, exist_ok=True); open(os.path.join(app, "Info.plist"), "w").write("<plist/>\n")
with_app = [m.get("title", "") for m in from_lua(J.menubar.menu())]
check("...and with the app built it says Open Jarvis Chat", "Open Jarvis Chat" in with_app and "Open Jarvis" not in with_app)
shutil.rmtree(os.path.join(HOME, "Applications"))
check("every entry is something to click, a submenu, a note or a line",
      all(m.get("title") == "-" or callable(m.get("fn")) or m.get("menu") or m.get("disabled") for m in menu))
check("no emoji anywhere in the menu", all(plain_mac_text(t) for t in every), str([t for t in every if not plain_mac_text(t)]))
settings = [m for m in menu if m.get("title") == "Settings"][0]["menu"]
short = [m for m in settings if m.get("title") == "Keyboard Shortcuts"][0]["menu"]
check("Settings lists the keys as they are set", any(m["title"].startswith("⌃⌥V") and "Hold to talk" in m["title"] for m in short), str([m["title"] for m in short]))
check("...and has the way to change them", any(m["title"] == "Edit Settings" for m in submenu(settings, "Advanced")) and any(m["title"] == "Change the Keys in Settings" for m in short))


def shortcut_rows():
    s = [m for m in from_lua(J.menubar.menu()) if m.get("title") == "Settings"][0]["menu"]
    return [m for m in s if m.get("title") == "Keyboard Shortcuts"][0]["menu"]


rebind(keys={"chat": "taken"})
rows = shortcut_rows(); names = [m["title"] for m in rows]
at = names.index("Open Jarvis Chat: no key") if "Open Jarvis Chat: no key" in names else -1
check("a key that couldn't be set is listed, with the reason on a row of its own beneath it",
      at >= 0 and rows[at + 1].get("indent") == 1 and rows[at + 1]["title"].startswith("macOS already uses") and rows[at + 1].get("disabled") is True, str(names))
J.cfg["keys"]["chat"] = False
rebind(holdKey="rightalt")
check("a hold key that works is listed the way the other keys are", any(m["title"] == "Right Option   Hold to talk" for m in shortcut_rows()), str([m["title"] for m in shortcut_rows()]))
rebind(holdKey=False)
check("...and not listed at all when there is none", not any("Hold to talk" in m["title"] and "⌃" not in m["title"] for m in shortcut_rows()))
# the wake word and hand gestures need a download the installer doesn't make: switching one on without it says so
fakebin = os.path.join(HOME, ".cache", "jarvis-lua-check-bin")
os.makedirs(fakebin, exist_ok=True)
with open(os.path.join(fakebin, "jarvis-ctl"), "w") as f:
    f.write('#!/bin/sh\n[ "$1" = status ] && echo \'{"voice": true, "wake": false, "gestures": false, "nudges": true}\'\nexit 0\n')
os.chmod(os.path.join(fakebin, "jarvis-ctl"), 0o755)
realbin = J.bin; J.bin = fakebin + "/"
wake = [m for m in from_lua(J.menubar.menu()) if m.get("title", "").startswith("Wake Word")][0]
check("the wake word is marked as an experiment, like hand gestures", "Experimental" in wake["title"], wake["title"])
hud("idle"); wake["fn"]()
[t for t in MOCK.timers.values() if isinstance(t.after, int) and not isinstance(t.after, bool) and t.after == 2 and t._stop is not True][-1].fn()
check("switching on the wake word before its download says what is missing and what to run", "didn't start" in words() and "jarvis-kit setup-wake" in words(), words())
J.bin = realbin
shutil.rmtree(fakebin)
check("macOS can remember where you dragged the icon in the menu bar", MOCK.menubar.autosave == "jarvis")
icon = [c for c in MOCK.menubar._calls.values() if c[1] == "setIcon"]
check("the menu bar icon is a template image (macOS tints it for light and dark)", len(icon) >= 1 and icon[-1][3] is True and icon[-1][2] is not None)
titles_set = [c[2] for c in MOCK.menubar._calls.values() if c[1] == "setTitle"]
check("with nothing waiting, the menu bar shows just the icon", titles_set[-1] == "", str(titles_set[-3:]))
n_icons = len(icon)
J.menubar.setCount(3)
icon = [c for c in MOCK.menubar._calls.values() if c[1] == "setIcon"]
titles_set = [c[2] for c in MOCK.menubar._calls.values() if c[1] == "setTitle"]
dotted = [c for c in MOCK.canvases.values() if c._frame.w == 22 and c._frame.h == 22][-1]
check("something waiting: a dot is cut into the icon (still one template image), and no number beside it, so it never changes width",
      len(icon) == n_icons + 1 and icon[-1][3] is True and titles_set[-1] == "" and dotted[5] is not None and dotted[4].compositeRule == "clear")
waiting_menu = [m.get("title", "") for m in from_lua(J.menubar.menu())]
check("...and the menu says how many, under the status line", waiting_menu[1] == "3 things need you", str(waiting_menu[:3]))
J.menubar.setCount(0)

print("Lua: Needs-you tray")
os.makedirs(os.path.join(ST, "needs"), exist_ok=True)
json.dump({"_since": 0}, open(os.path.join(ST, "needs/seen.json"), "w"))
subprocess.run([os.path.join(HOME, ".local/bin/jarvis-needs"), "add", "--kind", "decision", "--title", "Price the Team plan at 40 or 45?",
                "--detail", "The pricing agent stopped: your call."], capture_output=True)
J.tray.refresh()
check("the tray reads jarvis-needs", J.tray.count == 1 and J.tray["items"][1].kind == "decision", f"count={J.tray.count}")
check("...and the island and menu bar show the count", J.hud.needs == 1 and J.menubar.count == 1)
titles_set = [c[2] for c in MOCK.menubar._calls.values() if c[1] == "setTitle"]
check("...the menu bar as a dot cut into the icon, with no number beside it", titles_set[-1] == "" and J.menubar.dotted is True, str(titles_set[-3:]))
J.tray.toggle()
html = MOCK.webview._html if MOCK.webview else ""
check("the panel opens with the item in it", J.tray.shown and "Price the Team plan" in (html or "") and "/*DATA*/" not in (html or ""))
data = json.loads(J.tray.data())
check("the panel floats like a menu, over full-screen apps too, and isn't pinned above everything",
      MOCK.webview._level == 101 and "fullScreenAuxiliary" in (from_lua(MOCK.webview._behaviorAsLabels) or []), str(MOCK.webview._level))
check("the panel is told how this Mac looks (dark, contrast, motion)", data["dark"] is True and data["contrast"] is False and data["still"] is False and data["maxh"] > 300, str({k: v for k, v in data.items() if k != "items"}))
subprocess.run([os.path.join(HOME, ".local/bin/jarvis-needs"), "add", "--kind", "decision", "--title", "Second thing"], capture_output=True)
J.tray.refresh()
js = [c[2] for c in MOCK.webview._calls.values() if c[1] == "evaluateJavaScript"]
check("a change while it's open updates the page in place", len(js) >= 1 and js[-1].startswith("update(") and "Second thing" in js[-1])
item_id = [i.id for i in J.tray["items"].values() if lupa.lua_type(i) == "table" and "Price the Team" in i.title][0]
MOCK.usercontent.fn(to_lua({"body": {"act": item_id, "key": "dismiss"}}))
check("a button in the panel runs jarvis-needs act, and the item goes", J.tray.count == 1, f"count={J.tray.count}")
other = J.tray["items"][1].id
MOCK.usercontent.fn(to_lua({"body": {"act": other, "key": "dismiss"}}))
J.tray.hide()
# the plain chooser (tray.webview = false): a pull request still says its repo, number and checks under its title
prs = os.path.join(ST, "needs/prs.json")
json.dump([{"url": "https://github.example/acme/site/pull/41", "repo": "acme-site", "number": 41, "title": "Fix the VAT total on invoices", "checks": "failing"}], open(prs, "w"))
J.cfg.tray.webview = False
J.tray.toggle()
pr_choice = [c for c in (from_lua(MOCK.chooser._choices) or []) if str(c.get("id", "")).startswith("pr:")] if MOCK.chooser else []
check("the plain chooser shows a pull request with its repo, number and checks", len(pr_choice) == 1 and pr_choice[0]["text"] == "Fix the VAT total on invoices"
      and pr_choice[0]["subText"].startswith("acme-site #41 · checks: failing"), str(pr_choice))
older = to_lua({"kind": "pr", "title": "Fix the footer", "detail": "", "repo": "acme-site", "number": 42, "checks": "passing"})
check("...and builds that line itself from a list that has only the fields", J.tray.subline(older) == "acme-site #42 · checks: passing", str(J.tray.subline(older)))
J.cfg.tray.webview = True
os.remove(prs)
J.tray.refresh()

print("Lua: notifications with buttons")
nid = J.notify.send(to_lua({"id": 77, "title": "Focus over", "body": "How did it go?", "timeout": 0,
                            "actions": [{"key": "done", "label": "Done"}, {"key": "again", "label": "Another 25 min"}]}))
note = list(MOCK.notes.values())[-1]
check("buttons become the notification's actions", note.attrs.actionButtonTitle == "Done" and from_lua(note.attrs.additionalActions) == ["Another 25 min"])
check("...with the other answers one click away, not behind click-and-hold", note.attrs.alwaysShowAdditionalActions is True)
note.kind = 4; note.chosen = "Another 25 min"; note.fn(note)
res = os.path.join(ST, "notify/77.result")
check("clicking one writes its key for the waiting script", os.path.exists(res) and open(res).read() == "again")
J.notify.send(to_lua({"id": 78, "title": "Jarvis: the inbox triage report is ready to read now", "body": "x " * 200, "app": "Inbox agent"}))
note = list(MOCK.notes.values())[-1]
check("a banner's title says what happened in 40 characters or fewer, without \"Jarvis:\" in front", len(note.attrs.title) <= 40
      and note.attrs.title.startswith("The inbox triage") and note.attrs.title.endswith("…"), note.attrs.title)
check("...its body is two lines at most, and the agent is the subtitle", len(note.attrs.informativeText) <= 121 and note.attrs.subTitle == "Inbox agent")
J.notify.send(to_lua({"id": 79, "title": "Report ready: Inbox triage", "body": "Three need a reply.", "app": "Inbox agent"}))
check("one banner per agent: the next one from the same agent takes the last one's place", note._withdraw is True and list(MOCK.notes.values())[-1].attrs.title == "Report ready: Inbox triage")
n0 = len(MOCK.notes); J.hud.flash("Saved the draft.", 4)
J.notify.send(to_lua({"id": 80, "title": "Saved the draft.", "body": ""}))
check("nothing is sent about what the island is already saying", len(MOCK.notes) == n0)

print("Lua: the set-up window")
W = J.welcome
opener = [t for t in MOCK.timers.values() if isinstance(t.after, float) and t.after == 1.5 and t._stop is not True]
check("first run: the set-up window is due to open by itself", W.opener is not None and len(opener) == 1)
opener[0].fn()
check("once it has been shown, closing it any way you like counts: it doesn't come back at every login", os.path.exists(os.path.join(ST, "welcomed")))
view = MOCK.webview
html = view._html or ""
check("it opens as a normal window titled Jarvis", W.view is not None and view._windowTitle == "Jarvis" and "Welcome to Jarvis" in html and "/*DATA*/" not in html)
state = json.loads(W.state and lua.eval('require("jarvis").util.json(require("jarvis").welcome.state())'))
check("it knows your name and the keys as they are set", state["name"] == "Sam" and state["keys"]["talk"]["signs"] == ["⌃", "⌥", "V"] and state["keys"]["stop"]["text"] == "⌃⌥.", str(state["keys"]))
check("it shows what macOS has and hasn't allowed", state["permissions"]["accessibility"] is True and state["permissions"]["microphone"] is False)
check("it asks the kit what only a script can tell (Claude, speech model, voice)", state["claude"] in ("ok", "signed-out", "missing") and isinstance(state["stt"], bool) and state["voice"] in ("mac", "kokoro"), str({k: state[k] for k in ("claude", "stt", "voice")}))
MOCK.usercontent.fn(to_lua({"body": {"ask": "microphone"}}))
check("Allow… brings up macOS's own question first", list(MOCK.asked.values()) == ["microphone"] and len(MOCK.opened) == 0, str(list(MOCK.asked.values())))
MOCK.usercontent.fn(to_lua({"body": {"ask": "microphone"}}))
check("...and the next click opens the right page of System Settings", list(MOCK.opened.values()) == ["x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"], str(list(MOCK.opened.values())))
check("what macOS has been asked is remembered for later sessions (it only ever asks once)", json.load(open(os.path.join(ST, "welcome-asked.json"))).get("microphone") is True)
MOCK.perm.microphone = True
js0 = len([c for c in view._calls.values() if c[1] == "evaluateJavaScript"])
[t for t in MOCK.timers.values() if isinstance(t.every, int) and t.every == 2][-1].fn()
js = [c[2] for c in view._calls.values() if c[1] == "evaluateJavaScript"]
check("the tick appears by itself once macOS allows it", len(js) > js0 and '"microphone":true' in js[-1], js[-1][:200] if js else "")
state = json.loads(lua.eval('require("jarvis").util.json(require("jarvis").welcome.state())'))
check("...and what is allowed no longer counts as asked", state["asked"]["microphone"] is False, str(state["asked"]))
ready = lambda: len([c for c in calls("task") if c[0].endswith("/jarvis-mac") and c[1] == "ready"])
n0 = ready(); view._wcb("focusChange", view, True)
check("coming back to the window (from Terminal or the browser) looks again whether Claude is signed in", ready() == n0 + 1)
n0 = ready(); view._wcb("focusChange", view, False)
check("...leaving it does not", ready() == n0)
n0 = len(calls("task"))
MOCK.usercontent.fn(to_lua({"body": {"run": "claude-login"}}))
ran = [c for c in calls("task")[n0:] if c[0].endswith("/jarvis-term")]
check("Sign In opens Claude's own sign-in in a terminal window, and the window keeps looking for the tick",
      len(ran) == 1 and ran[0][1] == "run" and str(ran[0][4]).endswith("/jarvis-claude-login") and W.watch is not None, str(ran))
n0 = len(calls("task"))
MOCK.usercontent.fn(to_lua({"body": {"open": "guide"}}))
ran = [c for c in calls("task")[n0:] if c[0].endswith("/jarvis")]
check("What to Say First opens the day-one page, not the install guide", len(ran) == 1 and ran[0][1] == "tips", str(ran))
MOCK.usercontent.fn(to_lua({"body": {"try": "tray"}}))
check("Try it: Open shows the Needs-you tray", J.tray.shown)
J.tray.hide()
MOCK.usercontent.fn(to_lua({"body": {"done": True}}))
check("Done closes it and it doesn't come back by itself", W.view is None and os.path.exists(os.path.join(ST, "welcomed")))
r = cli("welcome")
check("jarvis-mac welcome opens it again", r["ok"] and W.view is not None, str(r))
W.close()
check("a callback your own Hammerspoon setup had for Accessibility changes keeps working", callable(lua.eval("hs.accessibilityStateCallback")))
# a later session (Hammerspoon has been restarted): what was asked before is still known
due = lambda: [t for t in MOCK.timers.values() if isinstance(t.after, float) and t.after == 1.5 and t._stop is not True]
MOCK.perm.microphone = False
json.dump({"microphone": True}, open(os.path.join(ST, "welcome-asked.json"), "w"))
n0 = len(due()); W.start()
check("later sessions: the window doesn't open by itself again", len(due()) == n0 and W.view is None)
open(os.path.join(ST, "welcome-again"), "w").write("1\n")
W.start()
check("after the restart Jarvis made for Accessibility it comes back, once", len(due()) == n0 + 1 and not os.path.exists(os.path.join(ST, "welcome-again")))
due()[-1].fn()
asked0, opened0 = len(list(MOCK.asked.values())), len(list(MOCK.opened.values()))
MOCK.usercontent.fn(to_lua({"body": {"ask": "microphone"}}))
check("a permission macOS was asked for in an earlier session goes straight to System Settings (asking again would do nothing)",
      len(list(MOCK.asked.values())) == asked0 and len(list(MOCK.opened.values())) == opened0 + 1 and list(MOCK.opened.values())[-1].endswith("Privacy_Microphone"))
W.close(); MOCK.perm.microphone = True
# without Accessibility Hammerspoon opens its own Preferences window at launch: Jarvis closes it when it opens its own
MOCK.perm.accessibility = False
n0, c0 = len(due()), len(calls("closePreferences")); W.start()
check("without Accessibility the window is due again", len(due()) == n0 + 1)
due()[-1].fn()
check("...and Hammerspoon's own Preferences window is closed: one window with an Accessibility button is enough", W.view is not None and len(calls("closePreferences")) == c0 + 1)
W.close(); MOCK.perm.accessibility = True; W.start()

print("Lua: where real Hammerspoon is stricter than a kind mock")
n_tasks = len(calls("task"))
check("every kit script is started with its output in files, never Hammerspoon's pipes", MOCK.wrapped == n_tasks and n_tasks > 10, f"{MOCK.wrapped} of {n_tasks}")
hold = os.path.join(HOME, ".local/bin/hold-test")
open(hold, "w").write("#!/bin/sh\n# leaves something running that keeps its output open, like the recorder\nsleep 3 &\necho started\n")
os.chmod(hold, 0o755)
got = {}
lua.globals().PY_GOT = lambda code, out, err: got.update(code=code, out=out)
t0 = time.time()
lua.execute('require("jarvis").util.run("hold-test", {}, function(code, out, err) PY_GOT(code, out, err) end)')
took = time.time() - t0
check("a script that leaves the recorder running doesn't hold Hammerspoon (hold-to-talk would freeze)", took < 1.5 and got.get("out", "").strip() == "started" and got.get("code") == 0, f"{took:.1f} s, {got}")
os.remove(hold)
check("clip never cuts a letter in half", lua.eval('require("jarvis").util.clip("déjà vu", 5)') == "déj…" and lua.eval('require("jarvis").util.clip("short", 9)') == "short")
check("Accessibility questions to an app that isn't answering time out after 2 s", MOCK.axTimeout == 2)
n_all = MOCK.axAll or 0
cli("ui")
check("a window's controls are read one answer per control, not ten", (MOCK.axAll or 0) > n_all)
MOCK.slowAX = 2
r = cli("ui")
check("a window too slow to list says truncated, after about 3 s, instead of holding Hammerspoon", r["ok"] and r["result"].get("truncated") is True, str(r)[:200])
MOCK.slowAX = None; MOCK.clockSkew = 0
clicks0 = len(calls("leftClick"))
MOCK.ax.send.actionResult = False
r = cli("press", "Send")
check("press: sent but not confirmed (a dialog opened) says so, and doesn't click again", r["ok"] and r["result"]["confirmed"] is False and r["result"]["how"] == "accessibility" and len(calls("leftClick")) == clicks0, str(r))
MOCK.ax.send.actionResult = "none"
r = cli("press", "Send")
check("press: when it can't be sent at all, a real click", r["ok"] and r["result"]["how"] == "click" and len(calls("leftClick")) == clicks0 + 1, str(r))
MOCK.ax.send.actionResult = None
strokes0 = len(calls("keyStrokes"))
MOCK.ax.to.refuses = to_lua(["AXValue", "AXFocused"]); MOCK.ax.to.attrs.AXFocused = None
r = cli("set", "To", "dana@example.com")
check("set: a field that refuses the text and doesn't have the keyboard is an error, not Select All in your document", not r["ok"] and "doesn't have the keyboard" in r["error"] and len(calls("keyStrokes")) == strokes0, str(r))
MOCK.ax.to.refuses = to_lua(["AXValue"])
r = cli("set", "To", "dana@example.com")
check("set: when the field does have the keyboard, the text is typed", r["ok"] and r["result"]["how"] == "typed" and ["dana@example.com"] in calls("keyStrokes"), str(r))
MOCK.ax.to.refuses = None
lua.execute('local M = require("mock_hs"); table.insert(M.running, 1, M.app("Xcode", "com.apple.dt.Xcode", 601)); table.insert(M.running, M.app("Code", "com.microsoft.VSCode", 602))')
r = cli("quit", "Code")
check("quit Code quits Code, not Xcode", r["ok"] and ["Code"] in calls("kill") and ["Xcode"] not in calls("kill"), str(r))
check("a window's title is not an app (\"running Invoices\")", cli("running", "Invoices")["result"] is False)
r = cli("quit", "o")
check("part of a name that fits several apps quits none", not r["ok"] and len(calls("kill")) == 1, str(r))
check("an app can be named by its bundle id", cli("hide", "com.apple.Notes")["ok"] and ["Notes"] in calls("hide"))
check("quit without a name is refused (never the app in front by accident)", not cli("quit")["ok"])
lua.execute('local M = require("mock_hs"); table.remove(M.running, 1); table.remove(M.running)')
MOCK.perm.screenRecording = False
r = cli("screenshot", os.path.join(HOME, "nope.png"))
check("no Screen Recording: Jarvis says so (macOS would quietly hand over the wallpaper)", not r["ok"] and "Screen Recording" in r["error"] and "screenRecording" in list(MOCK.asked.values()) and not os.path.exists(os.path.join(HOME, "nope.png")), str(r))
MOCK.perm.screenRecording = True
cli("screenshot", os.path.join(HOME, "shot.jpg"))
saves = calls("saveToFile")
check("screenshots are saved pixel for pixel, in the format the file name says", saves[-1][1] is True and saves[-1][2] == "JPEG" and saves[0][2] == "PNG", str(saves))
n0 = len(calls("mouseEvent")); cli("click", "10", "10", "double")
states = [c[3] for c in calls("mouseEvent")[n0:]]
check("a double-click is sent as a double-click (click 1 down/up, click 2 down/up)", states == [1, 1, 2, 2], str(states))
vol = MOCK.volume; MOCK.volume = None
r = cli("volume", "30")
check("a screen or speaker whose volume the Mac can't set is an error, not \"volume 0\"", not r["ok"] and "can't set the volume" in r["error"], str(r))
MOCK.volume = vol
page = os.path.join(HOME, "Q3 notes #2 — draft 100%.html"); open(page, "w").write("<p>hi</p>")
r = cli("reader", page, "Notes")
view = MOCK.webview
check("the reading window is an ordinary window: in front now, not pinned above everything", r["ok"] and view._level == "normal" and view._focused is True and view._shadow is True, f"level={view._level}")
url = [c[2] for c in view._calls.values() if c[1] == "url"][-1]
check("its address is escaped properly (#, %, spaces, accents)", url.endswith("/Q3%20notes%20%232%20%E2%80%94%20draft%20100%25.html"), url)
watcher = [w for w in MOCK.watchers.values() if w.path == HOME]
check("it follows the page by watching its folder (the page is replaced, not rewritten)", len(watcher) == 1)
check("the set-up window was an ordinary window too", all(v._level in ("normal", 101) for v in MOCK.webviews.values()), str([v._level for v in MOCK.webviews.values()]))
cb = lua.eval("hs.accessibilityStateCallback")
MOCK.perm.accessibility = False; cb()
check("losing Accessibility doesn't restart anything", not calls("relaunch"))
cb()                              # macOS says "something changed" a moment before the answer does
MOCK.perm.accessibility = True
[t for t in MOCK.timers.values() if isinstance(t.after, int) and not isinstance(t.after, bool) and t.after == 2 and t._stop is not True][-1].fn()
restart = [t for t in MOCK.timers.values() if isinstance(t.after, float) and t.after == 1.5 and t._stop is not True]
check("when you allow Accessibility (even if macOS answers a moment late), Jarvis gets ready to restart Hammerspoon", len(restart) >= 1 and not calls("relaunch"))
J.welcome.busy = "setup-stt"; restart[-1].fn()
check("...but not in the middle of a download, which the restart would stop", not calls("relaunch"))
J.welcome.busy = None
[t for t in MOCK.timers.values() if isinstance(t.after, int) and not isinstance(t.after, bool) and t.after == 3 and t._stop is not True][-1].fn()
check("...and restarts it itself once that is done (macOS needs the restart before keys can be watched)", len(calls("relaunch")) == 1)
check("Open at Login is switched on once, the first time", os.path.exists(os.path.join(ST, "autolaunch-set")))

print("Lua: watching the Mac")
MOCK.caffeinate.fn(1)
check("locking the screen sets the locked flag", os.path.exists(os.path.join(ST, "locked")))
check("...which jarvis-locked reads", subprocess.run([os.path.join(HOME, ".local/bin/jarvis-locked")]).returncode == 0)
MOCK.caffeinate.fn(2)
check("unlocking clears it", not os.path.exists(os.path.join(ST, "locked")))


def after3():
    [t for t in MOCK.timers.values() if isinstance(t.after, int) and t.after == 3][-1].fn()


MOCK.caffeinate.fn(5); locked_asleep = os.path.exists(os.path.join(ST, "locked"))
MOCK.caffeinate.fn(6); after3()
check("lid closed, then opened with no password asked: not left \"locked\" for the rest of the day", locked_asleep and not os.path.exists(os.path.join(ST, "locked")))
MOCK.caffeinate.fn(3); MOCK.session.CGSSessionScreenIsLocked = True
MOCK.caffeinate.fn(4); after3()
check("the screen saver ending at the lock screen is still locked", os.path.exists(os.path.join(ST, "locked")))
MOCK.session.CGSSessionScreenIsLocked = None; MOCK.caffeinate.fn(2)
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
check("the microphone is watched as it happens, not only every 20 s", MOCK.mic.watching is True and MOCK.mic.fn is not None)
MOCK.mic.fn(MOCK.mic, "gone")
check("an app using the microphone sets the mic flag at once (meeting guard)", os.path.exists(os.path.join(ST, "mic-in-use")))
MOCK.micInUse = False; tick()
check("...and the call ending clears it", not os.path.exists(os.path.join(ST, "mic-in-use")))

print("Lua: type to Jarvis")
J.prompt.toggle()
check("the box opens", MOCK.chooser is not None and MOCK.chooser._show)

print("Lua: short messages")
n0 = len(MOCK.alerts)
lua.execute('require("jarvis").util.say("Saved.", 3)')
check("a short message goes to the island, not a big box mid-screen", "Saved." in words() and len(MOCK.alerts) == n0, words())
J.cfg.hud.island = False
lua.execute('require("jarvis").util.say("Saved again.", 3)')
check("without the island it is a small banner at the top of the screen", len(MOCK.alerts) == n0 + 1 and MOCK.alertStyles[len(MOCK.alerts)].atScreenEdge == 1 and MOCK.alertStyles[len(MOCK.alerts)].textSize <= 16)
J.cfg.hud.island = True

print(f"RESULT: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
