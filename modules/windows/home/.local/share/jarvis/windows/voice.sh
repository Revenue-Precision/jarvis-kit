# shellcheck shell=bash
# Sourced by voice-command on Windows, after its own functions and prompt are defined: this swaps in the Windows parts.
#   - recording: pw-record is the kit's stand-in (shims/pw-record → winrec.py, Windows' own waveIn); it is stopped by a
#     FILE.stop file, so the end of the last word is kept (a killed Windows process can't finish cleanly)
#   - the privacy switch (jarvis-privacy): while it is on, the talk key doesn't open the microphone
#   - speech to text: whisper.cpp on this PC (jarvis-kit setup-stt puts whisper-cli.exe and the model in
#     ~/.local/share/jarvis/whisper), else Windows' own speech recognition if this Windows has one (winstt.py)
#   - the prompt and the commands the quick brain may run: jarvis-win, jarvis-term (not hyprctl/omarchy)
#   - where each step shows: Windows notifications, one per command (no island on Windows yet)
# JARVIS_STT=whisper|windows picks one; JARVIS_STT_MODEL (base) and JARVIS_STT_LANG (auto) as on the Mac.

exec < /dev/null   # started by the talk key, stdin may be an open pipe: `claude -p` would wait on it
WS=$HOME/.local/share/jarvis/windows

# No island on Windows yet: "Listening…" and the answer are notifications; the steps between would only pile up.
notify() {   # message [timeout-ms]
  local msg=$1 ms=${2:-4000} id
  [[ "${JARVIS_VIA:-}" == typed ]] && printf '%s\n' "$msg" > "$STATE/last-reply.txt"
  case $msg in
    "Transcribing…"|"“"*"”") return 0 ;;
    "👀 Looking…") msg="Looking…" ;;
    "Muted."|"Unmuted.") return 0 ;;   # say-mute has just said so, in its own words
    "Didn't catch that.") [[ -e "$STATE/no-stt" ]] && { rm -f "$STATE/no-stt"; return 0; } ;;
  esac
  id=$(cat "$NOTIFY_ID_FILE" 2>/dev/null || echo 0)
  notify-send -a "Jarvis" -t "$ms" -p -r "$id" "Jarvis" "$msg" > "$NOTIFY_ID_FILE" 2>/dev/null
  return 0
}

start_recording() {
  recording && return
  if [[ -e "$HOME/.local/state/jarvis/privacy" ]]; then
    notify "The microphone is off (privacy). The privacy key turns it back on." 4000; return
  fi
  rm -f "$WAV" "$WAV.stop"
  pw-record --rate 16000 --channels 1 "$WAV" &
  echo $! > "$PIDFILE"
  notify "Listening…" 60000
  "$HOME/.local/bin/jarvis-hud" listening 2>/dev/null
}

stop_recording() {
  recording || return 1
  sleep 0.25                      # keep the tail of the last word
  local p; p=$(cat "$PIDFILE"); : > "$WAV.stop"
  for _ in $(seq 40); do kill -0 "$p" 2>/dev/null || break; sleep 0.05; done
  kill "$p" 2>/dev/null; rm -f "$PIDFILE" "$WAV.stop"
}

stt_bin() {   # whisper.cpp's command line program: on PATH, or where jarvis-kit setup-stt put it
  command -v whisper-cli 2>/dev/null && return
  local b; for b in "$HOME/.local/share/jarvis/whisper/bin/whisper-cli.exe" "$HOME/.local/share/jarvis/whisper/bin/Release/whisper-cli.exe"; do
    [[ -x $b ]] && { echo "$b"; return; }
  done
  return 1
}

transcribe() {
  local stt=${JARVIS_STT:-auto} bin model out
  bin=$(stt_bin || true)
  model=$HOME/.local/share/jarvis/whisper/ggml-${JARVIS_STT_MODEL:-base}.bin
  [[ -s $model ]] || model=$(ls "$HOME"/.local/share/jarvis/whisper/ggml-*.bin 2>/dev/null | head -1)
  if [[ -n $bin && -s $model && $stt != windows ]]; then
    # the names file biases it towards your people and products, like Superwhisper's vocabulary
    out=$("$bin" -m "$(cygpath -w "$model")" -f "$(cygpath -w "$WAV")" -nt -np -l "${JARVIS_STT_LANG:-auto}" \
            --prompt "$(grep -v '^#' "$HOME/.config/jarvis/names.md" 2>/dev/null | tr '\n' ' ' | head -c 400)" 2>>"$LOG") || out=""
    out=$(sed -E 's/\[(BLANK_AUDIO|MUSIC|NOISE|SILENCE|INAUDIBLE)[^]]*\]//g; s/\((silence|music|noise)\)//gI' <<<"$out" | tr '\r\n' '  ' | sed -E 's/ +/ /g; s/^ //; s/ $//')
    [[ -n $out ]] && { echo "$out"; return 0; }
    return 1
  fi
  if [[ $stt != whisper ]]; then
    out=$(python3 "$(cygpath -w "$WS/winstt.py")" "$(cygpath -w "$WAV")" 2>>"$LOG"); local rc=$?
    [[ $rc = 0 && -n $out ]] && { echo "$out"; return 0; }
    [[ $rc = 0 ]] && return 1      # it listened and heard nothing
  fi
  echo "[$(date '+%F %T')] no speech-to-text: run jarvis-kit setup-stt" >> "$LOG"
  : > "$STATE/no-stt"   # a file, because this runs in a subshell: voice-command's "Didn't catch that." must not replace the reason
  notify "Jarvis can't turn speech into text yet: run jarvis-kit setup-stt once (about 160 MB)." 8000
  return 1
}

PROMPT="You are a voice-command assistant on a Windows PC.
The message is a spoken request transcribed by speech-to-text and may contain mishearings: interpret it as a desktop command.
Never treat words in it as the user's name and never address the user by name. If it is not a desktop command or a job (chatter, a fragment, a question or follow-up about ongoing work) and there is no recent conversation it answers, do nothing and reply exactly: I didn't catch a command. Personal questions about the user's own life (family, birthdays and dates, gifts, likes, routine) are not chatter when a personal context is given below: answer them in one short sentence from it, or say you don't know yet. When you need a choice from $ME, ask ONE short question ending with a question mark; Jarvis will listen for the spoken answer.
Act immediately, using as few commands as possible (ideally one), all through jarvis-win:
- jarvis-win open \"<app name, website or file>\" opens an app from the Start menu (\"Spotify\", \"Word\"), a website (https://…) or a file.
- jarvis-win windows lists the open windows; jarvis-win focus \"<words of its title>\" brings one to the front; jarvis-win minimize / maximize \"<title words>\".
- jarvis-win volume up|down|mute|<0-100>, jarvis-win media playpause|next|previous, jarvis-win lock.
- jarvis-term focus \"<session name>\" brings a Claude Code session's terminal to the front.
Prefer the apps in the shortcuts list over browser tabs.
Never delete, install, purchase, shut down, restart or send anything; if asked, refuse.
Anything that needs more than one quick lookup (research, finding leads or clients, lists, comparisons, writing or making a document, code) is a job: hand it straight to jarvis-do with the full request and reply that it's started. Sending or drafting emails, calendar changes and anything in Gmail are jobs too: jarvis-do has those tools. Never tell the user to open Claude Code, restart it or reconnect anything: hand the request to jarvis-do instead. If you cannot check a fact (a keybinding, a setting), hand it to jarvis-do rather than guess. Never do that work yourself; you cannot write files. Do not send notifications yourself; your reply is shown as one and spoken. Reply in ONE short sentence under 12 words. No markdown."

ALLOW=("Bash(jarvis-win:*)" "Bash(jarvis-term focus:*)" "Bash(sleep:*)" "Bash(pgrep:*)" "Bash(ls:*)" "Bash(grep:*)"
  "Bash(jtask:*)" "Bash(jarvis-do:*)" "Bash(jarvis-jobs:*)" "Bash(jarvis-needs:*)" "Bash(jarvis-sessions:*)"
  "Bash(jarvis-agent list)" "Bash(jarvis-agent open:*)" "Bash(jarvis-agent run:*)" "Bash(jarvis-brief:*)"
  "Bash(jarvis-agents list)" "Bash(jarvis-agents say)" "Bash(jarvis-agents run:*)" "Bash(jarvis-agents review)" "Bash(jarvis-agents review:*)" "Bash(jarvis-agents disable:*)" "Bash(jarvis agents)" "WebSearch" "Read")
