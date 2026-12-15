"use client";

/**
 * Marketing hub → Results: does marketing bring customers? One table by utm_campaign, grouped by source:
 * visits → sign-ups → key action → paid, the change on the period before, spend and cost per sign-up beside it.
 * From the app's own first-party events (marketing.config.ts → results); no cookies, no pixels. It replaces the
 * "every Friday" query. Totals and SEO stay in the admin's own tabs (linked, not copied).
 */
import { useEffect, useMemo, useState } from "react";
import type { HubData } from "@/lib/marketing/hub-server";
import type { Funnel, ResultGroup } from "@/lib/marketing/results";
import type { MarketingSpend } from "@/lib/marketing/studio";
import { Empty, Line, Note, Seg, Spinner, cx, eur, num, pct } from "./ui";

type Res = { days: number; available: boolean; from: string; to: string; groups: ResultGroup[]; total: (Funnel & { prev: Funnel; spendEur: number }) | null; studio: MarketingSpend | null };
export type CampaignNumbers = Funnel & { source: string | null };

const cache = new Map<number, Promise<Res>>();
function fetchResults(days: number): Promise<Res> {
  let p = cache.get(days);
  if (!p) {
    p = fetch(`/api/admin/marketing/results?days=${days}`, { cache: "no-store" }).then(async (r) => {
      const j = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(j.error || `HTTP ${r.status}`);
      return j as Res;
    });
    p.catch(() => cache.delete(days));
    cache.set(days, p);
  }
  return p;
}

/** Numbers per utm_campaign for the rows in Growth and Calendar (empty until loaded, or when there are none). */
export function useResults(days = 90): Map<string, CampaignNumbers> {
  const [m, setM] = useState<Map<string, CampaignNumbers>>(new Map());
  useEffect(() => {
    let live = true;
    fetchResults(days).then(
      (r) => live && setM(new Map(r.groups.flatMap((g) => g.lines.map((l) => [l.campaign, { visits: l.visits, signups: l.signups, activated: l.activated, paid: l.paid, source: l.source }] as const)))),
      () => undefined,
    );
    return () => { live = false; };
  }, [days]);
  return m;
}

/** "+12" / "−3" / "new" against the period before, as words, not pills. */
function Delta({ now, prev }: { now: number; prev: number }) {
  if (!prev && !now) return null;
  if (!prev) return <span className="mh-meta"> new</span>;
  const d = now - prev;
  if (!d) return <span className="mh-meta"> same</span>;
  return <span className={cx("mh-meta mh-num", d > 0 ? "mh-status-ok" : "mh-status-warn")}> {d > 0 ? "↑" : "↓"}{num(Math.abs(d))}</span>;
}

export function ResultsTab({ data }: { data: HubData }) {
  const [days, setDays] = useState<"7" | "28" | "90">("28");
  const [res, setRes] = useState<{ days: string; r?: Res; e?: string } | null>(null);
  useEffect(() => {
    let live = true;
    fetchResults(Number(days)).then((r) => live && setRes({ days, r }), (e: Error) => live && setRes({ days, e: e.message }));
    return () => { live = false; };
  }, [days]);
  const f = data.config.funnel;
  const r = res?.days === days ? res.r : undefined;
  const best = useMemo(() => r?.groups.flatMap((g) => g.lines).filter((l) => l.signups > 0 && l.campaign !== "(none)").sort((a, b) => b.signups - a.signups)[0], [r]);

  return (
    <div className="grid gap-7 min-w-0" data-testid="mh-results">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <Seg label="Period" value={days} onChange={setDays} options={[{ v: "7", t: "7 days" }, { v: "28", t: "28 days" }, { v: "90", t: "90 days" }]} />
        <Line items={data.config.adminLinks.map((l) => <a key={l.href} className="mh-link" href={l.href}>{l.label} →</a>)} />
      </div>
      {res?.e && res.days === days && <Note tone="bad">Couldn&apos;t load the numbers: {res.e}</Note>}
      {!r && !res?.e && <p className="mh-muted"><Spinner label="Loading" /> Reading the events…</p>}
      {r && !r.available && <Note>This app&apos;s events aren&apos;t connected to the hub yet (marketing.config.ts → results returns nothing).</Note>}
      {r && r.available && r.total && (
        <>
          <div className="grid gap-2">
            <p className="mh-lead">
              <span className="mh-num">{num(r.total.visits)}</span> visits → <span className="mh-num">{num(r.total.signups)}</span> {f.signups.toLowerCase()} → <span className="mh-num">{num(r.total.activated)}</span> {f.activated.toLowerCase()} → <span className="mh-num">{num(r.total.paid)}</span> {f.paid.toLowerCase()}
            </p>
            <Line
              items={[
                <span key="c">{pct(r.total.signups, r.total.visits)} of visits sign up</span>,
                <span key="p">the {days} days before: <span className="mh-num">{num(r.total.prev.visits)}</span> visits, <span className="mh-num">{num(r.total.prev.signups)}</span> {f.signups.toLowerCase()}</span>,
                r.total.spendEur > 0 && <span key="s">spend <b className="mh-num">{eur(r.total.spendEur)}</b></span>,
                r.studio && <span key="a" className="mh-muted">Studio AI this month <span className="mh-num">${r.studio.monthUsd.toFixed(2)}</span></span>,
                best && <span key="b">most sign-ups: <span className="mono">{best.campaign}</span></span>,
              ]}
            />
          </div>
          {!r.groups.length ? (
            <Empty>No visits in this period yet.</Empty>
          ) : (
            <div className="mh-table-wrap">
              <table className="mh-table mh-stack">
                <thead>
                  <tr>
                    <th>Campaign</th>
                    <th className="mh-r">Visits</th>
                    <th className="mh-r">{f.signups}</th>
                    <th className="mh-r">{f.activated}</th>
                    <th className="mh-r">{f.paid}</th>
                    <th className="mh-r">Spend</th>
                    <th className="mh-r">Per sign-up</th>
                  </tr>
                </thead>
                <tbody>
                  {r.groups.map((g) => (
                    <GroupRows key={g.key} g={g} />
                  ))}
                </tbody>
              </table>
            </div>
          )}
          <p className="mh-meta">First-party events only, by utm_campaign (first visit of each visitor in the period). Spend counts the months the period touches. No cookies, no pixels.</p>
        </>
      )}
    </div>
  );
}

function GroupRows({ g }: { g: ResultGroup }) {
  const [open, setOpen] = useState(g.lines.length <= 8);
  const lines = open ? g.lines : g.lines.slice(0, 8);
  return (
    <>
      <tr className="mh-group">
        <td data-label="">{g.label} <span className="mh-meta mh-num">({g.lines.length})</span></td>
        <td className="mh-r mh-num" data-label="Visits">{num(g.visits)}<Delta now={g.visits} prev={g.prev.visits} /></td>
        <td className="mh-r mh-num" data-label="Sign-ups">{num(g.signups)}<Delta now={g.signups} prev={g.prev.signups} /></td>
        <td className="mh-r mh-num" data-label="Key action">{num(g.activated)}</td>
        <td className="mh-r mh-num" data-label="Paid">{num(g.paid)}</td>
        <td className="mh-r mh-num" data-label="Spend">{g.spendEur ? eur(g.spendEur) : "—"}</td>
        <td className="mh-r mh-num" data-label="Per sign-up">{g.costPerSignupEur != null ? eur(g.costPerSignupEur) : "—"}</td>
      </tr>
      {lines.map((l) => (
        <tr key={l.campaign}>
          <td data-label="Campaign" className="mono text-[12px]">{l.campaign}{l.source && <span className="mh-meta"> · {l.source}</span>}</td>
          <td className="mh-r mh-num" data-label="Visits">{num(l.visits)}<Delta now={l.visits} prev={l.prev.visits} /></td>
          <td className="mh-r mh-num" data-label="Sign-ups">{num(l.signups)}</td>
          <td className="mh-r mh-num" data-label="Key action">{num(l.activated)}</td>
          <td className="mh-r mh-num" data-label="Paid">{num(l.paid)}</td>
          <td className="mh-r mh-num" data-label="Spend">{l.spendEur ? eur(l.spendEur) : "—"}</td>
          <td className="mh-r mh-num" data-label="Per sign-up">{l.costPerSignupEur != null ? eur(l.costPerSignupEur) : "—"}</td>
        </tr>
      ))}
      {g.lines.length > 8 && (
        <tr>
          <td colSpan={7}>
            <button type="button" className="mh-btn mh-btn-sm" onClick={() => setOpen(!open)}>{open ? "Show fewer" : `Show all ${g.lines.length}`}</button>
          </td>
        </tr>
      )}
    </>
  );
}
