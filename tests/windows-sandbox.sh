#!/usr/bin/env bash
# tests/windows-sandbox.sh — set up a real install test of Jarvis for Windows in Windows Sandbox: a throwaway Windows
# that is wiped when you close it, so nothing touches your own setup.
#
#   bash tests/windows-sandbox.sh [FOLDER]     writes FOLDER/jarvis-sandbox.wsb and FOLDER/start.cmd (default: a new
#                                              folder in your temp folder) and says how to open it. It starts nothing.
#
# The Sandbox gets, read-only: this kit folder (C:\jarvis-kit), this PC's Git for Windows (C:\Tools\Git) and Python
# (C:\Tools\Python), because a Sandbox has no winget to install them. jq is downloaded inside it by install-windows.ps1
# (checked against its published SHA-256). Nothing can be written back to this PC through these folders.
# Needs Windows 10/11 Pro or Enterprise with the "Windows Sandbox" feature on (Windows Features; needs admin once).
# docs/FIRST-10-MINUTES-WINDOWS.md walks through the test itself.
set -euo pipefail
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) ;; *) echo "run this on Windows, in Git Bash"; exit 1 ;; esac
KIT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
OUT=${1:-$(mktemp -d "${TMPDIR:-/tmp}/jarvis-sandbox.XXXXXX")}; mkdir -p "$OUT"
GIT_ROOT=$(cygpath -w /); GIT_ROOT=${GIT_ROOT%[\\]}          # Git Bash's own install folder (no trailing \)
PY=${JARVIS_PYTHON:-}
if [ -z "$PY" ]; then
  for p in $(type -ap python python3 2>/dev/null); do case $p in */WindowsApps/*|*/jarvis/windows/shims/*) continue ;; esac; PY=$p; break; done
fi
[ -n "$PY" ] || { echo "no Python 3 on this PC to map into the Sandbox: install it first (winget install -e --id Python.Python.3.12)"; exit 1; }
PY_ROOT=$(cygpath -w "$(dirname "$PY")")
x() { sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g' <<<"$1"; }   # XML-escape a path
map() { printf '    <MappedFolder><HostFolder>%s</HostFolder><SandboxFolder>%s</SandboxFolder><ReadOnly>true</ReadOnly></MappedFolder>\n' "$(x "$1")" "$(x "$2")"; }
{
  echo '<Configuration>'
  echo '  <MappedFolders>'
  map "$(cygpath -w "$KIT")" 'C:\jarvis-kit'
  map "$GIT_ROOT" 'C:\Tools\Git'
  map "$PY_ROOT" 'C:\Tools\Python'
  map "$(cygpath -w "$OUT")" 'C:\jarvis-sandbox'
  echo '  </MappedFolders>'
  echo '  <LogonCommand><Command>C:\jarvis-sandbox\start.cmd</Command></LogonCommand>'
  echo '</Configuration>'
} > "$OUT/jarvis-sandbox.wsb"
# what runs at the Sandbox's logon: the tools on PATH, then a PowerShell window in the kit folder (scripts allowed in
# that window only; this is a throwaway Windows anyway)
printf '%s\r\n' \
  '@echo off' \
  'rem Jarvis install test in Windows Sandbox: everything in here is thrown away when the Sandbox closes.' \
  'set "PATH=C:\Tools\Git\cmd;C:\Tools\Git\bin;C:\Tools\Python;C:\Tools\Python\Scripts;%PATH%"' \
  'setx PATH "C:\Tools\Git\cmd;C:\Tools\Git\bin;C:\Tools\Python;C:\Tools\Python\Scripts" >nul' \
  'start "Jarvis install test" powershell -NoExit -ExecutionPolicy Bypass -Command "cd C:\jarvis-kit; Write-Host ''Jarvis install test (Windows Sandbox). Next: .\install-windows.ps1  (docs\FIRST-10-MINUTES-WINDOWS.md)''"' \
  > "$OUT/start.cmd"
echo "Wrote $(cygpath -w "$OUT/jarvis-sandbox.wsb")"
echo "Open it (double-click, or: start \"$(cygpath -w "$OUT/jarvis-sandbox.wsb")\") to start a throwaway Windows with the kit in C:\\jarvis-kit."
echo "Mapped read-only: the kit ($(cygpath -w "$KIT")), Git ($GIT_ROOT), Python ($PY_ROOT)."
