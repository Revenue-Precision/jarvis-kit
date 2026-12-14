# shellcheck shell=bash
# Shared by install.sh and bin/jarvis-kit.
KIT_STATE=${KIT_STATE:-$HOME/.local/share/jarvis-kit}     # installed copy of the kit, manifest, backups
KIT_ENV=${KIT_ENV:-$HOME/.config/jarvis/kit.env}
MANIFEST=$KIT_STATE/manifest
ALL_MODULES="core agents work desktop self server mac"
DRY=${DRY:-0}

c_bold=$'\e[1m'; c_dim=$'\e[2m'; c_red=$'\e[31m'; c_grn=$'\e[32m'; c_yel=$'\e[33m'; c_off=$'\e[0m'
[ -t 1 ] || { c_bold=""; c_dim=""; c_red=""; c_grn=""; c_yel=""; c_off=""; }
say_()  { printf '%s\n' "$*"; }
info()  { printf '%s==>%s %s\n' "$c_bold" "$c_off" "$*"; }
ok()    { printf '  %s✓%s %s\n' "$c_grn" "$c_off" "$*"; }
warn()  { printf '  %s!%s %s\n' "$c_yel" "$c_off" "$*" >&2; }
die()   { printf '%serror:%s %s\n' "$c_red" "$c_off" "$*" >&2; exit 1; }

# run CMD...  — runs it, or prints it in --dry-run
run() {
  if [ "$DRY" = 1 ]; then printf '  %s[dry-run]%s %s\n' "$c_dim" "$c_off" "$(printf '%q ' "$@")"; return 0; fi
  "$@"
}

manifest_add() {   # manifest_add <kind> <args...>   (kinds: file, backup, unit, plugin, hyprinclude, dir)
  [ "$DRY" = 1 ] && return 0
  mkdir -p "$KIT_STATE"; printf '%s\n' "$*" >> "$MANIFEST"
}

manifest_drop() {   # manifest_drop <line>: forget one manifest line (a file the kit no longer ships)
  [ "$DRY" = 1 ] && return 0; [ -f "$MANIFEST" ] || return 0
  grep -vxF -- "$*" "$MANIFEST" > "$MANIFEST.tmp" || true; mv "$MANIFEST.tmp" "$MANIFEST"
}

# backup_file PATH — copy PATH into this run's backup folder (once) and record it
backup_file() {
  local p=$1 rel dst
  [ -e "$p" ] || return 0
  rel=${p#"$HOME"/}; dst=$BACKUP_DIR/$rel
  [ -e "$dst" ] && return 0
  if [ "$DRY" = 1 ]; then printf '  %s[dry-run]%s back up %s\n' "$c_dim" "$c_off" "$p"; return 0; fi
  mkdir -p "$(dirname "$dst")"; cp -a "$p" "$dst"
  manifest_add backup "$p" "$dst"
}

has_module() { [[ " $MODULES " == *" $1 "* ]]; }

# Which system this is: Darwin on a Mac (JARVIS_OS_OVERRIDE lets the tests pretend).
kit_os() { printf '%s' "${JARVIS_OS_OVERRIDE:-$(uname -s)}"; }
is_mac() { [ "$(kit_os)" = Darwin ]; }
# chat_has TEXT: does the Jarvis Chat on this computer have TEXT in it? On a Mac, the app in /Applications or
# ~/Applications. On Linux, the jarvis-chat on PATH and any of yours still running (even one an update has replaced
# since it started: /proc keeps what it runs). No Jarvis Chat: no.
chat_has() {
  local f p
  if is_mac; then
    for f in "/Applications/Jarvis Chat.app"/Contents/MacOS/* "$HOME/Applications/Jarvis Chat.app"/Contents/MacOS/*; do
      [ -f "$f" ] && grep -qaF -- "$1" "$f" && return 0
    done
  else
    f=$(command -v jarvis-chat 2>/dev/null) && [ -f "$f" ] && grep -qaF -- "$1" "$f" && return 0
    for p in $(pgrep -u "$(id -u)" -x jarvis-chat 2>/dev/null); do grep -qaF -- "$1" "/proc/$p/exe" 2>/dev/null && return 0; done
  fi
  return 1
}
# chat_open_older: a Mac only. Is a Jarvis Chat open that started before the app in Applications was last written (so it
# may still be the version before, until it is quit and reopened)? Linux needs no such guess: chat_has reads /proc.
chat_open_older() {
  is_mac || return 1
  local f p t d h m s x start newest=0 mt
  for f in "/Applications/Jarvis Chat.app"/Contents/MacOS/* "$HOME/Applications/Jarvis Chat.app"/Contents/MacOS/*; do
    [ -f "$f" ] || continue; mt=$(stat -c %Y "$f" 2>/dev/null || stat -f %m "$f" 2>/dev/null) || continue
    [ "${mt:-0}" -gt "$newest" ] && newest=$mt
  done
  [ "$newest" -gt 0 ] || return 1
  for p in $(pgrep -x jarvis-chat 2>/dev/null); do
    t=$(ps -o etime= -p "$p" 2>/dev/null | tr -d ' ') && [ -n "$t" ] || continue   # how long it has run: [[dd-]hh:]mm:ss
    d=0; h=0; [[ $t == *-* ]] && { d=${t%%-*}; t=${t#*-}; }
    IFS=: read -r m s x <<<"$t"; [ -n "$x" ] && { h=$m; m=$s; s=$x; }
    start=$(( $(date +%s) - (10#$d * 86400 + 10#$h * 3600 + 10#$m * 60 + 10#$s) ))
    [ "$start" -lt "$newest" ] && return 0
  done
  return 1
}
# real_home — your login home (a HOME that differs from it is a test or a container: files only)
real_home() {
  local h=""
  h=$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f6) || true
  [ -n "$h" ] || h=$(python3 -I -c 'import os,pwd; print(pwd.getpwuid(os.getuid()).pw_dir)' 2>/dev/null) || true
  printf '%s' "${h:-$HOME}"
}
# On a Mac, the one marked line that lets a Terminal find Jarvis's commands (~/.local/bin) and the stand-ins for the
# Linux commands the guides use (systemctl ...). install.sh adds it; uninstall removes every line with the mark.
# shellcheck disable=SC2016
MAC_PATH_LINE='export PATH="$HOME/.local/bin:$HOME/.local/share/jarvis/mac/shims:$PATH"   # added by jarvis-kit'
# mac_login_file zsh|bash — the file a new Terminal window (a login shell) of that shell reads: ~/.zprofile for zsh;
# for bash the first that exists of ~/.bash_profile, ~/.bash_login, ~/.profile (bash reads only that one), else
# ~/.bash_profile (a new one: never one that would hide an existing ~/.profile)
mac_login_file() {
  local f
  if [ "$1" = zsh ]; then printf '%s\n' "$HOME/.zprofile"; return 0; fi
  for f in .bash_profile .bash_login .profile; do
    if [ -e "$HOME/$f" ]; then printf '%s\n' "$HOME/$f"; return 0; fi
  done
  printf '%s\n' "$HOME/.bash_profile"
}
# mac_shebang FILE — on a Mac, kit scripts start through jrun so they get the kit PATH (GNU tools, stand-ins for the
# Linux commands) and Homebrew's bash, wherever they're started from. Only line 1 changes.
mac_shebang() {
  local f=$1 first run=$HOME/.local/share/jarvis/mac/jrun
  [[ $HOME == *" "* ]] && return 0
  IFS= read -r first < "$f" || true
  case $first in
    '#!/usr/bin/env bash'|'#!/bin/bash'|'#!/usr/bin/bash') ;;
    '#!/usr/bin/env python3'|'#!/usr/bin/python3') run=$run-py ;;
    *) return 0 ;;
  esac
  { printf '#!/bin/bash %s\n' "$run"; tail -n +2 "$f"; } > "$f.jrun" && cat "$f.jrun" > "$f" && rm -f "$f.jrun"
}

# pkg_of <command> — the Arch package (on a Mac: the Homebrew formula) that provides a command, or empty when a
# package install isn't the fix
pkg_of() {
  if is_mac; then
    case $1 in
      sox|rec|play) echo sox ;;  whisper-cli) echo whisper-cpp ;;  gh) echo gh ;;  python3) echo python ;;
      gdate|gtimeout|greadlink) echo coreutils ;;  gsed) echo gnu-sed ;;  gfind) echo findutils ;;  gawk) echo gawk ;;
      hs|claude|playwright-mcp|vercel|jarvis-chat|osascript|launchctl|screencapture|pbcopy|pnpm|docker) ;;
      *) echo "$1" ;;
    esac; return 0
  fi
  case $1 in
    pw-play|pw-record|pw-dump) echo pipewire ;;  notify-send) echo libnotify ;;  wl-copy) echo wl-clipboard ;;
    gh) echo github-cli ;;  qs) echo quickshell ;;  qmake6) echo qt6-base ;;  g++) echo gcc ;;  makepkg) echo base-devel ;;
    flock|setsid) echo util-linux ;;  busctl|systemd-run) echo systemd ;;  dbus-send) echo dbus ;;  python3) echo python ;;
    superwhisper) echo superwhisper-bin ;;  Xvfb) echo xorg-server-xvfb ;;
    claude|playwright-mcp|vercel|switcher|swipes|jarvis-chat|hyprctl|omarchy*|uwsm-app|xdg-terminal-exec|pnpm|docker|tailscale) ;;
    *) echo "$1" ;;
  esac
}
# fix_of <command> — one plain line saying how to get a command that isn't a plain package install
fix_of() {
  if is_mac; then case $1 in
    hs) echo "install Hammerspoon: brew install --cask hammerspoon   (then open it once and allow Accessibility)"; return 0 ;;
    jarvis-chat) echo "build Jarvis Chat: jarvis-kit apps   (needs: brew install qt)"; return 0 ;;
    osascript|launchctl|screencapture|pbcopy) echo "this comes with macOS: is this really a Mac?"; return 0 ;;
  esac; fi
  case $1 in
    claude) echo "install Claude Code: curl -fsSL https://claude.ai/install.sh | bash   (then run: claude, and log in)" ;;
    playwright-mcp) echo "npm install -g @playwright/mcp   (only agents that test in a browser need it)" ;;
    vercel) echo "npm install -g vercel   (only needed for deploy fallbacks)" ;;
    switcher|swipes|jarvis-chat) echo "build the desktop apps: cd ~/Work/jarvis-kit && ./install.sh --build-apps" ;;
    hyprctl|omarchy*|uwsm-app|xdg-terminal-exec) echo "Jarvis needs an up-to-date Omarchy laptop: run omarchy update, then try again" ;;
    *) p=$(pkg_of "$1"); [ -n "$p" ] && echo "$(pkg_cmd) $p" || echo "install $1" ;;
  esac
}
pkg_cmd() {   # how to install a package on this machine
  if is_mac; then echo "brew install"
  elif command -v omarchy-pkg-add >/dev/null 2>&1; then echo "omarchy pkg add"
  elif command -v pacman >/dev/null 2>&1; then echo "sudo pacman -S --needed"
  else echo "sudo apt install"; fi
}

# have_dep NAME — is one of a module's DEPS / OPTDEPS here? A command, by name; pyyaml is the Python library (what
# jarvis-parity-daily imports), asked of the python3 the kit's Python scripts run with (jrun-py: JARVIS_PYTHON, else
# the first python3 on the kit's PATH, Homebrew's on a Mac). Asked from / : Python run with -c looks in the current folder
# first, and a yaml.py there would answer (and run). Not -I: that would also hide a PyYAML installed with pip --user.
have_dep() {
  case $1 in
    pyyaml) (cd / && "${JARVIS_PYTHON:-python3}" -c 'import yaml') ;;
    *) command -v "$1" ;;
  esac >/dev/null 2>&1
}

module_conf() {   # module_conf <module> <VAR>
  ( DESC=""; DEPS=""; OPTDEPS=""; UNITS_ENABLE=""; UNITS_OPTIONAL=""; UNITS_TEAM=""; PLUGINS=""; BORROW=""; DEPS_MAC=""; OPTDEPS_MAC=""
    # shellcheck disable=SC1090
    . "$KIT_SRC/modules/$1/module.conf"; eval "printf '%s' \"\${$2}\"" )
}
# module_deps <module> DEPS|OPTDEPS — the commands a module needs on this system (module.conf DEPS_MAC on a Mac)
module_deps() { if is_mac; then module_conf "$1" "$2_MAC"; else module_conf "$1" "$2"; fi; }
