// no-model-guard.cjs: load into a Node server or test run to prove it makes no paid model calls.
//   NODE_OPTIONS="--require /path/to/no-model-guard.cjs" LOOP_GUARD_LOG=RUN/evidence/checker-outbound.jsonl npm start
// Every outbound fetch / http(s) request is logged as one JSON line (kind, host, bad). A request to a model host
// (Gemini, Vertex, OpenAI, Anthropic, …) throws instead of being sent, and a Stripe call made with a live key is
// refused the same way. The log never holds headers, bodies or query strings.
"use strict";
const fs = require("node:fs");
const MODEL = ["generativelanguage.googleapis.com", "aiplatform.googleapis.com", "api.openai.com", "api.anthropic.com", "openrouter.ai", "api.mistral.ai", "api.groq.com"];
const LOG = process.env.LOOP_GUARD_LOG || "";
const isModel = (h) => MODEL.some((m) => h === m || h.endsWith("." + m));
const isoLocal = (d = new Date()) => { const p = (x) => String(x).padStart(2, "0"); const o = -d.getTimezoneOffset(); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}${o >= 0 ? "+" : "-"}${p(Math.floor(Math.abs(o) / 60))}:${p(Math.abs(o) % 60)}`; };
const note = (kind, host, bad) => { if (LOG) try { fs.appendFileSync(LOG, JSON.stringify({ kind, host, bad, pid: process.pid, t: isoLocal() }) + "\n"); } catch {} };
// A start line on load: the log file exists even when nothing went out, which proves the guard was loaded.
note("start", "", false);
const liveStripe = (headers) => { try { const h = headers instanceof Headers ? headers.get("authorization") : headers && (headers.authorization || headers.Authorization); return typeof h === "string" && /sk_live_|rk_live_/.test(h); } catch { return false; } };
const hostOf = (u) => { try { return new URL(String(u && u.url ? u.url : u)).hostname; } catch { return ""; } };
if (typeof globalThis.fetch === "function") {
  const orig = globalThis.fetch;
  globalThis.fetch = function guardedFetch(input, init) {
    const host = hostOf(input);
    if (host && isModel(host)) { note("fetch", host, true); return Promise.reject(new Error(`LOOP GUARD: model host blocked: ${host}`)); }
    if (host === "api.stripe.com" && liveStripe((init && init.headers) || (input && input.headers))) { note("fetch", host, true); return Promise.reject(new Error("LOOP GUARD: live Stripe key refused")); }
    if (host) note("fetch", host, false);
    return orig.apply(this, arguments);
  };
}
for (const mod of ["http", "https"]) {
  const m = require(`node:${mod}`);
  for (const fn of ["request", "get"]) {
    const orig = m[fn];
    m[fn] = function guarded(...args) {
      const first = args[0];
      const host = typeof first === "string" || first instanceof URL ? hostOf(first) : (first && (first.hostname || (first.host || "").split(":")[0])) || "";
      if (host && isModel(host)) { note(mod, host, true); throw new Error(`LOOP GUARD: model host blocked: ${host}`); }
      if (host === "api.stripe.com" && liveStripe(first && first.headers)) { note(mod, host, true); throw new Error("LOOP GUARD: live Stripe key refused"); }
      if (host && host !== "localhost" && host !== "127.0.0.1") note(mod, host, false);
      return orig.apply(this, args);
    };
  }
}
