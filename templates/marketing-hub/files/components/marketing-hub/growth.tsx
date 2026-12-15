"use client";

/**
 * Marketing hub → Growth: the channels beyond posts, each a tracker, not a document (docs/sops/marketing-hub.md § 3).
 *   Directories · Outreach · Ads · Keywords · Share loop  (?tab=growth&g=outreach)
 * Rows come from the agent-written files in docs/marketing; what a person did is saved in marketing_listings,
 * marketing_outreach and marketing_spend. Each row shows its own Results numbers once it has any.
 */
import { useMemo, useState, type Dispatch, type SetStateAction } from "react";
import type { HubData, ListingState, OutreachLogRow, SpendRow } from "@/lib/marketing/hub-server";
import { LISTING_KINDS, OUTREACH_OUTCOMES, listingLink, outreachBlock, type Listing, type ListingKind } from "@/lib/marketing/growth";
import { Badge, CopyButton, CopyText, Empty, Field, Line, Note, Panel, Pick, Seg, cx, day, eur, num, send, useHubParam } from "./ui";
import { Blocks } from "./kit";
import { useResults, type CampaignNumbers } from "./results";

type SetData = Dispatch<SetStateAction<HubData | null>>;
const SECTIONS = [
  { v: "directories", t: "Directories" },
  { v: "outreach", t: "Outreach" },
  { v: "ads", t: "Ads" },
  { v: "keywords", t: "Keywords" },
  { v: "share", t: "Share loop" },
] as const;
type Section = (typeof SECTIONS)[number]["v"];

export function GrowthTab({ data, setData }: { data: HubData; setData: SetData }) {
  const [g, setG] = useHubParam("g");
  const section: Section = SECTIONS.some((s) => s.v === g) ? (g as Section) : "directories";
  const numbers = useResults(90);
  return (
    <div className="grid gap-6 min-w-0" data-testid="mh-growth">
      <Seg label="Growth section" value={section} onChange={(v) => setG(v)} options={SECTIONS.map((s) => ({ v: s.v, t: s.t }))} />
      {section === "directories" && <Directories data={data} setData={setData} numbers={numbers} />}
      {section === "outreach" && <Outreach data={data} setData={setData} />}
      {section === "ads" && <Ads data={data} setData={setData} numbers={numbers} />}
      {section === "keywords" && <Keywords data={data} />}
      {section === "share" && <ShareLoop data={data} numbers={numbers} />}
    </div>
  );
}

/** "38 visits · 4 sign-ups · 1 paid" for one campaign, or nothing before it has any. */
function Numbers({ n }: { n?: CampaignNumbers }) {
  if (!n || (!n.visits && !n.signups)) return null;
  return (
    <span className="mh-meta">
      <span className="mh-num">{num(n.visits)}</span> visits · <span className="mh-num">{num(n.signups)}</span> sign-ups{n.paid ? <> · <span className="mh-num">{num(n.paid)}</span> paid</> : null}
      <span className="mh-muted"> (90 days)</span>
    </span>
  );
}

const missingFile = (f: string, what: string) => (
  <Empty>
    <code>docs/marketing/{f}</code> isn&apos;t written yet. {what} Every product writes it before launch (the kit has a template).
  </Empty>
);

/* ---------------------------------------------------------------- Directories */

const STATUS: { v: ListingState["status"]; t: string; tone?: "ok" | "info" | "warn" | "bad" }[] = [
  { v: "todo", t: "To do" },
  { v: "submitted", t: "Submitted", tone: "info" },
  { v: "live", t: "Live", tone: "ok" },
  { v: "rejected", t: "Rejected", tone: "bad" },
  { v: "skipped", t: "Skipped" },
];

function Directories({ data, setData, numbers }: { data: HubData; setData: SetData; numbers: Map<string, CampaignNumbers> }) {
  const d = data.growth.directories;
  const [kind, setKind] = useState<ListingKind | "all">("all");
  const [status, setStatus] = useState<ListingState["status"] | "all">("all");
  const [owner, setOwner] = useState("all");
  const states = useMemo(() => new Map(data.state.listings.map((l) => [l.slug, l])), [data.state.listings]);
  if (!d) return missingFile("directories.md", "It lists the product directories, associations, local listings and communities, with cost, fit, timing and owner.");
  const st = (slug: string) => states.get(slug)?.status ?? "todo";
  const count = (s: ListingState["status"]) => d.listings.filter((l) => st(l.slug) === s).length;
  const paidOpen = d.listings.filter((l) => l.paid && st(l.slug) === "todo").length;
  const owners = [...new Set(d.listings.map((l) => l.owner.split(/[ (,]/)[0]).filter(Boolean))];
  const shown = d.listings.filter((l) => (kind === "all" || l.kind === kind) && (status === "all" || st(l.slug) === status) && (owner === "all" || l.owner.startsWith(owner)));

  const save = async (slug: string, body: Record<string, unknown>) => {
    const row = await send<ListingState>(`/api/admin/marketing/listings/${slug}`, "PUT", body);
    setData((x) => (x ? { ...x, state: { ...x.state, listings: [...x.state.listings.filter((l) => l.slug !== slug), row] } } : x));
  };

  return (
    <div className="grid gap-7 min-w-0">
      <div className="grid gap-2">
        <p className="mh-lead">
          <span className="mh-num">{count("live")}</span> live · <span className="mh-num">{count("submitted")}</span> submitted · <span className="mh-num">{count("todo")}</span> to do
        </p>
        <Line items={[<span key="a"><span className="mh-num">{d.listings.length}</span> places in directories.md</span>, paidOpen > 0 && <span key="p" className="mh-status-warn">{paidOpen} paid, each needs {data.config.approver}&apos;s written OK</span>, <span key="u" className="mh-muted">every link carries utm_campaign=dir-&lt;slug&gt;</span>]} />
      </div>
      <div className="mh-filters">
        <Seg label="Kind" value={kind} onChange={setKind} options={[{ v: "all", t: "All", n: d.listings.length }, ...LISTING_KINDS.filter((k) => d.listings.some((l) => l.kind === k.key)).map((k) => ({ v: k.key, t: k.label, n: d.listings.filter((l) => l.kind === k.key).length }))]} />
        <Pick label="Status" value={status} onChange={(v) => setStatus(v as typeof status)} options={[{ v: "all", t: "Any status" }, ...STATUS.map((s) => ({ v: s.v, t: s.t }))]} />
        {owners.length > 1 && <Pick label="Owner" value={owner} onChange={setOwner} options={[{ v: "all", t: "Everyone" }, ...owners.map((o) => ({ v: o, t: o }))]} />}
      </div>
      <div>
        {shown.map((l) => (
          <ListingRow key={l.slug} l={l} s={states.get(l.slug)} site={data.config.site} approver={data.config.approver} n={numbers.get(`dir-${l.slug}`)} save={save} />
        ))}
        {!shown.length && <Empty>Nothing matches these filters.</Empty>}
      </div>
      {d.copy.length > 0 && (
        <Panel title="Listing copy" note="Paste as is. Character counts turn red over the field's limit.">
          <div className="grid gap-6">
            {d.copy.map((g) => (
              <div key={g.title} className="grid gap-2">
                <h3 className="mh-h3">{g.title}</h3>
                {g.items.map((it, i) => (it.text.length > 90 ? <CopyText key={i} label={it.label} text={it.text} limit={it.limit} /> : <Field key={i} label={it.label} value={it.text} />))}
                <Blocks blocks={g.blocks} />
              </div>
            ))}
          </div>
        </Panel>
      )}
      {d.screenshots && <Panel title="Screenshots to upload"><SimpleTable t={d.screenshots} /></Panel>}
    </div>
  );
}

function ListingRow({ l, s, site, approver, n, save }: { l: Listing; s?: ListingState; site: string; approver: string; n?: CampaignNumbers; save: (slug: string, b: Record<string, unknown>) => Promise<void> }) {
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const [live, setLive] = useState(s?.live_url ?? "");
  const status = s?.status ?? "todo";
  const meta = STATUS.find((x) => x.v === status)!;
  const run = async (b: Record<string, unknown>) => {
    setBusy(true);
    setErr(null);
    try {
      await save(l.slug, b);
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <div className="mh-row" data-testid={`listing-${l.slug}`}>
      <div className="min-w-0 grid gap-1">
        <div className="flex flex-wrap items-baseline gap-x-3 gap-y-1">
          <span className="mh-row-title">{l.url ? <a className="mh-link" style={{ color: "inherit" }} href={l.url} target="_blank" rel="noopener noreferrer">{l.name} <span aria-hidden className="mh-muted">↗</span></a> : l.name}</span>
          <Badge tone={meta.tone}>{meta.t}{s?.submitted_at && status !== "todo" ? ` ${day(s.submitted_at)}` : ""}</Badge>
          {l.paid && status === "todo" && <Badge tone="warn">paid: needs {approver}&apos;s OK</Badge>}
        </div>
        <p className="mh-meta">{[l.section, l.country, l.cost, l.when && `when: ${l.when}`, l.owner && `owner: ${l.owner}`].filter(Boolean).join(" · ")}</p>
        {(l.how || l.verdict || l.fit) && <p className="text-[12.5px] mh-muted">{[l.verdict && `Do: ${l.verdict}`, l.fit && `Fit: ${l.fit}`, l.how].filter(Boolean).join(" — ")}</p>}
        <Numbers n={n} />
        {err && <p className="mh-bad text-[12.5px]">{err}</p>}
      </div>
      <div className="grid gap-1.5 content-start min-w-0">
        {(status === "live" || status === "submitted") && (
          <form className="flex gap-1.5" onSubmit={(e) => { e.preventDefault(); void run({ liveUrl: live.trim() || null }); }}>
            <input className="mh-input" type="url" placeholder="The live listing's URL" value={live} onChange={(e) => setLive(e.target.value)} aria-label={`${l.name}: live URL`} />
            <button className="mh-btn mh-btn-sm" disabled={busy || live.trim() === (s?.live_url ?? "")} style={{ height: 34 }}>Save</button>
          </form>
        )}
        {s?.live_url && <a className="mh-link text-[12.5px]" href={s.live_url} target="_blank" rel="noopener noreferrer">Open the listing ↗</a>}
      </div>
      <div className="mh-row-side">
        <CopyButton text={listingLink(site, l)} label="Copy link" />
        <select className="mh-select" value={status} disabled={busy} onChange={(e) => void run({ status: e.target.value })} aria-label={`${l.name}: status`} style={{ height: 28, fontSize: 12 }}>
          {STATUS.map((x) => (
            <option key={x.v} value={x.v}>{x.t}</option>
          ))}
        </select>
      </div>
    </div>
  );
}

function SimpleTable({ t }: { t: { head: string[]; rows: string[][] } }) {
  return (
    <div className="mh-table-wrap">
      <table className="mh-table mh-stack">
        <thead><tr>{t.head.map((h, i) => <th key={i}>{h.replace(/\*\*/g, "")}</th>)}</tr></thead>
        <tbody>
          {t.rows.map((r, i) => (
            <tr key={i}>{r.map((c, k) => <td key={k} data-label={t.head[k]?.replace(/\*\*/g, "")}>{c.replace(/\*\*|`/g, "")}</td>)}</tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

/* ---------------------------------------------------------------- Outreach */

function Outreach({ data, setData }: { data: HubData; setData: SetData }) {
  const o = data.growth.outreach;
  const log = data.state.outreach;
  const [audience, setAudience] = useState(o?.audiences[0] ?? "");
  const [lang, setLang] = useState("all");
  const [form, setForm] = useState({ orgName: "", templateId: "", outcome: "sent" as "sent" | "followed_up", country: data.config.countries[0] ?? "", note: "" });
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  if (!o) return missingFile("outreach.md", "It holds the GDPR rules per country, the target lists and the templates by audience and language.");
  const today = new Date().toISOString();
  const due = log.filter((r) => r.outcome === "sent" && r.follow_up_at && r.follow_up_at <= today && !log.some((x) => x.org_name === r.org_name && x.outcome !== "sent"));
  const langs = [...new Set(o.templates.map((t) => t.lang).filter(Boolean))] as string[];
  const templates = o.templates.filter((t) => t.group === audience && (lang === "all" || t.lang === lang));
  const tpl = o.templates.find((t) => t.id === form.templateId);
  const warn = form.orgName.trim() ? outreachBlock(log, { org_name: form.orgName, outcome: form.outcome }) : null;

  const add = async () => {
    setBusy(true);
    setErr(null);
    try {
      const row = await send<OutreachLogRow>("/api/admin/marketing/outreach", "POST", {
        orgName: form.orgName,
        audience: tpl?.group ?? audience,
        lang: tpl?.lang ?? null,
        templateId: form.templateId || null,
        channel: tpl?.channel ?? "email",
        country: form.country || null,
        utmCampaign: `out-${(tpl?.group ?? audience).toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 30)}-${today.slice(0, 7)}`,
        outcome: form.outcome,
        note: form.note || null,
      });
      setData((x) => (x ? { ...x, state: { ...x.state, outreach: [row, ...x.state.outreach] } } : x));
      setForm((f) => ({ ...f, orgName: "", note: "" }));
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  };
  const answer = async (id: string, outcome: string) => {
    try {
      const row = await send<OutreachLogRow>(`/api/admin/marketing/outreach/${id}`, "PATCH", { outcome });
      setData((x) => (x ? { ...x, state: { ...x.state, outreach: x.state.outreach.map((r) => (r.id === id ? row : r)) } } : x));
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    }
  };

  const orgs = new Set(log.map((r) => r.org_name.toLowerCase()));
  const replies = log.filter((r) => ["replied", "yes", "no"].includes(r.outcome)).length;
  return (
    <div className="grid gap-7 min-w-0">
      <div className="grid gap-2">
        <p className="mh-lead"><span className="mh-num">{orgs.size}</span> organisations contacted · <span className="mh-num">{replies}</span> answered</p>
        <Line items={[due.length > 0 ? <span key="d" className="mh-status-warn">{due.length} follow-up{due.length === 1 ? "" : "s"} due</span> : <span key="d" className="mh-muted">No follow-up due</span>, <span key="t"><span className="mh-num">{o.templates.length}</span> templates</span>, <span key="r" className="mh-muted">one follow-up at most, do-not-contact respected</span>]} />
      </div>
      {o.rules.map((r) => (
        <Panel key={r.title} title={`Read first: ${r.title}`}>
          <Blocks blocks={r.blocks} />
        </Panel>
      ))}
      <Panel title="Log a message you sent" note="Business details only: the organisation's name. No personal emails or phone numbers. The link's campaign is set for you.">
        <div className="mh-form">
          <label className="mh-pick"><span className="mh-label">Organisation</span><input className="mh-input" value={form.orgName} onChange={(e) => setForm({ ...form, orgName: e.target.value })} placeholder="Agency name" /></label>
          <Pick label="Template" value={form.templateId} onChange={(v) => setForm({ ...form, templateId: v, outcome: o.templates.find((t) => t.id === v)?.followUp ? "followed_up" : "sent" })} options={[{ v: "", t: "Pick a template" }, ...o.templates.map((t) => ({ v: t.id, t: `${t.group} · ${t.title}`.slice(0, 80) }))]} />
          <Pick label="What" value={form.outcome} onChange={(v) => setForm({ ...form, outcome: v as "sent" | "followed_up" })} options={[{ v: "sent", t: "First message" }, { v: "followed_up", t: "The one follow-up" }]} />
          {data.config.countries.length > 0 && <Pick label="Country" value={form.country} onChange={(v) => setForm({ ...form, country: v })} options={data.config.countries.map((c) => ({ v: c, t: c }))} />}
          <label className="mh-pick"><span className="mh-label">Note</span><input className="mh-input" value={form.note} onChange={(e) => setForm({ ...form, note: e.target.value })} placeholder="Optional" /></label>
          <button type="button" className="mh-btn mh-btn-primary" disabled={busy || !form.orgName.trim() || !!warn} onClick={() => void add()}>Log it</button>
        </div>
        {warn && <p className="mh-status-warn text-[12.5px] mt-2">{warn}</p>}
        {err && <p className="mh-bad text-[12.5px] mt-2">{err}</p>}
      </Panel>
      {log.length > 0 && (
        <Panel title="Sent" note="Record what came back. A follow-up is logged above as its own message.">
          <div className="mh-table-wrap">
            <table className="mh-table mh-stack">
              <thead><tr><th>Organisation</th><th>Audience</th><th>Template</th><th>Sent</th><th>Follow-up due</th><th>Outcome</th></tr></thead>
              <tbody>
                {log.map((r) => (
                  <tr key={r.id}>
                    <td data-label="Organisation">{r.org_name}{r.note && <div className="mh-meta">{r.note}</div>}</td>
                    <td data-label="Audience" className="mh-muted">{r.audience ?? "—"}</td>
                    <td data-label="Template" className="mh-muted">{o.templates.find((t) => t.id === r.template_id)?.title ?? "—"}</td>
                    <td data-label="Sent" className="mh-num">{day(r.sent_at)}</td>
                    <td data-label="Follow-up" className={cx("mh-num", r.follow_up_at && r.follow_up_at <= today && r.outcome === "sent" && "mh-status-warn")}>{r.outcome === "sent" && r.follow_up_at ? day(r.follow_up_at) : "—"}</td>
                    <td data-label="Outcome">
                      {r.outcome === "followed_up" ? (
                        <Badge>Followed up</Badge>
                      ) : (
                        <select className="mh-select" style={{ height: 28, fontSize: 12 }} value={r.outcome} onChange={(e) => void answer(r.id, e.target.value)} aria-label={`${r.org_name}: outcome`}>
                          {OUTREACH_OUTCOMES.filter((x) => x.key !== "followed_up").map((x) => <option key={x.key} value={x.key}>{x.label}</option>)}
                        </select>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </Panel>
      )}
      <Panel title="Templates" right={langs.length > 1 ? <Seg label="Language" value={lang} onChange={setLang} options={[{ v: "all", t: "All" }, ...langs.map((l) => ({ v: l, t: l.toUpperCase() }))]} /> : undefined}>
        <div className="grid gap-3">
          <Seg label="Audience" value={audience} onChange={setAudience} options={o.audiences.map((a) => ({ v: a, t: a, n: o.templates.filter((t) => t.group === a).length }))} />
          {templates.map((t) => (
            <div key={t.id} className="grid gap-2 border-t border-[var(--mh-border)] pt-3">
              <p className="mh-h3">{t.title} <span className="mh-meta">· {t.channel}{t.followUp ? " · follow-up" : ""}</span></p>
              {t.subject && <Field label="Subject" value={t.subject} />}
              <Blocks blocks={t.blocks} />
            </div>
          ))}
          {!templates.length && <Empty>No template for this audience in this language.</Empty>}
        </div>
      </Panel>
      {o.lists.map((r) => (
        <Panel key={r.title} title={r.title}><Blocks blocks={r.blocks} /></Panel>
      ))}
    </div>
  );
}

/* ---------------------------------------------------------------- Ads */

const ADS_STATUS = { proposal: { t: "Proposal, waiting for approval", tone: "warn" }, approved: { t: "Approved", tone: "info" }, running: { t: "Running", tone: "ok" }, stopped: { t: "Stopped", tone: undefined } } as const;

function Ads({ data, setData, numbers }: { data: HubData; setData: SetData; numbers: Map<string, CampaignNumbers> }) {
  const a = data.growth.ads;
  const spend = data.state.spend;
  const [form, setForm] = useState({ month: new Date().toISOString().slice(0, 7), channel: "", utmCampaign: "", amountEur: "", note: "" });
  const [err, setErr] = useState<string | null>(null);
  if (!a) return missingFile("ads-proposal.md", "It is the paid test for approval: tracking (UTM only), keyword groups, budget and the stop/scale rules.");
  const st = ADS_STATUS[a.status];
  const total = spend.reduce((s, r) => s + r.amount_eur, 0);
  const add = async () => {
    setErr(null);
    try {
      const row = await send<SpendRow>("/api/admin/marketing/spend", "POST", { ...form, amountEur: Number(form.amountEur) });
      setData((x) => (x ? { ...x, state: { ...x.state, spend: [{ ...row, amount_eur: Number(row.amount_eur) }, ...x.state.spend] } } : x));
      setForm((f) => ({ ...f, amountEur: "", note: "" }));
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    }
  };
  const remove = async (id: string) => {
    try {
      await send(`/api/admin/marketing/spend/${id}`, "DELETE");
      setData((x) => (x ? { ...x, state: { ...x.state, spend: x.state.spend.filter((r) => r.id !== id) } } : x));
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    }
  };
  return (
    <div className="grid gap-7 min-w-0">
      <div className="grid gap-2">
        <p className="mh-lead"><Badge tone={st.tone}>{st.t}</Badge></p>
        <Line items={[a.total && <span key="b">Asked: {a.total}</span>, <span key="s">Spent so far <b className="mh-num">{eur(total)}</b></span>, <span key="o" className="mh-muted">no money moves without {data.config.approver}&apos;s written OK</span>]} />
        {a.statusLine && <p className="mh-meta">“{a.statusLine}” (ads-proposal.md)</p>}
      </div>
      {a.budget.length > 0 && (
        <Panel title="Budget lines">
          <div className="mh-table-wrap">
            <table className="mh-table mh-stack">
              <thead><tr><th>Line</th><th className="mh-r">Budget</th><th className="mh-r">Per day</th><th>Why</th></tr></thead>
              <tbody>{a.budget.map((b) => <tr key={b.line}><td data-label="Line">{b.line}</td><td data-label="Budget" className="mh-r mh-num">{b.budget}</td><td data-label="Per day" className="mh-r mh-num">{b.perDay}</td><td data-label="Why" className="mh-muted">{b.why}</td></tr>)}</tbody>
            </table>
          </div>
        </Panel>
      )}
      <div className="mh-grid2">
        {a.campaigns.length > 0 && (
          <Panel title="Campaigns" note="Each ad group's utm_campaign; its numbers appear once it has visits.">
            {a.campaigns.map((c) => (
              <div key={c.id} className="mh-row" style={{ gridTemplateColumns: "minmax(0,1fr) auto" }}>
                <div className="min-w-0 grid gap-0.5">
                  <span className="text-[13.5px] font-medium">{c.title}</span>
                  <span className="mh-meta mono">{c.id}</span>
                  <Numbers n={numbers.get(c.id)} />
                </div>
                {c.landing && <CopyButton text={c.landing} label="Copy URL" />}
              </div>
            ))}
          </Panel>
        )}
        {a.rules.length > 0 && <Panel title="Stop and scale rules"><Blocks blocks={a.rules} /></Panel>}
      </div>
      <Panel title="Spend" note="Entered by hand from the ad platform's bill (and paid listings). Results shows cost per sign-up from it.">
        <div className="mh-form">
          <label className="mh-pick"><span className="mh-label">Month</span><input className="mh-input" type="month" value={form.month} onChange={(e) => setForm({ ...form, month: e.target.value })} /></label>
          <label className="mh-pick"><span className="mh-label">Channel</span><input className="mh-input" value={form.channel} onChange={(e) => setForm({ ...form, channel: e.target.value })} placeholder="Google Ads" /></label>
          <Pick label="Campaign" value={form.utmCampaign} onChange={(v) => setForm({ ...form, utmCampaign: v })} options={[{ v: "", t: "None" }, ...a.campaigns.map((c) => ({ v: c.id, t: c.id })), ...(data.growth.directories?.listings.filter((l) => l.paid).map((l) => ({ v: `dir-${l.slug}`, t: `dir-${l.slug}` })) ?? [])]} />
          <label className="mh-pick"><span className="mh-label">Amount (€)</span><input className="mh-input mono" inputMode="decimal" value={form.amountEur} onChange={(e) => setForm({ ...form, amountEur: e.target.value })} placeholder="0.00" /></label>
          <button type="button" className="mh-btn mh-btn-primary" disabled={!form.amountEur} onClick={() => void add()}>Add</button>
        </div>
        {err && <p className="mh-bad text-[12.5px] mt-2">{err}</p>}
        {spend.length > 0 && (
          <div className="mh-table-wrap mt-3">
            <table className="mh-table mh-stack">
              <thead><tr><th>Month</th><th>Channel</th><th>Campaign</th><th className="mh-r">Amount</th><th /></tr></thead>
              <tbody>
                {spend.map((r) => (
                  <tr key={r.id}>
                    <td data-label="Month" className="mh-num">{r.month.slice(0, 7)}</td>
                    <td data-label="Channel">{r.channel ?? "—"}</td>
                    <td data-label="Campaign" className="mono text-[12px]">{r.utm_campaign ?? "—"}</td>
                    <td data-label="Amount" className="mh-r mh-num">{eur(r.amount_eur)}</td>
                    <td className="mh-r"><button type="button" className="mh-btn mh-btn-sm" onClick={() => void remove(r.id)} aria-label="Remove this row">Remove</button></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Panel>
    </div>
  );
}

/* ---------------------------------------------------------------- Keywords */

function Keywords({ data }: { data: HubData }) {
  const k = data.growth.keywords;
  const [lang, setLang] = useState("all");
  if (!k) return missingFile("keyword-research.md", "It picks the blog topics per language, from autocomplete evidence, without clashing with the sister sites.");
  const langs = [...new Set(k.picks.map((p) => p.lang).filter(Boolean))];
  const shown = k.picks.filter((p) => lang === "all" || p.lang === lang);
  const live = k.picks.filter((p) => p.live).length;
  return (
    <div className="grid gap-7 min-w-0">
      <div className="grid gap-2">
        <p className="mh-lead"><span className="mh-num">{live}</span> of <span className="mh-num">{k.picks.length}</span> picks live</p>
        <Line items={[<span key="l" className="mh-muted">Live = the site has an article with that slug</span>, ...data.config.adminLinks.filter((l) => /search|seo/i.test(l.label)).map((l) => <a key={l.href} className="mh-link" href={l.href}>{l.label} →</a>)]} />
      </div>
      {langs.length > 1 && <Seg label="Language" value={lang} onChange={setLang} options={[{ v: "all", t: "All", n: k.picks.length }, ...langs.map((l) => ({ v: l, t: l, n: k.picks.filter((p) => p.lang === l).length }))]} />}
      <div className="mh-table-wrap">
        <table className="mh-table mh-stack">
          <thead><tr><th>Lang</th><th>Target term</th><th>Article</th><th>New or existing</th><th>Live</th></tr></thead>
          <tbody>
            {shown.map((p, i) => (
              <tr key={i}>
                <td data-label="Lang" className="mono">{p.lang}{p.n ? `-${p.n}` : ""}</td>
                <td data-label="Term">{p.term}</td>
                <td data-label="Article" className="mono text-[12px]">{p.slug ?? <span className="mh-muted">no slug yet</span>}</td>
                <td data-label="Kind" className="mh-muted">{p.kind}</td>
                <td data-label="Live">{p.live ? <Badge tone="ok">live</Badge> : <Badge>not yet</Badge>}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {k.rules.length > 0 && <Panel title="Rules for every writer"><Blocks blocks={k.rules} /></Panel>}
    </div>
  );
}

/* ---------------------------------------------------------------- Share loop */

function ShareLoop({ data, numbers }: { data: HubData; numbers: Map<string, CampaignNumbers> }) {
  const s = data.growth.shareLoop;
  if (!s) return missingFile("share-loop.md", "It audits what users already share and decides what (if anything) to build. No referral programme without a case.");
  const share = [...numbers.values()].filter((n) => n.source === "share" || n.source === "image").reduce((a, n) => ({ visits: a.visits + n.visits, signups: a.signups + n.signups }), { visits: 0, signups: 0 });
  return (
    <div className="grid gap-7 min-w-0">
      <div className="grid gap-2">
        <p className="mh-lead">{data.config.shareLoop ? <Badge tone="ok">Built</Badge> : <Badge tone="warn">Not built yet</Badge>}</p>
        <Line items={[s.status && <span key="s">{s.status}</span>, <span key="v"><span className="mh-num">{num(share.visits)}</span> visits and <span className="mh-num">{num(share.signups)}</span> sign-ups from utm_source=share in 90 days</span>]} />
        {s.summary && <p className="text-[13.5px] max-w-[78ch]">{s.summary}</p>}
      </div>
      {s.decisions && <Panel title="Decisions"><SimpleTable t={s.decisions} /></Panel>}
      {s.shareables && <Panel title="What people can share today"><SimpleTable t={s.shareables} /></Panel>}
      {!data.config.shareLoop && <Note>When it&apos;s built, set <code>shareLoop: true</code> in <code>marketing.config.ts</code> in the same PR.</Note>}
    </div>
  );
}
