"use client";

/**
 * Marketing hub (jarvis-kit templates/marketing-hub): the hub's own small parts, so it looks the same in every app
 * and needs no app UI kit. Styled by ./hub.css with `--mh-*` variables, which marketing.config.ts → theme maps onto
 * the app's own tokens (so the app's type, colours and dark mode carry through).
 *
 * The look (docs/sops/marketing-hub.md § 10, loop-design): a ledger, not a dashboard. Hairline rules and rows, not a
 * grid of white cards; one-line summaries, not KPI rows; status as a word with a typographic glyph (✓ → ·), not a
 * tinted pill; mono tabular numbers; no icon set, no sparkles.
 */
import { useCallback, useEffect, useRef, useState, type ReactNode } from "react";

export const cx = (...c: (string | false | null | undefined)[]) => c.filter(Boolean).join(" ");

/* ---------------------------------------------------------------- formatting */

export const num = (n: number) => n.toLocaleString("en-GB");
export const eur = (n: number) => n.toLocaleString("en-GB", { style: "currency", currency: "EUR", minimumFractionDigits: n % 1 ? 2 : 0, maximumFractionDigits: 2 });
export const pct = (a: number, b: number) => (b ? `${((a / b) * 100).toFixed(a / b < 0.1 ? 1 : 0)}%` : "—");
export const day = (iso: string | null | undefined) => (iso ? new Date(iso).toLocaleDateString("en-GB", { day: "numeric", month: "short" }) : "—");
export const dayYear = (iso: string | null | undefined) => (iso ? new Date(iso).toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric" }) : "—");

/* ---------------------------------------------------------------- layout */

/** A section: a title on a hairline, an optional note, and what's in it. No card. */
export function Panel({ title, note, right, children, className, testId }: { title?: ReactNode; note?: ReactNode; right?: ReactNode; children: ReactNode; className?: string; testId?: string }) {
  return (
    <section className={cx("mh-panel", className)} data-testid={testId}>
      {(title || right) && (
        <header className="mh-panel-head">
          <div className="min-w-0">
            {title && <h2 className="mh-h2">{title}</h2>}
            {note && <p className="mh-note">{note}</p>}
          </div>
          {right && <div className="mh-panel-right">{right}</div>}
        </header>
      )}
      {children}
    </section>
  );
}

/** A note in the flow: neutral, info, warn or bad, marked by a rule on the left, not a box. */
export function Note({ tone, children }: { tone?: "info" | "warn" | "bad"; children: ReactNode }) {
  return <div className={cx("mh-callout", tone && `mh-callout-${tone}`)} role={tone === "bad" ? "alert" : undefined}>{children}</div>;
}

/** A status written as a word with a glyph: ok ✓, warn !, bad ×, info →, none ·. */
export function Badge({ tone, children }: { tone?: "ok" | "warn" | "bad" | "info"; children: ReactNode }) {
  const glyph = tone === "ok" ? "✓" : tone === "warn" ? "!" : tone === "bad" ? "×" : tone === "info" ? "→" : "·";
  return (
    <span className={cx("mh-status", tone && `mh-status-${tone}`)}>
      <span aria-hidden className="mh-glyph">{glyph}</span>
      {children}
    </span>
  );
}

/** A small CSS spinner for work in progress (not an icon set). */
export function Spinner({ label = "Working" }: { label?: string }) {
  return <span className="mh-spinner" role="status" aria-label={label} />;
}

/** One line of facts separated by middots: the hub's summary instead of a KPI row. */
export function Line({ items, testId }: { items: (ReactNode | null | false)[]; testId?: string }) {
  const shown = items.filter(Boolean);
  return (
    <p className="mh-line" data-testid={testId}>
      {shown.map((it, i) => (
        <span key={i} className="mh-line-item">
          {i > 0 && <span className="mh-sep" aria-hidden>·</span>}
          {it}
        </span>
      ))}
    </p>
  );
}

/** A segmented control (filters, sub-sections). */
export function Seg<T extends string>({ label, value, options, onChange }: { label: string; value: T; options: { v: T; t: ReactNode; n?: number }[]; onChange: (v: T) => void }) {
  return (
    <div role="group" aria-label={label} className="mh-seg">
      {options.map((o) => (
        <button key={o.v} type="button" aria-pressed={value === o.v} onClick={() => onChange(o.v)} className="mh-seg-btn">
          {o.t}
          {o.n != null && <span className="mh-num mh-seg-n">{o.n}</span>}
        </button>
      ))}
    </div>
  );
}

/** A labelled select (filters with many values). */
export function Pick({ label, value, options, onChange, className }: { label: string; value: string; options: { v: string; t: string }[]; onChange: (v: string) => void; className?: string }) {
  return (
    <label className={cx("mh-pick", className)}>
      <span className="mh-label">{label}</span>
      <select value={value} onChange={(e) => onChange(e.target.value)} className="mh-select">
        {options.map((o) => (
          <option key={o.v} value={o.v}>{o.t}</option>
        ))}
      </select>
    </label>
  );
}

/** Copies to the clipboard; falls back to a hidden textarea where the Clipboard API isn't there. */
export function CopyButton({ text, label = "Copy", className }: { text: string; label?: string; className?: string }) {
  const [state, setState] = useState<"idle" | "ok" | "fail">("idle");
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  useEffect(() => () => { if (timer.current) clearTimeout(timer.current); }, []);
  const copy = async () => {
    let ok = false;
    try {
      await navigator.clipboard.writeText(text);
      ok = true;
    } catch {
      const ta = document.createElement("textarea");
      ta.value = text;
      ta.style.position = "fixed";
      ta.style.opacity = "0";
      document.body.appendChild(ta);
      ta.select();
      ok = document.execCommand("copy");
      document.body.removeChild(ta);
    }
    setState(ok ? "ok" : "fail");
    if (timer.current) clearTimeout(timer.current);
    timer.current = setTimeout(() => setState("idle"), 1600);
  };
  return (
    <button type="button" className={cx("mh-btn mh-btn-sm", state === "ok" && "mh-btn-done", className)} onClick={() => void copy()} aria-live="polite">
      {state === "ok" ? "✓ Copied" : state === "fail" ? "Select and copy" : label}
    </button>
  );
}

/** A paste-ready text: its label and length on a hairline, the text, and Copy. */
export function CopyText({ label, text, limit, maxHeight = 320 }: { label?: string | null; text: string; limit?: number | null; maxHeight?: number }) {
  const over = limit != null && text.length > limit;
  return (
    <div className="mh-copy">
      <div className="mh-copy-head">
        <span className="mh-label">
          {label ? `${label} · ` : ""}
          <span className={cx("mh-num", over && "mh-bad")}>{num(text.length)}{limit ? ` / ${limit}` : ""}</span> characters
        </span>
        <CopyButton text={text} />
      </div>
      <pre className="mh-copy-text" style={{ maxHeight }}>{text}</pre>
    </div>
  );
}

/** A key → value row with Copy (a link, alt text, a listing field). */
export function Field({ label, value, href }: { label: string; value: string; href?: string | null }) {
  return (
    <div className="mh-field">
      <span className="mh-label mh-field-k">{label}</span>
      <span className="mh-field-v">
        {href ? (
          <a href={href} target="_blank" rel="noopener noreferrer" className="mh-link">{value} <span aria-hidden>↗</span></a>
        ) : value}
      </span>
      <CopyButton text={value} />
    </div>
  );
}

/** An empty state: what's missing and what to do about it, in a sentence. */
export function Empty({ children }: { children: ReactNode }) {
  return <p className="mh-empty">{children}</p>;
}

/** PUT/POST JSON to a hub route; throws the route's own error text. */
export async function send<T = unknown>(url: string, method: "PUT" | "POST" | "PATCH" | "DELETE", body?: unknown): Promise<T> {
  const r = await fetch(url, { method, headers: body ? { "Content-Type": "application/json" } : undefined, body: body ? JSON.stringify(body) : undefined });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error((j as { error?: string }).error || `HTTP ${r.status}`);
  return j as T;
}

/** Read and write the hub's own query parameters without touching the rest of the URL (or the app's hash). */
export function useHubParam(name: string): [string | null, (v: string | null) => void] {
  const [v, setV] = useState<string | null>(null);
  useEffect(() => {
    const read = () => setV(new URLSearchParams(window.location.search).get(name));
    read();
    window.addEventListener("popstate", read);
    window.addEventListener("mh:url", read);
    return () => {
      window.removeEventListener("popstate", read);
      window.removeEventListener("mh:url", read);
    };
  }, [name]);
  const set = useCallback(
    (next: string | null) => {
      const u = new URL(window.location.href);
      if (next == null || next === "") u.searchParams.delete(name);
      else u.searchParams.set(name, next);
      window.history.replaceState(window.history.state, "", u.toString());
      window.dispatchEvent(new Event("mh:url"));
    },
    [name],
  );
  return [v, set];
}

