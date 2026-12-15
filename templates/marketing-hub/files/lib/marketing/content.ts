import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";

/**
 * Marketing hub (jarvis-kit templates/marketing-hub): the content in docs/marketing (social posts, the calendar,
 * emails, outreach templates, the plans), parsed into JSON. From PlotRender's lib/admin/marketing.ts (PR #42).
 * Nothing here posts or sends anything.
 *
 * The parse functions are pure (text in, data out) and tested against sample files (lib/marketing/tests). Markdown
 * stays markdown: the Kit renders it with react-markdown (no raw HTML). Fenced code blocks become `copy` blocks, the
 * paste-ready text, with the short line just above them ("Plain text:", "**1/5**") as their label.
 *
 * A post's status here is only its date against today; the Posted tick is in marketing_posts.
 */

export const MARKETING_DIR = path.join(process.cwd(), "docs", "marketing");
export const MARKETING_IMG_DIR = path.join(MARKETING_DIR, "posts", "img");
/** Image names the image route accepts (a file name, never a path). */
export const IMG_NAME = /^[\w-]+\.jpg$/;

/* ---------------------------------------------------------------- types (the API's shape) */

export type Block = { kind: "md"; text: string } | { kind: "copy"; label: string | null; lang: string; text: string };
export type Section = { title: string; blocks: Block[] };
export type PostStatus = "upcoming" | "today" | "past";

export type Post = {
  id: string;
  file: string;
  week: number | null;
  /** YYYY-MM-DD, null when the date line didn't parse. */
  date: string | null;
  dateLabel: string;
  status: PostStatus | null;
  channel: string;
  channelNote: string | null;
  lang: string;
  langLabel: string | null;
  /** The first name on the owner line, or "Community member" (the full line is ownerNote). */
  owner: string;
  ownerNote: string;
  topic: string;
  link: string | null;
  linkPlacement: string | null;
  image: { name: string | null; size: string | null; source: string | null; exists: boolean };
  alt: string | null;
  title: string | null;
  sections: Section[];
  /** Number of paste-ready text blocks. */
  texts: number;
  /** The text still has [FILL] slots: a template, not finished. */
  fill: boolean;
};

export type Week = { n: number; label: string; from: string | null; to: string | null; theme: string; audience: string };
export type CalendarRow = {
  date: string | null;
  dateLabel: string;
  week: number | null;
  status: PostStatus | null;
  channel: string;
  lang: string;
  id: string;
  topic: string;
  asset: string;
  link: string | null;
  /** Set when docs/marketing/posts/<id>.md exists. */
  postId: string | null;
};

export type Email = { id: string; title: string; subject: string | null; preheader: string | null; blocks: Block[] };
export type EmailFile = { file: string; title: string; intro: Block[]; emails: Email[] };
export type OutreachTemplate = { id: string; title: string; subject: string | null; blocks: Block[] };
export type OutreachGroup = { id: string; title: string; intro: Block[]; templates: OutreachTemplate[] };
export type Outreach = { file: string; title: string; intro: Block[]; groups: OutreachGroup[] };
export type Doc = { file: string; title: string; markdown: string };

export type MarketingData = {
  /** Today in the product's time zone, YYYY-MM-DD: what the statuses were worked out against. */
  today: string;
  tz: string;
  posts: Post[];
  weeks: Week[];
  calendar: CalendarRow[];
  emails: EmailFile[];
  outreach: Outreach | null;
  docs: Doc[];
  /** Anything that didn't parse cleanly (file: what). Empty when all is well. */
  issues: string[];
};

/* ---------------------------------------------------------------- dates */

const MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
const pad = (n: number) => String(n).padStart(2, "0");

/** Today as YYYY-MM-DD in a time zone (en-CA formats dates that way). */
export function todayIn(tz: string, now = new Date()) {
  return new Intl.DateTimeFormat("en-CA", { timeZone: tz, year: "numeric", month: "2-digit", day: "2-digit" }).format(now);
}

/** "Wed 6 Jan 2027" → "2027-01-06"; "Tue 5 Jan" with year 2027 → "2027-01-05". null when it doesn't read. */
export function parseDayMonth(s: string, year?: number | null): string | null {
  const m = /(\d{1,2})\s+([A-Za-z]{3})[a-z]*\.?(?:\s+(\d{4}))?/.exec(s);
  if (!m) return null;
  const mon = MONTHS.indexOf(m[2].toLowerCase());
  const y = m[3] ? Number(m[3]) : year;
  const d = Number(m[1]);
  if (mon < 0 || !y || d < 1 || d > 31) return null;
  return `${y}-${pad(mon + 1)}-${pad(d)}`;
}

export function postStatus(date: string | null, today: string): PostStatus | null {
  if (!date) return null;
  return date > today ? "upcoming" : date === today ? "today" : "past";
}

/* ---------------------------------------------------------------- markdown structure */

type Seg = { kind: "text"; lines: string[] } | { kind: "code"; lang: string; lines: string[]; closed: boolean };

/** Text and fenced code, in order. A fence closes on a line of the same character, at least as long. */
export function splitFences(md: string): Seg[] {
  const out: Seg[] = [];
  let text: string[] = [];
  let code: { fence: string; lang: string; lines: string[] } | null = null;
  for (const line of md.replace(/\r\n?/g, "\n").split("\n")) {
    if (code) {
      const t = line.trim();
      if (t.length >= code.fence.length && t[0] === code.fence[0] && /^(`+|~+)$/.test(t)) {
        out.push({ kind: "code", lang: code.lang, lines: code.lines, closed: true });
        code = null;
      } else code.lines.push(line);
      continue;
    }
    const open = /^\s{0,3}(`{3,}|~{3,})\s*([\w+-]*)\s*$/.exec(line);
    if (open) {
      if (text.length) out.push({ kind: "text", lines: text });
      text = [];
      code = { fence: open[1], lang: open[2] || "", lines: [] };
    } else text.push(line);
  }
  if (code) out.push({ kind: "code", lang: code.lang, lines: code.lines, closed: false });
  else if (text.length) out.push({ kind: "text", lines: text });
  return out;
}

/** The text before the first heading of `level` (outside code), then one entry per heading. */
export function splitSections(md: string, level: 2 | 3): { pre: string; sections: { title: string; body: string }[] } {
  const head = new RegExp(`^#{${level}}\\s+(.+?)\\s*#*\\s*$`);
  const pre: string[] = [];
  const sections: { title: string; lines: string[] }[] = [];
  let fence: string | null = null;
  for (const line of md.replace(/\r\n?/g, "\n").split("\n")) {
    const f = /^\s{0,3}(`{3,}|~{3,})/.exec(line);
    if (fence) {
      const t = line.trim();
      if (t[0] === fence[0] && t.length >= fence.length && /^(`+|~+)$/.test(t)) fence = null;
    } else if (f) fence = f[1];
    else {
      const h = head.exec(line);
      if (h) {
        sections.push({ title: h[1], lines: [] });
        continue;
      }
    }
    (sections.length ? sections[sections.length - 1].lines : pre).push(line);
  }
  return { pre: pre.join("\n"), sections: sections.map((s) => ({ title: s.title, body: s.lines.join("\n") })) };
}

/** Blank lines and horizontal rules off both ends. */
function trimMd(lines: string[]) {
  const junk = (l: string) => !l.trim() || /^\s*(-{3,}|\*{3,}|_{3,})\s*$/.test(l);
  let a = 0;
  let b = lines.length;
  while (a < b && junk(lines[a])) a++;
  while (b > a && junk(lines[b - 1])) b--;
  return lines.slice(a, b);
}

/** A short line just above a code block names it: "Plain text:", "**1/5** (attach the image)", "**PT**". */
function labelOf(line: string): string | null {
  const t = line.trim();
  if (!t || t.length > 160 || /^[-*+]\s|^\d+\.\s|^#|^\|/.test(t)) return null;
  if (!t.endsWith(":") && !t.startsWith("**")) return null;
  return t.replace(/\*\*/g, "").replace(/\s*:\s*$/, "").trim() || null;
}

/** A markdown body as blocks: markdown text, and each fenced block as paste-ready text with its label. */
export function parseBlocks(md: string, issues?: string[], where = ""): Block[] {
  const out: Block[] = [];
  for (const seg of splitFences(md)) {
    if (seg.kind === "text") {
      const lines = trimMd(seg.lines);
      if (lines.length) out.push({ kind: "md", text: lines.join("\n") });
      continue;
    }
    if (!seg.closed) issues?.push(`${where}: a code block isn't closed`);
    let label: string | null = null;
    const prev = out[out.length - 1];
    if (prev?.kind === "md") {
      const lines = prev.text.split("\n");
      const last = lines[lines.length - 1];
      const alone = lines.length === 1 || !lines[lines.length - 2].trim();
      label = alone ? labelOf(last) : null;
      if (label) {
        const rest = trimMd(lines.slice(0, -1));
        if (rest.length) prev.text = rest.join("\n");
        else out.pop();
      }
    }
    // Trailing blank lines inside the fence aren't part of the text.
    const lines = [...seg.lines];
    while (lines.length && !lines[lines.length - 1].trim()) lines.pop();
    out.push({ kind: "copy", label, lang: seg.lang, text: lines.join("\n") });
  }
  return out;
}

/** `| a | b |` → ["a", "b"] (escaped pipes kept). */
export function tableCells(line: string): string[] {
  const t = line.trim().replace(/^\|/, "").replace(/\|$/, "");
  const cells: string[] = [];
  let cur = "";
  for (let i = 0; i < t.length; i++) {
    if (t[i] === "\\" && t[i + 1] === "|") {
      cur += "|";
      i++;
    } else if (t[i] === "|") {
      cells.push(cur.trim());
      cur = "";
    } else cur += t[i];
  }
  cells.push(cur.trim());
  return cells;
}

/** The first markdown table in a body (outside code): header cells and rows. */
export function firstTable(md: string): { head: string[]; rows: string[][] } | null {
  for (const seg of splitFences(md)) {
    if (seg.kind !== "text") continue;
    const i = seg.lines.findIndex((l, k) => /^\s*\|/.test(l) && /^\s*\|?\s*:?-{2,}/.test(seg.lines[k + 1] ?? ""));
    if (i < 0) continue;
    const rows: string[][] = [];
    for (let k = i + 2; k < seg.lines.length && /^\s*\|/.test(seg.lines[k]); k++) rows.push(tableCells(seg.lines[k]));
    return { head: tableCells(seg.lines[i]), rows };
  }
  return null;
}

const titleOf = (md: string, fallback: string) => /^#\s+(.+)$/m.exec(md)?.[1].trim() ?? fallback;
export const slug = (s: string) =>
  s
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[̀-ͯ]/g, "")
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "")
    .slice(0, 60);
const unwrap = (s: string) => s.trim().replace(/^`(.*)`$/, "$1");

/* ---------------------------------------------------------------- posts */

const META = /^-\s+\*\*([^*]+?)\s*:\*\*\s*(.*)$/;
const POST_ID_RE = /^w\d{1,2}-[a-z]+-[a-z]{2}-\d{2}$/;
/** "[w1-linkedin-pt-01](posts/w1-linkedin-pt-01.md)" or "`w1-…`" → "w1-linkedin-pt-01". */
export const cellId = (s: string) => (/\[([^\]]+)\]/.exec(s)?.[1] ?? s).replace(/`/g, "").trim();

/** The `- **Key:** value` lines before the first section (a value may run on over indented lines). */
function metaLines(pre: string): Map<string, string> {
  const m = new Map<string, string>();
  let last: string | null = null;
  for (const line of pre.split("\n")) {
    const x = META.exec(line);
    if (x) {
      last = x[1].toLowerCase();
      m.set(last, x[2].trim());
    } else if (last && /^\s{2,}\S/.test(line)) m.set(last, `${m.get(last)} ${line.trim()}`);
    else last = null;
  }
  return m;
}

/** "HN (Show HN; …)" → ["HN", "Show HN; …"]. */
function splitParen(v: string): [string, string | null] {
  const i = v.indexOf(" (");
  if (i < 0) return [v.trim(), null];
  const rest = v.slice(i + 2).trim();
  return [v.slice(0, i).trim(), rest.endsWith(")") ? rest.slice(0, -1) : rest];
}

function ownerShort(v: string) {
  const name = /^([A-Z][a-z]+)\b/.exec(v)?.[1];
  if (name && name !== "A" && name !== "An" && name !== "The") return name;
  return "Community member";
}

/** One post file. `images` = the file names in posts/img (for `image.exists`). */
export function parsePost(file: string, md: string, o: { today: string; images: Set<string>; issues?: string[] }): Post {
  const issues = o.issues;
  const id = file.replace(/\.md$/, "");
  const { pre, sections } = splitSections(md, 2);
  const head = /^#\s+(.+)$/m.exec(pre)?.[1].trim();
  if (head && head !== id) issues?.push(`posts/${file}: heading "${head}" isn't the file name`);
  const meta = metaLines(pre);
  const need = (k: string) => {
    const v = meta.get(k);
    if (v == null || v === "") issues?.push(`posts/${file}: no "${k}" line`);
    return v ?? "";
  };

  const dateLabel = need("date");
  const date = parseDayMonth(dateLabel);
  if (dateLabel && !date) issues?.push(`posts/${file}: date "${dateLabel}" doesn't read as a date`);
  const [channel, channelNote] = splitParen(need("channel"));
  const [lang, langLabel] = splitParen(meta.get("language") || meta.get("lang") || /^w\d+-[a-z]+-([a-z]{2})-/.exec(id)?.[1] || need("language"));
  const ownerNote = need("owner");
  const imageLine = need("image");
  const imgName = /`img\/([^`]+)`/.exec(imageLine)?.[1] ?? null;
  const img = imgName && IMG_NAME.test(imgName) ? imgName : null;
  if (imageLine && !img) issues?.push(`posts/${file}: image path doesn't read as img/<name>.jpg`);
  if (img && !o.images.has(img)) issues?.push(`posts/${file}: image img/${img} is missing`);
  const week = Number(/^w(\d+)-/.exec(id)?.[1]) || null;
  if (!POST_ID_RE.test(id)) issues?.push(`posts/${file}: the id isn't w<week>-<channel>-<lang>-<nn>`);
  if (!week) issues?.push(`posts/${file}: the id doesn't start with w<week>-`);

  let title: string | null = null;
  const out: Section[] = [];
  for (const s of sections) {
    if (/^title$/i.test(s.title)) {
      title = trimMd(s.body.split("\n")).join(" ").trim() || null;
      continue;
    }
    out.push({ title: s.title, blocks: parseBlocks(s.body, issues, `posts/${file} § ${s.title}`) });
  }
  const texts = out.reduce((n, s) => n + s.blocks.filter((b) => b.kind === "copy").length, 0);
  if (!texts) issues?.push(`posts/${file}: no paste-ready text block`);

  return {
    id,
    file: `posts/${file}`,
    week,
    date,
    dateLabel,
    status: postStatus(date, o.today),
    channel,
    channelNote,
    lang,
    langLabel,
    owner: ownerShort(ownerNote),
    ownerNote,
    topic: meta.get("topic (calendar)") || meta.get("topic") || need("topic (calendar)"),
    link: unwrap(need("link")) || null,
    linkPlacement: meta.get("link placement") ?? null,
    image: {
      name: img,
      size: /\((\d+\s*×\s*\d+)\)/.exec(imageLine)?.[1] ?? null,
      source: /made from (.+)$/.exec(imageLine)?.[1].replace(/`/g, "") ?? null,
      exists: !!img && o.images.has(img),
    },
    alt: need("image alt text") || null,
    title,
    sections: out,
    texts,
    fill: /\[FILL/.test(md),
  };
}

/** The post ids listed in posts/README.md's index table. */
export function parsePostsIndex(md: string): string[] {
  const t = firstTable(md);
  if (!t) return [];
  const col = t.head.findIndex((h) => /post id/i.test(h));
  if (col < 0) return [];
  return t.rows.map((r) => cellId(r[col] ?? "")).filter(Boolean);
}

/* ---------------------------------------------------------------- calendar */

/** "5 to 10 Jan", "29 Jan to 4 Feb" → ISO from/to. */
function weekRange(s: string, year: number | null): [string | null, string | null] {
  const m = /(\d{1,2})(?:\s+([A-Za-z]{3}))?\s+to\s+(\d{1,2})\s+([A-Za-z]{3})/.exec(s);
  if (!m || !year) return [null, null];
  return [parseDayMonth(`${m[1]} ${m[2] ?? m[4]}`, year), parseDayMonth(`${m[3]} ${m[4]}`, year)];
}

/** content-calendar.md: the weekly themes and the calendar rows. `posts` = the post ids that have a file. */
export function parseCalendar(md: string, o: { today: string; posts: Set<string>; issues?: string[] }): { weeks: Week[]; rows: CalendarRow[] } {
  const issues = o.issues;
  const { sections } = splitSections(md, 2);
  const themes = sections.find((s) => /weekly themes|^weeks$/i.test(s.title));
  const cal = sections.find((s) => /^(the )?calendar$|^posts$/i.test(s.title));
  const tt = themes ? firstTable(themes.body) : null;
  const year = Number(/\((\d{4})\)/.exec(tt?.head.join(" ") ?? "")?.[1]) || null;
  if (!tt) issues?.push("content-calendar.md: no weekly themes table");
  if (!year) issues?.push("content-calendar.md: no year in the weekly themes table header, dates left as written");

  const weeks: Week[] = (tt?.rows ?? []).flatMap((r) => {
    const n = Number(r[0]);
    if (!n) return [];
    const [from, to] = weekRange(r[1] ?? "", year);
    return [{ n, label: r[1] ?? "", from, to, theme: r[2] ?? "", audience: r[3] ?? "" }];
  });

  const ct = cal ? firstTable(cal.body) : null;
  if (!ct) {
    issues?.push("content-calendar.md: no calendar table");
    return { weeks, rows: [] };
  }
  const col = (re: RegExp) => ct.head.findIndex((h) => re.test(h));
  const c = { date: col(/^date/i), channel: col(/^channel/i), lang: col(/^lang/i), id: col(/post id/i), topic: col(/^topic/i), asset: col(/^asset/i), link: col(/^link/i) };
  const get = (r: string[], i: number) => (i >= 0 ? (r[i] ?? "").trim() : "");
  const rows: CalendarRow[] = ct.rows.map((r) => {
    const dateLabel = get(r, c.date);
    const date = parseDayMonth(dateLabel, year);
    const id = cellId(get(r, c.id));
    if (!date) issues?.push(`content-calendar.md: row ${id || "?"}: date "${dateLabel}" doesn't read`);
    const fromId = Number(/^w(\d+)-/.exec(id)?.[1]) || null;
    const byDate = date ? (weeks.find((w) => w.from && w.to && date >= w.from && date <= w.to)?.n ?? null) : null;
    const link = get(r, c.link);
    return {
      date,
      dateLabel,
      week: fromId ?? byDate,
      status: postStatus(date, o.today),
      channel: get(r, c.channel),
      lang: get(r, c.lang),
      id,
      topic: get(r, c.topic),
      asset: get(r, c.asset),
      link: /^https?:\/\//.test(link) ? link : null,
      postId: o.posts.has(id) ? id : null,
    };
  });
  return { weeks, rows };
}

/* ---------------------------------------------------------------- emails and outreach */

/** `**Key:** value`, the value up to the next `**Other key:**` on the line. */
const FIELD = /\*\*([^*]+?)\s*:\*\*\s*((?:(?!\s\*\*[^*]+?:\*\*).)+)/g;
/** "Subject pattern" (the newsletter template) counts too. */
const SUBJECT = /^(subject|assunto|asunto|objet|betreff)( pattern| padrão| patrón)?$/i;
const PREVIEW = /^(preview|preheader|pré-visualização|previsualización|aperçu|vorschau)( pattern| padrão| patrón)?$/i;

/** Pull the subject and preview lines out of a section's text (outside code); the rest becomes blocks. */
function subjectAndBlocks(body: string, issues: string[] | undefined, where: string) {
  let subject: string | null = null;
  let preheader: string | null = null;
  const kept: string[] = [];
  for (const seg of splitFences(body)) {
    if (seg.kind === "code") {
      const fence = "```";
      kept.push(`${fence}${seg.lang}`, ...seg.lines, ...(seg.closed ? [fence] : []));
      continue;
    }
    for (const line of seg.lines) {
      // A field can start the line ("- **Subject:** …") or follow another on it ("**When:** … **Assunto:** …"); its
      // value runs to the next "**Key:**" or the end of the line.
      let rest = line;
      for (const f of [...line.matchAll(FIELD)]) {
        const key = f[1].trim();
        const value = f[2].trim();
        if (subject == null && SUBJECT.test(key)) subject = value;
        else if (preheader == null && PREVIEW.test(key)) preheader = value;
        else continue;
        rest = rest.replace(f[0], "");
      }
      if (rest === line) kept.push(line);
      else if (rest.replace(/^\s*[-*]\s*/, "").trim()) kept.push(rest.replace(/\s+$/, ""));
    }
  }
  return { subject, preheader, blocks: parseBlocks(kept.join("\n"), issues, where) };
}

/** A lifecycle or onboarding file: one email per `##` section. */
export function parseEmailFile(file: string, md: string, issues?: string[]): EmailFile {
  const { pre, sections } = splitSections(md, 2);
  const base = file.replace(/\.md$/, "");
  const emails = sections.map((s, i) => {
    const { subject, preheader, blocks } = subjectAndBlocks(s.body, issues, `emails/${file} § ${s.title}`);
    return { id: `${base}-${i + 1}-${slug(s.title)}`, title: s.title, subject, preheader, blocks };
  });
  if (!emails.length) issues?.push(`emails/${file}: no ## sections`);
  return { file: `emails/${file}`, title: titleOf(pre, base), intro: parseBlocks(pre.replace(/^#\s+.+$/m, ""), issues, `emails/${file}`), emails };
}

/** outreach.md: `##` groups (audiences, rules), `###` templates inside them. */
export function parseOutreach(file: string, md: string, issues?: string[]): Outreach {
  const { pre, sections } = splitSections(md, 2);
  const groups = sections.map((s, gi) => {
    const inner = splitSections(s.body, 3);
    const gid = `outreach-${gi + 1}-${slug(s.title)}`;
    return {
      id: gid,
      title: s.title,
      intro: parseBlocks(inner.pre, issues, `${file} § ${s.title}`),
      templates: inner.sections.map((t, ti) => {
        const r = subjectAndBlocks(t.body, issues, `${file} § ${t.title}`);
        return { id: `${gid}-${ti + 1}-${slug(t.title)}`, title: t.title, subject: r.subject, blocks: r.blocks };
      }),
    };
  });
  return { file, title: titleOf(pre, "Outreach"), intro: parseBlocks(pre.replace(/^#\s+.+$/m, ""), issues, file), groups };
}

export function parseDoc(file: string, md: string): Doc {
  return { file, title: titleOf(md, file), markdown: md.replace(/\r\n?/g, "\n") };
}

/* ---------------------------------------------------------------- loading */

/**
 * The Kit's documents, in this order (the standard, docs/sops/marketing-hub.md § 5). Missing ones are reported as an
 * issue only when they are one of the required Growth files (every product writes all six before launch).
 */
export const DOC_FILES = [
  "../MARKETING.md",
  "launch-plan.md",
  "directories.md",
  "outreach.md",
  "emails/outreach.md",
  "ads-proposal.md",
  "keyword-research.md",
  "share-loop.md",
  "video-script.md",
  "content-calendar.md",
  "posts/README.md",
  "emails/README.md",
];
export const REQUIRED_FILES = ["launch-plan.md", "directories.md", "ads-proposal.md", "keyword-research.md", "share-loop.md"];
/** outreach.md at the top of docs/marketing, or under emails/ (PlotRender's first layout). */
export const OUTREACH_FILES = ["outreach.md", "emails/outreach.md"];

export type Loaded = { read: (rel: string) => string | null; list: (rel: string) => string[]; issues: string[] };

/** File access in `dir`, with missing files noted (not fatal). */
export function reader(dir = MARKETING_DIR): Loaded {
  const issues: string[] = [];
  const read = (rel: string): string | null => {
    const p = path.join(dir, rel);
    if (!existsSync(p)) return null;
    return readFileSync(p, "utf8");
  };
  const list = (rel: string) => (existsSync(path.join(dir, rel)) ? readdirSync(path.join(dir, rel)) : []);
  return { read, list, issues };
}

/** Everything in docs/marketing, read from `dir` (the repo's by default). */
export function loadMarketing(o: { today: string; tz: string; emailFiles: string[]; dir?: string }): MarketingData {
  const { read, list, issues } = reader(o.dir);
  const today = o.today;

  const images = new Set(list("posts/img").filter((f) => IMG_NAME.test(f)));
  const postFiles = list("posts")
    .filter((f) => /^w\d+-[\w-]+\.md$/.test(f))
    .sort();
  if (!postFiles.length) issues.push("posts/: no post files yet");
  const posts = postFiles
    .map((f) => parsePost(f, read(`posts/${f}`) ?? "", { today, images, issues }))
    .sort((a, b) => (a.date ?? "9999").localeCompare(b.date ?? "9999") || a.id.localeCompare(b.id));
  const ids = new Set(posts.map((p) => p.id));

  const index = read("posts/README.md");
  if (index) {
    const listed = new Set(parsePostsIndex(index));
    if (listed.size) {
      for (const id of listed) if (!ids.has(id)) issues.push(`posts/README.md: ${id} is in the index but has no file`);
      for (const id of ids) if (!listed.has(id)) issues.push(`posts/README.md: ${id} has a file but isn't in the index`);
    }
  }

  const calMd = read("content-calendar.md");
  if (calMd == null) issues.push("content-calendar.md: file not found");
  const { weeks, rows } = calMd ? parseCalendar(calMd, { today, posts: ids, issues }) : { weeks: [], rows: [] };
  const social = rows.filter((r) => /^w\d+-/.test(r.id));
  for (const r of social) if (!r.postId) issues.push(`content-calendar.md: ${r.id} has no post file`);
  const inCal = new Set(rows.map((r) => r.id));
  for (const id of ids) if (calMd && !inCal.has(id)) issues.push(`posts/${id}.md: not in the calendar`);
  for (const p of posts) {
    const r = rows.find((x) => x.id === p.id);
    if (r?.date && p.date && r.date !== p.date) issues.push(`posts/${p.id}.md: dated ${p.date}, the calendar says ${r.date}`);
  }

  const emails = o.emailFiles.flatMap((f) => {
    const md = read(`emails/${f}`);
    if (md == null) issues.push(`emails/${f}: file not found`);
    return md == null ? [] : [parseEmailFile(f, md, issues)];
  });
  const of = OUTREACH_FILES.find((f) => read(f) != null);
  const outreach = of ? parseOutreach(of, read(of)!, issues) : null;
  for (const f of REQUIRED_FILES) if (read(f) == null) issues.push(`${f}: not written yet (every product writes it before launch)`);
  if (!of) issues.push("outreach.md: not written yet (every product writes it before launch)");
  const docs = DOC_FILES.flatMap((f) => {
    const md = read(f);
    return md == null ? [] : [parseDoc(f.replace(/^\.\.\//, "docs/"), md)];
  });

  return { today, tz: o.tz, posts, weeks, calendar: rows, emails, outreach, docs, issues };
}

/** The bytes of one post image, or null. Only names that are listed in posts/img are served; the request's text is
 *  never used as a path. */
export function readPostImage(name: string, dir = MARKETING_IMG_DIR): Buffer | null {
  if (!IMG_NAME.test(name) || !existsSync(dir)) return null;
  const hit = readdirSync(dir).find((f) => f === name && IMG_NAME.test(f));
  return hit ? readFileSync(path.join(dir, hit)) : null;
}
