#!/usr/bin/env bash
# jarvis-kit installer: Jarvis (voice assistant + agents + Windows-style desktop) for an Omarchy laptop.
#
#   ./install.sh                       interactive: asks your name and one line about you, then installs the recommended setup
#   ./install.sh --custom              interactive, but asks about every module and option
#   ./install.sh --dry-run             show everything it would do, change nothing
#   ./install.sh --yes --modules core,desktop --name Sam --voice af_heart
#   ./install.sh --profile ~/Work/jarvis-profile-NAME   your own private preset folder (profile.env, home/, hypr/), kept outside this repo
#   ./install.sh --profile server      headless team server (Ubuntu 24.04): see docs/server-setup.md
#   ./install-mac.sh                   on a Mac: installs Homebrew's tools and Hammerspoon first, then runs this (docs/MAC.md)
#   .\install-windows.ps1              on Windows: installs Git for Windows, Python, jq first, then runs this in Git Bash (docs/WINDOWS.md)
#
# Options:
#   --modules LIST       comma/space list of: core agents work desktop self   (core is always included)
#                        or just: server   (headless; installs alone, reusing the headless scripts of core/agents/work)
#   --profile NAME       preset from profiles/NAME or a path to your own profile folder (sets values and overrides files; default modules core,agents,work,desktop)
#   --name NAME          your first name (what Jarvis calls you)
#   --voice ID           Kokoro voice id (af_heart, af_nicole, af_bella, am_michael, bf_emma, bm_george, ...)
#   --voice-name NAME    what the voice is called in notifications (default: from the voice id)
#   --with UNITS         optional units to enable too, e.g. jarvis-wake.service,jarvis-crashfix.service
#   --bind-clash MODE    when a Jarvis key is already taken: ask (default), skip, replace or keep (bind both; profiles default to keep)
#   --yes                don't ask; use flags, the profile, your existing kit.env, then defaults (clashes: skip)
#   --dry-run            print what would happen; write nothing
#   --no-systemd         copy unit files but don't daemon-reload / enable / start anything
#   --no-hypr            don't write or include the keybindings file
#   --no-plugins         don't enable the HUD / panel shell plugins
#   --no-live-background keep the HUD as an overlay only (default: the live Jarvis background behind your windows)
#   --overwrite-config   replace existing config files (persona, shortcuts, agents.json, ...) instead of keeping them (backed up)
#   --custom             ask about every module, voice, work setting and optional unit (default: recommended setup)
#   --setup-voice        also download the Kokoro voice model into a venv (jarvis-kit setup-voice; automatic on a
#                        first interactive install)
#   --no-setup-voice     don't download the voice model
#   --build-apps         also build and install the switcher, swipes and jarvis-chat apps (desktop; makepkg asks for sudo)
#   --notifier MODE      where Jarvis's messages go: desktop (laptop default), file (server default), dryrun, none
#   --no-claude-hooks    (Mac, Windows) don't add the Claude Code hooks that let Jarvis see which sessions are waiting for you
#
# Windows, next to another Claude Code setup (other tools' hooks in ~/.claude/settings.json, or a CLAUDE.md of your own):
# Jarvis leaves both files exactly as they are, runs its own Claude calls without those hooks (kit.env
# JARVIS_CLAUDE_ISOLATE=1), switches on only the talk key, and refuses to replace a file it didn't put there. To change that:
#   --allow-claude-hooks     add Jarvis's hooks to ~/.claude/settings.json anyway (only its own entries; the file keeps its form)
#   --allow-claude-md        add the kit-rules line to ~/.claude/CLAUDE.md anyway (every Claude session then reads it)
#   --allow-background-jobs  switch on the background jobs too (morning brief, day wrap, meetings...: Claude runs on a timer)
#   --allow-replace          replace files in your home that Jarvis didn't put there (backed up first)
# --dry-run shows the exact changes to those two files as a diff.
#   --team               a team install (the default): the work module, the rule that tells Claude to push Jarvis
#                        changes back to the kit, automatic kit updates, trust for every folder under your work
#                        folder, and background jobs that may send email. Each has its own switch afterwards
#                        (Jarvis Chat › Settings › Advanced › Team, or jarvis-ctl set work|pushrule|updates|trust|send
#                        on|off; docs/OUTSIDE-INSTALL.md).
#   --no-team            start with all five off (JARVIS_TEAM=0 in kit.env); switch on the ones you want later
#   --any-linux          (Linux) install even though this isn't Omarchy (most of Jarvis's desktop side won't work)
#
# Everything it replaces is backed up under ~/.local/share/jarvis-kit/backups/<time>/ and listed in
# ~/.local/share/jarvis-kit/manifest, which `jarvis-kit uninstall` uses to remove and restore. A file of yours it edits
# in place (settings.json, CLAUDE.md) is put back byte for byte on uninstall when nothing else changed it since.
set -euo pipefail
KIT_SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/mac-boot.sh
. "$KIT_SRC/lib/mac-boot.sh"   # a Mac: Homebrew bash + GNU tools on PATH (does nothing on Linux)
# shellcheck source=lib/windows-boot.sh
. "$KIT_SRC/lib/windows-boot.sh"   # Windows: the kit's stand-ins for Linux commands and a real Python on PATH (nothing elsewhere)
# shellcheck source=lib/common.sh
. "$KIT_SRC/lib/common.sh"
MAC=0; is_mac && MAC=1
WIN=0; is_windows && WIN=1
kitlib() { python3 "$KIT_SRC/lib/kitlib.py" "$@"; }
VERSION=$(sed -n 's/^## \[\([0-9.]*\)\].*/\1/p' "$KIT_SRC/CHANGELOG.md" 2>/dev/null | head -1)

YES=0; DRY=0; DO_SYSTEMD=1; DO_HYPR=1; DO_PLUGINS=1; OVERWRITE_CONFIG=0; SETUP_VOICE=0; BUILD_APPS=0; LIVE_BG=; CUSTOM=0
PROFILE=""; ARG_MODULES=""; ARG_NAME=""; ARG_VOICE=""; ARG_VOICE_NAME=""; ARG_WITH=""; BIND_CLASH=""; ARG_NOTIFIER=""
DO_CLAUDE_HOOKS=1; ALLOW_HOOKS=0; ALLOW_MD=0; ALLOW_JOBS=0; ALLOW_REPLACE=0; ARG_TEAM=""; ANY_LINUX=0
while [ $# -gt 0 ]; do
  case "$1" in
    --modules) ARG_MODULES=$2; shift 2 ;;     --modules=*) ARG_MODULES=${1#*=}; shift ;;
    --profile) PROFILE=$2; shift 2 ;;         --profile=*) PROFILE=${1#*=}; shift ;;
    --name) ARG_NAME=$2; shift 2 ;;           --name=*) ARG_NAME=${1#*=}; shift ;;
    --voice) ARG_VOICE=$2; shift 2 ;;         --voice=*) ARG_VOICE=${1#*=}; shift ;;
    --voice-name) ARG_VOICE_NAME=$2; shift 2 ;; --voice-name=*) ARG_VOICE_NAME=${1#*=}; shift ;;
    --with) ARG_WITH=$2; shift 2 ;;           --with=*) ARG_WITH=${1#*=}; shift ;;
    --bind-clash) BIND_CLASH=$2; shift 2 ;;   --bind-clash=*) BIND_CLASH=${1#*=}; shift ;;
    --notifier) ARG_NOTIFIER=$2; shift 2 ;;   --notifier=*) ARG_NOTIFIER=${1#*=}; shift ;;
    --yes|-y) YES=1; shift ;;
    --dry-run|-n) DRY=1; shift ;;
    --no-systemd) DO_SYSTEMD=0; shift ;;
    --no-hypr) DO_HYPR=0; shift ;;
    --no-plugins) DO_PLUGINS=0; shift ;;
    --no-live-background) LIVE_BG=0; shift ;;
    --overwrite-config) OVERWRITE_CONFIG=1; shift ;;
    --setup-voice) SETUP_VOICE=1; shift ;;
    --no-setup-voice) SETUP_VOICE=-1; shift ;;
    --custom) CUSTOM=1; shift ;;
    --build-apps) BUILD_APPS=1; shift ;;
    --no-claude-hooks) DO_CLAUDE_HOOKS=0; shift ;;
    --allow-claude-hooks) ALLOW_HOOKS=1; shift ;;
    --allow-claude-md) ALLOW_MD=1; shift ;;
    --allow-background-jobs) ALLOW_JOBS=1; shift ;;
    --allow-replace) ALLOW_REPLACE=1; shift ;;
    --team) ARG_TEAM=1; shift ;;
    --no-team) ARG_TEAM=0; shift ;;
    --any-linux) ANY_LINUX=1; shift ;;
    -h|--help) sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
  esac
done
export DRY
# a profile is an exact preset: its binds stay as they are unless you say otherwise
[ -z "$BIND_CLASH" ] && [ -n "$PROFILE" ] && BIND_CLASH=keep
[ -z "$BIND_CLASH" ] && { [ "$YES" = 1 ] && BIND_CLASH=skip || BIND_CLASH=ask; }   # (the recommended setup turns ask into skip, below)
[[ $BIND_CLASH =~ ^(ask|skip|replace|keep)$ ]] || die "--bind-clash must be ask, skip, replace or keep"
PROFILE_DIR=""
if [ -n "$PROFILE" ]; then   # a name under profiles/ (e.g. server) or a path to your own private profile folder
  if [ -d "$PROFILE" ] && [[ $PROFILE == */* ]]; then PROFILE_DIR=$(cd "$PROFILE" && pwd); PROFILE=$(basename "$PROFILE_DIR"); PROFILE=${PROFILE#jarvis-profile-}
  else PROFILE_DIR=$KIT_SRC/profiles/$PROFILE; fi
  [ -d "$PROFILE_DIR" ] || die "no profile '$PROFILE' (have: $(ls "$KIT_SRC/profiles" | tr '\n' ' '), or pass a path to your own profile folder)"
fi
[ -z "$ARG_NOTIFIER" ] || [[ $ARG_NOTIFIER =~ ^(desktop|file|dryrun|none)$ ]] || die "--notifier must be desktop, file, dryrun or none"
# a profile may name its modules (profile.env JARVIS_MODULES); the server module is headless and installs on its own
PROFILE_MODULES=""
[ -n "$PROFILE" ] && PROFILE_MODULES=$(sed -n 's/^JARVIS_MODULES="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "$PROFILE_DIR/profile.env" 2>/dev/null)
SERVER=0; [[ " $(tr ',' ' ' <<<"${ARG_MODULES:-$PROFILE_MODULES}") " == *" server "* ]] && SERVER=1
[ "$SERVER" = 1 ] && { DO_HYPR=0; DO_PLUGINS=0; }
# A Mac: no Hyprland and no Omarchy shell. The mac module brings Hammerspoon (keys, HUD, tray, menu bar) and launchd.
MAC_SKIP=()
if [ "$MAC" = 1 ]; then
  [ "$SERVER" = 1 ] && die "the server module is for a Linux server, not a Mac"
  DO_HYPR=0; DO_PLUGINS=0
  mapfile -t MAC_SKIP < <(grep -vE '^[[:space:]]*(#|$)' "$KIT_SRC/modules/mac/skip")
fi
# Windows: no Hyprland, no Omarchy shell, no systemd. The windows module brings Task Scheduler and the stand-ins.
# Its skip list fills MAC_SKIP too, so every check below that leaves out a skipped unit works for both.
if [ "$WIN" = 1 ]; then
  [ "$SERVER" = 1 ] && die "the server module is for a Linux server, not Windows"
  DO_HYPR=0; DO_PLUGINS=0
  mapfile -t MAC_SKIP < <(grep -vE '^[[:space:]]*(#|$)' "$KIT_SRC/modules/windows/skip")
fi
mac_skipped() { local p; for p in "${MAC_SKIP[@]}"; do [[ $1 == $p ]] && return 0; done; return 1; }   # patterns in modules/mac/skip (Windows: modules/windows/skip)

# Installing into a HOME that isn't your login home (a test, a container): never touch the live session.
REAL_HOME=$(real_home)
LIVE=1
if [ "$HOME" != "$REAL_HOME" ]; then
  LIVE=0; DO_SYSTEMD=0; DO_PLUGINS=0
  warn "HOME ($HOME) isn't your login home: files only (no systemd, no shell plugins, no Hyprland reload)."
fi
[ "$DRY" = 1 ] && info "Dry run: nothing will be written."
# Interactive installs ask two questions and use the recommended setup; --custom asks about everything.
INTERACTIVE=0; [ "$YES" != 1 ] && [ -t 0 ] && INTERACTIVE=1
SIMPLE=0; [ "$INTERACTIVE" = 1 ] && [ "$CUSTOM" = 0 ] && [ -z "$PROFILE" ] && [ "$SERVER" = 0 ] && [ -z "$ARG_MODULES" ] && SIMPLE=1
UPDATING=0; [ -n "${JARVIS_KIT_KEEP:-}" ] && UPDATING=1   # run by `jarvis-kit update`
[ "$SIMPLE" = 1 ] && [ "$BIND_CLASH" = ask ] && BIND_CLASH=skip   # a key you already use stays yours; doctor lists what was skipped

ask() {   # ask VAR "Question" default
  local __v=$1 q=$2 d=${3:-} a
  if [ "$YES" = 1 ] || [ ! -t 0 ]; then printf -v "$__v" '%s' "$d"; return; fi
  read -r -p "  $q${d:+ [$d]}: " a || true
  printf -v "$__v" '%s' "${a:-$d}"
}
yesno() {  # yesno "Question" default(y|n)
  local a d=${2:-n}
  if [ "$YES" = 1 ] || [ ! -t 0 ]; then [ "$d" = y ]; return; fi
  read -r -p "  $1 [$([ "$d" = y ] && echo Y/n || echo y/N)]: " a || true
  a=${a:-$d}; [[ $a =~ ^[Yy] ]]
}

# ---------------------------------------------------------------- settings (defaults < kit.env < profile < flags)
declare -A CFG=()
load_env_file() {
  local k v
  [ -f "$1" ] || return 0
  while IFS='=' read -r k v; do
    [[ $k =~ ^[A-Z][A-Z0-9_]*$ ]] || continue
    v=${v#\"}; v=${v%\"}; CFG[$k]=$v
  done < <(grep -E '^[A-Z][A-Z0-9_]*=' "$1")
}
set_default() { [ -n "${CFG[$1]+x}" ] || CFG[$1]=$2; }
cap() { local s=$1; printf '%s' "${s^}"; }

HAD_ENV=0; [ -f "$KIT_ENV" ] && HAD_ENV=1
load_env_file "$KIT_ENV"
[ -n "$PROFILE" ] && load_env_file "$PROFILE_DIR/profile.env"
# A team install (the default) or an outside one (JARVIS_TEAM in kit.env; see --team above). The flag decides, then
# what kit.env or the profile already says, then JARVIS_TEAM in the environment (the tests); with none of those it is a
# team install. Each of the five things a team install switches on has its own setting, which wins over JARVIS_TEAM:
# JARVIS_KIT_RULES, JARVIS_AUTO_UPDATE, JARVIS_TRUST_ALL, JARVIS_DO_SEND (1 or 0) and the work module in JARVIS_MODULES.
if [ -n "$ARG_TEAM" ]; then CFG[JARVIS_TEAM]=$ARG_TEAM
elif [ -z "${CFG[JARVIS_TEAM]+x}" ]; then
  if [[ ${JARVIS_TEAM:-} =~ ^[01]$ ]]; then CFG[JARVIS_TEAM]=$JARVIS_TEAM
  else CFG[JARVIS_TEAM]=1; fi
fi
[ "${CFG[JARVIS_TEAM]}" = 1 ] || CFG[JARVIS_TEAM]=0
TEAM=${CFG[JARVIS_TEAM]}
on_by_team() { local v=${CFG[$1]:-}; [[ $v =~ ^[01]$ ]] || v=$TEAM; [ "$v" = 1 ]; }   # on_by_team KEY: its own setting, else what the install is
team_unit_on() {   # team_unit_on UNIT: is this one of a module's UNITS_TEAM switched on here?
  case $1 in jarvis-kit-automerge.*) [ "${CFG[JARVIS_KIT_AUTOMERGE]:-0}" = 1 ] ;;   # one machine only: kit.env says which, never the team default
    jarvis-kit-update.*) on_by_team JARVIS_AUTO_UPDATE ;; jarvis-trust.*) on_by_team JARVIS_TRUST_ALL ;; *) [ "$TEAM" = 1 ] ;; esac
}
# A first install made from now on may be asked once, at the end, for an email for Jarvis news (jarvis-hello). Installs
# that were already here, a profile and the server are never asked.
[ "$HAD_ENV" = 0 ] && [ -z "$PROFILE" ] && [ "$SERVER" = 0 ] && set_default JARVIS_HELLO 1
set_default JARVIS_USER_NAME "$(cap "$(id -un)")"
set_default JARVIS_VOICE af_heart
set_default JARVIS_USER_CONTEXT "not told yet (edit JARVIS_USER_CONTEXT in ~/.config/jarvis/kit.env, then run jarvis-kit render)."
set_default JARVIS_COMPANY "your company"
set_default JARVIS_WORK_DIR '$HOME/Work'
set_default JARVIS_BRIEFS_DIR '$HOME/Work/briefs'
set_default JARVIS_WORK_CONTEXT '$HOME/Work/JARVIS-WORK.md'
set_default JARVIS_BACKLOG '$HOME/Work/BACKLOG.md'
for k in JARVIS_OPS_CONTACT JARVIS_GITHUB_ORG JARVIS_VERCEL_TEAM JARVIS_DISCORD_CONTACT JARVIS_DISCORD_SELF_NAME JARVIS_STYLE_DIR \
         JARVIS_FIXER_AGENT JARVIS_FIXER_NAME JARVIS_FIXER_REPO JARVIS_FIXER_REPORT_FROM JARVIS_FIXER_SUPABASE_PROJECT \
         JARVIS_FIXER_SUPABASE_ID JARVIS_FIXER_VERCEL_PROJECT JARVIS_FIXER_NOTES; do set_default $k ""; done
set_default JARVIS_SESSION_TITLE jarvis
set_default JARVIS_PANEL_ANTIGRAVITY 0   # 1 = Antigravity (agy) button in the bar panel, when agy is installed
set_default JARVIS_FIXER_ID report-fixer
set_default JARVIS_FIXER_BASE main
set_default JARVIS_FIXER_REPORT_SUBJECT "daily report"
set_default JARVIS_PLAYWRIGHT_MCP "$(command -v playwright-mcp 2>/dev/null || echo playwright-mcp)"
set_default JARVIS_CHROMIUM "$(command -v chromium 2>/dev/null || echo /usr/bin/chromium)"
if [ "$MAC" = 1 ]; then
  CFG[JARVIS_OS]=mac
  [ "${CFG[JARVIS_CHROMIUM]}" = /usr/bin/chromium ] && CFG[JARVIS_CHROMIUM]="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
fi
if [ "$WIN" = 1 ]; then
  CFG[JARVIS_OS]=windows
  # the agents' browser: Chrome if it's there, else Edge (on every Windows 10/11). Kept as C:/... so Node (Playwright
  # MCP) and Git Bash both read it. An old /c/... value from an earlier install is turned into that form too.
  win_browser() {
    local k p
    for k in 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe' \
             'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe'; do
      p=$(MSYS2_ARG_CONV_EXCL='*' reg query "$k" /ve 2>/dev/null | tr -d '\r' | sed -n 's/^ *(Default) *REG_[A-Z_]* *//p')
      [ -n "$p" ] && [ -f "$(cygpath -u "$p")" ] && { cygpath -m "$p"; return; }
    done
    for p in "/c/Program Files/Google/Chrome/Application/chrome.exe" "/c/Program Files (x86)/Google/Chrome/Application/chrome.exe" \
             "$(cygpath -u "${LOCALAPPDATA:-C:/nowhere}")/Google/Chrome/Application/chrome.exe" \
             "/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe" "/c/Program Files/Microsoft/Edge/Application/msedge.exe"; do
      [ -f "$p" ] && { cygpath -m "$p"; return; }
    done
    return 1
  }
  case ${CFG[JARVIS_CHROMIUM]} in
    /usr/bin/chromium|"") CFG[JARVIS_CHROMIUM]=$(win_browser) || CFG[JARVIS_CHROMIUM]="" ;;
    /[a-z]/*) CFG[JARVIS_CHROMIUM]=$(cygpath -m "${CFG[JARVIS_CHROMIUM]}") ;;
  esac
fi
[ -n "$ARG_NAME" ] && CFG[JARVIS_USER_NAME]=$ARG_NAME
[ -n "$ARG_VOICE" ] && CFG[JARVIS_VOICE]=$ARG_VOICE
[ -n "$ARG_VOICE_NAME" ] && CFG[JARVIS_VOICE_NAME]=$ARG_VOICE_NAME
if [ "$SERVER" = 1 ]; then   # headless team server: no voice, no desktop; messages go to files + status.json
  CFG[JARVIS_HEADLESS]=1
  set_default JARVIS_NOTIFIER file
  set_default JARVIS_MAX_AGENTS 3
  set_default JARVIS_PR_BASE dev
  set_default JARVIS_PR_ALLOWED_BASES dev
  set_default JARVIS_TZ "$(timedatectl show -p Timezone --value 2>/dev/null || echo UTC)"
  set_default JARVIS_DATA_DIR '$HOME/jarvis-data'
  set_default JARVIS_REPORTS_DIR '$HOME/jarvis-data/reports'
  set_default JARVIS_REPOS_DIR '$HOME/repos'
  set_default JARVIS_BACKUP_DIR '$HOME/jarvis-backups'
  set_default JARVIS_STATUS_BIND 127.0.0.1:8787
  set_default JARVIS_DISPLAY :99
  CFG[JARVIS_WORK_DIR]='$HOME/repos'
  pw=$(ls -d "$HOME"/.cache/ms-playwright/chromium-*/chrome-linux*/chrome 2>/dev/null | tail -1 || true)
  [ -n "$pw" ] && [ "${CFG[JARVIS_CHROMIUM]}" = /usr/bin/chromium ] && CFG[JARVIS_CHROMIUM]=$pw
fi
[ -n "$ARG_NOTIFIER" ] && CFG[JARVIS_NOTIFIER]=$ARG_NOTIFIER

info "jarvis-kit ${VERSION:-} installer"
[ "$SIMPLE" = 1 ] && say_ "  Two questions, then it installs the recommended setup. Press Enter to take the answer in [brackets]."
ask v "Your first name (what Jarvis calls you)" "${CFG[JARVIS_USER_NAME]}"; CFG[JARVIS_USER_NAME]=$v
if [ "$SIMPLE" = 1 ]; then
  ctx_default=${CFG[JARVIS_USER_CONTEXT]}; [[ $ctx_default == "not told yet"* ]] && ctx_default=""
  say_ "  In one line, what do you do? e.g. \"Partner: sales, proposals and client calls\" or \"Developer on the PDM app\""
  ask v "About you (Enter to skip)" "$ctx_default"; [ -n "$v" ] && CFG[JARVIS_USER_CONTEXT]=$v
fi
old_voice=${CFG[JARVIS_VOICE]}
if [ "$SERVER" = 1 ] || [ "$SIMPLE" = 1 ]; then :   # no voice on a server; the recommended setup keeps the default voice
elif [ "$YES" != 1 ] && [ -t 0 ]; then
  say_ "  Voices (Kokoro): af_heart af_nicole af_bella af_sarah am_michael am_adam bf_emma bf_isabella bm_george bm_lewis"
fi
if [ "$SIMPLE" = 1 ]; then CFG[JARVIS_VOICE_NAME]=${CFG[JARVIS_VOICE_NAME]:-$(cap "${CFG[JARVIS_VOICE]#*_}")}
elif [ "$SERVER" != 1 ]; then
  ask v "Voice" "${CFG[JARVIS_VOICE]}"; CFG[JARVIS_VOICE]=$v
  vdefault=${CFG[JARVIS_VOICE]#*_}; vdefault=$(cap "$vdefault")
  # a new voice gets a new name unless one was given
  [ -z "$ARG_VOICE_NAME" ] && [ "${CFG[JARVIS_VOICE]}" != "$old_voice" ] && CFG[JARVIS_VOICE_NAME]=""
  ask v "What the voice is called" "${CFG[JARVIS_VOICE_NAME]:-$vdefault}"; CFG[JARVIS_VOICE_NAME]=$v
else CFG[JARVIS_VOICE_NAME]=Jarvis; fi

# ---------------------------------------------------------------- modules
default_modules="core agents work desktop"
[ "$TEAM" = 1 ] || default_modules="core agents desktop"   # the work module is built around one company's way of working: yours to add
[ -n "${CFG[JARVIS_MODULES]:-}" ] && [ -z "$PROFILE" ] && default_modules=${CFG[JARVIS_MODULES]}
[ -n "$PROFILE_MODULES" ] && default_modules=$PROFILE_MODULES
if [ "$MAC" = 1 ]; then   # the desktop module is Hyprland's window management: macOS has its own
  default_modules=$(for m in $default_modules; do [ "$m" = desktop ] || printf '%s ' "$m"; done)
fi
[ "$WIN" = 1 ] && default_modules="core agents$([ "$TEAM" = 1 ] && echo " work" || true)"   # Windows: no desktop module (Windows has its own); self is opt-in; work only in a team install
if [ -z "$ARG_MODULES" ] && [ "$YES" != 1 ] && [ -t 0 ] && [ "$SIMPLE" != 1 ]; then
  say_ ""; say_ "  Modules (core is always installed):"
  for m in $ALL_MODULES; do printf '    %-8s %s\n' "$m" "$(module_conf "$m" DESC)"; done
  say_ "    (work is built around one company's way of working: a Gmail and Calendar brief, a backlog, a night shift; self is opt-in self-tracking; server is headless and installs alone)"
  ask ARG_MODULES "Modules" "$default_modules"
fi
MODULES=" core "
for m in $(tr ',' ' ' <<<"${ARG_MODULES:-$default_modules}"); do
  [[ " $ALL_MODULES " == *" $m "* ]] || die "unknown module: $m (have: $ALL_MODULES)"
  [ "$m" = mac ] && { [ "$MAC" = 1 ] && continue || die "the mac module is added by itself on a Mac; it can't be installed on Linux"; }
  [ "$MAC" = 1 ] && [[ $m == desktop || $m == server ]] && die "the $m module isn't for a Mac (desktop is Hyprland window management; macOS has its own)"
  [ "$m" = windows ] && { [ "$WIN" = 1 ] && continue || die "the windows module is added by itself on Windows; it can't be installed here"; }
  [ "$WIN" = 1 ] && [[ $m == desktop || $m == server ]] && die "the $m module isn't for Windows (desktop is Hyprland window management; server is a headless Linux box)"
  [[ $MODULES == *" $m "* ]] || MODULES="$MODULES$m "
done
[ "$MAC" = 1 ] && MODULES="${MODULES}mac "
[ "$WIN" = 1 ] && MODULES="${MODULES}windows "
if [[ $MODULES == *" server "* ]]; then
  for m in desktop self; do [[ $MODULES == *" $m "* ]] && die "the server module is headless: it can't be combined with $m"; done
  [ "$SERVER" = 1 ] || die "server must be chosen up front (--modules server or --profile server)"
  MODULES=" server "   # core/agents/work aren't installed whole: server borrows their headless scripts (module.conf BORROW)
fi
MODULES=$(xargs <<<"$MODULES"); CFG[JARVIS_MODULES]=$MODULES
[ -n "$PROFILE" ] && CFG[JARVIS_PROFILE]=$PROFILE
info "Modules: $MODULES${PROFILE:+ (profile: $PROFILE)}"

if has_module work && [ "$YES" != 1 ] && [ -t 0 ] && [ -z "$PROFILE" ] && [ "$SIMPLE" != 1 ]; then
  say_ "  Work module settings (leave blank to skip; all editable later in ~/.config/jarvis/kit.env):"
  for q in "JARVIS_COMPANY|Company" "JARVIS_USER_CONTEXT|One line about your role and products, for the persona" \
           "JARVIS_GITHUB_ORG|GitHub org of your product repos" "JARVIS_VERCEL_TEAM|Vercel team slug" \
           "JARVIS_OPS_CONTACT|Who handles keys/billing (agents name them when blocked)" \
           "JARVIS_DISCORD_CONTACT|Who you DM most on Discord" "JARVIS_DISCORD_SELF_NAME|Your Discord display name"; do
    ask v "${q#*|}" "${CFG[${q%%|*}]}"; CFG[${q%%|*}]=$v
  done
fi

# ---------------------------------------------------------------- dependencies
# Jarvis for Linux is made for Omarchy (Arch with Hyprland): its keys, HUD, bar panel and voice all lean on it. On
# another Linux a real install stops here instead of leaving half of itself behind (--any-linux installs regardless;
# the team server, a dry run, an install into a throwaway HOME and an install that is already here are not asked).
if [ "$MAC" != 1 ] && [ "$WIN" != 1 ] && [ "$SERVER" != 1 ] && [ "$LIVE" = 1 ] && [ "$DRY" != 1 ] && [ "$ANY_LINUX" != 1 ] && [ "$HAD_ENV" != 1 ] \
   && ! command -v omarchy >/dev/null 2>&1 && ! command -v hyprctl >/dev/null 2>&1; then
  die "this doesn't look like Omarchy (no omarchy or hyprctl command). Jarvis for Linux needs Omarchy: https://omarchy.org. Nothing was installed. To install anyway: ./install.sh --any-linux"
fi
info "Checking dependencies"
missing=(); optmissing=()
for m in $MODULES; do
  for d in $(module_deps "$m" DEPS); do have_dep "$d" || missing+=("$d ($m)"); done
  for d in $(module_deps "$m" OPTDEPS); do have_dep "$d" || optmissing+=("$d ($m)"); done
done
if [ ${#missing[@]} -gt 0 ]; then
  warn "missing: ${missing[*]}"
  pkgs=(); others=()
  for d in "${missing[@]}"; do d=${d%% *}; p=$(pkg_of "$d"); if [ -n "$p" ]; then [[ " ${pkgs[*]} " == *" $p "* ]] || pkgs+=("$p"); else others+=("$d"); fi; done
  if [ ${#pkgs[@]} -gt 0 ]; then
    if [ "$INTERACTIVE" = 1 ] && [ "$DRY" != 1 ] && [ "$LIVE" = 1 ] && command -v omarchy-pkg-add >/dev/null \
       && yesno "Install them now with: omarchy pkg add ${pkgs[*]} (asks your password)?" y; then
      omarchy-pkg-add "${pkgs[@]}" && ok "installed ${pkgs[*]}" || warn "couldn't install them all: run omarchy pkg add ${pkgs[*]}"
    else say_ "    fix: $(pkg_cmd) ${pkgs[*]}"; fi
  fi
  for d in "${others[@]}"; do command -v "$d" >/dev/null 2>&1 || say_ "    fix for $d: $(fix_of "$d")"; done
  say_ "    (the install carries on; Jarvis features that need these won't work until they're there)"
else ok "all required commands found"; fi
[ ${#optmissing[@]} -gt 0 ] && say_ "  ${c_dim}-${c_off} optional, not installed (fine to ignore): ${optmissing[*]}"

# ---------------------------------------------------------------- optional units
declare -a OPT_UNITS=()
for m in $MODULES; do
  # (a module's UNITS_TEAM are on by themselves in a team install; one that is switched off is asked like the optional ones)
  for u in $(module_conf "$m" UNITS_OPTIONAL) $(for t in $(module_conf "$m" UNITS_TEAM); do team_unit_on "$t" || printf '%s ' "$t"; done); do
    { [ "$MAC" = 1 ] || [ "$WIN" = 1 ]; } && mac_skipped ".config/systemd/user/$u" && continue
    if [[ ",$ARG_WITH," == *",$u,"* ]]; then OPT_UNITS+=("$u")
    elif [ "$u" = jarvis-kit-automerge.timer ]; then continue   # not asked: JARVIS_KIT_AUTOMERGE=1 in kit.env on the one machine
    elif [ -z "$ARG_WITH" ] && [ "$YES" != 1 ] && [ -t 0 ] && [ "$SIMPLE" != 1 ]; then
      case $u in
        jarvis-wake.service) q='"Hey Jarvis" wake word (always-on mic, local; needs jarvis-kit setup-wake)' ;;
        jarvis-gestures.service) q='Hand gestures (webcam, local; needs jarvis-kit setup-gestures)' ;;
        jarvis-power.service) q='Battery saver (pauses gestures while unplugged)' ;;
        jarvis-gh-token-env.service) q="GitHub token for background jobs: gh's token is read once at login into the user services' memory, so gh stops asking gnome-keyring on every call (that can crash the keyring)" ;;
        jarvis-crashfix.service) q='Crash fixer (Claude diagnoses and fixes crashes; replaces Omarchy crash toasts)' ;;
        jarvis-agents-review.timer) q='Agents review on weekdays at 12:15: a read-only look at your scheduled agents that suggests small improvements (questions always wait for you)' ;;
        jarvis-autopilot.timer) q='Autopilot (hands backlog items to agents every 10 min)' ;;
        jarvis-report-fixer.timer) q='Daily-report fixer at 09:00 (configure JARVIS_FIXER_* first)' ;;
        jarvis-watch.timer) q='Watcher every 10 min: PR conflicts → agent, merges handled, a comment-only review of new agent PRs, disk guardian' ;;
        jarvis-metrics-review.timer) q='Monday 08:00 SEO + conversion review per product (needs ~/.config/jarvis/metrics-review.json)' ;;
        jarvis-seo-daily.timer) q='Daily 07:00 SEO review per product that fills the backlog (needs ~/.config/jarvis/seo-daily.json)' ;;
        jarvis-liability-scan.timer) q='Liability scan Mon + Thu 08:40: security and business risks in your project repos, fixes sent to each product agent (a PR, never merged)' ;;
        jarvis-parity-daily.timer) q='Daily 07:30 parity check: a product and its sibling sites, drift report + overdue-port tasks in the Hub, no AI (needs ~/.config/jarvis/parity.json)' ;;
        jarvis-spare.timer) q='Spare-capacity offers in the Hub (needs the Hub MCP; hub.enabled in server.json)' ;;
        jarvis-issues.timer) q='GitHub issues labelled jarvis → tasks (github_issues in server.json)' ;;
        jarvis-display.service|jarvis-novnc.service) q="$u: virtual display + noVNC to watch the agents' browser (apt: xvfb x11vnc novnc websockify)" ;;
        jarvis-night.timer) q='Night shift (jtask --for claude) at 02:00' ;;
        jarvis-discord.service) q='Discord DM alerts (reads new Discord DMs aloud; off unless you use Discord)' ;;
        jarvis-kit-update.timer) q='Automatic kit updates at 09:00 and 14:00: fetches the kit and installs what is new without asking (otherwise: run jarvis-kit update when you want)' ;;
        jarvis-trust.path|jarvis-trust.timer) q="$u: every folder under your work folder is marked trusted for Claude Code, so it never asks \"Do you trust this folder?\" there" ;;
        jarvis-personal.timer) q='Personal features timer (wind-down line, daily question; nothing happens until you switch them on in ~/.config/jarvis/personal/settings.env)' ;;
        *) q=$u ;;
      esac
      yesno "Enable: $q?" n && OPT_UNITS+=("$u")
    fi
  done
done

# live background: the Jarvis HUD lives behind your windows (jarvis-theme on); laptops only
if [ "$SERVER" = 1 ] || ! has_module core; then LIVE_BG=0
elif [ "$MAC" = 1 ]; then LIVE_BG=0   # on a Mac the island under the notch is the default; jarvis-theme on|overlay are opt-in
elif [ "$WIN" = 1 ]; then LIVE_BG=0   # the live background is Hyprland's
elif [ -z "$LIVE_BG" ] && [ "$SIMPLE" = 1 ]; then LIVE_BG=1
elif [ -z "$LIVE_BG" ]; then yesno "Live Jarvis background (HUD behind your windows, windows slightly see-through; jarvis-theme off undoes it)?" y && LIVE_BG=1 || LIVE_BG=0; fi

# ---------------------------------------------------------------- Windows: next to another Claude Code setup
# Other tools' hooks in ~/.claude/settings.json, or a CLAUDE.md of your own, mean this PC already has a working setup.
# Then Jarvis leaves both files exactly as they are (unless --allow-claude-hooks / --allow-claude-md), its own Claude
# runs don't fire those hooks (JARVIS_CLAUDE_ISOLATE=1: jarvis-claude adds --setting-sources ""), and only the talk key
# is switched on (unless --allow-background-jobs): nothing of Jarvis's starts Claude on its own.
OTHERS_HOOKS=0; OTHERS_MD=0; COEXIST=0; n_others=0
CH_SRC=$KIT_SRC/modules/mac/home/.local/share/jarvis/mac/claude-hooks.py
claude_hooks() {   # claude_hooks CMD: the kit's claude-hooks.py on this HOME's settings.json (never another HOME's)
  local s=$HOME/.claude/settings.json ch=$CH_SRC
  [ -f "$HOME/.local/share/jarvis/mac/claude-hooks.py" ] && [ "$1" != diff ] && [ "$1" != foreign ] && ch=$HOME/.local/share/jarvis/mac/claude-hooks.py
  if [ "$WIN" = 1 ]; then s=$(cygpath -w "$s"); ch=$(cygpath -w "$ch"); fi
  CLAUDE_SETTINGS=$s PYTHONUTF8=1 python3 "$ch" "$@"
}
if [ "$WIN" = 1 ]; then
  if [ -f "$HOME/.claude/settings.json" ]; then
    n_others=$(claude_hooks foreign 2>/dev/null) || n_others="?"
    [ "$n_others" = 0 ] || OTHERS_HOOKS=1   # unreadable counts as someone else's too
  fi
  [ -f "$HOME/.claude/CLAUDE.md" ] && tr -d '\r' < "$HOME/.claude/CLAUDE.md" \
    | grep -vxE '|# Jarvis (kit|for Mac) rules \(added by jarvis-kit\)|@~/\.config/jarvis/(kit|mac)-rules\.md' | grep -q '[^[:space:]]' && OTHERS_MD=1
  { [ "$OTHERS_HOOKS" = 1 ] || [ "$OTHERS_MD" = 1 ]; } && COEXIST=1
  if [ "$COEXIST" = 1 ]; then
    info "Next to your other Claude Code setup"
    [ "$OTHERS_HOOKS" = 1 ] && say_ "  ~/.claude/settings.json has $n_others hook(s) of other tools: $([ "$ALLOW_HOOKS" = 1 ] && echo "Jarvis adds its own next to them (--allow-claude-hooks)" || echo "left exactly as it is (--allow-claude-hooks adds Jarvis's)")"
    [ "$OTHERS_MD" = 1 ] && say_ "  ~/.claude/CLAUDE.md is yours: $([ "$ALLOW_MD" = 1 ] && echo "Jarvis adds its one rules line (--allow-claude-md)" || echo "left exactly as it is (--allow-claude-md adds Jarvis's rules line)")"
    if [ "$OTHERS_HOOKS" = 1 ]; then
      [ -n "${CFG[JARVIS_CLAUDE_ISOLATE]:-}" ] || CFG[JARVIS_CLAUDE_ISOLATE]=1
      say_ "  Jarvis's own Claude runs: $([ "${CFG[JARVIS_CLAUDE_ISOLATE]}" = 1 ] && echo "without those hooks (kit.env JARVIS_CLAUDE_ISOLATE=1)" || echo "with those hooks (kit.env JARVIS_CLAUDE_ISOLATE=${CFG[JARVIS_CLAUDE_ISOLATE]})")"
    fi
    say_ "  Background jobs: $([ "$ALLOW_JOBS" = 1 ] && echo "switched on (--allow-background-jobs)" || echo "only the talk key; the timed jobs stay off (--allow-background-jobs)")"
  fi
fi

# ---------------------------------------------------------------- files
# Config files you're likely to have edited are kept if they exist (unless --overwrite-config or a profile file).
keep_if_exists() {
  case $1 in
    .config/jarvis/*|.config/voice-command/*|.config/glow/jarvis.json|.config/swipes/*|.config/hypr/swipes.lua) return 0 ;;
  esac; return 1
}
# The files of a home tree to install: never Python bytecode (a __pycache__ that running a script from the kit leaves).
home_files() { find "$1" -type f -not -path '*/__pycache__/*' -not -name '*.pyc' -print0; }
declare -A SRC_OF=() FROM_PROFILE=() PROVIDED=()
for m in $ALL_MODULES; do
  [ -d "$KIT_SRC/modules/$m/home" ] || continue
  while IFS= read -r -d '' f; do
    rel=${f#"$KIT_SRC/modules/$m/home/"}; t=${rel%.tmpl}
    PROVIDED[$t]=1
    has_module "$m" && SRC_OF[$t]=$f
  done < <(home_files "$KIT_SRC/modules/$m/home")
done
# a module may install single files from another module (server: the headless scripts of core/agents/work)
for m in $MODULES; do
  for b in $(module_conf "$m" BORROW); do
    f=$KIT_SRC/modules/${b%%:*}/home/${b#*:}; [ -f "$f" ] || die "$m borrows a missing file: $b"
    t=${b#*:}; SRC_OF[${t%.tmpl}]=$f
  done
done
# A Mac: leave out what only works on Omarchy (modules/mac/skip), then add the Mac versions of each chosen module's
# desktop-bound scripts (modules/mac/home-<module>/). modules/mac/home itself came in with the mac module above.
if [ "$MAC" = 1 ]; then
  for t in "${!SRC_OF[@]}"; do
    [[ ${SRC_OF[$t]} == "$KIT_SRC/modules/mac/"* ]] && continue
    mac_skipped "$t" && unset "SRC_OF[$t]"
  done
  for m in $MODULES; do
    d=$KIT_SRC/modules/mac/home-$m; [ -d "$d" ] || continue
    while IFS= read -r -d '' f; do
      rel=${f#"$d/"}; t=${rel%.tmpl}; PROVIDED[$t]=1; SRC_OF[$t]=$f
    done < <(home_files "$d")
  done
fi
# Windows: the same, with modules/windows/skip. The Windows versions (modules/windows/home) came in above, after core,
# so they already replace the Linux ones; files borrowed from the Mac module stay.
if [ "$WIN" = 1 ]; then
  for t in "${!SRC_OF[@]}"; do
    [[ ${SRC_OF[$t]} == "$KIT_SRC/modules/windows/"* || ${SRC_OF[$t]} == "$KIT_SRC/modules/mac/"* ]] && continue
    mac_skipped "$t" && unset "SRC_OF[$t]"
  done
  # Jarvis's hooks left out of settings.json (next to other tools'): the script that adds them has no use here. The
  # kit's own copy adds them later (./install.sh --allow-claude-hooks), and that run installs it.
  [ "$OTHERS_HOOKS" = 1 ] && [ "$ALLOW_HOOKS" != 1 ] && ! grep -q '^claudehooks ' "$MANIFEST" 2>/dev/null \
    && unset "SRC_OF[.local/share/jarvis/mac/claude-hooks.py]"
  for m in $MODULES; do
    d=$KIT_SRC/modules/windows/home-$m; [ -d "$d" ] || continue
    while IFS= read -r -d '' f; do
      rel=${f#"$d/"}; t=${rel%.tmpl}; PROVIDED[$t]=1; SRC_OF[$t]=$f
    done < <(home_files "$d")
  done
fi
if [ -n "$PROFILE" ] && [ -d "$PROFILE_DIR/home" ]; then
  while IFS= read -r -d '' f; do
    rel=${f#"$PROFILE_DIR/home/"}; t=${rel%.tmpl}
    if [ -n "${SRC_OF[$t]:-}" ] || [ -z "${PROVIDED[$t]:-}" ]; then SRC_OF[$t]=$f; FROM_PROFILE[$t]=1; fi
  done < <(home_files "$PROFILE_DIR/home")
fi

# Windows: a file already in your home that Jarvis didn't put there (not in its records, not written by it) is
# someone else's. Nothing is replaced then, unless --allow-replace (each one backed up first, put back on uninstall).
if [ "$WIN" = 1 ] && [ "$ALLOW_REPLACE" != 1 ]; then
  theirs=()
  while IFS= read -r t; do
    dst=$HOME/$t
    { [ -e "$dst" ] || [ -L "$dst" ]; } || continue
    [ "$OVERWRITE_CONFIG" != 1 ] && keep_if_exists "$t" && continue   # a settings file of yours: kept anyway
    grep -qxF "file $dst" "$MANIFEST" 2>/dev/null && continue
    [ -f "$KIT_STATE/installed.sha256" ] && awk -v f="$dst" 'substr($0, 67) == f { found = 1 } END { exit !found }' "$KIT_STATE/installed.sha256" && continue
    theirs+=("~/$t")
  done < <(printf '%s\n' "${!SRC_OF[@]}" | sort)
  if [ ${#theirs[@]} -gt 0 ]; then
    warn "these are in your home already and Jarvis didn't put them there: ${theirs[*]}"
    if [ "$DRY" = 1 ]; then say_ "  [dry-run] the install would stop here (--allow-replace replaces them, backed up first)"
    else die "nothing installed: rename or move those, or run again with --allow-replace (each is backed up first and put back on uninstall)"; fi
  fi
fi

# ---------------------------------------------------------------- kit.env
STAMP=$(date +%Y%m%d-%H%M%S); BACKUP_DIR=$KIT_STATE/backups/$STAMP
info "Writing $KIT_ENV"
pairs=(); for k in $(printf '%s\n' "${!CFG[@]}" | sort); do pairs+=("$k=${CFG[$k]}"); done
if [ "$DRY" = 1 ]; then printf '  %s\n' "${pairs[@]}"
else
  mkdir -p "$(dirname "$KIT_ENV")" "$KIT_STATE"
  grep -qxF "file $KIT_ENV" "$MANIFEST" 2>/dev/null || backup_file "$KIT_ENV"
  kitlib env-write "$KIT_ENV" "${pairs[@]}"
  grep -qxF "file $KIT_ENV" "$MANIFEST" 2>/dev/null || manifest_add file "$KIT_ENV"
  ok "kit.env written"
fi

info "Installing files into $HOME"
n_new=0; n_upd=0; n_kept=0; n_same=0
# Mac updates (jarvis-kit update): settings files under .config/jarvis and .config/voice-command get the kit's changes
# when you never edited them; next to one you edited, the kit's version is written as <file>.kit-new and listed in
# kit-new.list for the update report.
mac_config() { case $1 in .config/jarvis/*|.config/voice-command/*) return 0 ;; esac; return 1; }
kit_wrote() {   # kit_wrote FILE: FILE has a checksum line from the last install (the kit wrote it; not one you made)
  [ -f "$KIT_STATE/installed.sha256" ] && awk -v f="$1" 'substr($0, 67) == f { found = 1 } END { exit !found }' "$KIT_STATE/installed.sha256"
}
kit_new() {   # kit_new DST SRC: the kit's version of DST, next to it, when the kit has changed it since it wrote yours
  local t was; t=$(mktemp "${TMPDIR:-/tmp}/jarvis-kit.XXXXXX")
  if [[ $2 == *.tmpl ]]; then kitlib render "$KIT_ENV" "$2" "$t"; else cp -p "$2" "$t"; fi
  [[ $1 == "$HOME"/.config/jarvis/*.sh ]] && mac_shebang "$t"
  if cmp -s "$t" "$1"; then rm -f "$t"; rm -f "$1.kit-new"; return 0; fi   # yours already says the same
  was=$(awk -v f="$1" 'substr($0, 67) == f { print substr($0, 1, 64); exit }' "$KIT_STATE/installed.sha256" 2>/dev/null)
  if [ -n "$was" ] && [ "$(sha256sum < "$t" | cut -c1-64)" = "$was" ]; then rm -f "$t"; return 0; fi   # nothing new from the kit
  if ! cmp -s "$t" "$1.kit-new" 2>/dev/null; then mv "$t" "$1.kit-new"; else rm -f "$t"; fi
  echo "$1" >> "$KIT_STATE/kit-new.list"
}
[ "$MAC" = 1 ] && [ "$UPDATING" = 1 ] && [ "$DRY" != 1 ] && rm -f "$KIT_STATE/kit-new.list"
install_one() {   # install_one <target-rel> <src>
  local rel=$1 src=$2 dst=$HOME/$1 tmp
  if [ -n "${JARVIS_KIT_KEEP:-}" ] && [ -e "$dst" ] && grep -qxF "$dst" "$JARVIS_KIT_KEEP" 2>/dev/null; then   # jarvis-kit update: you edited it
    n_kept=$((n_kept+1))
    # A Mac: for a settings file you edited, the kit's new version goes next to yours as <file>.kit-new
    [ "$MAC" = 1 ] && [ "$DRY" != 1 ] && mac_config "$rel" && kit_new "$dst" "$src"
    return 0
  fi
  if [ -e "$dst" ] && [ "$OVERWRITE_CONFIG" != 1 ] && [ -z "${FROM_PROFILE[$rel]:-}" ] && keep_if_exists "$rel"; then
    # A Mac, during an update: a settings file still exactly as the kit wrote it (its checksum matches, so it isn't in
    # JARVIS_KIT_KEEP) takes the kit's new version, backed up first. Anything else stays yours.
    if [ "$MAC" = 1 ] && [ "$UPDATING" = 1 ] && mac_config "$rel" && kit_wrote "$dst"; then
      # a copy in this run's backups folder (not recorded for uninstall: it is the kit's old version, not yours)
      [ "$DRY" = 1 ] || { mkdir -p "$(dirname "$BACKUP_DIR/$rel")"; cp -a "$dst" "$BACKUP_DIR/$rel"; }
    else n_kept=$((n_kept+1)); [ "$DRY" = 1 ] && printf '  %s[dry-run]%s keep your %s\n' "$c_dim" "$c_off" "$rel"; return 0; fi
  fi
  if [ "$DRY" = 1 ]; then
    if [[ $src != *.tmpl ]] && [ -e "$dst" ] && cmp -s "$src" "$dst"; then n_same=$((n_same+1)); return 0; fi
    printf '  %s[dry-run]%s %s %s%s\n' "$c_dim" "$c_off" "$([ -e "$dst" ] && echo 'replace (backed up)' || echo add)" "~/$rel" "$([[ $src == *.tmpl ]] && echo '  (template)')"
    if [ -e "$dst" ]; then n_upd=$((n_upd+1)); else n_new=$((n_new+1)); fi; return 0
  fi
  mkdir -p "$(dirname "$dst")"
  tmp=$(mktemp "${TMPDIR:-/tmp}/jarvis-kit.XXXXXX")
  if [[ $src == *.tmpl ]]; then cp -p "$src" "$tmp"; kitlib render "$KIT_ENV" "$src" "$tmp"; else cp -p "$src" "$tmp"; fi
  [ "$MAC" = 1 ] && [[ $rel == .local/bin/* || $rel == .config/jarvis/*.sh ]] && mac_shebang "$tmp"
  [ "$WIN" = 1 ] && [[ $rel == .local/bin/* || $rel == .config/jarvis/*.sh ]] && win_shebang "$tmp"
  if [ -e "$dst" ] && cmp -s "$tmp" "$dst"; then rm -f "$tmp"; n_same=$((n_same+1))
  else
    if [ -e "$dst" ]; then grep -qxF "file $dst" "$MANIFEST" 2>/dev/null || backup_file "$dst"; n_upd=$((n_upd+1)); else n_new=$((n_new+1)); fi
    mv "$tmp" "$dst"
  fi
  grep -qxF "file $dst" "$MANIFEST" 2>/dev/null || manifest_add file "$dst"
  if [[ $src == *.tmpl ]]; then   # remembered so `jarvis-kit render` can refill it from kit.env later
    grep -qxF "template $dst ${src#"$KIT_SRC"/}" "$MANIFEST" 2>/dev/null || manifest_add template "$dst" "${src#"$KIT_SRC"/}"
  fi
}
while IFS= read -r t; do install_one "$t" "${SRC_OF[$t]}"; done < <(printf '%s\n' "${!SRC_OF[@]}" | sort)
ok "$n_new added, $n_upd replaced (backed up), $n_same unchanged, $n_kept of your config files kept"

# the kit itself, so `jarvis-kit uninstall|doctor|render` work after this folder is gone
info "Installing the jarvis-kit command"
if [ "$DRY" = 1 ]; then say_ "  [dry-run] copy the kit to $KIT_STATE/kit and link ~/.local/bin/jarvis-kit"
elif [ "$KIT_SRC" != "$KIT_STATE/kit" ]; then
  rm -rf "$KIT_STATE/kit.new"; mkdir -p "$KIT_STATE/kit.new"
  # (not bytecode, and not ./.claude: Claude Code's own folder in a clone, with its worktrees, isn't part of the kit)
  (cd "$KIT_SRC" && tar --exclude=.git --exclude='*/build' --exclude=__pycache__ --exclude='*.pyc' --exclude=./.claude -cf - .) \
    | tar -C "$KIT_STATE/kit.new" -xf -
  rm -rf "$KIT_STATE/kit"; mv "$KIT_STATE/kit.new" "$KIT_STATE/kit"
  mkdir -p "$HOME/.local/bin"
  if [ "$WIN" = 1 ]; then   # Git Bash copies a symlink instead of linking: the copy wouldn't find the kit beside it
    rm -f "$HOME/.local/bin/jarvis-kit"
    printf '#!/bin/bash
# jarvis-kit, the kit'"'"'s own command (on Windows a launcher: Git Bash can'"'"'t link it)
exec bash %q "$@"
'       "$KIT_STATE/kit/bin/jarvis-kit" > "$HOME/.local/bin/jarvis-kit" && chmod +x "$HOME/.local/bin/jarvis-kit"
  else ln -sfn "$KIT_STATE/kit/bin/jarvis-kit" "$HOME/.local/bin/jarvis-kit"; fi
  grep -qxF "file $HOME/.local/bin/jarvis-kit" "$MANIFEST" || manifest_add file "$HOME/.local/bin/jarvis-kit"
  grep -qxF "dir $KIT_STATE/kit" "$MANIFEST" || manifest_add dir "$KIT_STATE/kit"
  ok "jarvis-kit → $KIT_STATE/kit"
fi

# ---------------------------------------------------------------- kit rules for Claude (keep everyone in sync)
# Every Jarvis reads ~/.config/jarvis/kit-rules.md through one import line in ~/.claude/CLAUDE.md, so changes made
# on any machine get pushed back to the kit. Adds the line once; never touches the rest of the file.
# The rules tell Claude to commit and push Jarvis changes to the kit. On in a team install; JARVIS_KIT_RULES=0 in kit.env
# (jarvis-ctl set pushrule off) or an outside install leaves the line out, and takes it out if it was there.
RULES_IMPORT="@~/.config/jarvis/kit-rules.md"
CMD=$HOME/.claude/CLAUDE.md
EOL='\n'; [ -f "$CMD" ] && [ -n "$(tr -cd '\r' < "$CMD" | head -c 1)" ] && EOL='\r\n'   # a CRLF file gets CRLF lines
if ! on_by_team JARVIS_KIT_RULES; then   # switched off (or an outside install): the line comes out if an earlier install put it there
  if tr -d '\r' < "$CMD" 2>/dev/null | grep -qxF "$RULES_IMPORT"; then
    if [ "$DRY" = 1 ]; then say_ "  [dry-run] take $RULES_IMPORT out of ~/.claude/CLAUDE.md"
    else
      cp -p "$CMD" "$CMD.bak.$(date +%s)"
      # (BINMODE=3: Git Bash's awk would turn CRLF lines into LF ones)
      awk -v BINMODE=3 -v want="$RULES_IMPORT" '{ l = $0; sub(/\r$/, "", l) } l == want || l == "# Jarvis kit rules (added by jarvis-kit)" { next } { print }' "$CMD" > "$CMD.jk" || true
      cat "$CMD.jk" > "$CMD"; rm -f "$CMD.jk"
      ok "kit rules taken out of ~/.claude/CLAUDE.md (pushing changes to the kit is switched off)"
    fi
  fi
elif tr -d '\r' < "$CMD" 2>/dev/null | grep -qxF "$RULES_IMPORT"; then :   # already there
elif [ "$WIN" = 1 ] && [ "$OTHERS_MD" = 1 ] && [ "$ALLOW_MD" != 1 ]; then
  say_ "  ~/.claude/CLAUDE.md left as it is (--allow-claude-md adds Jarvis's rules line)"
elif [ "$DRY" = 1 ]; then
  say_ "  [dry-run] ~/.claude/CLAUDE.md$([ -f "$CMD" ] || echo ' (a new file)'): these lines added at its end"
  printf '      +\n      +# Jarvis kit rules (added by jarvis-kit)\n      +%s\n' "$RULES_IMPORT"
else
  mkdir -p "$HOME/.claude"
  if [ "$WIN" = 1 ]; then pristine_save "$CMD"   # an exact copy for uninstall, kept in the kit's folder (not in ~/.claude)
  else [ -f "$CMD" ] && cp -p "$CMD" "$CMD.bak.$(date +%s)"; fi
  [ -f "$CMD" ] || manifest_add claudemdnew "$CMD"   # uninstall takes a file it made away again
  printf "${EOL}# Jarvis kit rules (added by jarvis-kit)${EOL}%s${EOL}" "$RULES_IMPORT" >> "$CMD" && ok "kit rules linked in ~/.claude/CLAUDE.md"
  [ "$WIN" = 1 ] && pristine_mark "$CMD"
fi
# On a Mac, also what every Claude session there should know (jarvis-mac, who may do what, asking before anything
# irreversible): ~/.config/jarvis/mac-rules.md, one more import line.
MAC_RULES_IMPORT="@~/.config/jarvis/mac-rules.md"
if [ "$MAC" = 1 ] && [ "$DRY" != 1 ] && ! grep -qxF "$MAC_RULES_IMPORT" "$HOME/.claude/CLAUDE.md" 2>/dev/null; then
  mkdir -p "$HOME/.claude"
  printf '\n# Jarvis for Mac rules (added by jarvis-kit)\n%s\n' "$MAC_RULES_IMPORT" >> "$HOME/.claude/CLAUDE.md" && ok "Mac rules linked in ~/.claude/CLAUDE.md"
fi

# ---------------------------------------------------------------- Mac: Hammerspoon (keys, HUD, tray, menu bar), Claude Code hooks
if [ "$MAC" = 1 ]; then
  info "Hammerspoon"
  HS=$HOME/.hammerspoon/init.lua
  HS_INCLUDE='pcall(require, "jarvis") -- jarvis-kit: Jarvis for Mac (remove with: jarvis-kit uninstall)'
  if grep -qF 'require, "jarvis")' "$HS" 2>/dev/null; then ok "already loaded from ~/.hammerspoon/init.lua"
  elif [ "$DRY" = 1 ]; then say_ "  [dry-run] back up ~/.hammerspoon/init.lua and append: $HS_INCLUDE"
  else
    mkdir -p "$HOME/.hammerspoon"; [ -f "$HS" ] && backup_file "$HS"
    printf '\n%s\n' "$HS_INCLUDE" >> "$HS"; manifest_add hsinclude "$HS"; ok "loaded from ~/.hammerspoon/init.lua (backed up first)"
  fi
  # Your own Terminal finds Jarvis's commands (jarvis, jarvis-mac, jarvis doctor, jarvis-agents, and Claude Code, which
  # also lives in ~/.local/bin) and the Mac's stand-in for systemctl that the guides use: one marked line in the login
  # file of zsh (the Mac's shell) and in the one bash reads (see mac_login_file), whatever $SHELL says now: this may be
  # run from another shell than the one Terminal opens. Added once, on updates too; uninstall takes it out again (and
  # removes a file it had to create, when nothing else was added to it).
  for rc in "$(mac_login_file zsh)" "$(mac_login_file bash)"; do
    grep -qF '# added by jarvis-kit' "$rc" 2>/dev/null && continue
    if [ "$DRY" = 1 ]; then say_ "  [dry-run] add Jarvis's folders to PATH in $rc"; continue; fi
    [ -e "$rc" ] || manifest_add pathnew "$rc"
    printf '\n%s\n' "$MAC_PATH_LINE" >> "$rc"; manifest_add pathline "$rc"
    ok "Terminal finds Jarvis's commands (one line in ${rc/#$HOME/\~}): open a new Terminal window to use them"
  done
  [ "${SHELL##*/}" = fish ] && warn "your shell is fish: run  fish_add_path ~/.local/bin ~/.local/share/jarvis/mac/shims  so Terminal finds Jarvis's commands"
  # The Jarvis keys (Hammerspoon) and the background jobs (launchd) don't start with a terminal's PATH. Remember this
  # terminal's folders, so claude, node or gh installed outside Homebrew (nvm, /usr/local/bin ...) are found there too.
  # env.sh reads the file. Only from a terminal: an update started by launchd has nothing worth remembering.
  if [ "$DRY" != 1 ] && { [ -t 0 ] || [ -n "${JARVIS_TERMINAL_PATH:-}" ]; }; then
    mp=""; IFS=: read -ra _mp <<<"${JARVIS_TERMINAL_PATH:-$PATH}"
    for _p in "${_mp[@]}"; do
      case $_p in /*) ;; *) continue ;; esac                                             # real folders only
      case $_p in "$HOME/.local/share/jarvis/mac/shims"|*/libexec/gnubin) continue ;; esac   # the kit's own, added by env.sh
      case ":$mp:" in *":$_p:"*) ;; *) mp="${mp:+$mp:}$_p" ;; esac
    done
    mkdir -p "$HOME/.config/jarvis"; printf '%s\n' "$mp" > "$HOME/.config/jarvis/mac-path"
    grep -qxF "file $HOME/.config/jarvis/mac-path" "$MANIFEST" 2>/dev/null || manifest_add file "$HOME/.config/jarvis/mac-path"
    unset mp _mp _p
  fi
  # Starting Hammerspoon brings up the Jarvis window, in front of this terminal. An update does it at once. A first
  # install waits until the downloads are done and the last question is answered (see "Starting Jarvis" further down).
  mac_start_hammerspoon() {
    [ "$LIVE" = 1 ] && [ "$DRY" != 1 ] || return 0
    if [ -d /Applications/Hammerspoon.app ] || [ -d "$HOME/Applications/Hammerspoon.app" ]; then
      "$HOME/.local/bin/jarvis-mac" reload >/dev/null 2>&1 || open -ga Hammerspoon 2>/dev/null || true
    else warn "Hammerspoon isn't installed: brew install --cask hammerspoon   (Jarvis's keys, island and tray live there)"; fi
  }
  [ "$UPDATING" = 1 ] && mac_start_hammerspoon
  if [ "$DO_CLAUDE_HOOKS" = 1 ]; then
    info "Claude Code hooks (which sessions are waiting for you)"
    CH=$HOME/.local/share/jarvis/mac/claude-hooks.py
    if [ "$DRY" = 1 ]; then say_ "  [dry-run] add Jarvis's hooks to ~/.claude/settings.json (backed up first)"
    elif [ -f "$CH" ]; then
      [ -f "$HOME/.claude/settings.json" ] && { grep -q '^claudehooks ' "$MANIFEST" 2>/dev/null || backup_file "$HOME/.claude/settings.json"; }
      [ -f "$HOME/.claude/settings.json" ] || manifest_add claudesettingsnew "$HOME/.claude/settings.json"
      if python3 "$CH" install; then grep -q '^claudehooks ' "$MANIFEST" 2>/dev/null || manifest_add claudehooks "$HOME/.claude/settings.json"
      else warn "couldn't add the hooks: run python3 $CH install"; fi
    fi
  fi
fi

# ---------------------------------------------------------------- Windows: Python, PATH, Claude Code hooks
if [ "$WIN" = 1 ]; then
  info "Windows"
  # The Python the kit's scripts run with (a fresh Windows has a python3 that only opens the Store) and this terminal's
  # folders (Task Scheduler and Claude Code hooks start with a shorter PATH): env.sh reads both files.
  if [ "$DRY" = 1 ]; then say_ "  [dry-run] remember the Python (${JARVIS_PYTHON:-none found}) and this terminal's PATH in ~/.config/jarvis"
  else
    mkdir -p "$HOME/.config/jarvis"
    if [ -n "${JARVIS_PYTHON:-}" ]; then printf '%s\n' "$JARVIS_PYTHON" > "$HOME/.config/jarvis/windows-python"; ok "Python: $JARVIS_PYTHON"
    else warn "no Python 3 found: run install-windows.ps1 (it installs it), then this again"; fi
    wp=""; IFS=: read -ra _wp <<<"${JARVIS_TERMINAL_PATH:-$PATH}"
    for _p in "${_wp[@]}"; do
      case $_p in /*) ;; *) continue ;; esac
      case $_p in */jarvis/windows/shims|"$HOME/.local/bin") continue ;; esac
      case ":$wp:" in *":$_p:"*) ;; *) wp="${wp:+$wp:}$_p" ;; esac
    done
    printf '%s\n' "$wp" > "$HOME/.config/jarvis/windows-path"
    for f in windows-python windows-path; do
      grep -qxF "file $HOME/.config/jarvis/$f" "$MANIFEST" 2>/dev/null || manifest_add file "$HOME/.config/jarvis/$f"
    done
    unset wp _wp _p
  fi
  if [ "$DO_CLAUDE_HOOKS" = 1 ]; then
    info "Claude Code hooks (which sessions are waiting for you: the Needs-you list)"
    CH=$HOME/.local/share/jarvis/mac/claude-hooks.py   # the Mac module's, the same file on Windows
    CS=$HOME/.claude/settings.json                      # this HOME's, never another (a test HOME gets its own)
    if [ "$OTHERS_HOOKS" = 1 ] && [ "$ALLOW_HOOKS" != 1 ] && ! grep -q '^claudehooks ' "$MANIFEST" 2>/dev/null; then
      say_ "  ${CS/#$HOME/\~} left exactly as it is: other tools' hooks are in it (--allow-claude-hooks adds Jarvis's)"
      say_ "  Without them the Needs-you list doesn't show your Claude Code sessions; everything else works."
    elif [ "$DRY" = 1 ]; then
      say_ "  [dry-run] ${CS/#$HOME/\~}$([ -f "$CS" ] || echo ' (a new file)'), exactly this change (an exact copy kept first):"
      claude_hooks diff 2>&1 | sed 's/^/      /'
    elif [ -f "$CH" ]; then
      pristine_save "$CS"   # an exact copy, put back byte for byte on uninstall when nothing else changed the file since
      [ -f "$CS" ] || manifest_add claudesettingsnew "$CS"
      if claude_hooks install; then
        grep -q '^claudehooks ' "$MANIFEST" 2>/dev/null || manifest_add claudehooks "$CS"
        pristine_mark "$CS"
      else warn "couldn't add the hooks: run python3 $CH install"; fi
    fi
  fi
fi

# ---------------------------------------------------------------- server: data dir, secrets file
if [ "$SERVER" = 1 ]; then
  info "Server data and secrets"
  DD=$(kitlib env-get "$KIT_ENV" JARVIS_DATA_DIR 2>/dev/null); DD=${DD:-$HOME/jarvis-data}
  [ "$DRY" = 1 ] && DD=${CFG[JARVIS_DATA_DIR]//\$HOME/"$HOME"}
  # everything Jarvis remembers (agent notes, sessions' data, queue, reports, logs) lives under one dir: easy to back up
  for pair in "share:.local/share/jarvis" "state:.local/state/jarvis"; do
    sub=${pair%%:*}; lnk=$HOME/${pair#*:}
    if [ -L "$lnk" ]; then ok "~/${pair#*:} → $(readlink "$lnk")"
    elif [ -e "$lnk" ]; then warn "~/${pair#*:} already exists as a folder: left as is (move it into $DD/$sub and link it to keep one data dir)"
    elif [ "$DRY" = 1 ]; then say_ "  [dry-run] mkdir $DD/$sub and link ~/${pair#*:} to it"
    else mkdir -p "$DD/$sub" "$(dirname "$lnk")"; ln -s "$DD/$sub" "$lnk"; manifest_add file "$lnk"; ok "~/${pair#*:} → $DD/$sub"; fi
  done
  [ "$DRY" = 1 ] || { mkdir -p "$DD/reports"; chmod 700 "$DD"; }
  SEC=$HOME/.config/jarvis/secrets.env
  if [ -e "$SEC" ]; then
    if [ "$(stat -c %a "$SEC")" != 600 ]; then run chmod 600 "$SEC"; warn "secrets.env was not mode 600: fixed"; else ok "secrets.env exists (mode 600; not shown)"; fi
  elif [ "$DRY" = 1 ]; then say_ "  [dry-run] create $SEC (mode 600) from secrets.env.example"
  else (umask 077; cp "$HOME/.config/jarvis/secrets.env.example" "$SEC"); chmod 600 "$SEC"; ok "created $SEC (mode 600): fill it in, it's never shown or backed up"; fi
fi

# ---------------------------------------------------------------- keybindings
HYPR=$HOME/.config/hypr
if [ "$DO_HYPR" = 1 ]; then
  info "Keybindings"
  frags=()
  if [ -n "$PROFILE" ] && compgen -G "$PROFILE_DIR/hypr/*.lua" >/dev/null; then
    frags=("$PROFILE_DIR"/hypr/*.lua)
  else
    for m in $MODULES; do for f in "$KIT_SRC"/modules/"$m"/hypr/*.lua; do [ -e "$f" ] && frags+=("$f"); done; done
  fi
  DEC=$(mktemp "${TMPDIR:-/tmp}/jarvis-kit-binds.XXXXXX")
  while IFS=$'\t' read -r keys ours theirs kind; do
    [ -n "$keys" ] || continue
    if [ "$kind" = rebind ]; then ok "$keys: \"$ours\" replaces \"$theirs\" (on purpose)"; continue; fi
    choice=$BIND_CLASH
    if [ "$choice" = ask ]; then
      if [ -t 0 ]; then
        read -r -p "  $keys is already \"$theirs\". For \"$ours\": [s]kip, [r]eplace, [k]eep both? [s]: " a </dev/tty || true
        case ${a:-s} in r*) choice=replace ;; k*) choice=keep ;; *) choice=skip ;; esac
      else choice=skip; fi
    fi
    printf '%s\t%s\n' "$keys" "$choice" >> "$DEC"
    case $choice in skip) warn "$keys is already \"$theirs\": skipped \"$ours\"" ;;
                    replace) warn "$keys was \"$theirs\": now \"$ours\"" ;;
                    keep) warn "$keys: \"$theirs\" and \"$ours\" both fire" ;; esac
  done < <(kitlib binds-scan "$HYPR" "${frags[@]}")
  out=$HYPR/jarvis-kit.lua
  if [ "$DRY" = 1 ]; then
    say_ "  [dry-run] write $out from: ${frags[*]##*/}"
    kitlib binds-compose "$DEC" "${frags[@]}" | grep -E '^\s*(o\.|hl\.unbind|-- \[jarvis-kit)' | sed 's/^/      /'
  else
    mkdir -p "$HYPR"
    kitlib binds-compose "$DEC" "${frags[@]}" > "$out.new"
    if [ -e "$out" ] && cmp -s "$out.new" "$out"; then rm -f "$out.new"
    else [ -e "$out" ] && ! grep -qxF "file $out" "$MANIFEST" && backup_file "$out"; mv "$out.new" "$out"; fi
    grep -qxF "file $out" "$MANIFEST" || manifest_add file "$out"
    ok "wrote $out"
  fi
  rm -f "$DEC"
  INCLUDE='pcall(require, "hypr.jarvis-kit") -- jarvis-kit: Jarvis keybindings (remove with: jarvis-kit uninstall)'
  if [ -f "$HYPR/hyprland.lua" ]; then
    if grep -qF 'hypr.jarvis-kit' "$HYPR/hyprland.lua"; then ok "already included from hyprland.lua"
    elif [ "$DRY" = 1 ]; then say_ "  [dry-run] back up hyprland.lua and append: $INCLUDE"
    else backup_file "$HYPR/hyprland.lua"; printf '\n%s\n' "$INCLUDE" >> "$HYPR/hyprland.lua"; manifest_add hyprinclude "$HYPR/hyprland.lua"; ok "included from hyprland.lua (backed up first)"; fi
    if [ "$LIVE" = 1 ] && [ "$DRY" != 1 ] && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
      hyprctl reload >/dev/null 2>&1 || true
      errs=$(hyprctl configerrors 2>/dev/null | grep -v '^$' || true)
      [ -n "$errs" ] && warn "Hyprland reports config errors: $errs"
    fi
  elif [ -f "$HYPR/hyprland.conf" ]; then warn "your Hyprland config is hyprland.conf (not Lua): include $out yourself or upgrade Omarchy"
  else warn "no $HYPR/hyprland.lua: keybindings written to $out but not included"; fi
fi

# ---------------------------------------------------------------- shell plugins (HUD, bar panel)
if [ "$DO_PLUGINS" = 1 ]; then
  info "Shell plugins"
  for old in "$HOME"/.config/omarchy/plugins/*jarvis-hud* "$HOME"/.config/omarchy/plugins/*jarvis-panel*; do
    [ -d "$old" ] && warn "an older Jarvis plugin is installed ($(basename "$old")): disable it with 'omarchy plugin disable $(basename "$old")' or you'll get two HUDs"
  done
  if [ -f "$HOME/.config/omarchy/shell.json" ] && command -v omarchy-plugin-enable >/dev/null; then
    backup_file "$HOME/.config/omarchy/shell.json"
    for m in $MODULES; do for p in $(module_conf "$m" PLUGINS); do
      id=${p%%:*}; sec=""; [[ $p == *:* ]] && sec=${p#*:}
      if grep -q "\"$id\"" "$HOME/.config/omarchy/shell.json"; then ok "$id already enabled"; continue; fi
      if run omarchy-plugin-enable "$id" ${sec:+--section "$sec"}; then manifest_add plugin "$id"; ok "enabled $id"; else warn "couldn't enable $id"; fi
    done; done
  else warn "no ~/.config/omarchy/shell.json: enable the plugins later with: omarchy plugin enable jarviskit.hud"; fi
fi

# ---------------------------------------------------------------- files the kit no longer ships
# A file the kit used to install and no longer does is taken out when the kit put it there (it is in the manifest) and
# it is still exactly as the kit wrote it (its checksum in installed.sha256); one you changed stays, and is named.
# Retired files go in groups: a timer, then its service and the command it runs. The timer comes first. When it is
# switched on it is switched off, even if you changed it (it can't run once its command is gone), and the timer that
# took its place is switched on instead (on a Mac too: the systemctl stand-in turns units into LaunchAgents). If the
# timer has to stay (you changed it, or it couldn't be switched off), its service and command stay with it, so nothing
# is left switched on that can't run. A command the installed Jarvis Chat still runs stays until that app is updated.
# Installs that never had these files see nothing. What this step did is written to $KIT_STATE/retired.md (the update
# report shows it).
#   one group per line: <timer, or -> <the timer that takes its place, or -> <the files that go with it ...>
RETIRED=(
  ".config/systemd/user/jarvis-crew-council.timer jarvis-agents-review.timer .config/systemd/user/jarvis-crew-council.service .local/bin/jarvis-crew"
)
# a command the Jarvis Chat of its time runs: kept while the Jarvis Chat installed here still has this text in it
declare -A RET_APP_USES=([.local/bin/jarvis-crew]=jarvis-crew)
# systemctl may be used here: a normal install in your own session, or `jarvis-kit update` (which runs this with
# --no-systemd, in your own session). JARVIS_KIT_UNITS_TEST: the tests, with a stand-in systemctl in a throwaway HOME.
SYS_OK=0
[ "$DRY" != 1 ] && { [ "$DO_SYSTEMD" = 1 ] || { [ "$UPDATING" = 1 ] && [ "$LIVE" = 1 ]; } || [ -n "${JARVIS_KIT_UNITS_TEST:-}" ]; } && SYS_OK=1
unit_on() {   # unit_on UNIT: is it switched on? Asks systemctl when it may; otherwise looks at the files systemctl keeps
  if [ "$SYS_OK" = 1 ]; then systemctl --user is-enabled --quiet "$1" 2>/dev/null
  elif [ "$MAC" = 1 ]; then grep -qxF "$1" "$HOME/.local/state/jarvis/mac/units-enabled" 2>/dev/null
  elif [ "$WIN" = 1 ]; then grep -qxF "$1" "$HOME/.local/state/jarvis/windows/units-enabled" 2>/dev/null
  else compgen -G "$HOME/.config/systemd/user/*.wants/$1" >/dev/null; fi
}
RET_FILE=$KIT_STATE/retired.md; [ "$DRY" = 1 ] || rm -f "$RET_FILE"
ret_head=0; ret_said() { [ "$ret_head" = 1 ] || info "Files the kit no longer ships"; ret_head=1; }
ret_note() { [ "$DRY" = 1 ] || printf -- '- %s\n' "$*" >> "$RET_FILE"; }
ret_ok() { ret_said; ok "$*"; ret_note "$*"; }
ret_warn() { ret_said; warn "$*"; ret_note "$*"; }
ret_state() {   # ret_state REL: skip (the kit still installs it, or never did) | gone | changed | same
  local f=$HOME/$1 was
  if [ -n "${SRC_OF[$1]:-}" ] || ! grep -qxF "file $f" "$MANIFEST" 2>/dev/null; then echo skip; return; fi
  if [ ! -e "$f" ] && [ ! -L "$f" ]; then echo gone; return; fi
  was=$(awk -v f="$f" 'substr($0, 67) == f { print substr($0, 1, 64); exit }' "$KIT_STATE/installed.sha256" 2>/dev/null) || true
  if [ -z "$was" ] || [ "$was" != "$(sha256sum < "$f" | cut -c1-64)" ]; then echo changed; else echo same; fi
}
ret_forget() { manifest_drop "file $HOME/$1"; [[ $1 == .config/systemd/user/* ]] && manifest_drop "unit ${1##*/}"; return 0; }
ret_names() {   # ret_names A B C: ~/A, ~/B and ~/C
  local out="" i n=$#
  for ((i = 1; i <= n; i++)); do
    out+="~/${!i}"; if [ "$i" -lt $((n - 1)) ]; then out+=", "; elif [ "$i" = $((n - 1)) ]; then out+=" and "; fi
  done
  printf '%s' "$out"
}
declare -a SWAP=(); declare -A RET_KEEP_SUM=()   # files you changed that stay keep their old checksum too (below)
for group in "${RETIRED[@]}"; do
  read -r lead new rest <<<"$group"; read -ra members <<<"$rest"
  [ "$lead" = - ] && lead=""; [ "$new" = - ] && new=""
  unset st; declare -A st=(); here=()
  for rel in $lead "${members[@]}"; do
    st[$rel]=$(ret_state "$rel")
    case ${st[$rel]} in gone) ret_forget "$rel" ;; same|changed) here+=("$rel") ;; esac
  done
  [ ${#here[@]} -gt 0 ] || continue
  ret_said
  keep=""; switched=0; u=""
  if [ -n "$lead" ] && [[ ${st[$lead]} == same || ${st[$lead]} == changed ]]; then   # the timer first
    u=${lead##*/}
    if unit_on "$u"; then
      if [ "$DRY" = 1 ]; then say_ "  ${c_dim}[dry-run]${c_off} switch off $u${new:+ and switch on $new in its place}"; switched=1
      elif [ "$SYS_OK" = 1 ] && systemctl --user disable --now "$u" >/dev/null 2>&1; then ret_ok "switched off $u"; switched=1
      else keep=on; fi
    fi
    [ -z "$keep" ] && [ "${st[$lead]}" = changed ] && keep=changed
  fi
  if [ -n "$keep" ]; then   # the timer stays, so everything it runs stays with it
    others=()
    for rel in "${here[@]}"; do
      [ "${st[$rel]}" = changed ] && RET_KEEP_SUM[$HOME/$rel]=1
      [ "$rel" != "$lead" ] && others+=("$rel")
    done
    with=""; [ ${#others[@]} -gt 0 ] && with=", and with it $(ret_names "${others[@]}")"
    if [ "$keep" = on ]; then
      ret_warn "kept ~/$lead$with: it is still switched on and couldn't be switched off here, so what it runs stays and it keeps working. To finish, run systemctl --user disable --now $u, then update the kit again (jarvis-kit update)."
    else
      ret_warn "kept your ~/$lead (you changed it)$with: it is switched off and the kit no longer uses them. Delete them together when you like."
    fi
  else
    if [ -n "$lead" ] && [ "${st[$lead]}" = same ]; then
      run rm -f "$HOME/$lead"; ret_forget "$lead"; [ "$DRY" = 1 ] || ret_ok "removed ~/$lead (the kit no longer has it)"
    fi
    for rel in "${members[@]}"; do
      f=$HOME/$rel; u=""; [[ $rel == .config/systemd/user/* ]] && u=${rel##*/}
      case ${st[$rel]} in
        changed) RET_KEEP_SUM[$f]=1; ret_warn "kept your ~/$rel: you changed it, and the kit no longer uses it (delete it when you like)"; continue ;;
        same) ;;
        *) continue ;;
      esac
      if [ -n "${RET_APP_USES[$rel]:-}" ] && chat_has "${RET_APP_USES[$rel]}"; then
        ret_warn "kept ~/$rel for now: the Jarvis Chat on this computer still uses it. Run jarvis-kit apps to get the new Jarvis Chat (then quit and reopen it); a later update takes ~/$rel out."
        continue
      elif [ -n "${RET_APP_USES[$rel]:-}" ] && chat_open_older; then
        ret_warn "kept ~/$rel for now: the Jarvis Chat open on this computer started before the new one was installed, and may still use it. Quit Jarvis Chat and open it again; a later update takes ~/$rel out."
        continue
      fi
      if [ -n "$u" ] && unit_on "$u"; then
        if [ "$DRY" = 1 ]; then say_ "  ${c_dim}[dry-run]${c_off} switch off $u"
        elif [ "$SYS_OK" = 1 ] && systemctl --user disable --now "$u" >/dev/null 2>&1; then ret_ok "switched off $u"
        else ret_warn "kept ~/$rel: it is switched on (systemctl --user disable --now $u, then update the kit again)"; continue; fi
      fi
      run rm -f "$f"; ret_forget "$rel"
      [ "$DRY" = 1 ] || ret_ok "removed ~/$rel (the kit no longer has it)"
    done
  fi
  [ "$switched" = 1 ] && [ -n "$new" ] && [ "$DRY" != 1 ] && SWAP+=("$new")
done
if [ ${#SWAP[@]} -gt 0 ]; then
  systemctl --user daemon-reload >/dev/null 2>&1 || true
  for n in "${SWAP[@]}"; do
    if [ -f "$HOME/.config/systemd/user/$n" ] && { systemctl --user enable --now "$n" >/dev/null 2>&1 || systemctl --user is-enabled --quiet "$n" 2>/dev/null; }; then
      grep -qxF "unit $n" "$MANIFEST" 2>/dev/null || manifest_add unit "$n"; ret_ok "switched on $n in its place"
    else ret_warn "couldn't switch on $n: run systemctl --user enable --now $n"; fi
  done
fi
# The update that first retires these files is run by the jarvis-kit of the version before, whose report doesn't show
# this step: tell the person from here. A jarvis-kit that shows it in its own report says so (JARVIS_KIT_REPORTS_RETIRED).
if [ "$UPDATING" = 1 ] && [ "$DRY" != 1 ] && [ -s "$RET_FILE" ] && [ -z "${JARVIS_KIT_REPORTS_RETIRED:-}" ] \
   && { [ "$LIVE" = 1 ] || [ -n "${JARVIS_KIT_UNITS_TEST:-}" ]; } && [ -x "$HOME/.local/bin/jarvis-notify" ]; then
  "$HOME/.local/bin/jarvis-notify" --source jarvis-kit --title "Jarvis update: files the kit no longer ships" --level info \
    --file "$RET_FILE" "$(sed 's/^- //' "$RET_FILE" | paste -sd ';' - | sed 's/;/; /g')" >/dev/null 2>&1 || true
fi
unset group lead new rest members st here keep switched others with rel f u n

# ---------------------------------------------------------------- systemd units
UNITS=(); for m in $MODULES; do for u in $(module_conf "$m" UNITS_ENABLE) $(for t in $(module_conf "$m" UNITS_TEAM); do team_unit_on "$t" && printf '%s ' "$t"; done); do
  { [ "$MAC" = 1 ] || [ "$WIN" = 1 ]; } && mac_skipped ".config/systemd/user/$u" && continue
  UNITS+=("$u"); done; done
UNITS+=("${OPT_UNITS[@]}")
# Windows next to another Claude Code setup: only the talk key (and units you named with --with); the timed jobs run
# Claude on their own, so they wait for --allow-background-jobs
if [ "$WIN" = 1 ] && [ "$COEXIST" = 1 ] && [ "$ALLOW_JOBS" != 1 ]; then
  keep=(); held=()
  for u in "${UNITS[@]}"; do
    case " jarvis-talkkey.service ${OPT_UNITS[*]} " in *" $u "*) keep+=("$u") ;; *) held+=("$u") ;; esac
  done
  UNITS=("${keep[@]}")
  [ ${#held[@]} -gt 0 ] && say_ "  held back, next to your other setup (--allow-background-jobs switches them on): ${held[*]}"
  unset keep held
fi
if [[ " ${OPT_UNITS[*]} " == *" jarvis-crashfix.service "* ]]; then   # Jarvis fixes crashes: mute Omarchy's click-to-diagnose toast
  d=$HOME/.config/systemd/user/omarchy-crash-watch.service.d/jarvis.conf
  if [ "$DRY" = 1 ]; then say_ "  [dry-run] add $d"
  else mkdir -p "$(dirname "$d")"; backup_file "$d"; cp "$KIT_SRC/modules/core/extras/omarchy-crash-watch-jarvis.conf" "$d"; grep -qxF "file $d" "$MANIFEST" || manifest_add file "$d"; fi
fi
if [ "$MAC" = 1 ]; then info "Background jobs (launchd, from the kit's unit files)"
elif [ "$WIN" = 1 ]; then info "Background jobs (Task Scheduler, folder Jarvis, from the kit's unit files)"
else info "Systemd user units"; fi
if [ "$SERVER" = 1 ] && [ "$DO_SYSTEMD" = 1 ] && [ "$(loginctl show-user "$(id -un)" -p Linger --value 2>/dev/null)" != yes ]; then
  warn "linger is off: the timers stop when you log out. Run once: sudo loginctl enable-linger $(id -un)"
fi
if [ "$DO_SYSTEMD" = 1 ]; then
  run systemctl --user daemon-reload
  for u in "${UNITS[@]}"; do
    # Switched off by the person after an earlier install: it stays off. Only --with <unit> switches it back on.
    if grep -qxF "unit $u" "$MANIFEST" 2>/dev/null && ! unit_on "$u" && [[ " ${OPT_UNITS[*]} " != *" $u "* ]]; then
      say_ "  kept off $u: you switched it off (--with $u switches it back on)"; continue
    fi
    if en_out=$(run systemctl --user enable --now "$u" 2>&1); then
      grep -qxF "unit $u" "$MANIFEST" 2>/dev/null || manifest_add unit "$u"; ok "enabled $u"
    elif [ "$MAC" = 1 ] && systemctl --user is-enabled --quiet "$u" 2>/dev/null; then
      # written and enabled, but launchd wouldn't load it now (no desktop session, as over ssh, or switched off under Login Items)
      grep -qxF "unit $u" "$MANIFEST" 2>/dev/null || manifest_add unit "$u"
      warn "$u is set up, but macOS didn't start it now. It starts at your next login; if you switched it off, turn it back on in System Settings › General › Login Items."
    else warn "couldn't enable $u: $(printf '%s
' "$en_out" | grep -v '^[[:space:]]*$' | tail -1)"; fi
  done
  unset en_out
else
  say_ "  unit files copied; not enabled (--no-systemd). To enable later:"
  say_ "    systemctl --user daemon-reload && systemctl --user enable --now ${UNITS[*]}"
fi

# ---------------------------------------------------------------- extras
if [ "$LIVE_BG" = 1 ]; then
  info "Live background"
  if [ "$DRY" = 1 ]; then say_ "  [dry-run] jarvis-theme on (HUD behind windows)"
  elif [ "$LIVE" = 1 ] && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then "$HOME/.local/bin/jarvis-theme" on >/dev/null 2>&1 && ok "on (turn off: jarvis-theme off)" || warn "couldn't turn it on: run jarvis-theme on"
  else mkdir -p "$HOME/.config/jarvis"; echo theme > "$HOME/.config/jarvis/hud-mode"; ok "set; run jarvis-theme on after logging in"; fi
fi
# The voice: downloaded on a first interactive install of a laptop (not in tests, updates or dry runs)
if [ "$SETUP_VOICE" = 0 ] && [ "$INTERACTIVE" = 1 ] && [ "$LIVE" = 1 ] && [ "$DRY" != 1 ] && [ "$UPDATING" = 0 ] \
   && [ "$SERVER" = 0 ] && [ "$WIN" = 0 ] && has_module core && [ ! -s "$HOME/.local/share/kokoro/kokoro-v1.0.onnx" ]; then
  info "Downloading Jarvis's voice (about 340 MB, once)"; SETUP_VOICE=1
fi
if [ "$SETUP_VOICE" = 1 ]; then run "$KIT_SRC/bin/jarvis-kit" setup-voice || warn "the voice didn't download: run jarvis-kit setup-voice later"; fi
# A Mac: speech to text runs on the Mac itself (whisper.cpp); its model is downloaded once, like the voice
if [ "$MAC" = 1 ] && [ "$INTERACTIVE" = 1 ] && [ "$LIVE" = 1 ] && [ "$DRY" != 1 ] && [ "$UPDATING" = 0 ] && has_module core \
   && ! command -v superwhisper >/dev/null 2>&1 && ! compgen -G "$HOME/.local/share/jarvis/whisper/ggml-*.bin" >/dev/null; then
  info "Downloading the speech-to-text model (about 550 MB, once)"
  run "$KIT_SRC/bin/jarvis-kit" setup-stt || warn "the model didn't download: run jarvis-kit setup-stt later"
fi
# A Mac that already hears with the small model gets the accurate one on its next update: downloaded in the background
# (about 550 MB, once, checked against its published checksum), and voice.sh switches to it as soon as it's there.
# Not when they chose a model themselves (JARVIS_STT_MODEL in kit.env) or don't use whisper.cpp at all.
STT_W=$HOME/.local/share/jarvis/whisper
if [ "$MAC" = 1 ] && [ "$UPDATING" = 1 ] && [ "$LIVE" = 1 ] && [ "$DRY" != 1 ] && has_module core \
   && compgen -G "$STT_W/ggml-*.bin" >/dev/null && ! compgen -G "$STT_W/ggml-large-v3-turbo*.bin" >/dev/null \
   && [ -z "$(kitlib env-get "$KIT_ENV" JARVIS_STT_MODEL 2>/dev/null)" ] \
   && [ -z "$(find "$STT_W" -name 'ggml-large-v3-turbo*.part' -mmin -120 2>/dev/null)" ]; then
  info "Better speech-to-text: downloading Whisper large-v3-turbo in the background (about 550 MB, once)"
  mkdir -p "$KIT_STATE"
  nohup "$KIT_SRC/bin/jarvis-kit" setup-stt > "$KIT_STATE/stt-upgrade.log" 2>&1 < /dev/null &
  ok "Jarvis switches to it when it's done (log: $KIT_STATE/stt-upgrade.log). To keep the small one: JARVIS_STT_MODEL=base in kit.env"
fi
# ...and TypeWhisper, if they want it: its own engines (Parakeet among them) and history; whisper.cpp stays the fallback
if [ "$MAC" = 1 ] && [ "$INTERACTIVE" = 1 ] && [ "$LIVE" = 1 ] && [ "$DRY" != 1 ] && [ "$UPDATING" = 0 ] && has_module core \
   && [ ! -d /Applications/TypeWhisper.app ] && [ ! -d "$HOME/Applications/TypeWhisper.app" ] && ! command -v superwhisper >/dev/null 2>&1; then
  say_ ""
  if yesno "Also install TypeWhisper (free) for speech to text? You pick its engine in its window; Jarvis falls back to whisper.cpp" y; then
    run "$KIT_SRC/bin/jarvis-kit" setup-typewhisper || warn "TypeWhisper wasn't set up: run jarvis-kit setup-typewhisper later"
  fi
fi
# The desktop apps (Jarvis Chat, the Alt+Tab switcher, swipes) are built from source: offered once, on a first interactive install
if [ "$BUILD_APPS" = 0 ] && [ "$INTERACTIVE" = 1 ] && [ "$LIVE" = 1 ] && [ "$DRY" != 1 ] && [ "$UPDATING" = 0 ] && has_module desktop \
   && ! command -v jarvis-chat >/dev/null 2>&1; then
  say_ ""
  yesno "Build the desktop apps now: Jarvis Chat (a normal chat window, no terminal), Alt+Tab with previews, touchpad swipes? Asks your password" y && BUILD_APPS=1
fi
if [ "$MAC" = 1 ]; then   # Jarvis Chat is the one desktop app on a Mac (Qt; built with Homebrew's Qt into /Applications)
  if [ "$BUILD_APPS" = 0 ] && [ "$INTERACTIVE" = 1 ] && [ "$LIVE" = 1 ] && [ "$DRY" != 1 ] && [ "$UPDATING" = 0 ] \
     && [ ! -d "/Applications/Jarvis Chat.app" ] && [ ! -d "$HOME/Applications/Jarvis Chat.app" ]; then
    say_ ""
    yesno "Build Jarvis Chat now (the chat window with Today, Work, Agents; installs Homebrew's Qt, takes a few minutes)?" y && BUILD_APPS=1
  fi
  [ "$BUILD_APPS" = 1 ] && { run "$KIT_SRC/bin/jarvis-kit" apps || warn "Jarvis Chat didn't build. Try again later with: jarvis-kit apps"; }
fi
if [ "$WIN" = 1 ]; then   # Jarvis Chat, the window: ready-made from the kit's prerelease (40 MB), or built if Qt is here
  la=$(cygpath -u "${LOCALAPPDATA:-$HOME/AppData/Local}" 2>/dev/null || echo "$HOME/AppData/Local")
  if [ "$BUILD_APPS" = 0 ] && [ "$LIVE" = 1 ] && [ "$DRY" != 1 ] && [ "$UPDATING" = 0 ] \
     && [ ! -f "${JARVIS_CHAT_DEST:-$la/Programs/Jarvis Chat}/jarvis-chat.exe" ]; then
    say_ ""
    yesno "Install Jarvis Chat now (the chat window, in the Start menu; a 40 MB download)?" y && BUILD_APPS=1
  fi
  [ "$BUILD_APPS" = 1 ] && [ "$DRY" != 1 ] && { [ "$LIVE" = 1 ] || [ -n "${JARVIS_KIT_APPS_TEST:-}" ]; } \
    && { run "$KIT_SRC/bin/jarvis-kit" apps || warn "Jarvis Chat isn't installed yet. Try again later with: jarvis-kit apps"; }
fi
if [ "$BUILD_APPS" = 1 ] && has_module desktop; then
  if [ "$DRY" != 1 ] && command -v omarchy-pkg-add >/dev/null; then   # what they're built with
    omarchy-pkg-add base-devel qt6-base qt6-declarative qt6-wayland layer-shell-qt || warn "couldn't install the build tools (qt6, base-devel)"
  fi
  for a in jarvis-chat switcher swipes; do
    info "Building $a"
    if run "$KIT_SRC/modules/desktop/apps/$a/bin/install"; then   # remember the sources it was built from (jarvis-kit apps)
      [ "$DRY" = 1 ] || { mkdir -p "$KIT_STATE/apps"; rm -f "$KIT_STATE/apps/$a.pending"
        git -C "$KIT_SRC" rev-parse -q --verify "HEAD:modules/desktop/apps/$a" > "$KIT_STATE/apps/$a.built" 2>/dev/null || rm -f "$KIT_STATE/apps/$a.built"; }
    else warn "$a didn't build. Try again later with: cd $KIT_SRC && ./install.sh --build-apps"; fi
  done
fi

# what `jarvis-kit update` needs: where this came from, and each installed file's checksum (so it can tell your edits apart)
if [ "$DRY" != 1 ]; then
  # Windows: C:/... paths, which Git Bash and Windows Python both read (Python can't read /c/..., so jarvis-better found no projects)
  srcpath() { if [ "$WIN" = 1 ]; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
  { [ -d "$KIT_SRC/.git" ] && printf 'KIT_REPO=%q\n' "$(srcpath "$KIT_SRC")"; [ -n "$PROFILE_DIR" ] && printf 'KIT_PROFILE_DIR=%q\n' "$(srcpath "$PROFILE_DIR")"; } > "$KIT_STATE/source" 2>/dev/null || true
  # the commit this install is (jarvis-kit update compares it with the clone: work pushed from this same clone moves the
  # clone without leaving it behind GitHub, and must still be installed)
  git -C "$KIT_SRC" rev-parse -q --verify HEAD > "$KIT_STATE/installed.commit" 2>/dev/null || rm -f "$KIT_STATE/installed.commit"
  mf_files=$(grep '^file ' "$MANIFEST" 2>/dev/null | cut -d' ' -f2- | awk '!seen[$0]++')
  old_sums=$(cat "$KIT_STATE/installed.sha256" 2>/dev/null || true)
  while IFS= read -r f; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    if { [ -n "${JARVIS_KIT_KEEP:-}" ] && grep -qxF "$f" "$JARVIS_KIT_KEEP"; } || [ -n "${RET_KEEP_SUM[$f]:-}" ]; then
      grep -F "  $f" <<<"$old_sums" | head -1   # still yours next time
    else sha256sum "$f"; fi
  done <<<"$mf_files" > "$KIT_STATE/installed.sha256.new" && mv "$KIT_STATE/installed.sha256.new" "$KIT_STATE/installed.sha256"
fi
# An update can bring new versions of the desktop apps: rebuild the ones you have, never asking (jarvis-kit apps --auto).
# Installed at once if sudo needs no password; otherwise an "Update ready" notification says to run jarvis-kit apps.
# On a Mac that is Jarvis Chat alone (there is no desktop module there): rebuilt when you have it and the update
# changed it. Before, a Mac's update left the app as it was and said nothing, so the kit and the app drifted apart.
if [ "$UPDATING" = 1 ] && [ "$DRY" != 1 ] && { has_module desktop || [ "$MAC" = 1 ]; } && { [ "$LIVE" = 1 ] || [ -n "${JARVIS_KIT_APPS_TEST:-}" ]; }; then
  info "Desktop apps"
  "$KIT_SRC/bin/jarvis-kit" apps --auto || warn "the desktop apps check didn't finish: run jarvis-kit apps"
fi

say_ ""
if [ "$DRY" = 1 ]; then info "Dry run finished: nothing was changed."; else info "Done. Backups and the manifest are in ~/.local/share/jarvis-kit."; fi
if [ "$DRY" != 1 ] && [ "$SERVER" = 1 ]; then
  say_ "  Next: fill in ~/.config/jarvis/secrets.env, then:"
  say_ "        jarvis-kit doctor            check everything is in place"
  say_ "        jarvis-server check          config, secrets (never shown), tools"
  say_ "        jarvis-server repos sync && jarvis-server seed"
  say_ "        jarvis-status                what it's doing (docs/server-setup.md has the first-run smoke test)"
elif [ "$DRY" != 1 ]; then
  if [ "$MAC" = 1 ] && [ "$UPDATING" = 0 ] && [ "$LIVE" = 1 ]; then
    info "Starting Jarvis"
    say_ "  If macOS asks whether to open Hammerspoon (an app downloaded from the Internet), click Open: Jarvis lives in it."
    mac_start_hammerspoon
    # the first start can take a moment (and waits for that question): give it up to 40 seconds before the check below
    if [ -d /Applications/Hammerspoon.app ] || [ -d "$HOME/Applications/Hammerspoon.app" ]; then
      _t0=$SECONDS
      until "$HOME/.local/bin/jarvis-mac" ping >/dev/null 2>&1 || [ $((SECONDS - _t0)) -ge 40 ]; do sleep 2; done
    fi
  fi
  if [ "$UPDATING" = 0 ] && [ "$LIVE" = 1 ]; then
    info "Checking your install"
    "$HOME/.local/bin/jarvis-kit" doctor --summary || true
  fi
  say_ ""
  say_ "  ${c_bold}Next${c_off}"
  [ "${CFG[JARVIS_COMPANY]}" = "your company" ] && say_ "    - Your company is \"your company\" for now (a placeholder): set JARVIS_COMPANY in ~/.config/jarvis/kit.env, then: jarvis-kit render"
  if [ "$WIN" = 1 ]; then
    say_ "    - Jarvis speaks with Windows' own voice for now; its own voice (Kokoro) comes in a later Windows version"
    command -v claude >/dev/null 2>&1 || say_ "    - Install Claude Code: in PowerShell, irm https://claude.ai/install.ps1 | iex   (then run: claude, and log in)"
    if [ "$COEXIST" = 1 ] && [ "$ALLOW_JOBS" != 1 ]; then
      say_ "    - Only the talk key is on, next to your other Claude Code setup. The timed jobs (morning brief, 15:00 nudge, 18:00 day wrap, night run) are off: ./install.sh --allow-background-jobs"
    else
      say_ "    - Its schedule (the morning brief at your first unlock after 07:00, the 15:00 nudge, the 18:00 day wrap) is in Task Scheduler, folder Jarvis"
    fi
    [ -n "${CFG[JARVIS_CHROMIUM]}" ] || say_ "    - No Chrome or Edge found for the agents' browser: set JARVIS_CHROMIUM in ~/.config/jarvis/kit.env, then: jarvis-kit render"
    say_ "    - Hand it a job: jarvis-do \"research the cheapest 1TB NVMe\"   then: jarvis-jobs   What needs you: jarvis-needs"
    say_ "    - Open Jarvis: run jarvis   (a chat with Claude Code in this terminal; no Jarvis Chat on Windows yet)"
    say_ "    - What Jarvis for Windows does and doesn't do yet: docs/WINDOWS.md"
    say_ "    - Anything wrong later: jarvis doctor"
  else
  if [ "$MAC" = 1 ]; then
    [ -f "$HOME/.local/share/kokoro/kokoro-v1.0.onnx" ] || say_ "    - Jarvis speaks with the Mac's voice for now. Its own voice (340 MB): the Download button in the Jarvis window, or jarvis-kit setup-voice"
    compgen -G "$HOME/.local/share/jarvis/whisper/ggml-*.bin" >/dev/null || command -v superwhisper >/dev/null 2>&1 || say_ "    - So it can hear you (550 MB): the Download button in the Jarvis window, or jarvis-kit setup-stt"
  elif [ ! -f "$HOME/.local/share/kokoro/kokoro-v1.0.onnx" ] && has_module core; then say_ "    - Give Jarvis a voice: jarvis-kit setup-voice"; fi
  if [ "$MAC" = 1 ]; then
    say_ "    - A window called Jarvis has opened (if not: jarvis setup). Allow the three things it lists; it has the keys to try."
    command -v claude >/dev/null 2>&1 || [ -x "$HOME/.local/bin/claude" ] || [ -x "$HOME/.claude/local/claude" ] \
      || say_ "    - Claude Code isn't installed yet: click Install… beside Claude in the Jarvis window (or run: jarvis-claude-login)"
    say_ "    - macOS may say \"Background Items Added\" a few times: that is Jarvis's schedule (the morning brief, the nudges, the night run). Leave them on."
    say_ "    - Quick commands: hold ⌃⌥V (Control-Option-V) and speak, or ⌃⌥H to type. What needs you: ⌃⌥N. Everything else: the Jarvis icon (a dot in two rings) in the menu bar."
    say_ "    - Open Jarvis: run jarvis   (Jarvis Chat if it's built, else a chat in this terminal)"
  elif command -v jarvis-chat >/dev/null 2>&1; then say_ "    - Open Jarvis: tap SUPER, type Jarvis Chat, press Enter (or run: jarvis)"
  else say_ "    - Open Jarvis: run jarvis   (a chat in this terminal; the Jarvis Chat window comes with ./install.sh --build-apps)"; fi
  [ "$MAC" != 1 ] && has_module core && say_ "    - Quick commands: hold SUPER+ALT+V and speak, or SUPER+ALT+J to type"
  if [ "$MAC" = 1 ]; then say_ "    - What to say on day one: jarvis tips   (opens docs/FIRST-10-MINUTES-MAC.md)"
  else say_ "    - What to say on day one: jarvis tips   (opens docs/FIRST-10-MINUTES.md)"; fi
  say_ "    - Anything wrong later: jarvis doctor"
  fi
  if [ "$TEAM" != 1 ] && [ "$UPDATING" = 0 ]; then
    say_ "    - Updates: run jarvis-kit update when you want the newest Jarvis (nothing updates by itself)"
    say_ "    - Off until you switch them on: automatic updates, trust for every folder under your work folder, the work module, email sent by background jobs. How: docs/OUTSIDE-INSTALL.md"
    say_ "    - Improved something? jarvis-contribute send \"What it does\" sends it to the project as a pull request from your fork (it asks first)"
  elif [ "$UPDATING" = 0 ] && [ "$HAD_ENV" = 0 ]; then
    say_ "    - On, each with its own switch (Jarvis Chat › Settings › Advanced › Team, or jarvis-ctl set <name> off): the work module (work), automatic updates (updates), trust for every folder under your work folder (trust), email sent by background jobs (send), Claude pushing Jarvis changes to the kit (pushrule)"
  fi
  # a first install is asked once, here, whether its person wants news about Jarvis (Enter skips; see jarvis-hello)
  if [ "$UPDATING" = 0 ] && [ "$INTERACTIVE" = 1 ] && [ "$LIVE" = 1 ] && [ -x "$HOME/.local/bin/jarvis-hello" ]; then
    "$HOME/.local/bin/jarvis-hello" ask || true
  fi
fi
