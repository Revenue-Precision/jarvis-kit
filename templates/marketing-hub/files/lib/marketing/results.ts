/**
 * Marketing hub (jarvis-kit templates/marketing-hub): Results → does marketing bring customers? One table by
 * utm_campaign (visits → sign-ups → key action → paid, with last period beside it), grouped by source, with spend
 * beside it where there is any. The numbers come from the app's own first-party events through one adapter,
 * marketing.config.ts → results(). Pure functions; tests in lib/marketing/tests.
 */
import type { ResultsRow } from "./config-types";

export type SourceGroup = "social" | "directory" | "outreach" | "ads" | "share" | "referral" | "organic";
export const SOURCE_GROUPS: { key: SourceGroup; label: string }[] = [
  { key: "social", label: "Social posts" },
  { key: "directory", label: "Directories and listings" },
  { key: "outreach", label: "Outreach" },
  { key: "ads", label: "Ads" },
  { key: "share", label: "Share loop" },
  { key: "referral", label: "Referrals and sister sites" },
  { key: "organic", label: "No campaign (search, direct)" },
];

/** Which group a campaign belongs to, from its own name first (the hub names them), then source and medium. */
export function sourceGroup(r: Pick<ResultsRow, "campaign" | "source" | "medium">): SourceGroup {
  const c = (r.campaign ?? "").toLowerCase();
  const s = (r.source ?? "").toLowerCase();
  const m = (r.medium ?? "").toLowerCase();
  if (!c || c === "(none)") return "organic";
  if (/^w\d{1,2}-[a-z]+-[a-z]{2}-\d{2}$/.test(c)) return "social";
  if (c.startsWith("dir-") || m === "directory") return "directory";
  if (c.startsWith("out-") || c.startsWith("outreach") || m === "outreach") return "outreach";
  if (c.startsWith("ads-") || c.startsWith("ad-") || /^(cpc|ppc|paid|paid_social|display)$/.test(m)) return "ads";
  if (s === "share" || s === "image" || c.startsWith("share")) return "share";
  if (m === "social") return "social";
  if (m === "email") return "outreach";
  return "referral";
}

export interface Funnel { visits: number; signups: number; activated: number; paid: number }
export interface ResultLine extends Funnel {
  campaign: string;
  source: string | null;
  group: SourceGroup;
  prev: Funnel;
  /** Money spent on this campaign in the period (EUR, marketing_spend). */
  spendEur: number;
  /** spend ÷ sign-ups, null without both. */
  costPerSignupEur: number | null;
}
export interface ResultGroup extends Funnel { key: SourceGroup; label: string; prev: Funnel; spendEur: number; costPerSignupEur: number | null; lines: ResultLine[] }

const zero = (): Funnel => ({ visits: 0, signups: 0, activated: 0, paid: 0 });
const add = (a: Funnel, b: Funnel): Funnel => ({ visits: a.visits + b.visits, signups: a.signups + b.signups, activated: a.activated + b.activated, paid: a.paid + b.paid });
const n = (v: unknown) => (Number.isFinite(Number(v)) ? Number(v) : 0);
const perSignup = (eur: number, signups: number) => (eur > 0 && signups > 0 ? Math.round((eur / signups) * 100) / 100 : null);

/**
 * This period's and last period's rows, merged by campaign, with spend attached, grouped by source and sorted by
 * sign-ups. `spend` = EUR per utm_campaign in this period.
 */
export function buildResults(now: ResultsRow[], prev: ResultsRow[], spend: Record<string, number> = {}): { groups: ResultGroup[]; total: Funnel & { prev: Funnel; spendEur: number } } {
  const lines = new Map<string, ResultLine>();
  const line = (r: ResultsRow) => {
    const key = (r.campaign ?? "").trim() || "(none)";
    let l = lines.get(key);
    if (!l) {
      l = { campaign: key, source: r.source ?? null, group: sourceGroup({ ...r, campaign: key === "(none)" ? "" : key }), ...zero(), prev: zero(), spendEur: 0, costPerSignupEur: null };
      lines.set(key, l);
    }
    if (!l.source && r.source) l.source = r.source;
    return l;
  };
  for (const r of now) {
    const l = line(r);
    Object.assign(l, add(l, { visits: n(r.visits), signups: n(r.signups), activated: n(r.activated), paid: n(r.paid) }));
  }
  for (const r of prev) {
    const l = line(r);
    l.prev = add(l.prev, { visits: n(r.visits), signups: n(r.signups), activated: n(r.activated), paid: n(r.paid) });
  }
  for (const [c, eur] of Object.entries(spend)) {
    const l = lines.get(c) ?? line({ campaign: c, source: null, medium: null, visits: 0, signups: 0, activated: 0, paid: 0 });
    l.spendEur += n(eur);
  }
  for (const l of lines.values()) l.costPerSignupEur = perSignup(l.spendEur, l.signups);

  const groups: ResultGroup[] = SOURCE_GROUPS.map((g) => {
    const ls = [...lines.values()].filter((l) => l.group === g.key).sort((a, b) => b.signups - a.signups || b.visits - a.visits || a.campaign.localeCompare(b.campaign));
    const sum = ls.reduce((a, l) => add(a, l), zero());
    const prevSum = ls.reduce((a, l) => add(a, l.prev), zero());
    const spendEur = ls.reduce((a, l) => a + l.spendEur, 0);
    return { key: g.key, label: g.label, ...sum, prev: prevSum, spendEur, costPerSignupEur: perSignup(spendEur, sum.signups), lines: ls };
  }).filter((g) => g.lines.length);
  const total = groups.reduce((a, g) => add(a, g), zero());
  return { groups, total: { ...total, prev: groups.reduce((a, g) => add(a, g.prev), zero()), spendEur: groups.reduce((a, g) => a + g.spendEur, 0) } };
}

/** The period: the last `days` days up to now, and the same length before it. */
export function periods(days: number, now = new Date()): { from: Date; to: Date; prevFrom: Date } {
  const to = now;
  const from = new Date(to.getTime() - days * 86400_000);
  return { from, to, prevFrom: new Date(from.getTime() - days * 86400_000) };
}

/** The campaign a link carries (`utm_campaign`), or null. */
export function campaignOf(url: string | null | undefined): string | null {
  if (!url) return null;
  try {
    return new URL(url).searchParams.get("utm_campaign");
  } catch {
    return null;
  }
}
