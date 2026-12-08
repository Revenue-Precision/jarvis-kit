#!/usr/bin/env node
// loop-shot: screenshots and short journeys for the agent loop, with no npm install.
// Drives the system Chromium over the DevTools protocol (Node 22+ has WebSocket built in).
//
//   loop-shot.mjs --url URL --out RUN/screens/<role>-<page> [--widths 390,1280] [options] [--step S]...
//
// Each width makes <out>-<width>-<stamp>.png (plus <out>-<name>-<width>-<stamp>.png for each `shot:` step), where
// <stamp> is the local date and time (20261208T142005); --no-stamp leaves it out. One JSON line per
// picture is appended to --log (default: RUN/evidence/<role>-screens-log.txt, worked out from --out) with the url,
// width, commit, time, sha256, page title, sideways overflow, and the --expect / --absent text checks.
//
// Options
//   --widths 390,1280        widths in CSS px (height 844 for < 600 wide, else 800)
//   --full                   full-page picture (default: the viewport)
//   --no-stamp               no date-time in the file names (the log line always has the time)
//   --cookie name=value      set a cookie on the URL's host (repeat)
//   --stub 'PATTERN=STATUS:FILE'  answer requests whose URL contains PATTERN with FILE's body (repeat)
//   --expect TEXT / --absent TEXT  text that must / must not be on the page (repeat); a miss makes exit 1
//   --html FILE              also save the rendered <head> and the visible text to FILE (for SEO and copy)
//   --wait-text TEXT         wait (up to --timeout ms, default 20000) until TEXT shows before the first step
//   --commit HASH            the commit under test (default: git rev-parse --short HEAD in --repo or cwd)
//   --step 'click:CSS' | 'type:CSS=TEXT' | 'wait-text:TEXT' | 'wait-ms:N' | 'goto:URL' | 'shot:NAME' | 'eval:JS'
// Model hosts (Gemini, OpenAI, Anthropic, …) are always blocked in the browser and logged if tried.
// Exit: 0 ok, 1 a check failed, 2 bad use or the browser failed.
import { spawn, execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, writeFileSync, appendFileSync, existsSync, rmSync, mkdirSync } from "node:fs";
import { createHash } from "node:crypto";
import { tmpdir } from "node:os";
import { join, dirname, basename } from "node:path";

const MODEL_HOSTS = ["generativelanguage.googleapis.com", "aiplatform.googleapis.com", "api.openai.com", "api.anthropic.com", "openrouter.ai", "api.mistral.ai", "api.groq.com"];
const a = { widths: "390,1280", cookie: [], stub: [], expect: [], absent: [], step: [], timeout: "20000" };
const multi = new Set(["cookie", "stub", "expect", "absent", "step"]);
const flags = new Set(["full", "no-stamp"]);
// Local ISO time with offset (2026-12-08T14:20:05+00:00), and a compact form for file names.
const isoLocal = (d = new Date()) => { const p = (n) => String(n).padStart(2, "0"); const o = -d.getTimezoneOffset(); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}${o >= 0 ? "+" : "-"}${p(Math.floor(Math.abs(o) / 60))}:${p(Math.abs(o) % 60)}`; };
const stampOf = (d = new Date()) => isoLocal(d).slice(0, 19).replace(/[-:]/g, "");
const argv = process.argv.slice(2);
for (let i = 0; i < argv.length; i++) {
  const k = argv[i].replace(/^--/, "");
  if (argv[i] === "-h" || argv[i] === "--help") { console.log(readFileSync(new URL(import.meta.url)).toString().split("\n").filter((l) => l.startsWith("//")).map((l) => l.slice(3)).join("\n")); process.exit(0); }
  if (flags.has(k)) { a[k] = true; continue; }
  const v = argv[++i];
  if (v === undefined) { console.error(`--${k} needs a value`); process.exit(2); }
  if (multi.has(k)) a[k].push(v); else a[k] = v;
}
if (!a.url || !a.out) { console.error("usage: loop-shot.mjs --url URL --out RUN/screens/<role>-<page> [--widths 390,1280] (see --help)"); process.exit(2); }
const role = basename(a.out).split("-")[0];
const log = a.log || join(dirname(dirname(a.out)), "evidence", `${role}-screens-log.txt`);
let commit = a.commit;
if (!commit) { try { commit = execFileSync("git", ["-C", a.repo || process.cwd(), "rev-parse", "--short", "HEAD"], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim(); } catch { commit = "unknown"; } }
const stubs = a.stub.map((s) => { const m = s.match(/^(.*)=(\d{3}):(.+)$/); if (!m) { console.error(`bad --stub ${s}`); process.exit(2); } return { pat: m[1], status: +m[2], body: readFileSync(m[3]) }; });

const chrome = process.env.CHROME || ["/usr/bin/chromium", "/usr/bin/chromium-browser", "/usr/bin/google-chrome", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"].find(existsSync);
if (!chrome) { console.error("no Chromium found (set CHROME=/path)"); process.exit(2); }
const profile = mkdtempSync(join(tmpdir(), "loop-shot-"));
const proc = spawn(chrome, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${profile}`, "--no-first-run", "--no-default-browser-check", "--hide-scrollbars", "--disable-gpu", "about:blank"], { stdio: ["ignore", "ignore", "pipe"] });
const cleanup = () => { try { proc.kill("SIGKILL"); } catch {} try { rmSync(profile, { recursive: true, force: true }); } catch {} };
process.on("exit", cleanup);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function wsUrl() {
  for (let i = 0; i < 100; i++) {
    const f = join(profile, "DevToolsActivePort");
    if (existsSync(f)) { const [port, path] = readFileSync(f, "utf8").split("\n"); if (path) return `ws://127.0.0.1:${port}${path}`; }
    await sleep(100);
  }
  throw new Error("Chromium did not start");
}

let ws, seq = 0; const pending = new Map(), handlers = [];
function send(method, params = {}, sessionId) {
  const id = ++seq; ws.send(JSON.stringify({ id, method, params, sessionId }));
  return new Promise((res, rej) => pending.set(id, { res, rej, method }));
}

async function main() {
  ws = new WebSocket(await wsUrl());
  await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
  ws.onmessage = (ev) => {
    const m = JSON.parse(ev.data);
    if (m.id && pending.has(m.id)) { const p = pending.get(m.id); pending.delete(m.id); m.error ? p.rej(new Error(`${p.method}: ${m.error.message}`)) : p.res(m.result); }
    else if (m.method) handlers.forEach((h) => h(m));
  };
  const { targetId } = await send("Target.createTarget", { url: "about:blank" });
  const { sessionId: s } = await send("Target.attachToTarget", { targetId, flatten: true });
  const S = (m, p) => send(m, p, s);
  await S("Page.enable"); await S("Runtime.enable"); await S("Network.enable");
  const blocked = [];
  await S("Fetch.enable", { patterns: [{ urlPattern: "*" }] });
  handlers.push(async (m) => {
    if (m.method !== "Fetch.requestPaused" || m.sessionId !== s) return;
    const { requestId, request } = m.params;
    try {
      const host = new URL(request.url).hostname;
      if (MODEL_HOSTS.some((h) => host === h || host.endsWith("." + h))) { blocked.push(host); return void S("Fetch.failRequest", { requestId, errorReason: "BlockedByClient" }); }
      const st = stubs.find((x) => request.url.includes(x.pat));
      if (st) return void S("Fetch.fulfillRequest", { requestId, responseCode: st.status, responseHeaders: [{ name: "content-type", value: "application/json; charset=utf-8" }], body: st.body.toString("base64") });
    } catch {}
    S("Fetch.continueRequest", { requestId }).catch(() => {});
  });
  for (const c of a.cookie) { const i = c.indexOf("="); await S("Network.setCookie", { name: c.slice(0, i), value: c.slice(i + 1), url: a.url }); }
  const evalJs = async (expr) => (await S("Runtime.evaluate", { expression: expr, returnByValue: true, awaitPromise: true })).result.value;
  const waitText = async (t) => { const end = Date.now() + +a.timeout; while (Date.now() < end) { if (await evalJs(`document.body && document.body.innerText.includes(${JSON.stringify(t)})`)) return true; await sleep(250); } return false; };
  const go = async (url) => { const loaded = new Promise((r) => { const h = (m) => { if (m.method === "Page.loadEventFired" && m.sessionId === s) { handlers.splice(handlers.indexOf(h), 1); r(); } }; handlers.push(h); }); await S("Page.navigate", { url }); await Promise.race([loaded, sleep(+a.timeout)]); await sleep(800); };
  let failed = false;
  mkdirSync(dirname(a.out), { recursive: true }); mkdirSync(dirname(log), { recursive: true });
  for (const w of a.widths.split(",").map(Number)) {
    const h = w < 600 ? 844 : 800;
    await S("Emulation.setDeviceMetricsOverride", { width: w, height: h, deviceScaleFactor: 1, mobile: w < 600 });
    await S("Emulation.setTouchEmulationEnabled", { enabled: w < 600 });
    await go(a.url);
    if (a["wait-text"] && !(await waitText(a["wait-text"]))) { console.error(`${w}: "${a["wait-text"]}" never showed`); failed = true; }
    const shoot = async (name) => {
      let clip;
      if (a.full) { const lm = await S("Page.getLayoutMetrics"); clip = { x: 0, y: 0, width: w, height: Math.min(lm.cssContentSize.height, 16000), scale: 1 }; }
      const { data } = await S("Page.captureScreenshot", { format: "png", captureBeyondViewport: !!a.full, ...(clip ? { clip } : {}) });
      const file = `${a.out}${name ? "-" + name : ""}-${w}${a["no-stamp"] ? "" : "-" + stampOf()}.png`; const buf = Buffer.from(data, "base64"); writeFileSync(file, buf);
      const info = await evalJs(`({title: document.title, url: location.href, overflow: document.documentElement.scrollWidth > innerWidth + 1, text: document.body ? document.body.innerText : ""})`);
      const checks = {};
      for (const t of a.expect) { checks["has: " + t] = info.text.includes(t); if (!checks["has: " + t]) failed = true; }
      for (const t of a.absent) { checks["absent: " + t] = !info.text.includes(t); if (!checks["absent: " + t]) failed = true; }
      if (info.overflow) failed = true;
      const line = { file: file.includes("/screens/") ? "screens/" + file.split("/screens/").pop() : file, url: info.url.replace(/([?&](token|key|secret|bypass)[^=]*=)[^&]+/gi, "$1…"), width: w, commit, time: isoLocal(), sha256: createHash("sha256").update(buf).digest("hex").slice(0, 16), title: info.title, sidewaysOverflow: info.overflow, checks, modelHostsBlocked: [...new Set(blocked)] };
      appendFileSync(log, JSON.stringify(line) + "\n");
      console.log(`${line.file}  overflow=${info.overflow}  ${Object.entries(checks).map(([k, v]) => `${v ? "ok" : "FAIL"} ${k}`).join("  ")}`);
      if (a.html && !name) { const head = await evalJs("document.head.outerHTML"); appendFileSync(a.html, `\n===== ${info.url} @ ${w}px, commit ${commit}, ${line.time}\n${head}\n----- visible text\n${info.text}\n`); }
    };
    let shotAtEnd = true;
    for (const st of a.step) {
      const i = st.indexOf(":"); const op = st.slice(0, i), arg = st.slice(i + 1);
      if (op === "click") { const ok = await evalJs(`(() => { const e = document.querySelector(${JSON.stringify(arg)}); if (!e) return false; e.scrollIntoView({block: "center"}); e.click(); return true; })()`); if (!ok) { console.error(`${w}: click: no ${arg}`); failed = true; } await sleep(600); }
      else if (op === "type") { const j = arg.indexOf("="); const ok = await evalJs(`(() => { const e = document.querySelector(${JSON.stringify(arg.slice(0, j))}); if (!e) return false; e.focus(); const set = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(e), "value").set; set.call(e, ${JSON.stringify(arg.slice(j + 1))}); e.dispatchEvent(new Event("input", {bubbles: true})); e.dispatchEvent(new Event("change", {bubbles: true})); return true; })()`); if (!ok) { console.error(`${w}: type: no ${arg.slice(0, j)}`); failed = true; } }
      else if (op === "wait-text") { if (!(await waitText(arg))) { console.error(`${w}: "${arg}" never showed`); failed = true; } }
      else if (op === "wait-ms") await sleep(+arg);
      else if (op === "goto") await go(arg);
      else if (op === "eval") console.log(`${w}: eval → ${JSON.stringify(await evalJs(arg))}`);
      else if (op === "shot") { await shoot(arg); shotAtEnd = false; }
      else { console.error(`unknown step ${st}`); process.exit(2); }
    }
    if (shotAtEnd || !a.step.some((x) => x.startsWith("shot:"))) await shoot("");
  }
  if (blocked.length) { console.error(`model hosts blocked in the browser: ${[...new Set(blocked)].join(", ")}`); failed = true; }
  ws.close(); cleanup(); process.exit(failed ? 1 : 0);
}
main().catch((e) => { console.error(String(e)); cleanup(); process.exit(2); });
