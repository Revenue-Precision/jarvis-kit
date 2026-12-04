#!/usr/bin/env python3
"""See what Jarvis draws on a Mac, without a Mac.

Runs the installed Hammerspoon Lua (~/.hammerspoon/jarvis) under the mock `hs`, puts the HUD in a few states, takes
the canvas elements Hammerspoon would have drawn (rectangles, circles, arcs, text) and renders them as SVG over a fake
macOS desktop in headless Chromium. The result is an illustration, not a screenshot: fonts and exact pixels differ on a
real Mac, but sizes, colours, positions and text are the ones the Lua asked for.

  render_hud.py <HOME of a pretend-Mac install> <output folder> [--light]

Writes one PNG per scene (the whole screen, and a close-up of the island). Needs the lupa Python package and Node with
Playwright (both optional for tests/mac.sh, which doesn't call this)."""
import html, json, math, os, subprocess, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import luaenv

W, H, MENUBAR = 1512, 982, 38   # the mock's built-in display (mock_hs.lua)


def rgba(c, default="rgba(0,0,0,0)"):
    if c is None:
        return default
    g = lambda k: float(c[k] if c[k] is not None else 0)
    a = c["alpha"]
    return f"rgba({round(g('red') * 255)},{round(g('green') * 255)},{round(g('blue') * 255)},{1 if a is None else round(float(a), 3)})"


def num(v, total=0.0):
    if isinstance(v, str) and v.endswith("%"):
        return float(v[:-1]) / 100 * total
    return float(v or 0)


_defs = []


def _gradient(e, bbox):
    """<linearGradient>/<radialGradient> for an element with fillGradient; returns the fill reference or None."""
    kind = e["fillGradient"]
    cols = e["fillGradientColors"]
    if kind not in ("linear", "radial") or cols is None:
        return None
    stops, i = [], 1
    while cols[i] is not None:
        stops.append(rgba(cols[i])); i += 1
    if len(stops) < 2:
        return None
    gid = f"g{len(_defs)}"
    st = "".join(f'<stop offset="{k / (len(stops) - 1):.3f}" stop-color="{c}"/>' for k, c in enumerate(stops))
    if kind == "linear":
        # hs.canvas: angle in degrees, 0 = left to right, 90 = bottom to top in an unflipped view; shown here as top to bottom
        ang = float(e["fillGradientAngle"] or 0)
        _defs.append(f'<linearGradient id="{gid}" gradientTransform="rotate({-ang} .5 .5)">{st}</linearGradient>')
    else:
        c = e["fillGradientCenter"]
        cx = 0.5 + 0.5 * float(c["x"] or 0) if c is not None else 0.5
        cy = 0.5 - 0.5 * float(c["y"] or 0) if c is not None else 0.5
        _defs.append(f'<radialGradient id="{gid}" cx="{cx}" cy="{cy}" r="0.75">{st}</radialGradient>')
    return f"url(#{gid})"


def _shadow(e):
    if not e["withShadow"]:
        return ""
    sh = e["shadow"]
    blur, col, dx, dy = 5.0, "rgba(0,0,0,0.33)", 5.0, 5.0
    if sh is not None:
        blur = float(sh["blurRadius"] if sh["blurRadius"] is not None else 5)
        if sh["color"] is not None: col = rgba(sh["color"])
        off = sh["offset"]
        if off is not None:
            dx = float(off["w"] or 0); dy = -float(off["h"] or 0)   # AppKit: a negative h drops the shadow downwards
    fid = f"f{len(_defs)}"
    _defs.append(f'<filter id="{fid}" x="-50%" y="-50%" width="200%" height="200%"><feDropShadow dx="{dx}" dy="{dy}" stdDeviation="{blur / 2}" flood-color="{col}"/></filter>')
    return f' filter="url(#{fid})"'


def element_svg(e, cw, ch):
    t = e["type"]
    action = e["action"] or "strokeAndFill"
    if action in ("skip", "clip", "build"):
        return ""
    grad = _gradient(e, None)
    fill = (grad or rgba(e["fillColor"], "rgba(255,0,0,1)")) if action in ("fill", "strokeAndFill") else "none"
    stroke = rgba(e["strokeColor"], "rgba(0,0,0,1)") if action in ("stroke", "strokeAndFill") else "none"
    sw = float(e["strokeWidth"] or 1)
    dash = ""
    dp = e["strokeDashPattern"]
    if dp is not None and dp[1] is not None:
        vals, i = [], 1
        while dp[i] is not None:
            vals.append(str(float(dp[i]))); i += 1
        dash = f' stroke-dasharray="{" ".join(vals)}"'
    cap = {"round": "round", "square": "square"}.get(e["strokeCapStyle"], "butt")
    join = {"round": "round", "bevel": "bevel"}.get(e["strokeJoinStyle"], "miter")
    style = f'fill="{fill}" stroke="{stroke}" stroke-width="{sw}" stroke-linecap="{cap}" stroke-linejoin="{join}"{dash}{_shadow(e)}'
    xf = ""
    tr = e["transformation"]
    if tr is not None and tr["m11"] is not None:
        xf = f' transform="matrix({float(tr["m11"])} {float(tr["m12"] or 0)} {float(tr["m21"] or 0)} {float(tr["m22"] or 1)} {float(tr["tX"] or 0)} {float(tr["tY"] or 0)})"'
    def frame():
        f = e["frame"]
        return (num(f["x"], cw), num(f["y"], ch), num(f["w"], cw), num(f["h"], ch)) if f is not None else (0, 0, cw, ch)
    if t == "rectangle":
        x, y, w, h = frame()
        r = e["roundedRectRadii"]
        rx, ry = (float(r["xRadius"] or 0), float(r["yRadius"] or 0)) if r is not None else (0, 0)
        return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" ry="{ry}" {style}{xf}/>'
    if t == "oval":
        x, y, w, h = frame()
        return f'<ellipse cx="{x + w / 2}" cy="{y + h / 2}" rx="{w / 2}" ry="{h / 2}" {style}{xf}/>'
    if t == "circle":
        c = e["center"]
        cx, cy = (num(c["x"], cw), num(c["y"], ch)) if c is not None else (cw / 2, ch / 2)
        rad = e["radius"]
        rad = num(rad, min(cw, ch)) if rad is not None else min(cw, ch) / 2
        return f'<circle cx="{cx}" cy="{cy}" r="{rad}" {style}{xf}/>'
    if t == "arc":   # hs.canvas: 0 degrees is 12 o'clock, angles grow clockwise (libcanvas.m subtracts 90 in a flipped view)
        c = e["center"]
        cx, cy = (num(c["x"], cw), num(c["y"], ch)) if c is not None else (cw / 2, ch / 2)
        r = float(e["radius"])
        a0 = float(e["startAngle"] or 0); a1 = float(e["endAngle"] if e["endAngle"] is not None else 360)
        p = lambda a: (cx + r * math.sin(math.radians(a)), cy - r * math.cos(math.radians(a)))
        (x0, y0), (x1, y1) = p(a0), p(a1)
        large = 1 if (a1 - a0) % 360 > 180 else 0
        legs = e["arcRadii"] is None or bool(e["arcRadii"])   # default true: a pie slice
        d = f"M {x0:.2f} {y0:.2f} A {r} {r} 0 {large} 1 {x1:.2f} {y1:.2f}"
        if legs:
            d = f"M {cx} {cy} L {x0:.2f} {y0:.2f} A {r} {r} 0 {large} 1 {x1:.2f} {y1:.2f} Z"
        return f'<path d="{d}" {style if legs else style.replace(f"fill=\"{fill}\"", "fill=\"none\"")}{xf}/>'
    if t == "segments":
        co = e["coordinates"]; d = []; i = 1
        while co is not None and co[i] is not None:
            pt = co[i]; x, y = num(pt["x"], cw), num(pt["y"], ch)
            if i == 1: d.append(f"M {x} {y}")
            elif pt["c1x"] is not None and pt["c2x"] is not None:
                d.append(f'C {num(pt["c1x"], cw)} {num(pt["c1y"], ch)} {num(pt["c2x"], cw)} {num(pt["c2y"], ch)} {x} {y}')
            else: d.append(f"L {x} {y}")
            i += 1
        if e["closed"]: d.append("Z")
        return f'<path d="{" ".join(d)}" {style}{xf}/>'
    if t == "text":
        x, y, w, h = frame()
        font = str(e["textFont"] or "")
        family = "ui-monospace, Menlo, 'DejaVu Sans Mono', monospace" if ("Menlo" in font or "Mono" in font) else \
            "-apple-system, 'SF Pro Text', system-ui, 'Helvetica Neue', 'DejaVu Sans', sans-serif"
        weight = 700 if "Bold" in font and "Semi" not in font else 600 if "Semibold" in font or "SemiBold" in font else 500 if "Medium" in font else 400
        size = float(e["textSize"] or 27)
        one_line = e["textLineBreak"] in ("truncateTail", "truncateMiddle", "truncateHead", "clip")
        align = e["textAlignment"] or "left"
        align = "left" if align == "natural" else "justify" if align == "justified" else align
        css = (f"font:{weight} {size}px/1.22 {family};color:{rgba(e['textColor'], 'rgba(255,255,255,1)')};text-align:{align};"
               f"width:{w}px;height:{h}px;overflow:hidden;" + ("white-space:nowrap;text-overflow:ellipsis;" if one_line else "white-space:pre-wrap;"))
        body = html.escape(str(e["text"] or ""))
        tx = e["text"]
        if luaenv.lupa.lua_type(tx) == "table" and tx["_styled"]:   # hs.styledtext: runs, each with its own font and colour
            spans, i = [], 1
            while tx["runs"][i] is not None:
                run = tx["runs"][i]; a = run["attrs"]; i += 1
                f = a["font"] if a is not None else None
                fname = str((f["name"] if f is not None and luaenv.lupa.lua_type(f) == "table" else f) or "")
                fsize = float(f["size"]) if f is not None and luaenv.lupa.lua_type(f) == "table" and f["size"] is not None else 12
                fw = 700 if "Bold" in fname else 600 if "Semibold" in fname else 500 if "Medium" in fname else 400
                col = rgba(a["color"], "rgba(0,0,0,1)") if a is not None else "rgba(0,0,0,1)"
                kern = f"letter-spacing:{float(a['kerning'])}px;" if a is not None and a["kerning"] is not None else ""
                spans.append(f'<span style="font-size:{fsize}px;font-weight:{fw};color:{col};{kern}">{html.escape(str(run["text"]))}</span>')
                ps = a["paragraphStyle"] if a is not None else None
                if ps is not None:
                    if ps["lineBreak"] in ("truncateTail", "truncateMiddle", "truncateHead", "clip"): one_line = True
                    if ps["alignment"] is not None: align = "left" if ps["alignment"] == "natural" else str(ps["alignment"])
            body = "".join(spans)
            css = (f"font:400 12px/1.22 {family};text-align:{align};width:{w}px;height:{h}px;overflow:hidden;"
                   + ("white-space:nowrap;text-overflow:ellipsis;" if one_line else "white-space:pre-wrap;"))
        return (f'<foreignObject x="{x}" y="{y}" width="{w}" height="{h}"{xf}><div xmlns="http://www.w3.org/1999/xhtml" style="{css}">'
                f'{body}</div></foreignObject>')
    return f"<!-- unsupported element type {t} -->"


def canvas_svg(c):
    """(frame, svg, level) of a mock canvas, or None when it isn't shown."""
    if c is None or not c._shown:
        return None
    f = c._frame
    x, y, w, h = float(f["x"]), float(f["y"]), float(f["w"]), float(f["h"])
    parts, i = [], 1
    del _defs[:]
    while c[i] is not None:
        parts.append(element_svg(c[i], w, h)); i += 1
    defs = "<defs>" + "".join(_defs) + "</defs>" if _defs else ""
    alpha = 1.0
    for call in c._calls.values():
        if call[1] == "alpha" and call[2] is not None:
            alpha = float(call[2])
    level = None
    for call in c._calls.values():
        if call[1] == "level":
            level = call[2]
    return {"x": x, "y": y, "w": w, "h": h, "level": level,
            "svg": f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" style="overflow:visible;opacity:{alpha}">' + defs + "".join(parts) + "</svg>"}


DESKTOP = """<!doctype html><html><head><meta charset="utf-8"><style>
html,body{margin:0;width:%(W)spx;height:%(H)spx;overflow:hidden;font:13px -apple-system,system-ui,'DejaVu Sans',sans-serif}
#wall{position:absolute;inset:0;background:%(wall)s}
#bar{position:absolute;left:0;top:0;width:100%%;height:%(MB)spx;background:%(bar)s;color:%(barfg)s;display:flex;align-items:center;gap:18px;padding:0 16px;box-sizing:border-box;font-weight:500;z-index:5}
#bar .r{margin-left:auto;display:flex;gap:16px;font-weight:400}
#notch{position:absolute;left:50%%;top:0;width:184px;height:%(MB)spx;margin-left:-92px;background:#000;border-radius:0 0 10px 10px;z-index:6}
.win{position:absolute;border-radius:11px;box-shadow:0 22px 50px rgba(0,0,0,.35);overflow:hidden;z-index:3}
.win .t{height:30px;display:flex;align-items:center;gap:7px;padding-left:12px}.win .t i{width:12px;height:12px;border-radius:50%%;display:block}
.cv{position:absolute}
.jarvis{display:inline-flex;align-items:center;gap:1px}.jarvis svg{display:block}
</style></head><body>
<div id="wall"></div>
<div id="bar"><b></b><b>Safari</b><span>File</span><span>Edit</span><span>View</span><span>History</span><span>Window</span><span>Help</span>
<span class="r"><span class="jarvis">%(icon)s%(count)s</span><span>Mon 30 Nov  09:41</span></span></div>
<div id="notch"></div>
<div class="win" style="left:90px;top:120px;width:640px;height:520px;background:%(win1)s"><div class="t" style="background:%(win1t)s"><i style="background:#ff5f57"></i><i style="background:#febc2e"></i><i style="background:#28c840"></i></div></div>
<div class="win" style="left:800px;top:190px;width:600px;height:600px;background:%(win2)s"><div class="t" style="background:%(win2t)s"><i style="background:#ff5f57"></i><i style="background:#febc2e"></i><i style="background:#28c840"></i></div></div>
%(layers)s
</body></html>"""
THEMES = {
    "dark": dict(wall="linear-gradient(160deg,#1b2a4a 0%,#3a2a5c 45%,#b0486a 100%)", bar="rgba(30,30,36,.55)", barfg="#fff",
                 win1="#1e1f24", win1t="#2b2c33", win2="#f6f6f4", win2t="#e7e6e3"),
    "light": dict(wall="linear-gradient(160deg,#9fd0ff 0%,#d7e7ff 45%,#ffd7c2 100%)", bar="rgba(250,250,252,.6)", barfg="#111",
                  win1="#ffffff", win1t="#ececec", win2="#1e1f24", win2t="#2b2c33"),
}


def page(layers, theme, icon="", count=""):
    out = []
    for l in layers:
        z = 2 if (l["level"] is not None and l["level"] < 0) else 9   # a desktop-level canvas sits behind the windows
        out.append(f'<div class="cv" style="left:{l["x"]}px;top:{l["y"]}px;width:{l["w"]}px;height:{l["h"]}px;z-index:{z}">{l["svg"]}</div>')
    return DESKTOP % dict(THEMES[theme], W=W, H=H, MB=MENUBAR, layers="\n".join(out), icon=icon, count=count)


def menubar_icon(MOCK, theme):
    """The menu bar icon as menubar.lua drew it (a 22-point canvas turned into a template image): macOS tints a
    template image for the menu bar, so its black becomes white on a dark bar."""
    for c in reversed(list(MOCK.canvases.values())):   # the icon menubar.lua drew last (with or without its dot)
        f = c._frame
        if float(f["w"]) == 22 and float(f["h"]) == 22 and c[1] is not None:
            del _defs[:]
            parts, i = [], 1
            while c[i] is not None:
                parts.append(element_svg(c[i], 22, 22)); i += 1
            svg = "".join(parts)
            if theme == "dark":
                svg = svg.replace("rgba(0,0,0,1.0)", "rgba(255,255,255,1)").replace("rgba(0,0,0,1)", "rgba(255,255,255,1)")
            return f'<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 22 22">{svg}</svg>'
    return "J"


SHOT_JS = r"""
const { chromium } = require('playwright'); const fs = require('fs');
(async () => {
  const jobs = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
  const browser = await chromium.launch();
  for (const j of jobs) {
    const page = await browser.newPage({ viewport: { width: j.width, height: j.height }, deviceScaleFactor: j.scale || 1 });
    await page.goto('file://' + j.html);
    await page.screenshot({ path: j.png, clip: j.clip || undefined });
    await page.close();
  }
  await browser.close();
})().catch(e => { console.error(String(e)); process.exit(1); });
"""


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) < 2:
        print(__doc__); return 2
    home, out = os.path.abspath(args[0]), os.path.abspath(args[1])
    theme = "light" if "--light" in sys.argv else "dark"
    os.makedirs(out, exist_ok=True)
    env = luaenv.boot(home)
    J, MOCK = env.J, env.MOCK
    if J is None:
        print("the Lua didn't load: " + env.error); return 1
    st = os.path.join(home, ".local/state/jarvis"); os.makedirs(st, exist_ok=True)

    def hud(state, text="", age=0):
        json.dump({"state": state, "text": text, "ts": time.time() - age}, open(os.path.join(st, "hud.json"), "w"))
        J.hud.readState()

    def info(**kw):
        J.hud.info = env.to_lua(kw); J.hud.render()

    scenes = [
        ("island-listening", lambda: (J.hud.reload("island"), info(), J.hud.setNeeds(0), hud("listening"))),
        ("island-thinking", lambda: hud("thinking", "put Safari on the left half")),
        ("island-speaking", lambda: hud("speaking", "Safari is on the left. Your next meeting is the pricing review at eleven.")),
        ("island-long", lambda: hud("speaking", "The billing agent has opened a pull request for the VAT fix, the tests pass, and it is waiting for you to review it before it goes any further than that.")),
        ("island-needs-you", lambda: (hud("idle"), info(agents=2, meeting="Pricing review in 12m", focus=0), J.hud.setNeeds(2))),
        ("island-focus", lambda: (J.hud.setNeeds(0), info(agents=0, meeting="", focus=18))),
        ("island-note", lambda: (info(), J.hud.flash("Muted.", 5))),
        ("island-nonotch", lambda: (setattr(J.cfg.hud, "notch", False), info(meeting="Pricing review in 12m"), J.hud.setNeeds(2))),
        ("island-nonotch-listening", lambda: (info(), J.hud.setNeeds(0), hud("listening", "put Safari on the left half"))),
        ("overlay-thinking", lambda: (setattr(J.cfg.hud, "notch", None), info(), J.hud.reload("overlay"), hud("thinking", "research the three best standing desks"))),
        ("overlay-speaking", lambda: hud("speaking", "I found three. The Flexispot is the best value.")),
        ("theme-idle", lambda: (J.hud.reload("theme"), hud("idle"))),
    ]
    jobs = []
    icon = menubar_icon(MOCK, theme)
    for name, setup in scenes:
        setup()
        # the rings are three canvases (the dimming, the rings, the words); the island is drawn last, on top
        layers = [l for l in (canvas_svg(J.hud.dim), canvas_svg(J.hud.reactor), canvas_svg(J.hud.words), canvas_svg(J.hud.pill)) if l]
        path = os.path.join(out, f"{name}.html")
        open(path, "w", encoding="utf-8").write(page(layers, theme, menubar_icon(MOCK, theme), ""))   # no number beside the icon
        jobs.append({"html": path, "png": os.path.join(out, f"{name}.png"), "width": W, "height": H})
        pill = canvas_svg(J.hud.pill)
        if pill and name.startswith("island"):   # a close-up, twice the size, of the top of the screen around the island
            jobs.append({"html": path, "png": os.path.join(out, f"{name}-closeup.png"), "width": W, "height": H, "scale": 2,
                         "clip": {"x": W / 2 - 400, "y": 0, "width": 800, "height": 110}})
            if name == "island-needs-you":   # the top of the screen, edge to edge, with the menu bar icon and its count
                jobs.append({"html": path, "png": os.path.join(out, "menubar.png"), "width": W, "height": H, "scale": 2,
                             "clip": {"x": W - 760, "y": 0, "width": 760, "height": 110}})
    J.hud.reload("island"); hud("idle")
    jf, js = os.path.join(out, "jobs.json"), os.path.join(out, "shot.js")
    json.dump(jobs, open(jf, "w")); open(js, "w").write(SHOT_JS)
    r = subprocess.run(["node", js, jf], capture_output=True, text=True, cwd=os.environ.get("RENDER_CWD") or os.path.dirname(os.path.abspath(__file__)))
    if r.returncode != 0:
        print("couldn't take the pictures (is Node with Playwright installed?): " + r.stderr.strip()[:300]); return 1
    for f in (jf, js):
        os.remove(f)
    for j in jobs:
        print(j["png"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
