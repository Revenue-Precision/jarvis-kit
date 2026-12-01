#!/usr/bin/env python3
"""Orchestration checks of Jarvis's Hammerspoon Lua (the Needs-you tray) under the mock `hs` (see lua_check.py).

  lua_check_orchestration.py <HOME of a pretend-Mac install>

A Claude Code permission request (jarvis-permission-hook) shows in the tray with what will run and its buttons; the
tray watches the folder those requests are written to, so one shows up at once; Deny from the tray answers it; a
stopped job offers Try Again."""
import json, os, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import luaenv
except ImportError:
    print("SKIP lua: the lupa package isn't installed (pip install lupa)"); sys.exit(0)

HOME = os.path.abspath(sys.argv[1])
ST = os.path.join(HOME, ".local/state/jarvis")
passed = failed = 0


def check(name, ok, detail=""):
    global passed, failed
    if ok:
        passed += 1; print(f"  PASS {name}")
    else:
        failed += 1; print(f"  FAIL {name}" + (f"  ({detail})" if detail else ""))


print("Lua (orchestration): load")
env = luaenv.boot(HOME)
lupa, MOCK, J, err, to_lua, from_lua = env.lupa, env.MOCK, env.J, env.error, env.to_lua, env.from_lua
check("~/.hammerspoon/jarvis loads", J is not None, err)
if J is None:
    print(f"RESULT: {passed} passed, {failed} failed"); sys.exit(1)


def calls(name):
    return [from_lua(c.args) for c in MOCK.calls.values() if c.name == name]


print("Lua (orchestration): permissions in the tray")
watched = [w.path for w in MOCK.watchers.values() if lupa.lua_type(w) == "table" and w.path]
check("the tray watches the permission requests' folder, so a new one shows at once",
      any(str(p).rstrip("/").endswith("permissions") for p in watched), str(watched))
os.makedirs(os.path.join(ST, "permissions"), exist_ok=True)
os.makedirs(os.path.join(ST, "needs"), exist_ok=True)
json.dump({"_since": 0}, open(os.path.join(ST, "needs/seen.json"), "w"))
now = int(time.time())
req = {"id": f"{now}-1", "kind": "session", "session": "sess-lua", "title": "Billing agent", "cwd": "/tmp/acme-site",
       "folder": "acme-site", "tool": "Bash", "what": "npm test", "detail": "{}", "ts": now, "expires": now + 60,
       "pid": os.getpid(), "claude": 0}
json.dump(req, open(os.path.join(ST, f"permissions/{req['id']}.json"), "w"))
J.tray.refresh()
items = [i for i in (from_lua(J.tray["items"]) or []) if isinstance(i, dict)]
perm = next((i for i in items if i.get("kind") == "permission"), None)
check("a permission request is in the tray, first, with who asks and exactly what will run",
      perm is not None and items[0] is perm and perm["title"] == "Billing agent wants to use Bash" and perm["detail"] == "npm test", str(items[:1]))
check("...with Allow Once, Deny and Open Session", perm is not None and [a["label"] for a in perm["actions"]] == ["Allow Once", "Deny", "Open Session"])
check("...and it counts on the island and the menu bar", J.tray.count >= 1 and J.hud.needs == J.tray.count)
J.tray.toggle()
html = MOCK.webview._html if MOCK.webview else ""
check("the panel shows it", J.tray.shown and "npm test" in (html or "") and "wants to use Bash" in (html or ""))
MOCK.usercontent.fn(to_lua({"body": {"act": perm["id"] if perm else "", "key": "deny"}}))
ans = os.path.join(ST, f"permissions/{req['id']}.answer")
check("Deny in the panel answers the request (the hook passes it to Claude Code)",
      os.path.exists(ans) and open(ans).read().strip() == "deny")
acted = [c for c in calls("task") if "act" in c and perm and perm["id"] in c]
check("...through jarvis-needs act, so the tray itself decides nothing", bool(acted) and acted[-1][-1] == "deny", str(acted[-1:]))
J.tray.hide()
for f in os.listdir(os.path.join(ST, "permissions")):
    os.unlink(os.path.join(ST, "permissions", f))

print("Lua (orchestration): stopped jobs")
jd = os.path.join(HOME, ".local/share/jarvis/jobs/1201-090000-7")
os.makedirs(jd, exist_ok=True)
json.dump({"id": "1201-090000-7", "task": "Research standing desks", "status": "stopped", "spoken": "Stopped by hand.",
           "source": "voice", "pid": 999999}, open(os.path.join(jd, "job.json"), "w"))
J.tray.refresh()
items = [i for i in (from_lua(J.tray["items"]) or []) if isinstance(i, dict)]
job = next((i for i in items if i.get("id") == "job:1201-090000-7"), None)
check("a stopped job is in the tray as stopped, with Try Again as its main button",
      job is not None and job.get("status") == "stopped" and job["actions"][0]["label"] == "Try Again" and job["actions"][0].get("primary") is True, str(job))
MOCK.usercontent.fn(to_lua({"body": {"act": "job:1201-090000-7", "key": "dismiss"}}))

print(f"RESULT: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
