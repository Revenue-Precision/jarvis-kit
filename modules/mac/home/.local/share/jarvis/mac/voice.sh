# shellcheck shell=bash
# Sourced by voice-command on a Mac, after its own functions and prompt are defined: this swaps in the Mac parts.
#   - speech to text: a `superwhisper` command if you have one, else the TypeWhisper app when its local API is on
#     (jarvis-kit setup-typewhisper), else whisper.cpp on this Mac (jarvis-kit setup-stt), else macOS's own dictation through `hear` (brew install hear)
#   - the prompt and the commands the quick brain may run: jarvis-mac, open, osascript, shortcuts (not hyprctl/omarchy)
#   - where each step shows: the island, not a notification per step
# Recording needs no change: voice-command calls pw-record, which is sox here (shims/pw-record).

# Started from Hammerspoon, a script's stdin is an open pipe; `claude -p` would wait on it forever. Nothing here reads stdin.
exec < /dev/null
# jarvis-mac keeps each caller's numbered listings apart (jarvis-mac ui / press <number>): this is the voice
export JARVIS_CALLER=voice

# On a Mac the island shows each step of a command: listening, your words, the answer. A notification for every step
# would slide in four times a command and pile up in Notification Centre. So a step goes to the island, and becomes a
# notification only when there is no island to show it (it is switched off, or Hammerspoon isn't running).
notify() {   # message [timeout-ms]
  local msg=$1 ms=${2:-4000} id
  [[ "${JARVIS_VIA:-}" == typed ]] && printf '%s\n' "$msg" > "$STATE/last-reply.txt"
  case $msg in
    "Listening…"|"“"*"”") return 0 ;;                                         # jarvis-hud shows these as they happen
    "Transcribing…") "$HOME/.local/bin/jarvis-hud" thinking ""; return 0 ;;   # the key is up: Jarvis is working on it
    "👀 Looking…") msg="Looking…" ;;
    "Muted."|"Unmuted.") return 0 ;;                                           # say-mute has just said so, in its own words
    "Didn't catch that.")                                                      # the island already says why: keep that line
      [[ -e "$STATE/no-stt" ]] && { rm -f "$STATE/no-stt"; return 0; } ;;
  esac
  "$HOME/.local/bin/jarvis-mac" hud say "$msg" "$(( (ms + 999) / 1000 ))" >/dev/null 2>&1 && return 0
  id=$(cat "$NOTIFY_ID_FILE" 2>/dev/null || echo 0)
  notify-send -a "Jarvis" -t "$ms" -p -r "$id" "Jarvis" "$msg" > "$NOTIFY_ID_FILE" 2>/dev/null
  return 0
}

transcribe_superwhisper() {   # the same contract as on Omarchy: transcribe → session id, then read until it matches
  local sid text
  sid=$(superwhisper transcribe "$WAV" 2>>"$LOG" | python3 -I -c 'import json,sys;print(json.load(sys.stdin).get("session_id",""))' 2>/dev/null)
  [[ -z "$sid" ]] && return 1
  for _ in $(seq 80); do
    sleep 0.25
    text=$(superwhisper read 2>/dev/null | SID="$sid" python3 -I -c '
import json,os,sys
try: d=json.load(sys.stdin)
except Exception: sys.exit(1)
if not d or str(d.get("session_id"))!=os.environ["SID"]: sys.exit(1)
print(d.get("text") or "")') && { echo "$text"; return 0; }
  done
  return 1
}

TW_INFO="$HOME/Library/Application Support/TypeWhisper/api-discovery.json"   # there only while TypeWhisper's API is on
transcribe_typewhisper() {   # the TypeWhisper app does it, with the engine and model picked there; the audio stays on this Mac
  local port token out lang=() _i                                            # unless you picked a cloud engine in it
  if [[ ! -s $TW_INFO ]]; then   # chosen, but not running: start it in the background and give it a moment
    [[ ${1:-} == start ]] || return 1
    open -gja TypeWhisper 2>>"$LOG" || return 1
    for _i in $(seq 24); do [[ -s $TW_INFO ]] && break; sleep 0.25; done
  fi
  port=$(jq -r '.port // empty' "$TW_INFO" 2>/dev/null); token=$(jq -r '.token // empty' "$TW_INFO" 2>/dev/null)
  [[ $port =~ ^[0-9]+$ ]] || return 1
  [[ ${JARVIS_STT_LANG:-auto} == auto ]] || lang=(-F "language=$JARVIS_STT_LANG")
  # the token goes in on stdin, so it never shows in the list of running programs
  out=$(printf 'header = "Authorization: Bearer %s"\n' "$token" | curl -sS --fail --connect-timeout 2 --max-time 60 -K - \
          -F "file=@$WAV" ${lang[@]+"${lang[@]}"} "http://127.0.0.1:$port/v1/transcribe" 2>>"$LOG") || return 1
  jq -e 'has("text")' >/dev/null 2>&1 <<<"$out" || return 1
  jq -r '.text' <<<"$out" | tr '\n' ' ' | sed -E 's/ +/ /g; s/^ //; s/ $//'
}

transcribe() {
  local stt=${JARVIS_STT:-auto} bin model out
  if [[ $stt == superwhisper || ( $stt == auto && -n $(command -v superwhisper) ) ]]; then
    transcribe_superwhisper && return 0
    [[ $stt == superwhisper ]] && return 1
  fi
  if [[ $stt == typewhisper || $stt == auto ]]; then   # it didn't answer: whisper.cpp below, so the talk key still works
    if out=$(transcribe_typewhisper "$([[ $stt == typewhisper ]] && echo start)"); then
      [[ -n $out ]] && { echo "$out"; return 0; }
      return 1   # it listened and there were no words
    fi
    [[ $stt == typewhisper ]] && echo "[$(date '+%F %T')] TypeWhisper didn't answer (is it open, with a model downloaded?): trying whisper.cpp" >> "$LOG"
  fi
  bin=$(command -v whisper-cli || command -v whisper-cpp || true)
  # JARVIS_STT_MODEL names one; otherwise the most accurate one downloaded (large-v3-turbo, then base, then any)
  model=""
  for m in ${JARVIS_STT_MODEL:-} large-v3-turbo-q5_0 large-v3-turbo base; do
    [[ -s $HOME/.local/share/jarvis/whisper/ggml-$m.bin ]] && { model=$HOME/.local/share/jarvis/whisper/ggml-$m.bin; break; }
  done
  [[ -n $model ]] || model=$(ls "$HOME"/.local/share/jarvis/whisper/ggml-*.bin 2>/dev/null | head -1)
  if [[ -n $bin && -s $model && $stt != hear ]]; then
    # the names file biases it towards your people and products, like Superwhisper's vocabulary
    out=$("$bin" -m "$model" -f "$WAV" -nt -np -l "${JARVIS_STT_LANG:-auto}" \
            --prompt "$(grep -v '^#' "$HOME/.config/jarvis/names.md" 2>/dev/null | tr '\n' ' ' | head -c 400)" 2>>"$LOG") || out=""
    out=$(sed -E 's/\[(BLANK_AUDIO|MUSIC|NOISE|SILENCE|INAUDIBLE)[^]]*\]//g; s/\((silence|music|noise)\)//gI' <<<"$out" | tr '\n' ' ' | sed -E 's/ +/ /g; s/^ //; s/ $//')
    [[ -n $out ]] && { echo "$out"; return 0; }
    return 1
  fi
  if command -v hear >/dev/null; then
    out=$(hear -d -i "$WAV" 2>>"$LOG" | tr '\n' ' ' | sed -E 's/ +/ /g; s/^ //; s/ $//')
    [[ -n $out ]] && { echo "$out"; return 0; }
    return 1
  fi
  echo "[$(date '+%F %T')] no speech-to-text: run jarvis-kit setup-stt (and brew install whisper-cpp)" >> "$LOG"
  : > "$STATE/no-stt"   # a file, because this runs in a subshell: voice-command's "Didn't catch that." must not replace the reason
  notify "Jarvis can't turn speech into text yet. Jarvis menu › Set Up Jarvis… has the download." 8000
  # bring up the window that has the Download button (once an hour at most, so it never nags)
  if [[ -z $(find "$STATE/no-stt-shown" -mmin -60 2>/dev/null) ]]; then
    : > "$STATE/no-stt-shown"; "$HOME/.local/bin/jarvis-mac" welcome >/dev/null 2>&1 &
  fi
  return 1
}

PROMPT="You are a voice-command assistant on a Mac (macOS).
The message is a spoken request transcribed by speech-to-text and may contain mishearings: interpret it as a desktop command.
Never treat words in it as the user's name and never address the user by name. If it is not a desktop command or a job (chatter, a fragment, a question or follow-up about ongoing work) and there is no recent conversation it answers, do nothing and reply exactly: I didn't catch a command. Personal questions about the user's own life (family, birthdays and dates, gifts, likes, routine) are not chatter when a personal context is given below: answer them in one short sentence from it, or say you don't know yet. When you need a choice from $ME, ask ONE short question ending with a question mark; Jarvis will listen for the spoken answer.
Act immediately, using as few commands as possible (ideally one):
- jarvis-mac for windows, apps and the system: focus / tile / close windows, launch and quit apps, volume, brightness, dark mode, media keys, lock, and INSIDE apps: jarvis-mac ui lists a window's buttons and fields, jarvis-mac press \"Label\" presses one, jarvis-mac set \"Label\" \"text\" fills one, jarvis-mac menu \"File > Save\" picks a menu item. These do not move the pointer: prefer them to clicking coordinates.
- open for apps (open -a \"App Name\"), websites (open \"https://…\"), files and folders.
- osascript for apps that script well: Music, Spotify, Notes, Reminders, Calendar, Mail, Finder, Safari, Chrome, System Events. Never use 'do shell script'.
- shortcuts run \"<name>\" for one of the user's Shortcuts.
Follow the shortcut syntax below exactly. Prefer the apps in the shortcuts list over browser tabs.
Never delete, install, purchase, shut down, restart or send anything; if asked, refuse.
Anything that needs more than one quick lookup (research, finding leads or clients, lists, comparisons, writing or making a document, code) is a job: hand it straight to jarvis-do with the full request and reply that it's started. Sending or drafting emails, calendar changes and anything in Gmail are jobs too: jarvis-do has those tools. A job that should repeat (\"every Monday…\", \"whenever a file lands in…\") is a routine: jarvis-routine add \"<the sentence>\". Never tell the user to open Claude Code, restart it or reconnect anything: hand the request to jarvis-do instead. If you cannot check a fact (a keybinding, a setting), hand it to jarvis-do rather than guess. Never do that work yourself; you cannot write files. Do not send notifications yourself; your reply is shown in the island and spoken. Reply in ONE short sentence under 12 words. No markdown."

ALLOW=("Bash(jarvis-mac:*)" "Bash(open:*)" "Bash(osascript:*)" "Bash(shortcuts run:*)" "Bash(shortcuts list)" "Bash(sleep:*)" "Bash(pgrep:*)"
  "Bash(ls:*)" "Bash(grep:*)" "Bash(mdfind:*)" "Bash(jtask:*)" "Bash(jarvis-do:*)" "Bash(jarvis-jobs:*)" "Bash(jarvis-yt:*)"
  "Bash(jarvis-spotify:*)" "Bash(jarvis-focus:*)" "Bash(jarvis-needs:*)" "Bash(jarvis-routine:*)" "Bash(jarvis-sessions:*)"
  "Bash(jarvis-agent list)" "Bash(jarvis-agent open:*)" "Bash(jarvis-agent run:*)" "Bash(jarvis-brief:*)" "Bash(jarvis-theme:*)"
  "Bash(jarvis-agents list)" "Bash(jarvis-agents say)" "Bash(jarvis-agents run:*)" "Bash(jarvis-agents review)" "Bash(jarvis-agents review:*)" "Bash(jarvis-agents settings theme:*)" "Bash(jarvis-agents disable:*)" "Bash(jarvis agents)" "WebSearch" "Read"
  # Never for the quick brain, as a second wall behind jarvis-mac's own refusal (it can tell a model from the person):
  # hs runs any code in Hammerspoon, browser js any JavaScript in your browser, standdown would lift your stop.
  # voice-command passes this list right after --allowedTools, so these words start Claude Code's deny list.
  --disallowedTools "Bash(jarvis-mac hs:*)" "Bash(jarvis-mac hs)" "Bash(jarvis-mac browser js:*)" "Bash(jarvis-mac standdown:*)")
