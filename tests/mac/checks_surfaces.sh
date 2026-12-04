# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): what the Mac surfaces are given to show.
#   Needs You: a pull request keeps its repo, number and checks in words (detail) for the plain list the voice reads
#   and the chooser, besides the fields the tray formats.
#   The reading window (mdview): its bar has the report's short name, in the same centred column as the text.
# Its own fresh install: by the time this runs, tests/mac.sh has uninstalled its own (section 10).
SURF_H=$H SURF_B=$B SURF_ST=$ST
H=$T/home-surfaces; B=$H/.local/bin; ST=$H/.local/state/jarvis
rm -rf "$H"; mkdir -p "$H"
M env HOME="$H" "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-surfaces.log" 2>&1
check "a fresh pretend-Mac install for these checks" "[ -x '$B/jarvis-needs' ] && [ -x '$B/mdview' ]"

# ---------------------------------------------------------------- a pull request on the Needs-you list
# (the work module's copy of the pull requests, fresh so nothing asks GitHub)
mkdir -p "$ST/needs"
echo '[{"url": "https://github.example/acme/site/pull/41", "repo": "acme-site", "number": 41, "title": "Fix the VAT total on invoices", "checks": "failing"}]' > "$ST/needs/prs.json"
check "a pull request is on the list with its own title, and repo, number and checks for the tray" "M '$B/jarvis-needs' list --json | jq -e '.items[] | select(.kind==\"pr\") | .title == \"Fix the VAT total on invoices\" and .repo == \"acme-site\" and .number == 41 and .checks == \"failing\" and .section == \"update\"'"
M "$B/jarvis-needs" list > "$T/needs-list.txt" 2>&1
check "...and the plain list (read by the voice) says its repo, number and checks under the title" "grep -q '^pr .*Fix the VAT total on invoices\$' '$T/needs-list.txt' && grep -qx ' *acme-site #41 · checks: failing' '$T/needs-list.txt'"
check "...the same words are its detail, for the chooser" "M '$B/jarvis-needs' list --json | jq -e '.items[] | select(.kind==\"pr\") | .detail == \"acme-site #41 · checks: failing\"'"
rm -f "$ST/needs/prs.json"

# ---------------------------------------------------------------- the reading window's bar
mkdir -p "$T/mdsurf/job" "$T/mdsurf/bin"
printf '#!/bin/bash\necho "<p>Text.</p>"\n' > "$T/mdsurf/bin/cmark-gfm"; chmod +x "$T/mdsurf/bin/cmark-gfm"
printf '# Standing desks: the three best for the home office\n' > "$T/mdsurf/standing-desks.md"
printf '# Cheapest train to Lisbon\n' > "$T/mdsurf/job/result.md"
for f in standing-desks.md job/result.md; do
  M env PATH="$T/mdsurf/bin:$FAKE:$PATH" "$B/mdview" "$T/mdsurf/$f" "Job report" >/dev/null 2>&1; pkill -f "mdview $T/mdsurf/$f" 2>/dev/null
done
page=$(grep -l 'mdsurf/standing-desks.md' "$H"/Library/Caches/jarvis-mdview/*.html | head -1)
check "the reading window's bar names a report by its short name, not its whole first heading again" "grep -q '<b>Standing desks</b><span>Job report · ' '$page' && ! grep -q '<b>Standing desks: the three' '$page'"
check "...in the same centred column as the text, so the name starts where the heading starts" "grep -q '#bar .in{max-width:664px;[^}]*padding:0 [0-9]*px 0 32px' '$page' && grep -q 'main{max-width:664px;margin:0 auto;padding:16px 32px' '$page' && grep -q '<header id=\"bar\"><div class=\"in\">' '$page'"
page=$(grep -l 'mdsurf/job/result.md' "$H"/Library/Caches/jarvis-mdview/*.html | head -1)
check "...a job's result.md is named by what it is (Job report), not by its file name or its heading" "grep -q '<b>Job report</b><span>Today ' '$page'"
H=$SURF_H B=$SURF_B ST=$SURF_ST
