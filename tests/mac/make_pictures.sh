#!/usr/bin/env bash
# tests/mac/make_pictures.sh — the pictures in docs/MAC.md, drawn from the code (not photographed: nobody has run this
# on a Mac yet). The island comes from the Hammerspoon Lua run under the mock (render_hud.py); the tray and the set-up
# window are their own pages in headless Chromium (pages_check.js). Needs the lupa Python package and Node with
# Playwright. Run it after changing how any of these look:   tests/mac/make_pictures.sh
set -euo pipefail
KIT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/jarvis-pictures.XXXXXX"); trap 'rm -rf "${T:?}"' EXIT
mkdir -p "$T/home" "$T/out" "$KIT/docs/img/mac"
HOME="$T/home" JARVIS_OS_OVERRIDE=Darwin "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install.log" 2>&1
python3 "$KIT/tests/mac/render_hud.py" "$T/home" "$T/out" > /dev/null
(cd "$KIT" && node tests/mac/pages_check.js "$T/out" > /dev/null)
cp "$T/out/island-needs-you-closeup.png" "$KIT/docs/img/mac/island.png"
cp "$T/out/island-listening-closeup.png" "$KIT/docs/img/mac/island-listening.png"
cp "$T/out/needs-you.png" "$KIT/docs/img/mac/needs-you.png"
cp "$T/out/welcome.png" "$KIT/docs/img/mac/welcome.png"
ls -la "$KIT/docs/img/mac"
