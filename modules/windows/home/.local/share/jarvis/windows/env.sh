# Jarvis on Windows: the environment kit scripts run with (Git Bash, the kit's stand-ins for Linux commands, a real Python).
# Sourced by jrun / jrun-py (how every kit script starts on Windows), install.sh, bin/jarvis-kit and the scheduled tasks.
# Does nothing off Windows. WIN_SHIMS may name another stand-ins folder (the installer uses the kit's own before the
# first install has put them in your home).
case "${JARVIS_OS_OVERRIDE:-$(uname -s)}" in MINGW*|MSYS*|CYGWIN*|Windows*) ;; *) return 0 2>/dev/null || exit 0 ;; esac
_jw_shims=${WIN_SHIMS:-$HOME/.local/share/jarvis/windows/shims}
case "$PATH" in "$_jw_shims:"*) ;; *) JARVIS_WIN_ENV= ;; esac
if [ -z "${JARVIS_WIN_ENV:-}" ]; then
  # A Task Scheduler start or a Claude Code hook may come with a shorter PATH than your terminal: the installer saves the
  # terminal's folders in ~/.config/jarvis/windows-path (one line); they go last, so nothing of the kit's is shadowed.
  _jw_x=""
  if [ -r "$HOME/.config/jarvis/windows-path" ]; then IFS= read -r _jw_x < "$HOME/.config/jarvis/windows-path" || :; fi
  PATH="$_jw_shims:$HOME/.local/bin:$PATH${_jw_x:+:$_jw_x}"
  JARVIS_WIN_ENV=1
  export PATH JARVIS_WIN_ENV
fi
# The Python the kit's scripts run with. A fresh Windows has a "python3" that only opens the Microsoft Store, so the
# installer writes the real one's path to ~/.config/jarvis/windows-python; otherwise the first real python on PATH.
if [ -z "${JARVIS_PYTHON:-}" ] || [ ! -x "${JARVIS_PYTHON:-}" ]; then
  JARVIS_PYTHON=""
  if [ -r "$HOME/.config/jarvis/windows-python" ]; then IFS= read -r JARVIS_PYTHON < "$HOME/.config/jarvis/windows-python" || :; fi
  if [ -z "$JARVIS_PYTHON" ] || [ ! -x "$JARVIS_PYTHON" ]; then
    JARVIS_PYTHON=""
    for _jw_p in $(type -ap python python3 2>/dev/null); do
      case $_jw_p in */WindowsApps/*|"$_jw_shims"/*) continue ;; esac
      JARVIS_PYTHON=$_jw_p; break
    done
  fi
  export JARVIS_PYTHON
fi
# Git Bash's own bash, in the Windows form a Windows program (Python, Task Scheduler) can start
[ -n "${JARVIS_BASH_W:-}" ] || { JARVIS_BASH_W=$(cygpath -w /usr/bin/bash.exe 2>/dev/null) && export JARVIS_BASH_W; }
# Every Python script reads and prints UTF-8 (Windows would pick the old code page, and an emoji in a title would crash it)
export PYTHONUTF8=1 PYTHONIOENCODING=utf-8
[ -n "${LANG:-}${LC_ALL:-}" ] || export LANG=C.UTF-8
export JARVIS_OS=windows   # the few shared scripts that do something different on Windows look at this
unset _jw_shims _jw_x _jw_p
