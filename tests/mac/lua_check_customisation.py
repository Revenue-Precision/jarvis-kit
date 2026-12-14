#!/usr/bin/env python3
"""Customisation checks for Jarvis for Mac, under the mock Hammerspoon (like lua_check.py):
mac.lua read through loadConfig (keys replaced whole, modifiers checked, unknown names reported), your own keys
(commands = ...), your own Lua (mac.d/*.lua), and `jarvis-mac setting` (mac-settings.json, mac.lua wins, live apply).

  lua_check_customisation.py <HOME of a pretend-Mac install>

Each case writes the settings files, boots Jarvis afresh and looks at what it did. Prints PASS/FAIL lines and exits 1
on any failure."""
import base64, hashlib, json, os, shutil, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import luaenv
except ImportError:
    print("SKIP lua: the lupa package isn't installed (pip install lupa)"); sys.exit(0)

HOME = os.path.abspath(sys.argv[1])
os.environ["JARVIS_MOCK_LISTDIRS"] = "1"   # the mock lists folders for real (mac.d)
CFG = os.path.join(HOME, ".config/jarvis")
MACLUA = os.path.join(CFG, "mac.lua")
SETTINGS = os.path.join(CFG, "mac-settings.json")
MACD = os.path.join(CFG, "mac.d")
TEMPLATE = open(MACLUA).read()   # the file a new install gets
passed = failed = 0


def check(name, ok, detail=""):
    global passed, failed
    if ok:
        passed += 1; print(f"  PASS {name}")
    else:
        failed += 1; print(f"  FAIL {name}" + (f"  ({detail})" if detail else ""))


class Boot:
    """Jarvis loaded afresh with these settings files: mac.lua text (None = the template), mac-settings.json, mac.d."""
    def __init__(self, maclua=None, settings=None, macd=None):
        open(MACLUA, "w").write(TEMPLATE if maclua is None else maclua)
        if settings is None:
            if os.path.exists(SETTINGS): os.remove(SETTINGS)
        elif settings is not False:
            open(SETTINGS, "w").write(settings if isinstance(settings, str) else json.dumps(settings))
        shutil.rmtree(MACD, ignore_errors=True)
        if macd:
            os.makedirs(MACD)
            for name, text in macd.items(): open(os.path.join(MACD, name), "w").write(text)
        self.env = luaenv.boot(HOME)
        self.J, self.MOCK, self.lua = self.env.J, self.env.MOCK, self.env.lua
        self.ok = self.J is not None

    def errors(self):
        return [str(e) for e in (self.env.from_lua(self.J.errors) or [])]

    def cli(self, verb, *args, caller=None):
        body = {"verb": verb, "args": list(args)}
        if caller: body["caller"] = caller
        return json.loads(self.J.api.cli(base64.b64encode(json.dumps(body).encode()).decode()))

    def keys(self):
        return self.cli("keys")["result"]

    def bound(self):
        return {b["name"]: b["keys"] for b in self.keys()["bound"]}

    def skipped(self):
        return {s["name"]: s["why"] for s in self.keys()["skipped"]}

    def hotkey(self, key):
        hs = [h for h in self.MOCK.hotkeys.values() if h.key == key and "delete" not in [c[1] for c in h._calls.values()]]
        return hs[-1] if hs else None

    def calls(self, name):
        return [self.env.from_lua(c.args) for c in self.MOCK.calls.values() if c.name == name]

    def fire(self, seconds):
        for t in list(self.MOCK.timers.values()):
            a = t.after
            if isinstance(a, (int, float)) and not isinstance(a, bool) and abs(float(a) - seconds) < 0.001 and t._stop is not True:
                t.fn()


def setting(b, *args):
    r = b.cli("setting", *args)
    return r.get("result") if r["ok"] else "ERROR: " + r.get("error", "")


def saved():
    try:
        return json.load(open(SETTINGS))
    except (OSError, ValueError):
        return None


print("Customisation: mac.lua through loadConfig")
b = Boot()
check("the new mac.lua loads with no errors, and the settings part is there", b.ok and b.errors() == [] and bool(b.J.loaded["settings"]), str(b.errors()))
b = Boot('return { keys = { mute = { key = "u" } } }')
check("a key written as { key = \"u\" } replaces the default whole: mute is ⌃⌥U, not ⌃⌥⇧U", b.bound().get("mute") == "⌃⌥U", str(b.bound()))
b = Boot('return { mod = { "ctrl", "opt" } }')
h = b.hotkey("v")
check("mod = { \"ctrl\", \"opt\" } binds ⌃⌥ for real (opt becomes alt, which Hammerspoon knows)", h is not None and b.env.from_lua(h.mods) == ["ctrl", "alt"] and b.bound().get("talk") == "⌃⌥V", str(h and b.env.from_lua(h.mods)))
b = Boot('return { mod = { "hyper" } }')
sk = b.skipped()
check("a modifier Hammerspoon doesn't know binds nothing (never a bare letter) and says why",
      b.hotkey("v") is None and "talk" in sk and "\"hyper\" isn't a modifier" in sk["talk"] and not b.bound(), str(sk))
b = Boot('return { mod = { "ctlr", "alt" } }')
check("...a typing mistake in a modifier too", b.hotkey("v") is None and "\"ctlr\" isn't a modifier" in b.skipped().get("talk", ""), str(b.skipped()))
b = Boot('return { keys = { talk = { mods = {}, key = "v" }, prompt = { mods = {}, key = "f5" } } }')
sk = b.skipped()
check("a letter with no modifier is refused (it would swallow typing)", "talk" in sk and "on its own" in sk["talk"] and b.hotkey("v") is None, str(sk))
check("...while f5 alone is fine", b.bound().get("prompt") == "F5", str(b.bound()))
b = Boot('return { mod = {}, windows = true }')
check("window snapping with no modifier is refused too (bare arrows)", not [n for n in b.bound() if n.startswith("window-")] and "window-left" in b.skipped(), str(b.keys()))
b = Boot('return { windows = true, mod = { "control", "option" } }')
check("window snapping uses the modifier as Hammerspoon writes it", b.bound().get("window-left") == "⌃⌥←" and b.env.from_lua(b.hotkey("left").mods) == ["ctrl", "alt"], str(b.bound()))

b = Boot('return { ghostCursr = false, windws = true, keys = { tlak = "x" }, hud = { width = "wide", glow = true }, ghostCursor = "no" }')
errs = b.errors()
def has(s): return any(s in e for e in errs)
check("an unknown name is reported, with a guess", has("'ghostCursr' isn't a setting Jarvis knows (did you mean ghostCursor?)") and has("'windws'"), str(errs))
check("an unknown key name is reported", has("keys.tlak isn't one of Jarvis's keys (did you mean talk?)"), str(errs))
check("a value of the wrong kind is reported, and Jarvis keeps its own (the island width stays a number)",
      has("hud.width should be a number") and b.J.cfg.hud.width == 460 and has("ghostCursor should be true or false") and b.J.cfg.ghostCursor is True, str(errs))
check("...a name under hud that doesn't exist too", has("hud.glow isn't a setting"), str(errs))
check("every one of them says it is mac.lua's", errs and all(e.startswith("mac.lua") for e in errs), str(errs))
check("the parts all still load", all(bool(b.J.loaded[p]) for p in ("keys", "hud", "menubar", "settings")))
note = b.J.hud.note
said_line = (note.text if note else "") + " ".join(str(a) for a in b.MOCK.alerts.values())
check("the warning line says it is your settings, not a broken Jarvis", "Your Jarvis settings have a mistake" in said_line and "didn't load" not in said_line, said_line)
b = Boot('return { keys = { talk = "v" ')
check("a mac.lua that isn't valid Lua is reported and Jarvis carries on with its own settings",
      any(e.startswith("mac.lua:") for e in b.errors()) and b.bound().get("talk") == "⌃⌥V", str(b.errors()))
b = Boot('local x = 1')
check("a mac.lua that returns nothing is explained", any("should end with return" in e for e in b.errors()), str(b.errors()))

print("Customisation: your own keys (commands)")
marker = os.path.join(HOME, "command-ran")
if os.path.exists(marker): os.remove(marker)
b = Boot('return { commands = { { key = "k", run = "echo ran > %s", label = "Test command" }, { key = "j" }, '
         '{ mods = {}, key = "q", run = "true" }, { mods = { "cmd", "shift" }, key = "y", run = "true" } } }' % marker)
bd, sk = b.bound(), b.skipped()
check("a command key is set and listed with its label", bd.get("command-1") == "⌃⌥K" and any(x["label"] == "Test command" for x in b.keys()["bound"]), str(b.keys()))
check("...with exact modifiers too", bd.get("command-4") == "⇧⌘Y", str(bd))
check("a command with nothing to run is skipped, with why", "command-2" in sk and "something to run" in sk["command-2"], str(sk))
check("a command on a bare letter is refused like the other keys", "command-3" in sk and "on its own" in sk["command-3"], str(sk))
hk = b.hotkey("k")
hk.pressed()
check("pressing it runs the command with /bin/sh", os.path.exists(marker) and ["/bin/sh", "-c", f"echo ran > {marker}"] in b.calls("task"), str(b.calls("task")[-2:]))
check("listed by K.list for the menu", any(x.name == "command-1" for x in b.J["keys"].list().values()))

print("Customisation: your own Lua (mac.d)")
b = Boot(macd={"20-hello.lua": 'require("jarvis").api.add("hello", function(who) return "hi " .. (who or "there") end, "hello: says hi")\n',
               "10-broken.lua": 'this is not lua\n', ".hidden.lua": 'error("hidden files are not loaded")\n', "notes.txt": "x"})
check("a mac.d file can add a jarvis-mac verb", b.cli("hello", "Sam") == {"ok": True, "result": "hi Sam"}, str(b.cli("hello", "Sam")))
check("a broken mac.d file is listed with the load errors, the others still load", any(e.startswith("mac.d/10-broken.lua") for e in b.errors()) and len(b.errors()) == 1, str(b.errors()))
check("they load in name order, after Jarvis's own parts", b.env.from_lua(b.J.mine) == ["20-hello.lua"], str(b.env.from_lua(b.J.mine)))
r = b.cli("help")
check("help lists the new verb", "hello" in r["result"], str(r))
b = Boot(macd={"x.lua": 'require("jarvis").api.add("ping", function() return "mine" end)\n'})
check("a mac.d file can't replace one of Jarvis's own verbs", b.cli("ping")["result"] == "pong" and any("mac.d/x.lua" in e for e in b.errors()), str(b.errors()))

print("Customisation: jarvis-mac setting")
b = Boot()
lst = setting(b, "list")
names = {x["name"]: x for x in lst} if isinstance(lst, list) else {}
check("setting list names every setting, with value, default, where from and what it does",
      {"keys.talk", "hud.chips", "hud.island", "holdKey", "windows", "ghostCursor", "voice", "focus.minutes", "focus.music", "saver", "timeline"} <= set(names)
      and names["hud.chips"]["value"] is True and names["hud.chips"]["from"] == "default" and names["keys.talk"]["shown"] == "⌃⌥V" and names["hud.chips"]["what"], str(lst)[:300])
check("setting get", setting(b, "get", "hud.chips") is True and setting(b, "get", "keys.talk") == "⌃⌥V")
before_sha = hashlib.sha256(open(MACLUA, "rb").read()).hexdigest()
r = setting(b, "set", "hud.chips", "off")
check("set hud.chips off: said in a sentence, applied at once, kept in mac-settings.json", r == "Island Details is off now." and b.J.cfg.hud.chips is False and saved() == {"hud.chips": False}, str(r))
check("...and mac.lua is never written", hashlib.sha256(open(MACLUA, "rb").read()).hexdigest() == before_sha)
check("...no reload was needed", not b.calls("reload"))
b = Boot(settings=False)
check("after a reload it is still off, and comes from your settings", b.J.cfg.hud.chips is False and {x["name"]: x for x in setting(b, "list")}["hud.chips"]["from"] == "settings")
r = setting(b, "reset", "hud.chips")
check("reset puts Jarvis's own value back", b.J.cfg.hud.chips is True and saved() == {} and "on now" in r, str(r))
check("bad values are refused with what is allowed", "on or off" in setting(b, "set", "hud.chips", "maybe") and "300 to 1200" in setting(b, "set", "hud.width", "wide")
      and "no setting called" in setting(b, "set", "hud.chipz", "off") and saved() == {})

talk = b.hotkey("v")
r = setting(b, "set", "keys.talk", "f5")
check("set keys.talk f5: the new key is set at once, the old one let go", b.bound().get("talk") == "F5" and b.hotkey("f5") is not None and "delete" in [c[1] for c in talk._calls.values()] and r == "Hold to talk is F5 now.", str(r))
check("...the new key still talks (press and release)", b.hotkey("f5").pressed is not None and b.hotkey("f5").released is not None)
check("...the other keys are still there", b.bound().get("prompt") == "⌃⌥H" and b.bound().get("mute") == "⌃⌥⇧M", str(b.bound()))
r = setting(b, "set", "keys.talk", "h")
check("a key another Jarvis key has is refused, and nothing changes", "already Type to Jarvis" in r and b.bound().get("talk") == "F5" and saved() == {"keys.talk": {"mods": [], "key": "f5"}}, str(r))
r = setting(b, "set", "keys.talk", "ctrl+alt+taken")
check("a key macOS keeps is refused, and the old key stays", "macOS already uses" in r and b.bound().get("talk") == "F5" and saved() == {"keys.talk": {"mods": [], "key": "f5"}}, str(r))
r = setting(b, "set", "keys.talk", "hyper+j")
check("a modifier that doesn't exist is refused", "isn't a modifier" in r, r)
r = setting(b, "set", "keys.talk", "nokey")
check("a key name that doesn't exist is refused", "isn't a key name" in r, r)
r = setting(b, "set", "keys.talk", "cmd+shift+space")
check("cmd+shift+space is exactly that", b.bound().get("talk") == "⇧⌘Space" and saved()["keys.talk"] == {"mods": ["shift", "cmd"], "key": "space"}, str(b.bound()))
setting(b, "set", "keys.chat", "o")
check("keys.chat o: the Jarvis modifier + O, a key that was off before", b.bound().get("chat") == "⌃⌥O", str(b.bound()))
setting(b, "set", "keys.chat", "off")
check("...and off takes it away again", "chat" not in b.bound())
setting(b, "reset", "all")
check("reset all: everything back, the file empty", saved() == {} and b.bound().get("talk") == "⌃⌥V", str(saved()))
r = setting(b, "set", "holdKey", "rightalt")
check("holdKey rightalt sets up the one-key talk at once", b.J["keys"].holdName == "Right Option" and "Right Option" not in str(b.skipped()), str(r))
check("...a hold key that doesn't exist is refused", "rightalt (Right Option)" in setting(b, "set", "holdKey", "capslock"))
setting(b, "set", "holdKey", "off")
r = setting(b, "set", "windows", "on")
check("windows on: the snapping keys come at once", b.bound().get("window-left") == "⌃⌥←", str(b.bound()))
setting(b, "reset", "windows")

hud = b.J.hud
hud.show("listening")
was = hud.visible is True
r = setting(b, "set", "hud.island", "off")
check("hud.island off hides the island at once", was and hud.visible is not True and b.J.cfg.hud.island is False, str(r))
check("...the picture and the canvas that takes its clicks (left behind, it would go on taking them unseen)", hud.pill._shown is False and hud.hit._shown is False)
check("...and Jarvis's short lines go to a banner instead", hud.flash("Muted.", 3) is False)
setting(b, "reset", "hud.island")
r = setting(b, "set", "timeline", "off")
b.fire(0.5)
check("a setting that needs a restart says so, and Jarvis reloads", "restarting" in r and b.calls("reload"), str(r))
setting(b, "reset", "timeline")

r = setting(b, "set", "voice", "daniel")
vf = os.path.join(HOME, ".config/say/mac-voice")
check("voice Daniel: checked against the Mac's voices, written for say", r.startswith("Jarvis speaks with Daniel") and open(vf).read() == "Daniel\n", r)
check("...a voice with a space in its name works", setting(b, "set", "voice", "Bad News").startswith("Jarvis speaks with Bad News"))
r = setting(b, "set", "voice", "Nobody")
check("...a voice this Mac doesn't have is refused, and the file keeps the old one", "no voice called Nobody" in r and open(vf).read() == "Bad News\n", r)
check("setting voices lists them", setting(b, "voices") == ["Bad News", "Daniel", "Samantha"], str(setting(b, "voices")))
setting(b, "reset", "voice")
check("...reset goes back to the Mac's own voice", not os.path.exists(vf))
r = setting(b, "set", "focus.minutes", "45")
check("focus.minutes 45 is kept for jarvis-focus", saved() == {"focus.minutes": 45} and setting(b, "get", "focus.minutes") == 45, str(saved()))
check("...outside 5 to 240 is refused", "5 to 240" in setting(b, "set", "focus.minutes", "500"))
setting(b, "set", "focus.music", "rain", "sounds")
check("focus.music takes several words", saved().get("focus.music") == "rain sounds", str(saved()))
setting(b, "reset", "all")
check("the short form works: setting hud.chips / setting hud.chips off", setting(b, "hud.chips") is True and setting(b, "hud.chips", "off") == "Island Details is off now.")
setting(b, "reset", "all")
log = open(os.path.join(HOME, ".local/state/jarvis/logs/settings.log")).read()
check("every change is logged, with who asked", "person set hud.chips false" in log, log[-200:])
b.cli("setting", "set", "hud.chips", "off", caller="voice")
log = open(os.path.join(HOME, ".local/state/jarvis/logs/settings.log")).read()
check("...including the voice's", "voice set hud.chips false" in log)
setting(b, "reset", "all")

b = Boot('return { hud = { chips = true }, keys = { talk = "j" } }')
before_sha = hashlib.sha256(open(MACLUA, "rb").read()).hexdigest()
r = setting(b, "set", "hud.chips", "off")
check("a setting mac.lua sets is refused, with where to change it, and nothing is written",
      "set in your own settings file" in r and b.J.cfg.hud.chips is True and saved() is None and hashlib.sha256(open(MACLUA, "rb").read()).hexdigest() == before_sha, r)
check("...a key mac.lua sets too", "set in your own settings file" in setting(b, "set", "keys.talk", "f5"))
check("...while one it doesn't set can still be changed", setting(b, "set", "hud.island", "off") == "Island is off now.")
lst = {x["name"]: x for x in setting(b, "list")}
check("setting list says where each value comes from", lst["hud.chips"]["from"] == "mac.lua" and lst["keys.talk"]["shown"] == "⌃⌥J" and lst["hud.island"]["from"] == "settings", str({k: lst[k]["from"] for k in ("hud.chips", "keys.talk", "hud.island")}))
b = Boot('return { hud = { chips = false } }', settings={"hud.chips": True, "hud.width": 700})
check("mac-settings.json is laid under mac.lua: mac.lua wins, the rest still applies", b.J.cfg.hud.chips is False and b.J.cfg.hud.width == 700)
b = Boot(settings={"hud.width": "wide", "keys.talk": {"mods": ["hyper"], "key": "v"}})
check("a hand-edited mac-settings.json with a wrong value is reported and left out", any(e.startswith("mac-settings.json: hud.width") for e in b.errors()) and b.J.cfg.hud.width == 460, str(b.errors()))
check("...and a bad modifier in it binds nothing, with why", b.hotkey("v") is None and "isn't a modifier" in b.skipped().get("talk", ""), str(b.skipped()))
b = Boot(settings="{not json")
check("a mac-settings.json that isn't JSON is reported, Jarvis carries on", any("mac-settings.json couldn't be read" in e for e in b.errors()) and b.bound().get("talk") == "⌃⌥V", str(b.errors()))

print("Customisation: persona rules by voice")
b = Boot()
PERSONA = os.path.join(CFG, "persona.md")
orig = open(PERSONA).read()
r = b.cli("persona", "add", "always", "answer", "in", "one", "sentence")
text = open(PERSONA).read()
lines = text.rstrip("\n").split("\n")
check("persona add puts the rule under ## Rules", r["ok"] and "- always answer in one sentence" in lines and lines.index("- always answer in one sentence") > lines.index("## Rules"), str(r))
check("...and persona show lists it", b.cli("persona", "show")["result"] == ["always answer in one sentence"], str(b.cli("persona", "show")))
r2 = b.cli("persona", "add", "call me Captain")
check("...a second rule goes after the first", open(PERSONA).read().rstrip("\n").endswith("- always answer in one sentence\n- call me Captain"), open(PERSONA).read()[-120:])
check("a rule with an e-mail address, a comment or a line break is refused, and nothing is written",
      not b.cli("persona", "add", "mail sam@example.com")["ok"] and not b.cli("persona", "add", "<!-- x")["ok"] and not b.cli("persona", "add", "a\nb")["ok"] and "sam@example.com" not in open(PERSONA).read())
b.cli("persona", "undo")
check("persona undo takes the last rule back", "call me Captain" not in open(PERSONA).read() and "- always answer in one sentence" in open(PERSONA).read())
open(PERSONA, "w").write(orig)

open(MACLUA, "w").write(TEMPLATE)
for f in (SETTINGS,):
    if os.path.exists(f): os.remove(f)
shutil.rmtree(MACD, ignore_errors=True)
print(f"RESULT: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
