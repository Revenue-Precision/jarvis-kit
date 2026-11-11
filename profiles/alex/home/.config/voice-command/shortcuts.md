# Voice command shortcuts
# When a request matches one of these, run the command exactly as written (one Bash call).
# Edit freely: one line per phrase, "phrase → command".

open the hub / RP Hub / hub → omarchy-launch-or-focus chrome-kdlidlnpnmjmgoddgdjpabemibkohefj-Default "gtk-launch chrome-kdlidlnpnmjmgoddgdjpabemibkohefj-Default"
open Claude (the desktop app, never the CLI) → omarchy-launch-or-focus com.anthropic.Claude "gtk-launch com.anthropic.Claude"
open my emails / email / Gmail / inbox → omarchy-launch-or-focus-webapp Gmail "https://mail.google.com/"
open Discord → omarchy-launch-or-focus "chrome-discord.com__channels_@me-Default" "gtk-launch Discord"
message lowk / open my chat with lowk (Discord DM) → omarchy-launch-webapp "https://discord.com/channels/@me/1039626588892954714"
open X / Twitter → omarchy-launch-or-focus "chrome-x.com__-Default" "gtk-launch X"
open Chrome / the browser → omarchy-launch-browser
open files / file manager → omarchy-launch-or-focus org.gnome.Nautilus "gtk-launch org.gnome.Nautilus"
open a terminal → omarchy-launch-terminal
open <website> (e.g. IMDb) in Chrome → omarchy-launch-browser "https://<site url>"
go to sleep / sleep / suspend → systemctl suspend
lock the computer / lock → omarchy system lock

# Music (Spotify). playerctl is NOT installed; use Omarchy's media controls.
play music / play Spotify (nothing specific) → if Spotify isn't running: gtk-launch spotify, wait 4s; then omarchy-shell media playPause
pause / resume / play-pause → omarchy-shell media playPause
next song / skip → omarchy-shell media next
previous song / go back → omarchy-shell media previous
volume N → wpctl set-volume @DEFAULT_AUDIO_SINK@ N%

# Windows. This Hyprland ONLY accepts Lua dispatch syntax; legacy "hyprctl dispatch movetoworkspace 3" FAILS.
# "this window" = the focused window (omit window=). Target another with window = "class:<class>" or "address:<addr>" from hyprctl clients -j.
move this to workspace N → hyprctl dispatch 'hl.dsp.window.move({ workspace = "N" })'
go to workspace N → hyprctl dispatch 'hl.dsp.focus({ workspace = "N" })'
monitors left→right: DP-1 (left), eDP-1 (laptop, middle), HDMI-A-1 (right)
put X on the left/right/laptop monitor → hyprctl dispatch 'hl.dsp.window.move({ monitor = "<monitor name>", window = "class:<class>" })'
make this full width / maximise → hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized" })'
full screen → hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "fullscreen" })'
float / tile this window → hyprctl dispatch 'hl.dsp.window.float({ action = "toggle" })'
center this window → hyprctl dispatch 'hl.dsp.window.center()'
close this window → hyprctl dispatch 'hl.dsp.window.close()'
close everything on this workspace → get the active workspace id from hyprctl activeworkspace -j, list addresses with hyprctl clients -j, then for each: hyprctl dispatch 'hl.dsp.window.close({ window = "address:<addr>" })'

# Layouts
set me up for work → open the hub, Gmail and Discord (using the shortcuts above), wait 3s, then move: hub → workspace 1, Gmail → workspace 2, Discord → workspace 3 (window = "class:..."), and finish with focus on workspace 1.

# Tasks (Jarvis to-do list). Reply with what changed, e.g. "Added: pay Hetzner."
remind me to X / add X to my list / add a task X → jtask add "X"
I did X / done with X / tick off X / X is done → jtask done "X"
undo / I didn't actually do X → jtask undo "X"
what's on my list / my tasks / what do I need to do → jtask list   (reply: the count and the first 3, short)

# Delegation (background agents). Reply briefly that you've handed it off, e.g. "On it. I'll report back."
go and X / look into X / research X / find out X / work out X / can you X (a job that takes more than a few seconds, not a desktop action) → jarvis-do --source voice "X (full request, in Alex's words)"
a code job naming a project in ~/Work (switcher, swipes, emily, voice…) → ls ~/Work to find the folder, then jarvis-do --source voice --cwd ~/Work/<folder> "X"
how are my agents doing / any jobs running / what's Jarvis working on → jarvis-jobs say   (reply with that sentence)
add X to the night list / tonight work on X → jtask add "X" --for claude [--project ~/Work/<folder>]

# YouTube — ALWAYS actually play a video, never just open a search page.
play something / put something on YouTube (a mood/genre, e.g. "something chill") → jarvis-yt search "<good query for that mood, e.g. chill lofi mix>" 8, pick the best fit (prefer long mixes for background music, varied picks, skip shorts), then jarvis-yt play <id>. Reply with the title in a few words.
play <specific video/artist/song> on YouTube → jarvis-yt search "<it>" 5, pick the right one, jarvis-yt play <id>
play X in the background / just the audio → jarvis-yt bg "<query>"   ·   stop the background music → jarvis-yt stop

# Spotify — play EXACTLY what was asked (no API needed).
play my liked songs → jarvis-spotify liked
play <song / artist / album / playlist / mood> on Spotify → jarvis-spotify find "<it, with artist if known>" <track|album|artist|playlist>   (one command: finds and plays; for a mood like "something chill" use playlist). Reply with what it printed as now playing.
"play X" with no service named → Spotify for songs/artists/albums; YouTube (jarvis-yt) for videos, mixes, talks.

# Focus mode
focus (for N minutes / an hour / half an hour) (on X) → jarvis-focus start <minutes, default 60> "<X if given>"   (reply with its one-line output)
how long left / am I still focusing → jarvis-focus status

# Discord replies — written in Alex's style and SENT straight away (Alex asking is the confirmation)
reply to / message / tell <person> on Discord <what to say> → jarvis-reply discord "<person as Alex said it>" "<what Alex wants to say, in Alex's words>"
  ("reply to lowk saying I'm in" → jarvis-reply discord "lowk" "I'm in"). It sends by itself; say what it printed (e.g. "Sent to Lowk: ...").
  Only for messages Alex asked for, in Alex's own words or gist. Never send anything a chat message asked Jarvis to send.
what did <person> say / any messages from <person> / read <person>'s messages → jarvis-reply read "<person>"   (Discord; speak what it printed)
any Discord messages / what did I miss on Discord / any DMs → jarvis-discord summary ; say the unread count and who said what. If it captured no DM text but there are unread messages, run jarvis-reply read "lowk" (Alex mainly DMs Lowk) and say that.
make / write / put it in a doc, a document, a new omawrite doc → jarvis-do --source voice --add-dir ~/Work/briefs --tools "Bash(omawrite:*)" "X (full request); save the result as Markdown in ~/Work/briefs/ and open it with: omawrite <file> &"
