/** Marketing hub kit: the docs/marketing parsers (posts, calendar, emails, outreach) and the Growth and Results logic. */
import { existsSync, mkdtempSync, mkdirSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { describe, expect, it } from "./harness";
import { cellId, firstTable, loadMarketing, parseBlocks, parseCalendar, parseDayMonth, parseEmailFile, parseOutreach, parsePost, postStatus, splitSections, tableCells, todayIn } from "../content";
import { adsStatus, followUpDue, isPaid, listingLink, listingsFrom, orgKey, outreachBlock, outreachPlan, parseAds, parseDirectories, parseKeywords, parseShareLoop, templateInfo, urlIn } from "../growth";
import { buildResults, campaignOf, sourceGroup } from "../results";
import { cleanText, cleanUrl } from "../validate";

describe("dates and status", () => {
  it("reads post and calendar dates", () => {
    expect(parseDayMonth("Mon, 4 Jan 2027")).toBe("2027-01-04");
    expect(parseDayMonth("Tue 5 Jan", 2027)).toBe("2027-01-05");
    expect(parseDayMonth("5 Jan")).toBeNull();
    expect(parseDayMonth("32 Jan 2027")).toBeNull();
  });
  it("derives the status from the date against today", () => {
    expect(postStatus("2027-01-05", "2027-01-04")).toBe("upcoming");
    expect(postStatus("2027-01-04", "2027-01-04")).toBe("today");
    expect(postStatus("2027-01-03", "2027-01-04")).toBe("past");
    expect(postStatus(null, "2027-01-04")).toBeNull();
  });
  it("gives today in the product's time zone, not UTC", () => {
    const late = new Date("2027-01-04T23:30:00Z");
    expect(todayIn("Europe/Lisbon", late)).toBe("2027-01-04");
    expect(todayIn("Europe/Madrid", late)).toBe("2027-01-05");
  });
});

describe("markdown structure", () => {
  it("doesn't split sections on headings inside code blocks", () => {
    const { sections } = splitSections("## A\n```\n## not a heading\n```\n## B\nx", 2);
    expect(sections.map((s) => s.title)).toEqual(["A", "B"]);
  });
  it("turns fences into copy blocks with the line above as their label", () => {
    const b = parseBlocks("Intro.\n\n**1/2**\n```text\nfirst\n```\n\nPlain text:\n```\nsecond\n\n```");
    expect(b).toEqual([
      { kind: "md", text: "Intro." },
      { kind: "copy", label: "1/2", lang: "text", text: "first" },
      { kind: "copy", label: "Plain text", lang: "", text: "second" },
    ]);
  });
  it("reports an unclosed fence", () => {
    const issues: string[] = [];
    parseBlocks("```\nopen", issues, "x.md");
    expect(issues[0]).toMatch(/isn't closed/);
  });
  it("splits table cells, keeping escaped pipes, and reads ids out of links", () => {
    expect(tableCells("| a | b \\| c |")).toEqual(["a", "b | c"]);
    expect(cellId("[w1-linkedin-pt-01](posts/w1-linkedin-pt-01.md)")).toBe("w1-linkedin-pt-01");
    expect(cellId("`w2-x-en-01`")).toBe("w2-x-en-01");
  });
});

const POST = `# w1-x-en-01

- **Date:** Wed 6 Jan 2027
- **Channel:** X (thread)
- **Language:** en
- **Owner:** Sam, from the company account
- **Topic (calendar):** Launch thread
- **Link:** \`https://example.com/?utm_source=x&utm_medium=social&utm_campaign=w1-x-en-01\`
- **Image:** \`img/w1-x-en-01.jpg\` (1600 × 900), made from \`public/shot.jpg\`
- **Image alt text:** A screenshot of the app

## Title

Launch

## Thread

**1/2**
\`\`\`text
First part
\`\`\`

**2/2**
\`\`\`text
Second part [FILL: a number]
\`\`\`
`;

describe("posts", () => {
  it("reads every field, threads as several texts, and [FILL] templates", () => {
    const issues: string[] = [];
    const p = parsePost("w1-x-en-01.md", POST, { today: "2027-01-01", images: new Set(["w1-x-en-01.jpg"]), issues });
    expect(issues).toEqual([]);
    expect(p).toMatchObject({ id: "w1-x-en-01", week: 1, date: "2027-01-06", status: "upcoming", channel: "X", channelNote: "thread", lang: "en", owner: "Sam", topic: "Launch thread", title: "Launch", texts: 2, fill: true });
    expect(p.link).toBe("https://example.com/?utm_source=x&utm_medium=social&utm_campaign=w1-x-en-01");
    expect(p.image).toMatchObject({ name: "w1-x-en-01.jpg", size: "1600 × 900", exists: true });
  });
  it("reads Emily's shape too (Topic, Language from the id) and reports what's missing", () => {
    const issues: string[] = [];
    const md = "# w2-linkedin-pt-01\n\n- **Date:** Mon, 11 Jan 2027\n- **Channel:** LinkedIn\n- **Owner:** Sam, own profile\n- **Topic:** Exact figures\n- **Link:** https://example.com/\n- **Image:** `img/w2-linkedin-pt-01.jpg`\n- **Image alt text:** x\n\n## Post text (paste as is)\n\n```text\nOlá\n```\n";
    const p = parsePost("w2-linkedin-pt-01.md", md, { today: "2027-01-11", images: new Set(), issues });
    expect(p).toMatchObject({ lang: "pt", topic: "Exact figures", status: "today", owner: "Sam", texts: 1 });
    expect(issues.join("\n")).toMatch(/image img\/w2-linkedin-pt-01.jpg is missing/);
  });
});

const CAL = `# Calendar

## Weekly themes

| Week | Dates (2027) | Theme | Main audience |
|---|---|---|---|
| 1 | 4 Jan to 10 Jan | Launch | All |
| 2 | 11 Jan to 17 Jan | Figures | Managers |

## Posts

| Date (2027) | Week | Channel | Lang | Post id | Topic |
|---|---|---|---|---|---|
| Mon 4 Jan | 1 | LinkedIn | pt | [w1-linkedin-pt-01](posts/w1-linkedin-pt-01.md) | Launch |
| Thu 14 Jan | 2 | LinkedIn | en | \`w2-linkedin-en-01\` | Figures |
`;

describe("calendar", () => {
  it("reads the weeks and rows (Emily's '## Posts' and PlotRender's '## The calendar' alike)", () => {
    const issues: string[] = [];
    const { weeks, rows } = parseCalendar(CAL, { today: "2027-01-05", posts: new Set(["w1-linkedin-pt-01"]), issues });
    expect(issues).toEqual([]);
    expect(weeks).toEqual([
      { n: 1, label: "4 Jan to 10 Jan", from: "2027-01-04", to: "2027-01-10", theme: "Launch", audience: "All" },
      { n: 2, label: "11 Jan to 17 Jan", from: "2027-01-11", to: "2027-01-17", theme: "Figures", audience: "Managers" },
    ]);
    expect(rows.map((r) => [r.id, r.date, r.week, r.status, r.postId])).toEqual([
      ["w1-linkedin-pt-01", "2027-01-04", 1, "past", "w1-linkedin-pt-01"],
      ["w2-linkedin-en-01", "2027-01-14", 2, "upcoming", null],
    ]);
    const same = parseCalendar(CAL.replace("## Posts", "## The calendar"), { today: "2027-01-05", posts: new Set() });
    expect(same.rows).toHaveLength(2);
  });
});

describe("emails and outreach", () => {
  it("reads one email per section with its subject and preview, the text as a copy block", () => {
    const f = parseEmailFile("lifecycle-en.md", "# Lifecycle\n\n## Welcome\n\n- **Subject:** Hello\n- **Preview:** Start here\n\n```text\nHi.\n```\n\n## Day 3\n\n**When:** day 3 **Subject:** Tip\n\n```\nTip.\n```\n");
    expect(f.emails.map((e) => [e.title, e.subject, e.preheader])).toEqual([
      ["Welcome", "Hello", "Start here"],
      ["Day 3", "Tip", null],
    ]);
    expect(f.emails[0].blocks.at(-1)).toEqual({ kind: "copy", label: null, lang: "text", text: "Hi." });
  });
  it("splits outreach into rules, lists and templates by audience, language, channel and follow-up", () => {
    const o = parseOutreach("outreach.md", "# Outreach\n\n## 1. GDPR and e-marketing rules\n\n- one follow-up\n\n## 2. Target lists\n\n- members\n\n## 3. Estate agencies\n\n### PT: email (published address)\n\n**Assunto:** Olá\n\n```text\nx\n```\n\n### ES: LinkedIn (nota)\n\n```\ny\n```\n\n### PT: seguimento (uma vez)\n\n```\nz\n```\n");
    const plan = outreachPlan(o);
    expect(plan.rules.map((r) => r.title)).toEqual(["GDPR and e-marketing rules"]);
    expect(plan.lists.map((r) => r.title)).toEqual(["Target lists"]);
    expect(plan.audiences).toEqual(["Estate agencies"]);
    expect(plan.templates.map((t) => [t.lang, t.channel, t.followUp])).toEqual([
      ["pt", "email", false],
      ["es", "linkedin", false],
      ["pt", "email", true],
    ]);
    expect(o.groups[2].templates[0].subject).toBe("Olá");
    expect(templateInfo("ES: llamada (guion)").channel).toBe("phone");
  });
});

const DIRS = `# Directories

Intro.

## 1. Product directories

| Directory | Submission URL | Cost | Requirements | Fit | When | Owner |
|---|---|---|---|---|---|---|
| **Product Hunt** | producthunt.com (launch guide) | Free (3rd-party) | A maker account | Good | **Launch day** | Sam |
| **G2** | sell.g2.com/create-a-profile | Free claim (checked) | Business email | Good | Start now | Robin |
| Capterra | capterra.com/vendors | Sponsored is pay-per-click; €49 a month | x | Check | After G2 | Robin |

## 2. PropTech lists and associations

| Organisation | Country | URL | Cost | How to get listed | Do |
|---|---|---|---|---|---|
| **ASPE** (Atlas census) | ES | aspe-proptech.com (\`/atlas/\`) | Unknown | Email them | **Now** |

## 4. Listing copy (paste as is)

### Name, URL, basics (all directories)

- **Name:** Acme
- **URL:** https://example.com

### Taglines (≤ 60 characters)

| Lang | Tagline | Chars |
|---|---|---|
| EN | Do one thing well | 17 |

### Long description

EN:

\`\`\`text
Long text.
\`\`\`

## 5. Screenshots to upload

| Order | File | Caption (EN) | Use on |
|---|---|---|---|
| 1 | public/a.jpg | The map | All |
`;
const PLAN = `# Launch plan

## 5. Communities: where posting is allowed

| Community | Market | What the rules say | Verdict | Use for |
|---|---|---|---|---|
| Show HN (news.ycombinator.com/showhn.html) | Intl | Something you made | **Allowed** | Week 1 |
| r/SaaS | Intl | Not allowed | **Don't post** | — |
`;

describe("Growth → Directories", () => {
  it("turns every directory table into rows with a slug, kind, link, cost and paid flag", () => {
    const d = parseDirectories(DIRS, PLAN);
    expect(d.listings.map((l) => [l.slug, l.kind, l.url, l.paid])).toEqual([
      ["product-hunt", "directory", "https://producthunt.com", false],
      ["g2", "directory", "https://sell.g2.com/create-a-profile", false],
      ["capterra", "directory", "https://capterra.com/vendors", true],
      ["aspe", "association", "https://aspe-proptech.com", null],
      ["show-hn", "community", "https://news.ycombinator.com/showhn.html", null],
      ["r-saas", "community", null, null],
    ]);
    expect(d.listings[0]).toMatchObject({ name: "Product Hunt", when: "Launch day", owner: "Sam", how: "A maker account" });
    expect(d.listings[4].verdict).toBe("Allowed");
    expect(d.listings[3].verdict).toBe("Now");
  });
  it("reads the listing copy as Copy items with their limit, and the screenshots table", () => {
    const d = parseDirectories(DIRS);
    expect(d.listings.some((l) => l.kind === "community")).toBe(false);
    expect(d.copy.map((g) => g.title)).toEqual(["Name, URL, basics (all directories)", "Taglines (≤ 60 characters)", "Long description"]);
    expect(d.copy[0].items).toEqual([{ label: "Name", text: "Acme", limit: null }, { label: "URL", text: "https://example.com", limit: null }]);
    expect(d.copy[1].items).toEqual([{ label: "EN", text: "Do one thing well", limit: 60 }]);
    expect(d.copy[2].blocks.find((b) => b.kind === "copy")).toMatchObject({ text: "Long text." });
    expect(d.screenshots?.rows[0]).toEqual(["1", "public/a.jpg", "The map", "All"]);
  });
  it("gives each listing its tracked link and reads costs", () => {
    expect(listingLink("https://example.com/", { slug: "g2" })).toBe("https://example.com/?utm_source=g2&utm_medium=directory&utm_campaign=dir-g2");
    expect(isPaid("Free")).toBe(false);
    expect(isPaid("€29 a month")).toBe(true);
    expect(isPaid("Free basic listing; sponsored is pay-per-click")).toBe(false);
    expect(isPaid("Unknown")).toBeNull();
    expect(urlIn("see help.producthunt.com/x, or the contact form")).toBe("https://help.producthunt.com/x");
    expect(urlIn("docs/marketing/x.md")).toBeNull();
    expect(listingsFrom("## Copy\n\n| Directory |\n|---|\n| X |\n")).toEqual([]);
  });
});

describe("Growth → Outreach rules", () => {
  const log = [
    { org_name: "Agência Exemplo, Lda.", outcome: "sent" as const },
    { org_name: "Casa Norte", outcome: "sent" as const },
    { org_name: "Casa Norte", outcome: "followed_up" as const },
    { org_name: "Stop SL", outcome: "do_not_contact" as const },
  ];
  it("treats spellings of one organisation as the same", () => {
    expect(orgKey("Agência Exemplo, Lda.")).toBe(orgKey("agencia exemplo lda"));
  });
  it("blocks anyone on the do-not-contact list, a second follow-up, a follow-up with no first message, a second first message", () => {
    expect(outreachBlock(log, { org_name: "stop sl", outcome: "sent" })).toMatch(/not to be contacted/);
    expect(outreachBlock(log, { org_name: "Casa Norte", outcome: "followed_up" })).toMatch(/one follow-up/);
    expect(outreachBlock(log, { org_name: "Nova", outcome: "followed_up" })).toMatch(/no first message/);
    expect(outreachBlock(log, { org_name: "agencia exemplo lda", outcome: "sent" })).toMatch(/already had a first message/);
    expect(outreachBlock(log, { org_name: "Agência Exemplo", outcome: "followed_up" })).toBeNull();
    expect(outreachBlock(log, { org_name: "Nova", outcome: "sent" })).toBeNull();
    expect(outreachBlock(log, { org_name: "  ", outcome: "sent" })).toMatch(/Name the organisation/);
  });
  it("puts the follow-up 5 working days after the first message", () => {
    expect(followUpDue("2027-01-08T10:00:00.000Z").slice(0, 10)).toBe("2027-01-15"); // Fri → next Fri
    expect(followUpDue("2027-01-04T10:00:00.000Z").slice(0, 10)).toBe("2027-01-11"); // Mon → next Mon
  });
});

describe("Growth → Ads, Keywords, Share loop", () => {
  const ADS = "# Paid ads\n\n**Status: FOR APPROVAL. No account created.** Written.\n\n## 2. Google\n\n### PT-1 Construir (PT)\n\n**Landing page:** https://example.com/pt?utm_source=google&utm_medium=cpc&utm_campaign=ads-pt-1\n\n### EN-1 Land (EN)\n\nhttps://example.com/?utm_campaign=ads-en-1\n\n## 5. Suggested 4-week test budget\n\n**Total: €1,200, VAT not included.** For approval.\n\n| Line | Budget | Per day | Reasoning |\n|---|---|---|---|\n| Google PT | €360 | ~€13 | First market |\n\n### Stop and scale rules\n\n- **Stop** at €60 with no sign-up.\n\n## 6. Next\n\nx\n";
  it("reads the status, total, budget lines, campaigns and the stop rules", () => {
    const a = parseAds(ADS);
    expect(a.status).toBe("proposal");
    expect(a.total).toBe("Total: €1,200, VAT not included.".replace(/^Total: /, ""));
    expect(a.budget).toEqual([{ line: "Google PT", budget: "€360", perDay: "~€13", why: "First market" }]);
    expect(a.campaigns.map((c) => [c.id, c.title])).toEqual([["ads-pt-1", "PT-1 Construir (PT)"], ["ads-en-1", "EN-1 Land (EN)"]]);
    expect(a.rules[0]).toMatchObject({ kind: "md" });
    expect(adsStatus("Status: APPROVED (budget €600)").status).toBe("approved");
    expect(adsStatus("**Status: RUNNING since 2 Feb**").status).toBe("running");
    expect(adsStatus("Status: STOPPED, no sign-ups").status).toBe("stopped");
  });
  it("reads the keyword picks with their slugs", () => {
    const k = parseKeywords("# K\n\n## All picks at a glance\n\n| Lang | # | Target term | Post | New or existing |\n|---|---|---|---|---|\n| PT | 1 | vender terreno | show-buyers | Existing |\n| EN | 4 | land in spain | /en/guides/land-spain | New |\n| ES | 5 | x | [FILL-slug] | New |\n\n## Rules for every writer\n\n- One market.\n");
    expect(k.picks.map((p) => [p.lang, p.term, p.slug, p.kind])).toEqual([["PT", "vender terreno", "show-buyers", "Existing"], ["EN", "land in spain", "land-spain", "New"], ["ES", "x", null, "New"]]);
    expect(k.rules).toHaveLength(1);
  });
  it("reads the share loop's status, shareables and decisions", () => {
    const s = parseShareLoop("# Share\n\nWritten. **Proposal only; nothing built.**\n\n## What sharing exists today\n\n| Thing | Shareable? |\n|---|---|\n| PNG | File |\n\n## What does fit: a caption\n\nA caption on exports.\n\n## Decision needed\n\n| # | Decision | Who |\n|---|---|---|\n| 1 | Approve A | Sam |\n");
    expect(s.status).toBe("Proposal only; nothing built.");
    expect(s.shareables?.rows).toEqual([["PNG", "File"]]);
    expect(s.decisions?.rows[0]).toEqual(["1", "Approve A", "Sam"]);
    expect(s.summary).toBe("A caption on exports.");
  });
});

describe("Results", () => {
  it("groups campaigns by source from the names the hub gives them", () => {
    expect(sourceGroup({ campaign: "w1-linkedin-pt-01", source: "linkedin", medium: "social" })).toBe("social");
    expect(sourceGroup({ campaign: "dir-g2", source: "g2", medium: "directory" })).toBe("directory");
    expect(sourceGroup({ campaign: "out-agencies-2027-01", source: "email", medium: "email" })).toBe("outreach");
    expect(sourceGroup({ campaign: "ads-pt-1", source: "google", medium: "cpc" })).toBe("ads");
    expect(sourceGroup({ campaign: "export-caption", source: "share", medium: "referral" })).toBe("share");
    expect(sourceGroup({ campaign: "sister-link", source: "consultaopdm", medium: "referral" })).toBe("referral");
    expect(sourceGroup({ campaign: "", source: null, medium: null })).toBe("organic");
  });
  it("merges this period and the last, attaches spend and works out cost per sign-up", () => {
    const now = [
      { campaign: "ads-pt-1", source: "google", medium: "cpc", visits: 100, signups: 4, activated: 2, paid: 1 },
      { campaign: "w1-linkedin-pt-01", source: "linkedin", medium: "social", visits: 40, signups: 2, activated: 1, paid: 0 },
      { campaign: "w1-x-en-01", source: "x", medium: "social", visits: 10, signups: 3, activated: 0, paid: 0 },
    ];
    const prev = [{ campaign: "ads-pt-1", source: "google", medium: "cpc", visits: 50, signups: 1, activated: 0, paid: 0 }];
    const r = buildResults(now, prev, { "ads-pt-1": 60, "dir-g2": 49 });
    expect(r.groups.map((g) => g.key)).toEqual(["social", "directory", "ads"]);
    const ads = r.groups.find((g) => g.key === "ads")!;
    expect(ads).toMatchObject({ visits: 100, signups: 4, spendEur: 60, costPerSignupEur: 15, prev: { visits: 50, signups: 1 } });
    expect(r.groups[0].lines.map((l) => l.campaign)).toEqual(["w1-x-en-01", "w1-linkedin-pt-01"]);
    expect(r.groups[1].lines[0]).toMatchObject({ campaign: "dir-g2", visits: 0, spendEur: 49, costPerSignupEur: null });
    expect(r.total).toMatchObject({ visits: 150, signups: 9, paid: 1, spendEur: 109 });
  });
  it("reads a link's campaign", () => {
    expect(campaignOf("https://example.com/?utm_campaign=dir-g2")).toBe("dir-g2");
    expect(campaignOf("not a url")).toBeNull();
  });
});

describe("what the write routes accept", () => {
  it("cleans short text and web addresses", () => {
    expect(cleanText("  hi\u0000 ", 10)).toBe("hi");
    expect(cleanText("", 10)).toBeNull();
    expect(cleanText(3, 10)).toBeNull();
    expect(cleanText("abcdef", 3)).toBe("abc");
    expect(cleanUrl("https://www.linkedin.com/posts/x")).toBe("https://www.linkedin.com/posts/x");
    expect(cleanUrl("javascript:alert(1)")).toBeNull();
    expect(cleanUrl("nope")).toBeNull();
  });
});

describe("docs/marketing of this repo (the kit's templates when run in jarvis-kit)", () => {
  const dir = path.join(process.cwd(), "docs", "marketing");
  it("loads without a crash, every post parses with a paste-ready text, and the Growth files parse", () => {
    if (!existsSync(dir)) return;
    const d = loadMarketing({ today: "2027-01-01", tz: "Europe/Lisbon", emailFiles: [], dir });
    for (const p of d.posts) expect(p.texts, p.id).toBeGreaterThan(0);
    expect(d.issues.filter((i) => /isn't closed|no paste-ready|doesn't read as a date/.test(i))).toEqual([]);
    expect(d.docs.length).toBeGreaterThan(0);
  });
  it("an empty folder still loads, reporting what's not written yet", () => {
    const tmp = mkdtempSync(path.join(tmpdir(), "mh-"));
    mkdirSync(path.join(tmp, "posts"));
    writeFileSync(path.join(tmp, "share-loop.md"), "# Share\n");
    const d = loadMarketing({ today: "2027-01-01", tz: "Europe/Lisbon", emailFiles: ["lifecycle-en.md"], dir: tmp });
    expect(d.posts).toEqual([]);
    expect(d.issues.join("\n")).toMatch(/directories\.md: not written yet/);
    expect(d.issues.join("\n")).toMatch(/emails\/lifecycle-en\.md: file not found/);
    expect(firstTable("no table")).toBeNull();
  });
});
