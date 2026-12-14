#!/bin/bash
# install-mac.sh — Jarvis on a Mac, from nothing. Run this instead of ./install.sh the first time.
#
#   ./install-mac.sh                 installs what's missing with Homebrew, then runs ./install.sh
#   ./install-mac.sh --check         only say what's missing
#   ./install-mac.sh --import EXPORT  also bring in your Jarvis from Omarchy (the folder or .tar.gz it exported for the
#                                    Mac), for you only: see jarvis-import --help
#   ./install-mac.sh <options>       anything else is passed on to ./install.sh (--yes, --custom, --name Sam, ...)
#
# It installs: Homebrew's bash and GNU tools (the kit's scripts are written for them; macOS's own bash is from 2007),
# a current python3, jq, sox (microphone and speaker), whisper.cpp (speech to text, on this Mac), cmark-gfm and glow (reading windows),
# gh (GitHub), and Hammerspoon (the free app Jarvis's keys, island, tray and menu live in). Nothing is removed and your
# own shell, bash and tools are left as they are: the kit's scripts find Homebrew's copies by themselves.
# This file is written for macOS's bash 3.2. See docs/MAC.md for the whole walk-through.
set -u
KIT=$(cd "$(dirname "$0")" && pwd)
CHECK=0; ARGS=(); IMPORT=""; next_is_import=0
for a in "$@"; do
  if [ $next_is_import = 1 ]; then IMPORT=$a; next_is_import=0
  elif [ "$a" = --check ]; then CHECK=1
  elif [ "$a" = --import ]; then next_is_import=1
  else ARGS[${#ARGS[@]}]=$a; fi
done
[ $next_is_import = 1 ] && { printf '%s\n' "--import needs the export: ./install-mac.sh --import ~/Downloads/jarvis-mac-export.tar.gz"; exit 1; }
if [ -n "$IMPORT" ] && [ ! -e "$IMPORT" ]; then printf '%s\n' "There is no $IMPORT. Give the folder or .tar.gz your Omarchy Jarvis exported."; exit 1; fi
say_() { printf '%s\n' "$*"; }
[ "$(uname -s)" = Darwin ] || { say_ "install-mac.sh is for a Mac. On Omarchy or a server, run ./install.sh"; exit 1; }
case $(sw_vers -productVersion 2>/dev/null) in 1[0-2].*) say_ "Jarvis needs macOS 13 (Ventura) or newer; this is $(sw_vers -productVersion)."; exit 1 ;; esac

BREW=""
for p in /opt/homebrew /usr/local; do [ -x "$p/bin/brew" ] && { BREW=$p/bin/brew; break; }; done
if [ -z "$BREW" ]; then
  say_ "Homebrew isn't installed. It's the standard way to add command-line tools on a Mac."
  say_ "Install it (it asks for your password once), then run this again:"
  say_ '  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
  exit 1
fi
PREFIX=$("$BREW" --prefix)
FORMULAE="bash coreutils gnu-sed findutils gawk grep jq sox whisper-cpp cmark-gfm glow gh"
need=""
for f in $FORMULAE; do [ -d "$PREFIX/opt/$f" ] || need="$need $f"; done
[ -x "$PREFIX/bin/python3" ] || need="$need python"   # the kit's Python scripts want a current python3 (macOS's own is old)
cask=""
[ -d /Applications/Hammerspoon.app ] || [ -d "$HOME/Applications/Hammerspoon.app" ] || cask=hammerspoon
have_claude=1; command -v claude >/dev/null 2>&1 || [ -x "$HOME/.local/bin/claude" ] || [ -x "$HOME/.claude/local/claude" ] || have_claude=0

if [ -z "$need" ] && [ -z "$cask" ]; then say_ "Homebrew tools and Hammerspoon: all there."
else
  [ -n "$need" ] && say_ "To install with Homebrew:$need"
  [ -n "$cask" ] && say_ "To install: Hammerspoon (the app Jarvis's keys, island and tray live in)"
fi
[ $have_claude = 1 ] || say_ "Claude Code isn't installed yet. That's fine: the Jarvis window that opens at the end has an Install… button for it."
[ $CHECK = 1 ] && exit 0

if [ -n "$need" ]; then
  # shellcheck disable=SC2086
  "$BREW" install $need || { say_ "Homebrew couldn't install everything. Fix what it says above, then run this again."; exit 1; }
fi
if [ -n "$cask" ]; then
  "$BREW" install --cask hammerspoon || { say_ "Hammerspoon didn't install: get it from https://www.hammerspoon.org and run this again. Nothing of Jarvis was installed yet."; exit 1; }
fi
say_ ""
if [ -z "$IMPORT" ]; then exec "$PREFIX/bin/bash" "$KIT/install.sh" ${ARGS[@]+"${ARGS[@]}"}; fi
"$PREFIX/bin/bash" "$KIT/install.sh" ${ARGS[@]+"${ARGS[@]}"} || { say_ "The install didn't finish, so your export wasn't brought in. Fix what it says, then run this again."; exit 1; }
say_ ""
say_ "Bringing in your Jarvis from Omarchy (for you only: everything stays in your home folder)"
"$HOME/.local/bin/jarvis-import" "$IMPORT"
