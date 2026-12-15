/**
 * Marketing hub (jarvis-kit templates/marketing-hub): Growth → the channels beyond posts, each a tracker, not a
 * document (docs/sops/marketing-hub.md § 3). The rows come from the agent-written files in docs/marketing; the state
 * (submitted, sent, spent) comes from the database. Pure functions: text in, data out (tests in lib/marketing/tests).
 *
 *   directories.md      → listings (directories, associations, local listings, communities) + listing copy
 *   launch-plan.md      → its "Communities" table, when directories.md has none
 *   outreach.md         → rules, target lists and templates (parsed by content.ts parseOutreach), + the send rules
 *   ads-proposal.md     → status, budget lines, campaigns (utm_campaign), stop/scale rules
 *   keyword-research.md → the picks; "live" is worked out from the site's own article slugs
 *   share-loop.md       → what is shareable today and the decisions
 */
import { firstTable, parseBlocks, slug, splitSections, tableCells, type Block, type Outreach } from "./content";

/* ---------------------------------------------------------------- shared */

/** "**Product Hunt**", "[G2](https://…)" → plain text. */
export const plain = (s: string) =>
  s
    .replace(/\[([^\]]+)\]\([^)]*\)/g, "$1")
    .replace(/\*\*|__|`/g, "")
    .replace(/\s+/g, " ")
    .trim();

/** The first web address in a cell ("producthunt.com (launch guide: …)", "Show HN (news.ycombinator.com/showhn.html)"). */
export function urlIn(s: string): string | null {
  const full = /https?:\/\/[^\s)|>\]]+/.exec(s)?.[0];
  if (full) return full.replace(/[.,;]+$/, "");
  const bare = /\b((?:[a-z0-9-]+\.)+[a-z]{2,}(?:\/[^\s)|,;]*)?)/i.exec(plain(s))?.[1];
  if (!bare || /@/.test(bare) || /\.(md|ts|tsx|jpg|png)$/i.test(bare)) return null;
  return `https://${bare.replace(/[.,;]+$/, "")}`;
}

/** Column index by header, -1 when absent. */
const col = (head: string[], re: RegExp) => head.findIndex((h) => re.test(plain(h)));
const cell = (row: string[], i: number) => (i >= 0 ? (row[i] ?? "").trim() : "");

/* ---------------------------------------------------------------- directories */

export type ListingKind = "directory" | "association" | "local" | "community";
export const LISTING_KINDS: { key: ListingKind; label: string }[] = [
  { key: "directory", label: "Product directories" },
  { key: "association", label: "Associations and lists" },
  { key: "local", label: "Local listings" },
  { key: "community", label: "Communities" },
];

export interface Listing {
  /** Row key in marketing_listings, and `utm_campaign=dir-<slug>`. */
  slug: string;
  name: string;
  kind: ListingKind;
  section: string;
  url: string | null;
  cost: string;
  /** Costs money (needs the approver's written OK); null when the doc doesn't say. */
  paid: boolean | null;
  fit: string;
  when: string;
  owner: string;
  country: string;
  /** Requirements / how to get listed / what the rules say. */
  how: string;
  /** "Do" / "Verdict" column: the doc's own call ("Skip", "Allowed", "Don't post"). */
  verdict: string;
}

export interface CopyItem { label: string; text: string; limit: number | null }
export interface CopyGroup { title: string; items: CopyItem[]; blocks: Block[] }
export interface Directories { listings: Listing[]; copy: CopyGroup[]; screenshots: { head: string[]; rows: string[][] } | null; intro: string }

export function listingKind(title: string): ListingKind {
  if (/communit/i.test(title)) return "community";
  if (/local/i.test(title)) return "local";
  if (/associat|lists?\b|organisation|organization|chamber|trade/i.test(title)) return "association";
  return "directory";
}

/** "Free (checked)" → false; "€49 a year", "Paid, price not shown", "Sponsored" → true; "Unknown" → null. */
export function isPaid(cost: string): boolean | null {
  const c = plain(cost).toLowerCase();
  if (!c || /unknown|not stated|check|\?/.test(c) && !/€|\$|£|free/.test(c)) return null;
  if (/^free\b|^gratis|^grátis|^gratuit|^kostenlos/.test(c)) return false;
  if (/€|\$|£|\bpaid\b|\bfee\b|\bsponsor|per month|a month|a year|\/mo|\/yr/.test(c)) return true;
  if (/free/.test(c)) return false;
  return null;
}

/** Listings from every table in a section whose header has a name column (Directory, Organisation, Community, Name). */
export function listingsFrom(md: string, kindOf: (title: string) => ListingKind = listingKind, skip = /listing copy|screenshot|copy\b/i): Listing[] {
  const out: Listing[] = [];
  const seen = new Set<string>();
  for (const s of splitSections(md, 2).sections) {
    if (skip.test(s.title)) continue;
    const t = firstTable(s.body);
    if (!t) continue;
    const h = t.head;
    const iName = col(h, /^(directory|organisation|organization|community|name|listing|site|platform)$/i);
    if (iName < 0) continue;
    const i = {
      url: col(h, /url|link|where/i),
      cost: col(h, /^cost|price/i),
      fit: col(h, /^fit/i),
      when: col(h, /^when|timing/i),
      owner: col(h, /^owner|who/i),
      country: col(h, /^country|market/i),
      how: col(h, /requirement|how to|rules|what the rules/i),
      verdict: col(h, /^do$|verdict|use for|online-only/i),
    };
    const verdictCols = h.map((x, k) => ({ x: plain(x), k })).filter(({ x }) => /^do$|verdict/i.test(x)).map(({ k }) => k);
    const kind = kindOf(s.title);
    for (const r of t.rows) {
      const name = plain(cell(r, iName)).replace(/\s*\(.*?\)\s*$/, "") || plain(cell(r, iName));
      if (!name) continue;
      let key = slug(name);
      if (!key) continue;
      if (seen.has(key)) key = `${key}-${kind}`;
      seen.add(key);
      const cost = plain(cell(r, i.cost));
      const verdict = verdictCols.length ? verdictCols.map((k) => plain(cell(r, k))).join(" · ") : plain(cell(r, i.verdict));
      out.push({
        slug: key,
        name,
        kind,
        section: s.title.replace(/^\d+\.\s*/, ""),
        url: urlIn(cell(r, i.url)) ?? urlIn(cell(r, iName)),
        cost,
        paid: isPaid(cost),
        fit: plain(cell(r, i.fit)),
        when: plain(cell(r, i.when)),
        owner: plain(cell(r, i.owner)),
        country: plain(cell(r, i.country)),
        how: plain(cell(r, i.how)),
        verdict,
      });
    }
  }
  return out;
}

/** "Taglines (≤ 60 characters)" → 60. */
const limitOf = (title: string) => Number(/≤\s*(\d+)|<=\s*(\d+)|max\.?\s*(\d+)/i.exec(title)?.slice(1).find(Boolean)) || null;

/** The listing copy section: one group per `###`, each paste-ready line a Copy item. */
export function parseListingCopy(body: string): CopyGroup[] {
  const groups: CopyGroup[] = [];
  for (const s of splitSections(body, 3).sections) {
    const limit = limitOf(s.title);
    const items: CopyItem[] = [];
    const t = firstTable(s.body);
    if (t) {
      const iLang = col(t.head, /^lang|language/i);
      const iText = col(t.head, /tagline|text|description|copy|pitch/i);
      if (iText >= 0) for (const r of t.rows) items.push({ label: plain(cell(r, iLang)) || `${items.length + 1}`, text: plain(cell(r, iText)), limit });
    }
    // `- **Name:** PlotRender` lines become copy items too (the basics every form asks for).
    for (const line of s.body.split("\n")) {
      const m = /^-\s+\*\*([^*]+?):\*\*\s*(.+)$/.exec(line);
      if (m) items.push({ label: m[1].trim(), text: plain(m[2]), limit: null });
    }
    // Tables and key lines are shown as items; the rest (fenced blocks, prose) as blocks.
    const rest = s.body
      .split("\n")
      .filter((l) => !(t && /^\s*\|/.test(l)) && !/^-\s+\*\*[^*]+?:\*\*/.test(l))
      .join("\n");
    groups.push({ title: s.title, items, blocks: parseBlocks(rest) });
  }
  return groups;
}

export function parseDirectories(md: string, launchPlan?: string | null): Directories {
  const { pre, sections } = splitSections(md, 2);
  const listings = listingsFrom(md);
  if (!listings.some((l) => l.kind === "community") && launchPlan) {
    const comm = splitSections(launchPlan, 2).sections.find((s) => /communit/i.test(s.title));
    if (comm) {
      const taken = new Set(listings.map((l) => l.slug));
      for (const l of listingsFrom(`## ${comm.title}\n${comm.body}`, () => "community")) listings.push(taken.has(l.slug) ? { ...l, slug: `${l.slug}-community` } : l);
    }
  }
  const copySec = sections.find((s) => /listing copy|copy\b/i.test(s.title));
  const shotSec = sections.find((s) => /screenshot/i.test(s.title));
  return {
    listings,
    copy: copySec ? parseListingCopy(copySec.body) : [],
    screenshots: shotSec ? firstTable(shotSec.body) : null,
    intro: pre.replace(/^#\s+.+$/m, "").trim(),
  };
}

/** `?utm_source=<directory>&utm_medium=directory&utm_campaign=dir-<slug>` on the site's address. */
export function listingLink(site: string, l: Pick<Listing, "slug">): string {
  const u = new URL(site);
  u.searchParams.set("utm_source", l.slug);
  u.searchParams.set("utm_medium", "directory");
  u.searchParams.set("utm_campaign", `dir-${l.slug}`);
  return u.toString();
}

/* ---------------------------------------------------------------- outreach */

export type OutreachChannel = "email" | "linkedin" | "phone" | "other";
export type OutreachOutcome = "sent" | "followed_up" | "replied" | "yes" | "no" | "do_not_contact";
export const OUTREACH_OUTCOMES: { key: OutreachOutcome; label: string }[] = [
  { key: "sent", label: "Sent" },
  { key: "followed_up", label: "Followed up" },
  { key: "replied", label: "Replied" },
  { key: "yes", label: "Yes" },
  { key: "no", label: "No" },
  { key: "do_not_contact", label: "Do not contact" },
];

export interface OutreachTemplateInfo { id: string; group: string; title: string; lang: string | null; channel: OutreachChannel; followUp: boolean }
export interface OutreachPlan { rules: { title: string; blocks: Block[] }[]; lists: { title: string; blocks: Block[] }[]; audiences: string[]; templates: OutreachTemplateInfo[] }

/** "PT: email (…)", "ES: LinkedIn (nota …)", "EN: follow-up (once)" → language, channel, follow-up. */
export function templateInfo(title: string): { lang: string | null; channel: OutreachChannel; followUp: boolean } {
  const lang = /^([A-Z]{2})\b\s*[:·-]/.exec(title.trim())?.[1].toLowerCase() ?? null;
  const t = title.toLowerCase();
  // A follow-up or an untagged template goes out by email unless its title names LinkedIn or a call.
  const channel: OutreachChannel = /linkedin/.test(t) ? "linkedin" : /call|llamada|chamada|phone|telefone|téléphone|anruf/.test(t) ? "phone" : "email";
  const followUp = /follow|seguimento|seguimiento|relance|nachfass|erinnerung/.test(t);
  return { lang, channel, followUp };
}

/** outreach.md split into rules (read first), target lists, and the templates by audience. */
export function outreachPlan(o: Outreach): OutreachPlan {
  const rules = o.groups.filter((g) => /gdpr|rule|law|consent|legal|rgpd|dsgvo/i.test(g.title)).map((g) => ({ title: g.title.replace(/^\d+\.\s*/, ""), blocks: g.intro }));
  const lists = o.groups.filter((g) => /target|lists?\b|where to find/i.test(g.title) && !g.templates.length).map((g) => ({ title: g.title.replace(/^\d+\.\s*/, ""), blocks: g.intro }));
  const tpl = o.groups.filter((g) => g.templates.length);
  return {
    rules,
    lists,
    audiences: tpl.map((g) => g.title.replace(/^\d+\.\s*/, "")),
    templates: tpl.flatMap((g) => g.templates.map((t) => ({ id: t.id, group: g.title.replace(/^\d+\.\s*/, ""), title: t.title, ...templateInfo(t.title) }))),
  };
}

export interface OutreachRow {
  id?: string;
  org_name: string;
  audience?: string | null;
  country?: string | null;
  lang?: string | null;
  template_id?: string | null;
  channel?: OutreachChannel | null;
  utm_campaign?: string | null;
  sent_at?: string | null;
  follow_up_at?: string | null;
  outcome: OutreachOutcome;
  note?: string | null;
}

/** "Agência Exemplo, Lda." and "agencia exemplo lda" are the same organisation. */
export const orgKey = (s: string) =>
  s
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[̀-ͯ]/g, "")
    .replace(/\b(lda|ltd|limitada|sl|s\.?l\.?u?|sa|s\.?a\.?|gmbh|sarl|sas|unipessoal|inc|llc)\b\.?/g, "")
    .replace(/[^a-z0-9]+/g, " ")
    .trim();

/**
 * The send rules (outreach.md's GDPR section, the same for every product): nothing more to anyone marked do not
 * contact, at most one follow-up per organisation, and a follow-up only after a first message. null = allowed.
 */
export function outreachBlock(log: Pick<OutreachRow, "org_name" | "outcome">[], next: Pick<OutreachRow, "org_name" | "outcome">): string | null {
  const k = orgKey(next.org_name);
  if (!k) return "Name the organisation.";
  const same = log.filter((r) => orgKey(r.org_name) === k);
  if (same.some((r) => r.outcome === "do_not_contact") && next.outcome !== "do_not_contact")
    return `${next.org_name} asked not to be contacted. Nothing more goes to them.`;
  if (next.outcome === "followed_up") {
    if (!same.length) return "There is no first message to follow up. Log the first message instead.";
    if (same.some((r) => r.outcome === "followed_up")) return `${next.org_name} already had its one follow-up.`;
    if (same.some((r) => r.outcome === "replied" || r.outcome === "yes" || r.outcome === "no")) return `${next.org_name} already answered: reply to them, no follow-up.`;
  }
  if (next.outcome === "sent" && same.some((r) => r.outcome === "sent" || r.outcome === "followed_up"))
    return `${next.org_name} already had a first message. Log a follow-up (one at most) or their answer.`;
  return null;
}

/** When the one follow-up falls due: 5 working days after the first message (outreach.md). */
export function followUpDue(sentAt: string, workingDays = 5): string {
  const d = new Date(sentAt);
  let n = 0;
  while (n < workingDays) {
    d.setUTCDate(d.getUTCDate() + 1);
    const wd = d.getUTCDay();
    if (wd !== 0 && wd !== 6) n++;
  }
  return d.toISOString();
}

/* ---------------------------------------------------------------- ads */

export type AdsStatus = "proposal" | "approved" | "running" | "stopped";
export interface AdsPlan {
  status: AdsStatus;
  statusLine: string;
  total: string | null;
  budget: { line: string; budget: string; perDay: string; why: string }[];
  campaigns: { id: string; title: string; landing: string | null }[];
  rules: Block[];
}

/** "**Status: FOR APPROVAL. …**" → proposal; approved / running / stopped / paused as written. */
export function adsStatus(md: string): { status: AdsStatus; line: string } {
  const line = plain(/^\**\s*status\s*:\s*(.+)$/im.exec(md)?.[1] ?? "");
  const l = line.toLowerCase();
  const status: AdsStatus = /stopp|paused|ended/.test(l) ? "stopped" : /running|live\b|active/.test(l) ? "running" : /^approved|approved\b(?!.*for)/.test(l) && !/for approval/.test(l) ? "approved" : "proposal";
  return { status, line };
}

export function parseAds(md: string): AdsPlan {
  const { status, line } = adsStatus(md);
  const total = plain(/\*\*\s*total\s*:\s*([^*]+)\*\*/i.exec(md)?.[1] ?? "") || null;
  const budgetSec = splitSections(md, 2).sections.find((s) => /budget/i.test(s.title));
  const bt = budgetSec ? firstTable(budgetSec.body) : null;
  const budget = bt
    ? bt.rows.map((r) => ({
        line: plain(cell(r, col(bt.head, /^line|channel|campaign/i))),
        budget: plain(cell(r, col(bt.head, /^budget|amount/i))),
        perDay: plain(cell(r, col(bt.head, /per day|daily/i))),
        why: plain(cell(r, col(bt.head, /reason|why/i))),
      }))
    : [];
  // Campaigns: every utm_campaign in the doc, titled by the ### heading it sits under.
  const campaigns: AdsPlan["campaigns"] = [];
  const seen = new Set<string>();
  let heading = "";
  for (const l of md.split("\n")) {
    const h = /^###\s+(.+)$/.exec(l);
    if (h) heading = plain(h[1]);
    for (const m of l.matchAll(/utm_campaign=([\w-]+)/g)) {
      const id = m[1];
      if (seen.has(id) || /<|dir-|^w\d/.test(id)) continue;
      seen.add(id);
      campaigns.push({ id, title: heading || id, landing: urlIn(l) });
    }
  }
  const rulesSec = splitSections(md, 3).sections.find((s) => /stop|scale/i.test(s.title));
  return { status, statusLine: line, total, budget, campaigns, rules: rulesSec ? parseBlocks(rulesSec.body.split(/^##\s/m)[0]) : [] };
}

/* ---------------------------------------------------------------- keywords */

export interface KeywordPick { lang: string; n: string; term: string; slug: string | null; kind: string }

/** The picks: "All picks at a glance" (Lang | # | Target term | Post | New or existing), else every "Picks" table. */
export function parseKeywords(md: string): { picks: KeywordPick[]; rules: Block[] } {
  const secs = splitSections(md, 2).sections;
  const glance = secs.find((s) => /at a glance|all picks|picks/i.test(s.title) && firstTable(s.body));
  const picks: KeywordPick[] = [];
  const fromTable = (t: { head: string[]; rows: string[][] }, lang?: string) => {
    const i = { lang: col(t.head, /^lang/i), n: col(t.head, /^#$|^no\.?$/i), term: col(t.head, /term|keyword|query/i), slug: col(t.head, /^post|slug|page|url/i), kind: col(t.head, /new or|status|kind|type/i) };
    if (i.term < 0) return;
    for (const r of t.rows) {
      const term = plain(cell(r, i.term));
      if (!term) continue;
      const s = plain(cell(r, i.slug)).replace(/^\/?(?:[a-z]{2}\/)?(?:guides|blog|articles?)\//, "").replace(/^\//, "");
      picks.push({ lang: (plain(cell(r, i.lang)) || lang || "").toUpperCase(), n: plain(cell(r, i.n)), term, slug: /^[a-z0-9-]+$/.test(s) ? s : null, kind: plain(cell(r, i.kind)) });
    }
  };
  if (glance) fromTable(firstTable(glance.body)!);
  else
    for (const s of secs) {
      const lang = /\b([A-Z]{2})\b|(portuguese|spanish|english|french|german)/i.exec(s.title)?.[0] ?? "";
      for (const sub of splitSections(s.body, 3).sections) if (/picks?/i.test(sub.title)) { const t = firstTable(sub.body); if (t) fromTable(t, lang.slice(0, 2)); }
    }
  const rulesSec = secs.find((s) => /rules/i.test(s.title));
  return { picks, rules: rulesSec ? parseBlocks(rulesSec.body) : [] };
}

/* ---------------------------------------------------------------- share loop */

export interface ShareLoop { status: string; shareables: { head: string[]; rows: string[][] } | null; decisions: { head: string[]; rows: string[][] } | null; summary: string }

export function parseShareLoop(md: string): ShareLoop {
  const { pre, sections } = splitSections(md, 2);
  const status = plain(/\*\*([^*]+)\*\*/.exec(pre)?.[1] ?? "");
  const exists = sections.find((s) => /exists|today|what sharing/i.test(s.title));
  const decide = sections.find((s) => /decision/i.test(s.title));
  const fits = sections.find((s) => /what does fit|proposal|recommend/i.test(s.title));
  const firstPara = (body: string) => body.split(/\n\s*\n/).map((p) => p.trim()).find((p) => p && !/^\||^#|^```/.test(p)) ?? "";
  return {
    status,
    shareables: exists ? firstTable(exists.body) : null,
    decisions: decide ? firstTable(decide.body) : null,
    summary: plain(fits ? firstPara(fits.body) : ""),
  };
}

/** A row's cells, for the UI's plain tables (escaped pipes kept). Re-exported so the client needn't import content.ts. */
export { tableCells };
