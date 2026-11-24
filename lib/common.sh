# shellcheck shell=bash
# Shared by install.sh and bin/jarvis-kit.
KIT_STATE=${KIT_STATE:-$HOME/.local/share/jarvis-kit}     # installed copy of the kit, manifest, backups
KIT_ENV=${KIT_ENV:-$HOME/.config/jarvis/kit.env}
MANIFEST=$KIT_STATE/manifest
ALL_MODULES="core agents work desktop self server"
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

# pkg_of <command> — the Arch package that provides a command, or empty when a package install isn't the fix
pkg_of() {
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
  if command -v omarchy-pkg-add >/dev/null 2>&1; then echo "omarchy pkg add"
  elif command -v pacman >/dev/null 2>&1; then echo "sudo pacman -S --needed"
  else echo "sudo apt install"; fi
}

module_conf() {   # module_conf <module> <VAR>
  ( DESC=""; DEPS=""; OPTDEPS=""; UNITS_ENABLE=""; UNITS_OPTIONAL=""; PLUGINS=""; BORROW=""
    # shellcheck disable=SC1090
    . "$KIT_SRC/modules/$1/module.conf"; eval "printf '%s' \"\${$2}\"" )
}
