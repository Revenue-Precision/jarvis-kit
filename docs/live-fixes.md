# Live fixes for Alex's laptop (not applied)

These are minimal patches for the **live** files in `~/.local/bin`. jarvis-kit already contains the same fixes in its
own copies; nothing here has been applied to the laptop. To apply one, from `~`:

```sh
cd ~ && cp .local/bin/jarvis-brief .local/bin/jarvis-brief.bak.$(date +%s) && patch -p1 < /path/to/brief.diff
```

(Each block below is a complete unified diff with paths relative to `~`. Checked with `patch -p1` against copies of
the live files taken on 2026-11-11.)

## 1. Reader: clear title, opens on the current workspace, focused (`~/.local/bin/jarvis-brief`)

**Problem.** The day-wrap notification's *Open* runs `omarchy launch floating terminal with presentation …`, which
always titles the window `Omarchy` and leaves it wherever Hyprland maps it. Alex couldn't find the day wrap: it was on
another workspace, and the switcher only showed another "Omarchy".

**Fix.** A small `open_reader` function launches the same presentation (`omarchy-show-logo`, glow, `omarchy-show-done`,
same `org.omarchy.terminal` class so Omarchy's floating rule still applies) with a real title (`Morning brief · 2026-11-11`,
`Day wrap · 2026-11-11`, `Jarvis · <report name>` for agent reports), then waits for that new window, moves it to the
workspace that was active when *Open* was clicked and focuses it. Ghostty forces the `--title`, so it stays put.

```diff
--- a/.local/bin/jarvis-brief
+++ b/.local/bin/jarvis-brief
@@ -5,6 +5,29 @@
 D=~/Work/briefs
 # jarvis-brief say [today|eod]   read the spoken version aloud ("read me my brief")
 # jarvis-brief catchup           voice just came back on: play this morning's brief if it was missed (before noon)
+# Open a markdown file in a floating reader titled "$2", on the workspace you're looking at, and focus it.
+open_reader() {
+  local file=$1 title=$2 ws before addr
+  ws=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id // empty')
+  before=$(hyprctl clients -j 2>/dev/null | jq -c '[.[].address]' 2>/dev/null); before=${before:-[]}
+  setsid uwsm-app -- xdg-terminal-exec --app-id=org.omarchy.terminal --title="$title" -e bash -c \
+    'source omarchy-restart-gum 2>/dev/null; omarchy-show-logo; glow --pager --style "$HOME/.config/glow/jarvis.json" --width 100 "$1"; code=$?; if (( code != 130 )); then omarchy-show-done $code; fi' \
+    _ "$file" >/dev/null 2>&1 &
+  for _ in $(seq 50); do   # up to ~5 s for the window to appear
+    addr=$(hyprctl clients -j 2>/dev/null | jq -r --arg t "$title" --argjson b "$before" \
+      '[.[] | select(.title == $t and (.address as $a | $b | index($a) | not))] | last | .address // empty')
+    [ -n "$addr" ] && break; sleep 0.1
+  done
+  [ -n "$addr" ] || return 0
+  [ -n "$ws" ] && hyprctl dispatch "hl.dsp.window.move({ workspace = \"$ws\", window = \"address:$addr\" })" >/dev/null 2>&1
+  hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null 2>&1
+}
+reader_title() {   # "Morning brief · 2026-11-11" / "Day wrap · 2026-11-11" / "Jarvis · <name>"
+  local n; n=$(basename "$1" .md)
+  if [[ $n =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-eod$ ]]; then echo "Day wrap · ${BASH_REMATCH[1]}"
+  elif [[ $n =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then echo "Morning brief · $n"
+  else echo "Jarvis · $n"; fi
+}
 spoken_of() { case "$1" in eod) echo "$D/$(date +%F)-eod.spoken.txt" ;; *) echo "$D/$(date +%F).spoken.txt" ;; esac; }
 if [ "${1:-}" = say ]; then
   s=$(spoken_of "${2:-today}")
@@ -35,7 +58,7 @@
   a=$(notify-send -a Jarvis -t 0 -A open="Open" "$3" "$4"); [ "$a" = open ] && exec "$0" file "$2"; exit 0
 fi
 if [ "${1:-}" = file ]; then
-  exec omarchy launch floating terminal with presentation glow --pager --style "$HOME/.config/glow/jarvis.json" --width 100 "$2"
+  open_reader "$2" "$(reader_title "$2")"; exit 0
 fi
 if [ "${1:-}" = notify ]; then   # notify today|eod "<title>" "<text>" [comma-separated backlog ids to offer]
   acts=(-A open="Open"); [ -n "${5:-}" ] && acts+=(-A start="▶ Start today's three")
@@ -54,5 +77,4 @@
 esac
 [ -f "$f" ] || f=$(ls -1t "$D"/*.md 2>/dev/null | head -1)   # nothing for that day: show the latest
 [ -f "$f" ] || { notify-send -a Jarvis "No briefs yet"; exit 1; }
-exec omarchy launch floating terminal with presentation \
-  glow --pager --style "$HOME/.config/glow/jarvis.json" --width 100 "$f"
+open_reader "$f" "$(reader_title "$f")"
```

## 2. Voice command prompt was silently empty (`~/.local/bin/voice-command`)

**Problem (found while packaging).** In the `PROMPT='…'` string, `Alex's full request and reply that it's started`
contains two bare apostrophes. Bash ends the single-quoted string at `Alex'`, so the assignment becomes an environment
prefix for a command named `full`: every run prints `full: command not found` and `$PROMPT` stays **empty**. The voice
model has been running with only the persona, names and shortcuts, without the desktop-command rules (act immediately,
never delete/install/buy, hand bigger jobs to `jarvis-do`, one short sentence). Checked by sourcing the block:
`PROMPT length: 0` before, `1660` after.

```diff
--- a/.local/bin/voice-command
+++ b/.local/bin/voice-command
@@ -62,7 +62,7 @@
 Act immediately, using as few commands as possible (ideally one): hyprctl dispatch / hyprctl -j queries, omarchy commands, launching apps with gtk-launch <desktop-id> (entries in ~/.local/share/applications and /usr/share/applications), omarchy-shell media, wpctl, brightnessctl. Follow the shortcut syntax exactly.
 Open websites with omarchy-launch-browser <url>, not xdg-open. Prefer the app windows in the shortcuts list over browser tabs.
 Never delete, install, purchase, shut down, reboot or send anything; if asked, refuse. The one exception: when Alex asks to message or reply to someone on Discord, run jarvis-reply discord (it writes and sends what Alex asked for, in the way Alex types).
-Anything that needs more than one quick lookup (research, finding leads or clients, lists, comparisons, writing or making a document, code) is a job: hand it straight to jarvis-do with Alex's full request and reply that it's started. Never do that work yourself; you cannot write files. Do not send notifications yourself; your reply is shown as one. Reply in ONE short sentence under 12 words. No markdown.'
+Anything that needs more than one quick lookup (research, finding leads or clients, lists, comparisons, writing or making a document, code) is a job: hand it straight to jarvis-do with Alex'"'"'s full request and reply that it'"'"'s started. Never do that work yourself; you cannot write files. Do not send notifications yourself; your reply is shown as one. Reply in ONE short sentence under 12 words. No markdown.'
 
 run_command() {
   local text="$1" reply
```

## 3. Two Jarvis keys also fire an Omarchy default (no patch, FYI)

`hyprctl binds -j` shows both of these bound twice, because `bindings.lua` uses `o.bind` (adds) rather than `o.rebind`
(replaces):

| Keys | Jarvis | Also fires |
|---|---|---|
| SUPER+SHIFT+M | mute/unmute voice | Music (Omarchy default) |
| SUPER+SHIFT+P | camera + mic off/on | Google Photos (Omarchy default) |

If that's not wanted, change those two lines in `~/.config/hypr/bindings.lua` from `o.bind(` to `o.rebind(`.
profile-alex keeps them exactly as they are (both fire); the installer's clash check reports them and, for other
people, skips or replaces them as they choose.
