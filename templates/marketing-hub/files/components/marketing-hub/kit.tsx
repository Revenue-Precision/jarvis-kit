"use client";

/**
 * Marketing hub → Kit: read the rest. The document list beside a reader (Emily's layout; react-markdown + remark-gfm,
 * no raw HTML), MARKETING.md first, then the launch plan, the Growth files, the video script and the posting guide.
 * Every link opens a new tab; a post id in a doc opens that post in Calendar. Emails (lifecycle, onboarding) one at a
 * time: subject, preheader, the plain text with Copy. Never two versions stacked.
 */
import { useMemo } from "react";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import type { Block } from "@/lib/marketing/content";
import type { HubData } from "@/lib/marketing/hub-server";
import { CopyText, Empty, cx, useHubParam } from "./ui";

const POST_ID = /\b(w\d{1,2}-[a-z]+-[a-z]{2}-\d{2})\b/;

/** Open a post in Calendar (the hub's URL state). */
export function openPost(id: string) {
  const u = new URL(window.location.href);
  for (const p of ["doc", "g"]) u.searchParams.delete(p);
  u.searchParams.set("tab", "calendar");
  u.searchParams.set("post", id);
  u.hash = id;
  window.history.replaceState(window.history.state, "", u.toString());
  window.dispatchEvent(new Event("mh:url"));
  setTimeout(() => document.getElementById(id)?.scrollIntoView({ block: "start" }), 300);
}

/** Markdown as the hub shows it: GFM tables, links in a new tab, post ids open the post. No raw HTML. */
export function Markdown({ text }: { text: string }) {
  return (
    <ReactMarkdown
      remarkPlugins={[remarkGfm]}
      components={{
        a: ({ href, children }) => {
          const id = href ? POST_ID.exec(href)?.[1] : undefined;
          if (id && !/^https?:/.test(href ?? ""))
            return (
              <a href={`?tab=calendar&post=${id}#${id}`} onClick={(e) => { e.preventDefault(); openPost(id); }}>
                {children}
              </a>
            );
          return href && /^https?:/.test(href) ? (
            <a href={href} target="_blank" rel="noopener noreferrer">{children}</a>
          ) : (
            <span className="mh-link">{children}</span>
          );
        },
        code: ({ children }) => {
          const t = String(children ?? "");
          const id = POST_ID.exec(t)?.[1];
          return id && t.trim() === id ? (
            <a href={`?tab=calendar&post=${id}#${id}`} onClick={(e) => { e.preventDefault(); openPost(id); }}><code>{t}</code></a>
          ) : (
            <code>{children}</code>
          );
        },
      }}
    >
      {text}
    </ReactMarkdown>
  );
}

/** Blocks (markdown and paste-ready texts) in order. */
export function Blocks({ blocks, plain }: { blocks: Block[]; plain?: boolean }) {
  return (
    <div className="grid gap-2 min-w-0">
      {blocks.map((b, i) =>
        b.kind === "copy" ? (
          plain && b.lang === "markdown" ? null : <CopyText key={i} label={b.label} text={b.text} />
        ) : (
          <div key={i} className="mh-prose"><Markdown text={b.text} /></div>
        ),
      )}
    </div>
  );
}

export function KitTab({ data }: { data: HubData }) {
  const { docs, emails } = data.content;
  const [docParam, setDoc] = useHubParam("doc");
  const items = useMemo(
    () => [
      ...docs.map((d) => ({ key: d.file, title: d.title, file: d.file, group: "Documents" })),
      ...emails.flatMap((f) => f.emails.map((e) => ({ key: e.id, title: e.title, file: f.file, group: f.title }))),
    ],
    [docs, emails],
  );
  const current = items.find((i) => i.key === docParam) ?? items[0];
  if (!current) return <Empty>No marketing documents yet. Start with <code>docs/MARKETING.md</code> (the kit has a template).</Empty>;
  const doc = docs.find((d) => d.file === current.key);
  const email = emails.flatMap((f) => f.emails.map((e) => ({ ...e, file: f.file }))).find((e) => e.id === current.key);
  const groups = [...new Set(items.map((i) => i.group))];

  return (
    <div className="mh-kit" data-testid="mh-kit">
      <nav className="mh-doclist" aria-label="Marketing documents">
        {groups.map((g) => (
          <div key={g} className="contents">
            <div className="mh-doclist-h">{g === "Documents" ? "Documents" : `Emails · ${g}`}</div>
            {items
              .filter((i) => i.group === g)
              .map((i) => (
                <button key={i.key} type="button" className="mh-doc" aria-current={i.key === current.key} onClick={() => setDoc(i.key)}>
                  {i.title}
                  {g === "Documents" && <small>{i.file}</small>}
                </button>
              ))}
          </div>
        ))}
      </nav>
      <article className={cx("min-w-0", doc && "mh-prose")}>
        {doc && <Markdown text={doc.markdown} />}
        {email && (
          <div className="grid gap-3 max-w-[78ch]">
            <p className="mh-meta mono">{email.file}</p>
            <h2 className="mh-title" style={{ fontSize: 22 }}>{email.title}</h2>
            {email.subject && <CopyText label="Subject" text={email.subject} maxHeight={80} />}
            {email.preheader && <CopyText label="Preheader" text={email.preheader} maxHeight={80} />}
            <Blocks blocks={email.blocks} plain />
          </div>
        )}
      </article>
    </div>
  );
}
