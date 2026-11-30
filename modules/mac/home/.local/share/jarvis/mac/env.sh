# Jarvis on macOS: the PATH kit scripts run with (GNU tools from Homebrew, then the kit's stand-ins for Linux commands).
# Sourced by jrun (how every kit script starts on a Mac), install.sh, bin/jarvis-kit and the LaunchAgents.
# Does nothing off macOS. Must stay valid for /bin/bash 3.2 and sh.
case "${JARVIS_OS_OVERRIDE:-$(uname -s)}" in Darwin) ;; *) return 0 2>/dev/null || exit 0 ;; esac
if [ -z "${JARVIS_MAC_ENV:-}" ]; then
  JARVIS_BREW=${JARVIS_BREW:-}
  if [ -z "$JARVIS_BREW" ]; then
    for _jp in /opt/homebrew /usr/local; do [ -x "$_jp/bin/brew" ] && { JARVIS_BREW=$_jp; break; }; done
  fi
  _jp="$HOME/.local/share/jarvis/mac/shims"
  if [ -n "$JARVIS_BREW" ]; then
    for _jf in coreutils gnu-sed findutils gawk grep; do
      [ -d "$JARVIS_BREW/opt/$_jf/libexec/gnubin" ] && _jp="$_jp:$JARVIS_BREW/opt/$_jf/libexec/gnubin"
    done
    _jp="$_jp:$HOME/.local/bin:$HOME/.claude/local:$JARVIS_BREW/bin"
  else
    _jp="$_jp:$HOME/.local/bin:$HOME/.claude/local"
  fi
  PATH="$_jp:$PATH"
  JARVIS_MAC_ENV=1
  export PATH JARVIS_BREW JARVIS_MAC_ENV
  unset _jp _jf
fi
