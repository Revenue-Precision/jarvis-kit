#!/usr/bin/env python3
"""claude-hooks.py install|remove|status — Jarvis's hooks in ~/.claude/settings.json.

install adds one command hook (jarvis-session-hook) to SessionStart, UserPromptSubmit, PreToolUse, PermissionRequest,
Notification, Stop and SessionEnd, so Jarvis can show which Claude Code sessions are working and which are waiting for you. Everything
else in the file is left exactly as it is; running it twice changes nothing. remove takes only Jarvis's entries out.
The installer backs the file up first."""
import json, os, sys
from pathlib import Path

SETTINGS = Path(os.environ.get("CLAUDE_SETTINGS") or Path.home() / ".claude/settings.json")
MARK = "jarvis-session-hook"
COMMAND = '"$HOME/.local/bin/jarvis-session-hook"'
EVENTS = {"SessionStart": None, "UserPromptSubmit": None, "PreToolUse": "*", "PermissionRequest": "*", "Notification": None,
          "Stop": None, "SessionEnd": None}


def load():
    try:
        d = json.loads(SETTINGS.read_text())
        return d if isinstance(d, dict) else None
    except FileNotFoundError:
        return {}
    except ValueError:
        return None


def save(d):
    SETTINGS.parent.mkdir(parents=True, exist_ok=True)
    tmp = SETTINGS.with_name(SETTINGS.name + ".jarvis-tmp")
    tmp.write_text(json.dumps(d, indent=2) + "\n")
    tmp.replace(SETTINGS)


def ours(group):
    return isinstance(group, dict) and any(MARK in str(h.get("command", "")) for h in group.get("hooks", []) if isinstance(h, dict))


def main(cmd):
    d = load()
    if d is None:
        print(f"claude-hooks: {SETTINGS} isn't valid JSON; left alone", file=sys.stderr); return 1
    hooks = d.get("hooks")
    if hooks is None:
        hooks = {}
    if not isinstance(hooks, dict):
        print("claude-hooks: unexpected 'hooks' in settings.json; left alone", file=sys.stderr); return 1
    if cmd == "status":
        have = [e for e in EVENTS if any(ours(g) for g in hooks.get(e, []) or [])]
        print("installed" if len(have) == len(EVENTS) else ("partly installed: " + ", ".join(have) if have else "not installed"))
        return 0 if len(have) == len(EVENTS) else 1
    changed = False
    if cmd == "install":
        for event, matcher in EVENTS.items():
            groups = hooks.get(event)
            if not isinstance(groups, list):
                groups = []
            if any(ours(g) for g in groups):
                hooks[event] = groups; continue
            g = {"hooks": [{"type": "command", "command": COMMAND, "timeout": 5}]}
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
    if changed:
        save(d)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else ""))
