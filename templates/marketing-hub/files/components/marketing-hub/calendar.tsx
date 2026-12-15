"use client";

/**
 * Marketing hub → Calendar: what goes out, and when. One line on top (posts · posted · past their date · next), the
 * week table (Emily's: week, dates, theme, audience, a chip per post, ticked or not), the filters (PlotRender's:
 * search, week, channel, language, owner, posted), then every post open: its picture or a Studio pick, each
 * paste-ready text with Copy, the link and alt text, the notes, and the Posted tick with the live post's URL.
 * Data: GET /api/admin/marketing (content + state.posts); writes: PUT /api/admin/marketing/posts/:id.
 */
import { useMemo, useState, type Dispatch, type SetStateAction } from "react";
import type { Block, Post } from "@/lib/marketing/content";
import type { HubData } from "@/lib/marketing/hub-server";
import type { Asset, PostState } from "@/lib/marketing/studio";
import { Badge, CopyText, Empty, Field, Line, Note, Pick, Seg, cx, day, num, send, useHubParam } from "./ui";
import { Markdown } from "./kit";
import { KIND_LABEL, Preview, useStudio } from "./studio";

type SetData = Dispatch<SetStateAction<HubData | null>>;

/** The config's channel for a post's "LinkedIn" / "X (thread)" / "linkedin". */
export function channelOf(data: HubData, name: string) {
  const n = name.toLowerCase().replace(/\s*\(.*$/, "").trim();
  return data.config.channels.find((c) => c.key === n || c.label.toLowerCase() === n || c.short.toLowerCase() === n) ?? { key: n, label: name, short: name.slice(0, 2).toUpperCase() };
}

export function CalendarTab({ data, setData }: { data: HubData; setData: SetData }) {
  const { content } = data;
  const posts = content.posts;
  const [q, setQ] = useState("");
  const [week, setWeek] = useState("all");
  const [channel, setChannel] = useState("all");
  const [lang, setLang] = useState("all");
  const [owner, setOwner] = useState("all");
  const [show, setShow] = useState<"all" | "todo" | "posted">("all");
  const [openPost, setOpenPost] = useHubParam("post");
  const studio = useStudio();
  const assets = studio.load.state === "ok" ? studio.load.data.assets.filter((a) => a.status === "ready" && a.url) : [];

  const ticks = useMemo(() => new Map(data.state.posts.map((p) => [p.post_id, p])), [data.state.posts]);
  const posted = (id: string) => !!ticks.get(id)?.posted_at;
  const today = content.today;
  const done = posts.filter((p) => posted(p.id)).length;
  const late = posts.filter((p) => p.date && p.date < today && !posted(p.id));
  const next = posts.find((p) => p.date && p.date >= today && !posted(p.id));

  const opts = (vals: string[], all: string) => [{ v: "all", t: all }, ...[...new Set(vals)].filter(Boolean).sort().map((v) => ({ v, t: v }))];
  const needle = q.trim().toLowerCase();
  const visible = posts.filter(
    (p) =>
      (week === "all" || String(p.week) === week) &&
      (channel === "all" || channelOf(data, p.channel).key === channel) &&
      (lang === "all" || p.lang === lang) &&
      (owner === "all" || p.owner === owner) &&
      (show === "all" || (show === "posted") === posted(p.id)) &&
      (!needle || [p.id, p.topic, p.title ?? "", ...p.sections.flatMap((s) => s.blocks.map((b) => b.text))].join(" ").toLowerCase().includes(needle)),
  );

  const save = async (id: string, body: { posted?: boolean; postedUrl?: string | null; assetId?: string | null }) => {
    const row = await send<PostState>(`/api/admin/marketing/posts/${id}`, "PUT", body);
    setData((d) => (d ? { ...d, state: { ...d.state, posts: [...d.state.posts.filter((p) => p.post_id !== id), row] } } : d));
  };

  if (!posts.length && !content.weeks.length) return <Empty>No posts yet. Write <code>docs/marketing/content-calendar.md</code> and one file per post in <code>docs/marketing/posts/</code> (the posts SOP), then they show here.</Empty>;

  return (
    <div className="grid gap-7 min-w-0" data-testid="mh-calendar">
      <div className="grid gap-2">
        <p className="mh-lead">
          <span className="mh-num">{done}</span> of <span className="mh-num">{posts.length}</span> posted
          {late.length > 0 && <span className="mh-status-warn"> · <span className="mh-num">{late.length}</span> past their date</span>}
        </p>
        <Line
          items={[
            posts.length > 0 && <span key="r">{posts[0].dateLabel} to {posts[posts.length - 1].dateLabel}</span>,
            next ? <span key="n">Next: <b>{next.dateLabel}</b>, {channelOf(data, next.channel).label} {next.lang.toUpperCase()} <a className="mh-link" href={`#${next.id}`} onClick={() => setOpenPost(next.id)}>→</a></span> : <span key="n">Nothing left to post</span>,
            <span key="t" className="mh-muted">Today {day(`${today}T12:00:00Z`)} ({content.tz})</span>,
          ]}
        />
      </div>

      {content.issues.length > 0 && <Issues issues={content.issues} />}

      {content.weeks.length > 0 && <WeekTable data={data} posted={posted} />}

      <div className="grid gap-3">
        <div className="mh-filters">
          <label className="mh-pick" style={{ flex: "1 1 220px" }}>
            <span className="mh-label">Search</span>
            <input className="mh-input" type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder="id, topic or text" />
          </label>
          <Pick label="Week" value={week} onChange={setWeek} options={[{ v: "all", t: "All weeks" }, ...content.weeks.map((w) => ({ v: String(w.n), t: `Week ${w.n}` }))]} />
          <Pick label="Channel" value={channel} onChange={setChannel} options={[{ v: "all", t: "All channels" }, ...[...new Set(posts.map((p) => channelOf(data, p.channel).key))].map((k) => ({ v: k, t: channelOf(data, k).label }))]} />
          <Pick label="Language" value={lang} onChange={setLang} options={opts(posts.map((p) => p.lang), "All languages")} />
          <Pick label="Owner" value={owner} onChange={setOwner} options={opts(posts.map((p) => p.owner), "Everyone")} />
          <Seg label="Posted" value={show} onChange={setShow} options={[{ v: "all", t: "All" }, { v: "todo", t: "To post", n: posts.length - done }, { v: "posted", t: "Posted", n: done }]} />
        </div>
        <p className="mh-meta"><span className="mh-num">{num(visible.length)}</span> shown</p>
      </div>

      <div>
        {visible.map((p) => (
          <PostCard key={p.id} data={data} post={p} tick={ticks.get(p.id)} assets={assets} save={save} focused={openPost === p.id} />
        ))}
        {!visible.length && <Empty>No post matches these filters.</Empty>}
      </div>
    </div>
  );
}

function Issues({ issues }: { issues: string[] }) {
  const [open, setOpen] = useState(false);
  return (
    <Note tone="warn">
      <button type="button" className="mh-link" style={{ background: "none", border: 0, padding: 0, font: "inherit", cursor: "pointer", color: "inherit" }} onClick={() => setOpen(!open)} aria-expanded={open}>
        {issues.length} {issues.length === 1 ? "thing" : "things"} in docs/marketing didn&apos;t read cleanly {open ? "↑" : "↓"}
      </button>
      {open && (
        <ul className="mt-2 grid gap-0.5 text-[12.5px]">
          {issues.map((i) => (
            <li key={i} className="mono">{i}</li>
          ))}
        </ul>
      )}
    </Note>
  );
}

function WeekTable({ data, posted }: { data: HubData; posted: (id: string) => boolean }) {
  const { weeks, posts, today } = data.content;
  const year = weeks.find((w) => w.from)?.from?.slice(0, 4);
  return (
    <div className="mh-table-wrap" data-testid="mh-weeks">
      <table className="mh-table mh-stack">
        <thead>
          <tr>
            <th>Week</th>
            <th>Dates{year ? ` (${year})` : ""}</th>
            <th>Theme</th>
            <th>Audience</th>
            <th>Posts</th>
          </tr>
        </thead>
        <tbody>
          {weeks.map((w) => {
            const ps = posts.filter((p) => p.week === w.n);
            const current = !!(w.from && w.to && w.from <= today && today <= w.to);
            const n = ps.filter((p) => posted(p.id)).length;
            return (
              <tr key={w.n} className={cx(current && "mh-current")}>
                <td data-label="Week" className="mh-num">{w.n}{current && <span className="mh-meta"> · now</span>}</td>
                <td data-label="Dates" className="whitespace-nowrap mh-muted">{w.label}</td>
                <td data-label="Theme">{w.theme}</td>
                <td data-label="Audience" className="mh-muted">{w.audience}</td>
                <td data-label="Posts">
                  <div className="mh-chips">
                    {ps.map((p) => {
                      const c = channelOf(data, p.channel);
                      const done = posted(p.id);
                      return (
                        <a key={p.id} href={`#${p.id}`} title={`${p.dateLabel} · ${p.topic}`} className={cx("mh-chip", done ? "mh-chip-done" : p.date && p.date < today && "mh-chip-late")}>
                          {c.short} {p.lang.toUpperCase()}
                          {done && <span aria-label="posted">✓</span>}
                        </a>
                      );
                    })}
                    {ps.length > 0 && <span className="mh-meta mh-num">{n}/{ps.length}</span>}
                  </div>
                </td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

function PostCard({ data, post, tick, assets, save, focused }: { data: HubData; post: Post; tick?: PostState; assets: Asset[]; save: (id: string, b: { posted?: boolean; postedUrl?: string | null; assetId?: string | null }) => Promise<void>; focused: boolean }) {
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const [url, setUrl] = useState(tick?.posted_url ?? "");
  const picked = tick?.asset_id ? (assets.find((a) => a.id === tick.asset_id) ?? null) : null;
  const isPosted = !!tick?.posted_at;
  const today = data.content.today;
  const c = channelOf(data, post.channel);
  const status = isPosted ? null : !post.date ? null : post.date === today ? "today" : post.date < today ? "late" : null;

  const run = async (b: { posted?: boolean; postedUrl?: string | null; assetId?: string | null }) => {
    setBusy(true);
    setErr(null);
    try {
      await save(post.id, b);
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <article id={post.id} className="mh-post" data-focused={focused || undefined}>
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div className="min-w-0">
          <p className="mh-meta">
            <span className="mh-num">{post.dateLabel}</span> · week {post.week} · {c.label}
            {post.channelNote ? ` (${post.channelNote})` : ""} · {post.lang.toUpperCase()} · {post.owner}
          </p>
          <h3 className="mh-h3 mt-0.5">{post.title ?? post.topic}</h3>
          <p className="mh-meta mt-0.5">
            <span className="mono">{post.id}</span>
            {post.fill && <> · <Badge tone="warn">template, has [FILL] slots</Badge></>}
            {status === "today" && <> · <Badge tone="info">today</Badge></>}
            {status === "late" && <> · <Badge tone="warn">past its date</Badge></>}
          </p>
        </div>
        <label className={cx("mh-btn", isPosted && "mh-btn-done")} style={{ cursor: busy ? "wait" : "pointer" }}>
          <input type="checkbox" className="accent-[var(--mh-ok)]" checked={isPosted} disabled={busy} onChange={(e) => void run({ posted: e.target.checked })} />
          {isPosted ? `Posted ${day(tick!.posted_at)}` : "Posted"}
        </label>
      </div>
      {err && <p className="mh-bad text-[12.5px] mt-1">{err}</p>}
      {isPosted && (
        <form
          className="mt-2 flex flex-wrap items-center gap-2"
          onSubmit={(e) => {
            e.preventDefault();
            void run({ postedUrl: url.trim() || null });
          }}
        >
          <input className="mh-input" style={{ flex: "1 1 260px", maxWidth: 520 }} type="url" placeholder="The live post's URL (https://…)" value={url} onChange={(e) => setUrl(e.target.value)} aria-label="The live post's URL" />
          <button className="mh-btn mh-btn-sm" disabled={busy || url.trim() === (tick?.posted_url ?? "")}>Save link</button>
          {tick?.posted_url && <a className="mh-link text-[12.5px]" href={tick.posted_url} target="_blank" rel="noopener noreferrer">Open the post ↗</a>}
        </form>
      )}

      <div className="mh-post-grid">
        <div className="grid gap-2 content-start">
          <PostMedia post={post} picked={picked} />
          <label className="mh-pick">
            <span className="mh-label">Picture or clip</span>
            <select className="mh-select" value={tick?.asset_id ?? ""} disabled={busy} onChange={(e) => void run({ assetId: e.target.value || null })}>
              <option value="">{post.image.exists ? "The post's own image" : "No picture yet"}</option>
              {assets.map((a) => (
                <option key={a.id} value={a.id}>{KIND_LABEL[a.kind]}: {(a.title || a.id).slice(0, 60)}</option>
              ))}
            </select>
          </label>
          {!picked && post.image.exists && post.image.name && (
            <a href={`/api/admin/marketing/img/${post.image.name}`} download={post.image.name} className="mh-link text-[12.5px]">Download the image ↓</a>
          )}
        </div>
        <div className="grid gap-3 min-w-0 content-start">
          {post.sections.map((s) => (
            <Section key={s.title} title={s.title} blocks={s.blocks} />
          ))}
          {post.link && <Field label="Link" value={post.link} href={post.link} />}
          {post.linkPlacement && <p className="mh-meta">Link: {post.linkPlacement}</p>}
          {post.alt && <Field label="Alt text" value={post.alt} />}
        </div>
      </div>
    </article>
  );
}

/** A post section: paste-ready texts as Copy blocks, notes as markdown ("Before posting" stays quiet). */
function Section({ title, blocks }: { title: string; blocks: Block[] }) {
  const quiet = /before posting|notes?$/i.test(title);
  return (
    <div className={cx("grid gap-2", quiet && "mh-muted text-[13px]")}>
      {blocks.map((b, i) =>
        b.kind === "copy" ? (
          <CopyText key={i} label={b.label ?? title.replace(/\s*\(paste as is\)\s*/i, "")} text={b.text} />
        ) : (
          <div key={i} className="mh-prose text-[13px]">
            {i === 0 && <p className="mh-label" style={{ margin: 0 }}>{title}</p>}
            <Markdown text={b.text} />
          </div>
        ),
      )}
    </div>
  );
}

function PostMedia({ post, picked }: { post: Post; picked: Asset | null }) {
  if (picked) return <Preview a={picked} className="mh-media aspect-video" controls />;
  if (!post.image.exists || !post.image.name) return <div className="mh-media aspect-video grid place-items-center mh-meta">No image yet</div>;
  // eslint-disable-next-line @next/next/no-img-element -- an admin-only file from docs/marketing, served by the hub
  return <img src={`/api/admin/marketing/img/${post.image.name}`} alt={post.alt ?? ""} loading="lazy" className="mh-media" />;
}
