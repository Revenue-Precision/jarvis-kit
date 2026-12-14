#!/usr/bin/env python3
"""loop-sheet.py: a screen sheet for a run folder. Reads every RUN/evidence/*-screens-log.txt (one JSON line per
picture, from loop-shot.mjs) and writes RUN/screens/index.html: each picture with its marks drawn over it as boxes
(placed in % of the picture, so they stay put at any size; the PNG itself stays clean), and under it the commit,
time, load time, failed checks, console errors, 5xx answers, broken links and stopped writes.

  loop-sheet.py RUN
"""
import glob, html, json, os, struct, sys, datetime as dt
if len(sys.argv) != 2: print(__doc__); sys.exit(2)
run = sys.argv[1]
rows = []
for f in sorted(glob.glob(os.path.join(run, "evidence", "*-screens-log*.txt"))):
    for line in open(f, encoding="utf-8"):
        try: d = json.loads(line)
        except ValueError: continue
        if "file" in d: rows.append(d)
def size(p):
    try:
        with open(p, "rb") as fh: head = fh.read(24)
        return struct.unpack(">II", head[16:24])
    except Exception: return None
COL = {"fail": "#d00", "warn": "#e8a000", "info": "#06c", "opinion": "#80c"}
out = [f"<!doctype html><meta charset=utf-8><title>Screens: {html.escape(os.path.basename(os.path.abspath(run)))}</title>",
       "<style>body{font:14px system-ui;margin:20px;background:#fafafa}.s{display:inline-block;vertical-align:top;margin:0 16px 24px 0;max-width:420px}"
       ".p{position:relative}.p img{width:100%;border:1px solid #ccc;display:block}.b{position:absolute;border:2px solid;box-sizing:border-box}"
       ".b span{position:absolute;top:-18px;left:0;font-size:11px;color:#fff;padding:0 3px;white-space:nowrap}.bad{color:#d00}small{color:#555}</style>",
       f"<h1>Screens</h1><p>{len(rows)} pictures · sheet made {dt.datetime.now().astimezone().isoformat(timespec='seconds')}</p>"]
for r in rows:
    pic = os.path.join(run, r.get("file", "")); wh = size(pic)
    missing = wh is None
    if missing:  # no picture: still place the marks, on the logged width and a phone or desktop height
        wh = (r.get("width") or 390, 844 if (r.get("width") or 390) < 600 else 800)
    boxes = ""
    for m in r.get("marks", []) or []:
        if wh and "x" in m:
            W = r.get("width") or wh[0]; H = wh[1]
            c = COL.get(m.get("severity"), "#06c")
            boxes += (f'<div class=b style="left:{100*m["x"]/W:.2f}%;top:{100*m["y"]/H:.2f}%;width:{100*m["w"]/W:.2f}%;height:{100*m["h"]/H:.2f}%;border-color:{c}">'
                      f'<span style="background:{c}">{html.escape(m.get("label",""))}</span></div>')
    bad = [k for k, v in (r.get("checks") or {}).items() if not v]
    probs = (["picture missing"] if missing else []) + bad + (["sideways overflow"] if r.get("sidewaysOverflow") else []) + [f"error: {e}" for e in r.get("consoleErrors", [])] \
        + [f"5xx: {e}" for e in r.get("badResponses", [])] + [f"broken link: {e}" for e in r.get("brokenLinks", [])] + [f"write stopped: {e}" for e in r.get("stoppedWrites", [])]
    rel = os.path.relpath(pic, os.path.join(run, "screens"))
    out.append(f'<div class=s><div class=p><img src="{html.escape(rel)}" loading=lazy>{boxes}</div>'
               f'<b>{html.escape(os.path.basename(pic))}</b><br><small>{html.escape(r.get("url",""))}<br>{r.get("width")} px · commit {html.escape(str(r.get("commit")))} · {html.escape(r.get("time",""))} · load {r.get("loadMs","?")} ms</small>'
               + "".join(f'<div class=bad>{html.escape(p)}</div>' for p in probs) + "</div>")
dst = os.path.join(run, "screens", "index.html")
os.makedirs(os.path.dirname(dst), exist_ok=True)
open(dst, "w", encoding="utf-8").write("\n".join(out))
print(f"{dst}: {len(rows)} pictures")
