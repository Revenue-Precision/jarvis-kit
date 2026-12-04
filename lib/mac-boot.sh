# shellcheck shell=bash
# Sourced first thing by install.sh and bin/jarvis-kit. On a Mac it puts Homebrew's GNU tools and the kit's stand-ins
# on PATH (modules/mac/.../env.sh) and, when this is macOS's own bash 3.2, starts the script again under Homebrew's
# bash. On Linux it does nothing. Must stay valid for bash 3.2.
_mb_env=${KIT_SRC:-}/modules/mac/home/.local/share/jarvis/mac/env.sh
# shellcheck disable=SC1090
[ -f "$_mb_env" ] && . "$_mb_env"
if [ "${JARVIS_MAC_ENV:-}" = 1 ] && [ "${BASH_VERSINFO[0]:-3}" -lt 4 ]; then
  if [ -n "${JARVIS_BREW:-}" ] && [ -x "$JARVIS_BREW/bin/bash" ]; then exec "$JARVIS_BREW/bin/bash" "$0" "$@"; fi
  echo "Jarvis on a Mac needs Homebrew's bash and tools first. Run: ./install-mac.sh" >&2; exit 1
fi
unset _mb_env
