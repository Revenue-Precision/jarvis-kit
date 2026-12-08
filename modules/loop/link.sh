#!/usr/bin/env bash
# modules/loop/link.sh: link the agent-loop roles and skills into Claude Code for this user.
#   agents/<role>.md   -> ~/.claude/agents/<role>.md
#   skills/<name>/     -> ~/.claude/skills/<name>
#   bin/               -> ~/.claude/loop-bin   (the loop's tools: loop-run, loop-shot.mjs, no-model-guard.cjs, …)
# Links point at this checkout, so a `git pull` (or the kit's auto-update) updates every role at once.
# A file or folder that is already there and differs is never overwritten: it's reported and kept.
# Usage: link.sh [--dry-run] [--check] [--remove] [--help]   (CLAUDE_DIR overrides ~/.claude)
set -uo pipefail
SRC=$(cd "$(dirname "$0")" && pwd -P)
CD=${CLAUDE_DIR:-$HOME/.claude}
mode=link
case ${1:-} in
  --dry-run) mode=dry ;; --check) mode=check ;; --remove) mode=remove ;;
  -h|--help) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; echo "Exit: 0 all linked; 1 (--check) something to do; 3 kept a different file of yours."; exit 0 ;;
  "") ;; *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
esac
linked=0 same=0 kept=0 todo=0 removed=0

ours() {   # $1 = an existing symlink: does it point into a modules/loop folder (this or an older checkout)?
  case $(readlink "$1") in */modules/loop/agents/*|*/modules/loop/skills/*|*/modules/loop/bin) return 0 ;; esac; return 1
}
identical() { if [ -d "$1" ]; then diff -rq "$1" "$2" >/dev/null 2>&1; else cmp -s "$1" "$2"; fi; }

one() {   # $1 = source in this checkout, $2 = destination in ~/.claude
  local src=$1 dst=$2 name=${2#"$CD"/}
  if [ $mode = remove ]; then
    if [ -L "$dst" ] && ours "$dst"; then rm "$dst"; removed=$((removed+1)); echo "  removed  $name"; fi
    return
  fi
  if [ -L "$dst" ] && [ "$(readlink -f "$dst")" = "$src" ]; then same=$((same+1)); return; fi
  local why=new
  if [ -L "$dst" ] && ours "$dst"; then why="relinked (was $(readlink "$dst"))"
  elif [ -e "$dst" ] || [ -L "$dst" ]; then
    if [ -e "$dst" ] && identical "$src" "$dst"; then why="same content, now a link"
    else kept=$((kept+1)); echo "  KEPT     $name: yours differs from the kit's; not touched (compare: diff -r $dst $src)"; return; fi
  fi
  todo=$((todo+1))
  case $mode in
    check) echo "  to do    $name ($why)" ;;
    dry)   echo "  would link $name ($why)" ;;
    link)  mkdir -p "$(dirname "$dst")"
           { [ "$why" = new ] || rm -rf "$dst"; } && ln -s "$src" "$dst" && linked=$((linked+1)) && echo "  linked   $name ($why)" ;;
  esac
}

for f in "$SRC"/agents/*.md; do one "$f" "$CD/agents/$(basename "$f")"; done
for d in "$SRC"/skills/*/; do d=${d%/}; one "$d" "$CD/skills/$(basename "$d")"; done
one "$SRC/bin" "$CD/loop-bin"

case $mode in
  remove) echo "loop roles: removed $removed link(s) (only links into modules/loop; your own files untouched)"; exit 0 ;;
  check)  echo "loop roles: $same linked, $todo to do, $kept kept (differ)"; [ $todo = 0 ] && [ $kept = 0 ] && exit 0; exit 1 ;;
  dry)    echo "loop roles (dry run): $same already linked, $todo would be linked, $kept kept (differ)"; exit 0 ;;
  link)   echo "loop roles: $linked linked, $same already linked, $kept kept (differ) in $CD"; [ $kept = 0 ] || exit 3 ;;
esac
