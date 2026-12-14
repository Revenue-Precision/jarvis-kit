#!/usr/bin/env python3
"""claude-hooks.py install|remove|status|diff|foreign — Jarvis's hooks in ~/.claude/settings.json.

install adds one command hook (jarvis-session-hook) to SessionStart, UserPromptSubmit, PreToolUse, PostToolUse,
PostToolUseFailure, PermissionRequest, Notification, Stop and SessionEnd, so Jarvis can show which Claude Code sessions
are working and which are waiting for you; and a second one (jarvis-permission-hook) to PermissionRequest, so a
permission can be answered from the Needs-you tray (it waits for an answer; ~/.config/jarvis/kit.env
JARVIS_TRAY_PERMISSIONS=off turns it off). Everything else in the file is left exactly as it is; running it twice
changes nothing, and running it on an older install adds only what is missing. remove takes only Jarvis's entries out.
The file keeps its own form: its indent, line endings (CRLF stays CRLF), a byte-order mark, letters as they are.
  diff     what install would change, as a unified diff; writes nothing
  foreign  how many hook entries in the file are someone else's (not Jarvis's); writes nothing
The installer backs the file up first."""
import difflib, json, os, re, sys
from pathlib import Path

SETTINGS = Path(os.environ.get("CLAUDE_SETTINGS") or Path.home() / ".claude/settings.json")
WIN = sys.platform == "win32"


def command_for(name):
    # On Windows the same settings.json may be copied to another PC that has no Jarvis: there the hook does nothing
    # instead of failing on every tool call.
    if WIN:
        return f'f="$HOME/.local/bin/{name}"; [ -x "$f" ] && "$f" || true'
    return f'"$HOME/.local/bin/{name}"'


# (the name that marks the entry as Jarvis's, the command, its time limit in seconds, {event: matcher})
HOOKS = [
    ("jarvis-session-hook", command_for("jarvis-session-hook"), 5,
     {"SessionStart": None, "UserPromptSubmit": None, "PreToolUse": "*", "PostToolUse": "*", "PostToolUseFailure": "*",
      "PermissionRequest": "*", "Notification": None, "Stop": None, "SessionEnd": None}),
    # waits up to about 9 minutes for an answer from the tray; Claude Code's own dialog stays open meanwhile
    ("jarvis-permission-hook", command_for("jarvis-permission-hook"), 600, {"PermissionRequest": "*"}),
]
MARKS = [h[0] for h in HOOKS]


class Form:
    """How the file is written, so a rewrite changes only what Jarvis adds or takes out."""
    def __init__(self, raw=b""):
        self.bom = raw.startswith(b"\xef\xbb\xbf")
        self.crlf = b"\r\n" in raw
        m = re.search(rb"\n([ \t]+)\S", raw)
        self.indent = m.group(1).decode() if m else "  "
        self.indent = len(self.indent) if self.indent.strip(" ") == "" else self.indent
        self.final_newline = raw.endswith(b"\n") or not raw

    def render(self, d):
        text = json.dumps(d, indent=self.indent, ensure_ascii=False) + ("\n" if self.final_newline else "")
        if self.crlf:
            text = text.replace("\n", "\r\n")
        return ("﻿" if self.bom else "") + text


def load():
    """(settings dict or None when it isn't valid JSON, Form, the raw text)"""
    try:
        raw = SETTINGS.read_bytes()
    except FileNotFoundError:
        return {}, Form(), ""
    text = raw.decode("utf-8-sig", errors="replace")
    try:
        d = json.loads(text)
    except ValueError:
        return None, Form(raw), text
    return (d if isinstance(d, dict) else None), Form(raw), raw.decode("utf-8", errors="replace")


def save(d, form):
    SETTINGS.parent.mkdir(parents=True, exist_ok=True)
    tmp = SETTINGS.with_name(SETTINGS.name + ".jarvis-tmp")
    tmp.write_bytes(form.render(d).encode("utf-8"))
    tmp.replace(SETTINGS)


def ours(group, marks=None):
    return isinstance(group, dict) and any(m in str(h.get("command", "")) for h in group.get("hooks", []) if isinstance(h, dict)
                                           for m in (marks or MARKS))


def foreign(hooks):
    n = 0
    for groups in hooks.values():
        for g in groups if isinstance(groups, list) else []:
            if isinstance(g, dict):
                n += sum(1 for h in g.get("hooks", []) if isinstance(h, dict) and not any(m in str(h.get("command", "")) for m in MARKS))
    return n


def main(cmd):
    d, form, before = load()
    if d is None:
        print(f"claude-hooks: {SETTINGS} isn't valid JSON; left alone", file=sys.stderr); return 1
    hooks = d.get("hooks")
    if hooks is None:
        hooks = {}
    if not isinstance(hooks, dict):
        print("claude-hooks: unexpected 'hooks' in settings.json; left alone", file=sys.stderr); return 1
    if cmd == "foreign":
        print(foreign(hooks)); return 0
    wanted = [(mark, event) for mark, _, _, events in HOOKS for event in events]
    if cmd == "status":
        have = [f"{event} ({mark})" for mark, event in wanted if any(ours(g, [mark]) for g in hooks.get(event, []) or [])]
        print("installed" if len(have) == len(wanted) else ("partly installed: " + ", ".join(have) if have else "not installed"))
        return 0 if len(have) == len(wanted) else 1
    changed = False
    if cmd in ("install", "diff"):
        for mark, command, timeout, events in HOOKS:
            for event, matcher in events.items():
                groups = hooks.get(event)
                if not isinstance(groups, list):
                    groups = []
                if any(ours(g, [mark]) for g in groups):
                    hooks[event] = groups; continue
                g = {"hooks": [{"type": "command", "command": command, "timeout": timeout}]}
                if matcher:
                    g["matcher"] = matcher
                groups.append(g); hooks[event] = groups; changed = True
        d["hooks"] = hooks
    elif cmd == "remove":
        for event in list(hooks):
            groups = hooks.get(event)
            if not isinstance(groups, list):
                continue
            kept = [g for g in groups if not ours(g)]
            if len(kept) != len(groups):
                changed = True
                if kept: hooks[event] = kept
                else: del hooks[event]
        if not hooks and "hooks" in d:
            del d["hooks"]
    else:
        print(__doc__); return 2
    if cmd == "diff":
        after = form.render(d) if changed else before
        a, b = before.replace("\r\n", "\n").lstrip("﻿"), after.replace("\r\n", "\n").lstrip("﻿")
        out = sys.stdout
        out.writelines(difflib.unified_diff(a.splitlines(True), b.splitlines(True), str(SETTINGS), str(SETTINGS) + " (with Jarvis)", n=1))
        if a == b:
            print("(no change)")
        return 0
    if changed:
        save(d, form)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else ""))
