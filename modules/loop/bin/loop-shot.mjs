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
//   --locale fr-FR --tz Europe/Paris   the customer's language and time zone (phones also get a phone user agent)
//   --links                  HEAD the first 15 same-origin links on the page; broken ones go in the log line
//   --read-only              refuse every browser request but GET/HEAD/OPTIONS (logged), except --allow-write PATTERN
//   --log-body PATTERN       log the method, URL and body (first 2000 chars) of every request whose URL contains PATTERN
//                            (repeat), as "sent" in the next picture's log line: e.g. what the page tracks or asks for
// Each log line also has (ideas from Verity, the Hub's QA checker): loadMs, consoleErrors, badResponses (5xx),
// brokenLinks, stoppedWrites, and marks: boxes {x,y,w,h,label,severity} in CSS px on the picture, kept as data beside
// a clean PNG (elements that stick out sideways are marked by themselves; add your own with a mark: step).
// The page is settled before each picture: reduced motion, animations and caret frozen, layout read until stable.
// An uncaught page error or a 5xx answer fails the run, like a failed --expect.
//   --cookie name=value      set a cookie on the URL's host (repeat)
//   --stub 'PATTERN=STATUS:FILE'  answer requests whose URL contains PATTERN with FILE's body (repeat);
//                            'PATTERN=STATUS+MSms:FILE' answers after MS ms (to picture a loading state)
//   --expect TEXT / --absent TEXT  text that must / must not be on the page (repeat); a miss makes exit 1
//   --html FILE              also save the rendered <head> and the visible text to FILE (for SEO and copy)
//   --wait-text TEXT         wait (up to --timeout ms, default 20000) until TEXT shows before the first step
//   --commit HASH            the commit under test (default: git rev-parse --short HEAD in --repo or cwd)
//   --step 'click:CSS' | 'type:CSS=TEXT' (an = inside [attr=x] belongs to the CSS) | 'wait-text:TEXT' | 'wait-ms:N' | 'goto:URL' | 'shot:NAME' | 'eval:JS'
//          | 'mark:CSS=LABEL' (or LABEL|fail, |warn, |info: a box on the next picture)
//          | 'key:Tab' (a real key press: Tab, Shift+Tab, Enter, Space, Escape, ArrowDown…; 'key:Tab*3' presses it 3 times;
//            each press logs the focused element)
//          | 'expect:TEXT' | 'absent:TEXT' (checked on the next picture only; --expect/--absent are checked on every one)
// Text checks ignore case (CSS text-transform changes what innerText returns) and treat no-break spaces as spaces. A 5xx that --stub answered on purpose
// doesn't fail the run; --allow-5xx PATTERN accepts a known 5xx (say why in the report).
// Model hosts (Gemini, OpenAI, Anthropic, …) are always blocked in the browser and logged if tried.
// Exit: 0 ok, 1 a check failed, 2 bad use or the browser failed.
import { spawn, execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, writeFileSync, appendFileSync, existsSync, rmSync, mkdirSync } from "node:fs";
import { createHash } from "node:crypto";
import { tmpdir } from "node:os";
import { join, dirname, basename } from "node:path";

const MODEL_HOSTS = ["generativelanguage.googleapis.com", "aiplatform.googleapis.com", "api.openai.com", "api.anthropic.com", "openrouter.ai", "api.mistral.ai", "api.groq.com"];
const a = { widths: "390,1280", cookie: [], stub: [], expect: [], absent: [], step: [], "allow-write": [], "allow-5xx": [], "log-body": [], timeout: "20000" };
const multi = new Set(["cookie", "stub", "expect", "absent", "step", "allow-write", "allow-5xx", "log-body"]);
const flags = new Set(["full", "no-stamp", "links", "read-only"]);
const PHONE_UA = "Mozilla/5.0 (Linux; Android 14; SM-S921B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36";
const FREEZE = "*,*::before,*::after{animation:none!important;transition:none!important;caret-color:transparent!important;scroll-behavior:auto!important}";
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
const stubs = a.stub.map((s) => { const m = s.match(/^(.*)=(\d{3})(?:\+(\d+)ms)?:(.+)$/); if (!m) { console.error(`bad --stub ${s}`); process.exit(2); } return { pat: m[1], status: +m[2], delay: +(m[3] || 0), body: readFileSync(m[4]) }; });

const chrome = process.env.CHROME || ["/usr/bin/chromium", "/usr/bin/chromium-browser", "/usr/bin/google-chrome", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"].find(existsSync);
if (!chrome) { console.error("no Chromium found (set CHROME=/path)"); process.exit(2); }
const profile = mkdtempSync(join(tmpdir(), "loop-shot-"));
const proc = spawn(chrome, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${profile}`, "--no-first-run", "--no-default-browser-check", "--hide-scrollbars", "--disable-gpu", "about:blank"], { stdio: ["ignore", "ignore", "pipe"] });
const cleanup = () => { try { proc.kill("SIGKILL"); } catch {} try { rmSync(profile, { recursive: true, force: true }); } catch {} };
process.on("exit", cleanup);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const splitSel = (x) => { let d = 0; for (let i = 0; i < x.length; i++) { const c = x[i]; if (c === "[") d++; else if (c === "]") d--; else if (c === "=" && d === 0) return i; } return -1; };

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
  const blocked = [], stoppedWrites = [], sent = [];
  let consoleErrors = [], badResponses = [], loadMs = null;
  const cut = (x) => String(x).replace(/([?&](token|key|secret|bypass|code)[^=]*=)[^&\s]+/gi, "$1…").slice(0, 200);
  handlers.push((m) => {
    if (m.sessionId !== s) return;
    if (m.method === "Runtime.exceptionThrown") consoleErrors.push(cut(m.params.exceptionDetails?.exception?.description || m.params.exceptionDetails?.text || "exception"));
    else if (m.method === "Runtime.consoleAPICalled" && m.params.type === "error") consoleErrors.push(cut((m.params.args || []).map((x) => x.value ?? x.description ?? "").join(" ")));
    else if (m.method === "Network.responseReceived" && m.params.response.status >= 500) {
      const u = m.params.response.url;
      if (!stubs.some((x) => u.includes(x.pat)) && !a["allow-5xx"].some((p) => u.includes(p))) badResponses.push(`${m.params.response.status} ${cut(u)}`);
    }
  });
  const { userAgent: desktopUA } = await send("Browser.getVersion");
  await S("Emulation.setEmulatedMedia", { features: [{ name: "prefers-reduced-motion", value: "reduce" }] });
  if (a.locale) await S("Emulation.setLocaleOverride", { locale: a.locale }).catch(() => {});
  if (a.tz) await S("Emulation.setTimezoneOverride", { timezoneId: a.tz }).catch(() => {});
  await S("Fetch.enable", { patterns: [{ urlPattern: "*" }] });
  handlers.push(async (m) => {
    if (m.method !== "Fetch.requestPaused" || m.sessionId !== s) return;
    const { requestId, request } = m.params;
    try {
      const host = new URL(request.url).hostname;
      if (MODEL_HOSTS.some((h) => host === h || host.endsWith("." + h))) { blocked.push(host); return void S("Fetch.failRequest", { requestId, errorReason: "BlockedByClient" }); }
      if (a["read-only"] && !["GET", "HEAD", "OPTIONS"].includes(request.method) && !a["allow-write"].some((p) => request.url.includes(p))) { stoppedWrites.push(`${request.method} ${cut(request.url)}`); return void S("Fetch.failRequest", { requestId, errorReason: "BlockedByClient" }); }
      if (a["log-body"].some((p) => request.url.includes(p))) sent.push({ method: request.method, url: cut(request.url), body: request.postData !== undefined ? String(request.postData).slice(0, 2000) : (request.hasPostData ? "(body not readable)" : "") });
      const st = stubs.find((x) => request.url.includes(x.pat));
      if (st && st.delay) await sleep(st.delay);
      if (st) return void S("Fetch.fulfillRequest", { requestId, responseCode: st.status, responseHeaders: [{ name: "content-type", value: "application/json; charset=utf-8" }], body: st.body.toString("base64") });
    } catch {}
    S("Fetch.continueRequest", { requestId }).catch(() => {});
  });
  for (const c of a.cookie) { const i = c.indexOf("="); await S("Network.setCookie", { name: c.slice(0, i), value: c.slice(i + 1), url: a.url }); }
  const evalJs = async (expr) => (await S("Runtime.evaluate", { expression: expr, returnByValue: true, awaitPromise: true })).result.value;
  const waitText = async (t) => { const end = Date.now() + +a.timeout; while (Date.now() < end) { if (await evalJs(`document.body && document.body.innerText.replace(/[\\u00a0\\u202f\\u2009]/g, " ").toLocaleLowerCase("fr").includes(${JSON.stringify(t.replace(/[\u00a0\u202f\u2009]/g, " ").toLocaleLowerCase("fr"))})`)) return true; await sleep(250); } return false; };
  const go = async (url) => { const loaded = new Promise((r) => { const h = (m) => { if (m.method === "Page.loadEventFired" && m.sessionId === s) { handlers.splice(handlers.indexOf(h), 1); r(); } }; handlers.push(h); }); consoleErrors = []; badResponses = []; const t0 = Date.now(); await S("Page.navigate", { url }); await Promise.race([loaded, sleep(+a.timeout)]); loadMs = Date.now() - t0; await sleep(800); };
  let pendingMarks = [], pendingChecks = [];
  const low = (x) => x.replace(/[\u00a0\u202f\u2009]/g, " ").toLocaleLowerCase("fr"); // French no-break spaces count as spaces
  let keepFocus = false;   // set by a key: step, so a picture right after Tab shows the focus ring
  const settle = async () => { await evalJs(`(() => { let s = document.getElementById("loop-shot-freeze"); if (!s) { s = document.createElement("style"); s.id = "loop-shot-freeze"; s.textContent = ${JSON.stringify(FREEZE)}; document.head.appendChild(s); } if (${keepFocus} === false && document.activeElement) document.activeElement.blur(); return true; })()`); let prev = -1; for (let i = 0; i < 6; i++) { const hgt = await evalJs("document.documentElement.scrollHeight"); if (hgt === prev) break; prev = hgt; await sleep(250); } };
  const boxesJs = (full) => `((marks) => { const off = ${full ? "scrollY" : "0"}; const out = []; for (const [sel, label, severity] of marks) { const e = document.querySelector(sel); if (!e) { out.push({label, severity, missing: sel}); continue; } const r = e.getBoundingClientRect(); out.push({x: Math.round(r.x), y: Math.round(r.y + off), w: Math.round(r.width), h: Math.round(r.height), label, severity}); } if (document.documentElement.scrollWidth > innerWidth + 1) { let n = 0; for (const e of document.body.querySelectorAll("*")) { const r = e.getBoundingClientRect(); if (r.right > innerWidth + 1 && r.width > 0 && !(e.parentElement && e.parentElement.getBoundingClientRect().right > innerWidth + 1)) { out.push({x: Math.round(r.x), y: Math.round(r.y + off), w: Math.round(r.width), h: Math.round(r.height), label: "sticks out sideways: <" + e.tagName.toLowerCase() + (e.className && typeof e.className === "string" ? "." + e.className.trim().split(/\\s+/)[0] : "") + ">", severity: "fail"}); if (++n >= 10) break; } } } return out.slice(0, 25); })`;
  const linksJs = `(async () => { const seen = new Set(), bad = []; for (const el of document.querySelectorAll("a[href]")) { const u = new URL(el.href, location.href); if (u.origin !== location.origin || /logout|signout|delete|supprimer|deconnexion/i.test(u.pathname) || seen.has(u.pathname)) continue; seen.add(u.pathname); if (seen.size > 15) break; try { const r = await fetch(u.href, {method: "HEAD", redirect: "follow"}); if (r.status >= 400) bad.push(r.status + " " + u.pathname); } catch (e) { bad.push("failed " + u.pathname); } } return bad; })()`;
  let failed = false; let shots = 0;
  mkdirSync(dirname(a.out), { recursive: true }); mkdirSync(dirname(log), { recursive: true });
  for (const w of a.widths.split(",").map(Number)) {
    const h = w < 600 ? 844 : 800;
    await S("Emulation.setDeviceMetricsOverride", { width: w, height: h, deviceScaleFactor: 1, mobile: w < 600 });
    await S("Emulation.setTouchEmulationEnabled", { enabled: w < 600 });
    await S("Emulation.setUserAgentOverride", { userAgent: w < 600 ? PHONE_UA : desktopUA, ...(a.locale ? { acceptLanguage: a.locale } : {}) });
    await go(a.url);
    if (a["wait-text"] && !(await waitText(a["wait-text"]))) { console.error(`${w}: "${a["wait-text"]}" never showed`); failed = true; }
    const shoot = async (name) => {
      await settle();
      const marks = await evalJs(`${boxesJs(!!a.full)}(${JSON.stringify(pendingMarks)})`); pendingMarks = [];
      const brokenLinks = a.links ? await evalJs(linksJs) : undefined;
      let clip;
      if (a.full) { const lm = await S("Page.getLayoutMetrics"); clip = { x: 0, y: 0, width: w, height: Math.min(lm.cssContentSize.height, 16000), scale: 1 }; }
      const { data } = await S("Page.captureScreenshot", { format: "png", captureBeyondViewport: !!a.full, ...(clip ? { clip } : {}) });
      const file = `${a.out}${name ? "-" + name : ""}-${w}${a["no-stamp"] ? "" : "-" + stampOf()}.png`; const buf = Buffer.from(data, "base64"); writeFileSync(file, buf);
      const info = await evalJs(`({title: document.title, url: location.href, overflow: document.documentElement.scrollWidth > innerWidth + 1, text: document.body ? document.body.innerText : ""})`);
      const checks = {};
      const txt = low(info.text);
      for (const t of [...a.expect, ...pendingChecks.filter((c) => c[0] === "expect").map((c) => c[1])]) { checks["has: " + t] = txt.includes(low(t)); if (!checks["has: " + t]) failed = true; }
      for (const t of [...a.absent, ...pendingChecks.filter((c) => c[0] === "absent").map((c) => c[1])]) { checks["absent: " + t] = !txt.includes(low(t)); if (!checks["absent: " + t]) failed = true; }
      pendingChecks = [];
      if (info.overflow) failed = true;
      if (consoleErrors.some((x) => !/^Failed to load resource/.test(x)) || badResponses.length) failed = true;
      if (brokenLinks && brokenLinks.length) failed = true;
      const line = { file: file.includes("/screens/") ? "screens/" + file.split("/screens/").pop() : file, url: info.url.replace(/([?&](token|key|secret|bypass)[^=]*=)[^&]+/gi, "$1…"), width: w, commit, time: isoLocal(), sha256: createHash("sha256").update(buf).digest("hex").slice(0, 16), title: info.title, sidewaysOverflow: info.overflow, checks, loadMs, consoleErrors: consoleErrors.slice(0, 10), badResponses: badResponses.slice(0, 10), ...(brokenLinks ? { brokenLinks } : {}), ...(a["read-only"] ? { stoppedWrites } : {}), ...(a["log-body"].length ? { sent: sent.splice(0) } : {}), marks, ...(a.locale ? { locale: a.locale } : {}), ...(a.tz ? { tz: a.tz } : {}), modelHostsBlocked: [...new Set(blocked)], ...(stubs.length ? { stubs: stubs.map((x) => `${x.pat}=${x.status}`) } : {}) };
      appendFileSync(log, JSON.stringify(line) + "\n"); shots++;
      console.log(`${line.file}  load=${loadMs}ms overflow=${info.overflow} errors=${line.consoleErrors.length} 5xx=${line.badResponses.length} marks=${marks.length}  ${Object.entries(checks).map(([k, v]) => `${v ? "ok" : "FAIL"} ${k}`).join("  ")}`);
      if (a.html && !name) { const head = await evalJs("document.head.outerHTML"); appendFileSync(a.html, `\n===== ${info.url} @ ${w}px, commit ${commit}, ${line.time}\n${head}\n----- visible text\n${info.text}\n`); }
    };
    let shotAtEnd = true; keepFocus = false;
    for (const st of a.step) {
      const i = st.indexOf(":"); const op = st.slice(0, i), arg = st.slice(i + 1);
      if (!["key", "shot", "expect", "absent", "mark", "wait-ms", "eval"].includes(op)) keepFocus = false;
      if (op === "click") { const ok = await evalJs(`(() => { const e = document.querySelector(${JSON.stringify(arg)}); if (!e) return false; e.scrollIntoView({block: "center"}); e.click(); return true; })()`); if (!ok) { console.error(`${w}: click: no ${arg}`); failed = true; } await sleep(600); }
      else if (op === "type") { const j = splitSel(arg); const ok = await evalJs(`(() => { const e = document.querySelector(${JSON.stringify(arg.slice(0, j))}); if (!e) return false; e.focus(); const set = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(e), "value").set; set.call(e, ${JSON.stringify(arg.slice(j + 1))}); e.dispatchEvent(new Event("input", {bubbles: true})); e.dispatchEvent(new Event("change", {bubbles: true})); return true; })()`); if (!ok) { console.error(`${w}: type: no ${arg.slice(0, j)}`); failed = true; } }
      else if (op === "wait-text") { if (!(await waitText(arg))) { console.error(`${w}: "${arg}" never showed`); failed = true; } }
      else if (op === "wait-ms") await sleep(+arg);
      else if (op === "goto") await go(arg);
      else if (op === "key") { keepFocus = true;
        const [spec, times] = arg.split("*"); const parts = spec.split("+"); const key = parts.pop();
        const mods = { Alt: 1, Control: 2, Ctrl: 2, Meta: 4, Shift: 8 }; const modifiers = parts.reduce((m, p) => m | (mods[p] || 0), 0);
        const codes = { Tab: [9, "Tab"], Enter: [13, "Enter"], Space: [32, "Space"], Escape: [27, "Escape"], ArrowDown: [40, "ArrowDown"], ArrowUp: [38, "ArrowUp"], ArrowLeft: [37, "ArrowLeft"], ArrowRight: [39, "ArrowRight"] };
        const [vk, code] = codes[key] || [key.toUpperCase().charCodeAt(0), "Key" + key.toUpperCase()];
        for (let k = 0; k < (+times || 1); k++) {
          const base = { key: key === "Space" ? " " : key, code, windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk, modifiers };
          await S("Input.dispatchKeyEvent", { type: "rawKeyDown", ...base });
          if (key === "Enter" || key === "Space") await S("Input.dispatchKeyEvent", { type: "char", ...base, text: key === "Enter" ? "\r" : " " });
          await S("Input.dispatchKeyEvent", { type: "keyUp", ...base });
          await sleep(120);
          console.log(`${w}: key ${arg} → focus ${JSON.stringify(await evalJs(`(() => { const e = document.activeElement; if (!e || e === document.body) return "body"; return e.tagName.toLowerCase() + (e.id ? "#" + e.id : "") + (e.getAttribute("href") ? "[href=" + e.getAttribute("href") + "]" : "") + " " + (e.innerText || e.value || "").trim().slice(0, 40) + (e.matches(":focus-visible") ? " (focus-visible)" : ""); })()`))}`);
        }
      }
      else if (op === "eval") console.log(`${w}: eval → ${JSON.stringify(await evalJs(arg))}`);
      else if (op === "shot") { await shoot(arg); shotAtEnd = false; }
      else if (op === "expect" || op === "absent") pendingChecks.push([op, arg]);
      else if (op === "mark") { const j = splitSel(arg); const [label, sev] = arg.slice(j + 1).split("|"); pendingMarks.push([arg.slice(0, j), label, sev || "warn"]); }
      else { console.error(`unknown step ${st}`); process.exit(2); }
    }
    if (shotAtEnd || !a.step.some((x) => x.startsWith("shot:"))) await shoot("");
  }
  if (blocked.length) { console.error(`model hosts blocked in the browser: ${[...new Set(blocked)].join(", ")}`); failed = true; }
  appendFileSync(log, JSON.stringify({ run: "end", exit: failed ? 1 : 0, time: isoLocal(), url: a.url.replace(/([?&](token|key|secret|bypass)[^=]*=)[^&]+/gi, "$1…"), commit, pictures: shots }) + "\n");
  ws.close(); cleanup(); process.exit(failed ? 1 : 0);
}
main().catch((e) => { console.error(String(e)); cleanup(); process.exit(2); });
