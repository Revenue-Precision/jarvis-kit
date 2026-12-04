#!/usr/bin/env python3
"""Check every Hammerspoon call in Jarvis's Lua against Hammerspoon's own documented API.

Jarvis for Mac is written and tested off a Mac, against a mock of Hammerspoon. A mock can't tell you that a function
doesn't exist. This reads the API straight from a checkout of Hammerspoon's source (its doc comments are the API
reference) and checks:

  names     every hs.x.y the Lua mentions is a documented function, constant or module; every obj:method( is a
            documented method of some Hammerspoon object
  shapes    (with a pretend-Mac HOME) the tables the Lua really builds when it runs under the mock: canvas element
            attributes, menu item keys, notification attributes

  hs_api_check.py <hammerspoon source> [<HOME of a pretend-Mac install>]
  git clone --depth 1 https://github.com/Hammerspoon/hammerspoon   gets the source (about 75 MB; nothing is built or run)

Exit 0 when everything is known, 1 when something isn't (each with file:line), 2 on a usage error. It checks names and
shapes, not meaning: argument order, units and what a call returns still need reading the docs it points to."""
import os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
KIT = os.path.dirname(os.path.dirname(HERE))
LUA_DIR = os.path.join(KIT, "modules/mac/home/.hammerspoon/jarvis")
KINDS = ("Function", "Method", "Constructor", "Constant", "Field", "Variable", "Deprecated")
# methods that belong to Lua itself (strings, files, tables), not to Hammerspoon objects
LUA_METHODS = set("gsub sub find match gmatch lower upper format rep byte len reverse read write close lines seek "
                  "setvbuf flush".split())


def load_api(src):
    """{name: {kind, sig, file, line, doc}} for every documented hs.* item, from the /// and --- comment blocks."""
    api, modules = {}, set()
    roots = [os.path.join(src, "extensions"), os.path.join(src, "Hammerspoon")]
    head = re.compile(r"^\s*(///|---)\s?(hs(?:\.[A-Za-z_]\w*)*(?:[.:][A-Za-z_]\w*)?)(.*)$")
    for root in roots:
        for d, _, files in os.walk(root):
            for f in files:
                if not f.endswith((".m", ".lua", ".h", ".mm")):
                    continue
                path = os.path.join(d, f)
                try:
                    lines = open(path, encoding="utf-8", errors="replace").read().split("\n")
                except OSError:
                    continue
                for i, line in enumerate(lines[:-1]):
                    m = head.match(line)
                    if not m:
                        continue
                    nxt = lines[i + 1].strip()
                    kind = nxt[3:].strip() if nxt.startswith(m.group(1)) else ""
                    if kind == "" and re.match(r"^\s*(///|---)\s*===\s*hs[\w.]*\s*===", line):
                        continue
                    if kind not in KINDS:
                        continue
                    name = m.group(2)
                    doc, j = [], i + 2
                    while j < len(lines) and lines[j].lstrip().startswith(m.group(1)) and j < i + 400:
                        doc.append(lines[j].lstrip()[3:]); j += 1
                    api.setdefault(name, {"kind": kind, "sig": m.group(3).strip(), "file": os.path.relpath(path, src),
                                          "line": i + 1, "doc": "\n".join(doc)})
                # module headers:  --- === hs.window.filter ===
                for line in lines:
                    mm = re.match(r"^\s*(///|---)\s*===\s*(hs[\w.]*)\s*===", line)
                    if mm:
                        modules.add(mm.group(2))
    ext = os.path.join(src, "extensions")
    if os.path.isdir(ext):
        for name in os.listdir(ext):
            if os.path.isdir(os.path.join(ext, name)) and not name.startswith("_"):
                modules.add("hs." + name)
    for name in api:   # hs.eventtap.event.newSystemKeyEvent → modules hs.eventtap, hs.eventtap.event
        base = re.split(r"[:]", name)[0]
        parts = base.split(".")
        for k in range(2, len(parts)):
            modules.add(".".join(parts[:k]))
    modules.add("hs")
    return api, modules


def strip_lua(text):
    """The Lua with comments and string contents blanked (same length, same line numbers)."""
    out, i, n = [], 0, len(text)
    while i < n:
        c = text[i]
        if text.startswith("--[[", i):
            j = text.find("]]", i); j = n if j < 0 else j + 2
            out.append("".join(ch if ch == "\n" else " " for ch in text[i:j])); i = j
        elif text.startswith("--", i):
            j = text.find("\n", i); j = n if j < 0 else j
            out.append(" " * (j - i)); i = j
        elif text.startswith("[[", i):
            j = text.find("]]", i); j = n if j < 0 else j + 2
            out.append("".join(ch if ch == "\n" else " " for ch in text[i:j])); i = j
        elif c in "\"'":
            j = i + 1
            while j < n and text[j] != c:
                j += 2 if text[j] == "\\" else 1
            out.append(c + " " * max(0, j - i - 1) + (c if j < n else "")); i = j + 1
        else:
            out.append(c); i += 1
    return "".join(out)


def check_names(api, modules):
    methods = {}
    for name in api:
        if ":" in name:
            mod, meth = name.split(":")
            methods.setdefault(meth, set()).add(mod)
    problems, seen_ok = [], set()
    for f in sorted(os.listdir(LUA_DIR)):
        if not f.endswith(".lua"):
            continue
        raw = open(os.path.join(LUA_DIR, f), encoding="utf-8").read()
        code = strip_lua(raw)
        for m in re.finditer(r"(?<![\w.])hs((?:\.[A-Za-z_]\w*)+)", code):
            path = "hs" + m.group(1)
            line = code.count("\n", 0, m.start()) + 1
            parts = path.split(".")
            ok = False
            for k in range(len(parts), 1, -1):
                prefix, rest = ".".join(parts[:k]), parts[k:]
                e = api.get(prefix)
                if e and not rest:
                    ok = True; break
                if e and e["kind"] in ("Constant", "Field", "Variable"):
                    # a member of a documented table (hs.canvas.windowLevels.overlay): its name should be in the docs,
                    # or the table is documented as built at run time
                    member = rest[0]
                    ok = bool(re.search(r"\b" + re.escape(member) + r"\b", e["doc"] + e["sig"])) or len(e["doc"]) < 5
                    if not ok:
                        problems.append((f, line, path, f"{prefix} is documented, but its docs don't mention '{member}' ({e['file']}:{e['line']})"))
                        ok = None   # reported; neither "fine" nor "unknown name"
                    break
                if prefix in modules and not rest:
                    ok = True; break
                if prefix in modules and rest:
                    break   # hs.module.something that isn't documented
            if ok:
                seen_ok.add(path)
            elif ok is False:
                problems.append((f, line, path, "not a documented Hammerspoon function, constant or module"))
        for m in re.finditer(r":([A-Za-z_]\w*)\s*\(", code):
            meth = m.group(1)
            if meth in LUA_METHODS or meth in methods:
                continue
            line = code.count("\n", 0, m.start()) + 1
            problems.append((f, line, ":" + meth + "()", "no Hammerspoon object documents a method with this name"))
    return problems, seen_ok, methods


def doc_keys(api, name, pattern):
    e = api.get(name)
    return set(re.findall(pattern, e["doc"], re.M)) if e else set()


def check_shapes(api, home):
    """Run the Lua under the mock and compare the tables it builds with the documented keys."""
    sys.path.insert(0, HERE)
    try:
        import luaenv
    except ImportError:
        return [("(shapes)", 0, "lupa", "the lupa Python package isn't installed: shapes not checked")], 0
    import json, time
    env = luaenv.boot(home)
    if env.J is None:
        return [("(shapes)", 0, "load", "the Lua didn't load under the mock: " + env.error)], 0
    J, MOCK, problems, checked = env.J, env.MOCK, [], 0
    # hs.canvas.attributes documents the element types first, then (after a marker sentence) every attribute
    cdoc = api.get("hs.canvas.attributes", {}).get("doc", "")
    head, _, tail = cdoc.partition("The following is a list of all valid attributes")
    types = set(re.findall(r"^\s{3}\* `(\w+)`", head, re.M))
    canvas_keys = set(re.findall(r"^\s{3}\* `(\w+)`", tail, re.M))
    if canvas_keys:
        canvas_keys.add("type")
    st = os.path.join(home, ".local/state/jarvis"); os.makedirs(st, exist_ok=True)

    def hud(state, text=""):
        json.dump({"state": state, "text": text, "ts": time.time()}, open(os.path.join(st, "hud.json"), "w"))
        J.hud.readState()
    for mode in ("island", "overlay", "theme"):
        J.hud.reload(mode)
        for state in ("listening", "thinking", "speaking", "idle"):
            hud(state, "hello")
    J.hud.setNeeds(2); J.hud.reload("island"); hud("idle"); J.hud.setNeeds(0)
    if J.cursor is not None:
        J.cursor.flash(100, 100)
    if canvas_keys:
        for c in MOCK.canvases.values():
            i = 1
            while c[i] is not None:
                el = c[i]
                for k in el.keys():
                    checked += 1
                    if isinstance(k, str) and k not in canvas_keys:
                        problems.append(("(canvas element)", 0, k, f"not a documented hs.canvas element attribute (type {el['type']})"))
                if types and el["type"] not in types:
                    problems.append(("(canvas element)", 0, str(el["type"]), "not a documented hs.canvas element type"))
                i += 1
    else:
        problems.append(("(shapes)", 0, "hs.canvas.attributes", "couldn't find the attribute list in the source"))
    menu_keys = doc_keys(api, "hs.menubar:setMenu", r"^\s+\* `(\w+)`")
    if menu_keys and J.menubar is not None:
        def walk(items):
            n = 0
            for it in items.values():
                for k in it.keys():
                    n += 1
                    if k not in menu_keys:
                        problems.append(("menubar.lua", 0, str(k), "not a documented key of an hs.menubar menu item"))
                if it["menu"] is not None and env.lupa.lua_type(it["menu"]) == "table":
                    n += walk(it["menu"])
            return n
        checked += walk(J.menubar.menu())
    note_keys = doc_keys(api, "hs.notify.new", r"^\s+\* (?:`)?(\w+)(?:`)?\s+-")
    if J.notify is not None:
        J.notify.send(env.to_lua({"id": 9, "title": "t", "body": "b", "timeout": 0,
                                  "actions": [{"key": "a", "label": "A"}, {"key": "b", "label": "B"}]}))
        attrs = list(MOCK.notes.values())[-1].attrs
        known = note_keys | {a.split(":")[1] for a in api if a.startswith("hs.notify:")}
        for k in attrs.keys():
            checked += 1
            if known and k not in known:
                problems.append(("notify.lua", 0, str(k), "not a documented hs.notify attribute"))
    return problems, checked


def main(a):
    if not a or a[0] in ("-h", "--help"):
        print(__doc__); return 2
    src = os.path.abspath(a[0])
    if not os.path.isdir(os.path.join(src, "extensions")):
        print(f"{src} doesn't look like the Hammerspoon source (no extensions/ folder)"); return 2
    api, modules = load_api(src)
    if len(api) < 500:
        print(f"only {len(api)} documented items found in {src}: is the checkout complete?"); return 2
    problems, ok, methods = check_names(api, modules)
    checked = 0
    if len(a) > 1:
        more, checked = check_shapes(api, os.path.abspath(a[1]))
        problems += more
    print(f"Hammerspoon API: {len(api)} documented items in {len(modules)} modules; "
          f"{len(ok)} distinct hs.* names used by Jarvis are documented" + (f"; {checked} table keys checked" if checked else ""))
    if "--list" in a:
        for name in sorted(ok):
            e = api.get(name)
            print(f"  ok   {name:<46} {(e['file'] + ':' + str(e['line'])) if e else '(module or table member)'}")
    seen = set()
    for f, line, what, why in problems:
        key = (f, what, why)
        if key in seen:
            continue
        seen.add(key)
        print(f"  CHECK {f}:{line}  {what}  — {why}")
    print("RESULT: " + ("all names and shapes are documented" if not problems else f"{len(seen)} thing(s) to check"))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
