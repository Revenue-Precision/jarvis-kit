#!/usr/bin/env python3
"""jarvis-kit helpers, called by install.sh and bin/jarvis-kit (no third-party modules).

  kitlib.py env-get   ENVFILE KEY                       print one value ($HOME expanded)
  kitlib.py env-write OUT KEY=VALUE...                  write kit.env (validates values). An existing file is edited in
                                                        place: changed keys rewritten, new keys added at the end, every
                                                        other line (comments, blank lines, other keys) kept
  kitlib.py render    ENVFILE SRC DST                   fill @@VAR@@ placeholders from kit.env (+ @@HOME@@)
  kitlib.py placeholders FILE...                        list the @@VAR@@ names used
  kitlib.py binds-scan HYPRDIR FRAGMENT...              TSV of clashes: key, ours, theirs, kind(bind|rebind)
  kitlib.py binds-compose DECISIONS FRAGMENT...         the combined jarvis-kit.lua on stdout
"""
import json, os, re, shutil, subprocess, sys

VAR = re.compile(r"@@([A-Z][A-Z0-9_]*)@@")
BIND = re.compile(r'^(\s*)o\.(bind|rebind|bind_hold)\(\s*"([^"]+)"\s*,\s*"([^"]*)"')
MODS = {"SHIFT": 1, "CAPS": 2, "CTRL": 4, "CONTROL": 4, "ALT": 8, "MOD2": 16, "MOD3": 32,
        "SUPER": 64, "WIN": 64, "LOGO": 64, "MOD4": 64, "MOD5": 128}
BAD_VALUE = re.compile(r'["\\`]|\$\(')


def read_env(path):
    env = {}
    try:
        for line in open(path, encoding="utf-8"):
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, v = line.split("=", 1)
                env[k.strip()] = v.strip().strip('"').strip("'")
    except OSError:
        pass
    return env


def expand(v):
    return os.path.expandvars(os.path.expanduser(v))


def render(envfile, src, dst):
    env = {k: expand(v) for k, v in read_env(envfile).items()}
    env["HOME"] = os.path.expanduser("~")
    text = open(src, encoding="utf-8").read()
    missing = sorted({m for m in VAR.findall(text) if m not in env})
    text = VAR.sub(lambda m: env.get(m.group(1), m.group(0)), text)
    tmp = dst + ".jarvis-kit.tmp"
    open(tmp, "w", encoding="utf-8").write(text)
    shutil.copymode(src, tmp)
    os.replace(tmp, dst)
    for m in missing:
        print(f"warning: {dst}: @@{m}@@ has no value in kit.env (left as is)", file=sys.stderr)


HEADER = ["# jarvis-kit settings. Installs and updates change only the values they set; your comments and other lines stay.",
          "# Bash-style KEY=\"value\". Scripts read it at run time. After a change, run: jarvis-kit render (it refills the config"
          " files you haven't edited; next to one you edited it writes <file>.kit-new for you to compare).",
          "# $HOME is allowed in values; quotes, backslashes, backticks and $( are not."]
OLD_HEADER = {"# jarvis-kit settings. Written by install.sh; edit freely, then run: jarvis-kit render": HEADER[0],
              "# Bash-style KEY=\"value\". Scripts read it at run time; config templates are filled from it by jarvis-kit render.": HEADER[1]}
ENV_LINE = re.compile(r"^\s*([A-Z][A-Z0-9_]*)\s*=(.*)$")


def env_write(out, pairs):
    """Write kit.env. A file that is there already keeps its lines: a key whose value changed is rewritten where it is,
    a new key goes at the end, and comments, blank lines and keys not given stay as they are."""
    want = {}
    for p in pairs:
        k, _, v = p.partition("=")
        if not re.fullmatch(r"[A-Z][A-Z0-9_]*", k):
            sys.exit(f"bad key: {k}")
        if BAD_VALUE.search(v):
            sys.exit(f'{k}: value may not contain quotes, backslashes, backticks or "$(": {v}')
        want[k] = v
    try:
        lines = open(out, encoding="utf-8").read().splitlines()
    except OSError:
        lines = list(HEADER)
    seen = set()
    for i, line in enumerate(lines):
        if line in OLD_HEADER:
            lines[i] = OLD_HEADER[line]
            continue
        m = ENV_LINE.match(line)
        if not m or m.group(1) not in want:
            continue
        k = m.group(1)
        seen.add(k)
        if m.group(2).strip().strip('"').strip("'") != want[k]:
            lines[i] = f'{k}="{want[k]}"'
    lines += [f'{k}="{v}"' for k, v in want.items() if k not in seen]
    tmp = out + ".tmp"
    open(tmp, "w", encoding="utf-8").write("\n".join(lines) + "\n")
    os.replace(tmp, out)


def key_of(keys):
    """'SUPER + SHIFT + M' -> (65, 'M')"""
    parts = [p.strip() for p in keys.split("+") if p.strip()]
    mask, key = 0, parts[-1] if parts else ""
    for p in parts[:-1]:
        mask |= MODS.get(p.upper(), 0)
    return mask, key.upper()


def fragment_binds(paths):
    for path in paths:
        for i, line in enumerate(open(path, encoding="utf-8")):
            m = BIND.match(line)
            if m and not line.lstrip().startswith("--"):
                yield path, i, m.group(2), m.group(3), m.group(4)


def existing_binds(hyprdir):
    """[(mask, KEY, description, source)] from the running Hyprland and from the user's own .lua files."""
    out = []
    try:
        data = json.loads(subprocess.run(["hyprctl", "binds", "-j"], capture_output=True, text=True, timeout=5).stdout or "[]")
        for b in data:
            if not b.get("release") and not b.get("mouse"):
                out.append((int(b.get("modmask", 0)), str(b.get("key", "")).upper(), b.get("description") or b.get("arg") or "?", "running Hyprland"))
    except Exception:
        pass
    if os.path.isdir(hyprdir):
        for f in sorted(os.listdir(hyprdir)):
            if not f.endswith(".lua") or f.startswith("jarvis-kit"):
                continue
            for line in open(os.path.join(hyprdir, f), encoding="utf-8", errors="replace"):
                if line.lstrip().startswith("--"):
                    continue
                m = BIND.match(line) or re.match(r'^\s*()hl\.(bind)\(\s*"([^"]+)"\s*,()', line)
                if m:
                    mask, key = key_of(m.group(3))
                    out.append((mask, key, (m.group(4) if m.lastindex >= 4 else "") or "?", f"~/.config/hypr/{f}"))
    return out


def binds_scan(hyprdir, frags):
    have = existing_binds(hyprdir)
    seen = set()
    for _, _, kind, keys, desc in fragment_binds(frags):
        mask, key = key_of(keys)
        for hm, hk, hdesc, src in have:
            if (hm, hk) == (mask, key) and hdesc != desc and (keys, hdesc) not in seen:
                seen.add((keys, hdesc))
                print(f"{keys}\t{desc}\t{hdesc} ({src})\t{'rebind' if kind == 'rebind' else 'bind'}")


def binds_compose(decisions, frags):
    dec = {}
    if decisions and os.path.exists(decisions):
        for line in open(decisions, encoding="utf-8"):
            k, _, v = line.rstrip("\n").partition("\t")
            if k:
                dec[k] = v
    print("-- Generated by jarvis-kit: Jarvis keybindings, loaded from hyprland.lua by")
    print('--   pcall(require, "hypr.jarvis-kit")')
    print("-- It is rewritten on every install, so put your own changes in bindings.lua. Remove with: jarvis-kit uninstall")
    for path in frags:
        print()
        for line in open(path, encoding="utf-8"):
            line = line.rstrip("\n")
            m = BIND.match(line)
            if m and not line.lstrip().startswith("--"):
                indent, kind, keys = m.group(1), m.group(2), m.group(3)
                d = dec.get(keys, "")
                if d == "skip":
                    line = f"{indent}-- [jarvis-kit: skipped, {keys} is already bound] {line.strip()}"
                elif d == "replace" and kind == "bind":
                    line = line.replace("o.bind(", "o.rebind(", 1)
                elif d == "replace" and kind == "bind_hold":
                    line = f'{indent}hl.unbind("{keys}")\n{line}'
            print(line)


def main(a):
    cmd = a[0] if a else ""
    if cmd == "env-get":
        print(expand(read_env(a[1]).get(a[2], "")))
    elif cmd == "env-write":
        env_write(a[1], a[2:])
    elif cmd == "render":
        render(a[1], a[2], a[3])
    elif cmd == "placeholders":
        names = set()
        for f in a[1:]:
            names |= set(VAR.findall(open(f, encoding="utf-8", errors="replace").read()))
        print("\n".join(sorted(names)))
    elif cmd == "binds-scan":
        binds_scan(a[1], a[2:])
    elif cmd == "binds-compose":
        binds_compose(a[1], a[2:])
    else:
        print(__doc__); sys.exit(2)


if __name__ == "__main__":
    main(sys.argv[1:])
