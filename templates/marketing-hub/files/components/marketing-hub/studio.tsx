"use client";

/**
 * Marketing hub (jarvis-kit templates/marketing-hub) → Studio: on-brand pictures (every current Nano Banana model,
 * the product's brand built into the prompt), Edit, picture → clip (Gemini Omni), a longer video joined in the browser,
 * clickable ideas with "Suggest ideas" / "Suggest motion", and the library (Supabase Storage). Every AI call is logged
 * with purpose = marketing; the spend is one line at the top. From Emily's studio (PRs #593–#601) via PlotRender's port.
 *
 * Data: GET /api/admin/marketing/studio and the routes under it. Library files are read through their signed links
 * with fetch (the site's CSP allows Supabase for connect-src only) and shown as blob: URLs.
 */
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { Asset, MarketingSpend } from "@/lib/marketing/studio";
import { Badge, Note, Panel, Spinner, cx } from "./ui";
import { API, DownloadLink, KIND_LABEL, Preview, Seg, blobCache, setFilePrefix, btn, btnPrimary, field, select, unitUsd, usd, when, type StudioData, type StudioLoad } from "./studio-parts";
import { ClipTools, EditTab } from "./studio-edit";

export { DownloadLink, KIND_LABEL, Preview, fileName, usd, useBlobUrl, type StudioData, type StudioLoad } from "./studio-parts";

/** The Studio's state, with a reload (the generic useAdmin has none). */
export function useStudio(): { load: StudioLoad; reload: () => Promise<void> } {
  const [load, setLoad] = useState<StudioLoad>({ state: "loading" });
  const reload = useCallback(async () => {
    try {
      const r = await fetch(API, { cache: "no-store" });
      const j = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(j.error || `HTTP ${r.status}`);
      setLoad({ state: "ok", data: j as StudioData });
    } catch (e) {
      setLoad({ state: "error", message: e instanceof Error ? e.message : String(e) });
    }
  }, []);
  useEffect(() => {
    let live = true;
    // Polling the clips still being made is done by the Studio; this is the first load.
    void (async () => { if (live) await reload(); })();
    return () => { live = false; };
  }, [reload]);
  return { load, reload };
}

/** Clip labels for the follow-ups. */
const CLIP_MODE: Record<string, string> = { extend: "Extended", edit: "Changed", trim: "Trimmed", first_last: "First → last" };

function StatusBadge({ a }: { a: Asset }) {
  if (a.status === "ready") return <Badge tone="ok">{KIND_LABEL[a.kind]}{a.seconds ? ` · ${Math.round(Number(a.seconds))}s` : ""}</Badge>;
  if (a.status === "failed") return <Badge tone="bad">Failed</Badge>;
  return <Badge tone="warn">Making…</Badge>;
}

/* ---------------------------------------------------------------- the Studio */

/** A request to the Clips tab from another tab: pick this picture (and this motion). `n` makes each one new. */
type ClipPick = { imageId: string; prompt?: string; n: number };

export function MarketingStudio({ data, reload }: { data: StudioData; reload: () => Promise<void> }) {
  const [tab, setTab] = useState("pictures");
  const [editId, setEditId] = useState<string | null>(null);
  const [clipPick, setClipPick] = useState<ClipPick | null>(null);
  const toEdit = useCallback((id: string) => { setEditId(id); setTab("edit"); }, []);
  const toClip = useCallback((imageId: string, prompt?: string) => { setClipPick((p) => ({ imageId, prompt, n: (p?.n ?? 0) + 1 })); setTab("clips"); }, []);

  // Poll the clips still being made (each poll asks Google once; the server saves the clip exactly once).
  const processing = useMemo(() => data.assets.filter((a) => a.kind === "clip" && (a.status === "processing" || a.status === "finishing")).map((a) => a.id), [data]);
  useEffect(() => {
    if (!processing.length) return;
    const t = setInterval(async () => {
      const results = await Promise.all(processing.map((id) => fetch(`${API}/clips/${id}`).then((r) => r.json()).catch(() => null)));
      if (results.some((r) => r && r.status !== "processing" && r.status !== "finishing")) void reload();
    }, 6000);
    return () => clearInterval(t);
  }, [processing, reload]);

  setFilePrefix(data.slug);
  const counts = data.assets.reduce<Record<string, number>>((c, a) => ((c[a.kind] = (c[a.kind] ?? 0) + 1), c), {});
  return (
    <div className="space-y-4" data-testid="marketing-studio">
      <SpendStrip spend={data.spend} />
      {!data.hasKey && <Note>There&apos;s no <code>GEMINI_API_KEY</code> on this server, so nothing can be generated here. Joining clips, GIFs, imports and the library still work.</Note>}
      <Seg
        label="Studio section"
        value={tab}
        onChange={setTab}
        options={[
          { value: "pictures", label: <>Pictures</> },
          { value: "edit", label: <>Edit</> },
          { value: "clips", label: <>Clips</> },
          { value: "video", label: <>Longer video</> },
          { value: "library", label: <>Library <span className="mono text-[11.5px] opacity-70">{data.assets.length}</span></> },
        ]}
      />
      {tab === "pictures" && <PicturesTab data={data} reload={reload} toClips={() => setTab("clips")} toEdit={toEdit} />}
      {tab === "edit" && <EditTab data={data} reload={reload} editId={editId} setEditId={setEditId} toClip={(id) => toClip(id)} />}
      {tab === "clips" && <ClipsTab data={data} reload={reload} pick={clipPick} toEdit={toEdit} />}
      {tab === "video" && <JoinTab data={data} reload={reload} />}
      {tab === "library" && <LibraryTab data={data} reload={reload} counts={counts} toEdit={toEdit} />}
    </div>
  );
}

/** The spend, as one line (the standard: one line, not three cards; on a phone it wraps under the tabs). */
function SpendStrip({ spend }: { spend: MarketingSpend }) {
  const month = new Date(spend.monthStart).toLocaleDateString("en-GB", { month: "long", timeZone: "UTC" });
  return (
    <p className="mh-line" data-testid="marketing-spend">
      <span>Marketing AI in {month} <b className="mh-num">{usd(spend.monthUsd)}</b></span>
      <span className="mh-sep" aria-hidden>·</span>
      <span>all time <b className="mh-num">{usd(spend.allTimeUsd)}</b> <span className="mh-muted">({spend.allTimeCalls} {spend.allTimeCalls === 1 ? "call" : "calls"})</span></span>
      <span className="mh-sep" aria-hidden>·</span>
      <span className="mh-muted">product AI in {month} <span className="mh-num">{usd(spend.monthProductUsd)}</span>, same key</span>
    </p>
  );
}

/**
 * Clickable ideas under a prompt box: the ready ones, then "Suggest …" asks the text model for fresh ones (recorded
 * as marketing spend; the cost of the batch shows beside the button). One click fills the box.
 */
function Ideas({ ready, kind, imageId, onPick, label, hasKey }: { ready: string[]; kind: "picture" | "motion"; imageId?: string; onPick: (s: string) => void; label: string; hasKey: boolean }) {
  const [fresh, setFresh] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const [spent, setSpent] = useState<{ last: number; total: number } | null>(null);
  const [picked, setPicked] = useState<string | null>(null);

  async function suggest() {
    setBusy(true);
    setErr(null);
    try {
      const r = await fetch(`${API}/ideas`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ kind, imageId, avoid: [...fresh, ...ready] }) });
      const j = await r.json();
      if (!r.ok) throw new Error(j.error || `HTTP ${r.status}`);
      setFresh(j.ideas);
      setSpent((s) => ({ last: j.costUsd ?? 0, total: (s?.total ?? 0) + (j.costUsd ?? 0) }));
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }

  const chip = (s: string, isFresh: boolean) => (
    <button key={s} type="button" onClick={() => { setPicked(s); onPick(s); }} title={s}
      className={cx("max-w-full rounded-full border px-3 py-1 text-left text-[12px] leading-snug hover:border-[var(--mh-accent)] hover:bg-[var(--mh-hover)]", isFresh ? "border-[var(--mh-accent)]/50" : "border-[var(--mh-border)]", picked === s && "border-[var(--mh-accent)] bg-[var(--mh-sel)]")}>
      <span className="line-clamp-2">{s}</span>
    </button>
  );

  return (
    <div className="space-y-2">
      <div className="flex flex-wrap items-center gap-2">
        <span className="text-[12px] text-[var(--mh-muted)]">{label}</span>
        <button type="button" className={cx(btn, "h-8 px-2.5 text-[12px] sm:h-7")} onClick={suggest} disabled={busy || !hasKey}>
          {busy ? <Spinner /> : }
          {kind === "motion" ? (fresh.length ? "More motion" : "Suggest motion") : fresh.length ? "More ideas" : "Suggest ideas"} · ~$0.01
        </button>
        {spent && <span className="mono text-[11.5px] text-[var(--mh-muted)]" title="Recorded as marketing spend">{unitUsd(spent.last)} this batch{spent.total !== spent.last ? ` · ${unitUsd(spent.total)} so far` : ""}</span>}
      </div>
      {err && <p className="text-[12px] text-[var(--mh-bad)]">{err}</p>}
      {fresh.length > 0 && <div className="flex flex-wrap gap-1.5">{fresh.map((s) => chip(s, true))}</div>}
      <div className="flex flex-wrap gap-1.5">{ready.map((s) => chip(s, false))}</div>
    </div>
  );
}

function PicturesTab({ data, reload, toClips, toEdit }: { data: StudioData; reload: () => Promise<void>; toClips: () => void; toEdit: (id: string) => void }) {
  const [prompt, setPrompt] = useState("");
  const [aspect, setAspect] = useState(data.aspects[0] ?? "16:9");
  const [model, setModel] = useState(data.defaultImageModel);
  const [count, setCount] = useState(1);
  const [size, setSize] = useState("");
  const [brandOn, setBrandOn] = useState(true);
  const [brand, setBrand] = useState(data.brandPreset);
  const [showBrand, setShowBrand] = useState(false);
  const [refKeys, setRefKeys] = useState<string[]>([]);
  const [ownRefs, setOwnRefs] = useState<File[]>([]);
  const [busy, setBusy] = useState<string | null>(null);
  const [err, setErr] = useState<string | null>(null);
  const importRef = useRef<HTMLInputElement>(null);
  const modelInfo = data.imageModels.find((m) => m.key === model);
  // Bigger pictures where the model makes them (2K / 4K, 8K on Nano Banana 3), each at Google's price.
  const sizeNow = modelInfo?.sizes.includes(size) ? size : modelInfo?.size ?? "";
  const each = (sizeNow && modelInfo?.sizePrices[sizeNow]) || modelInfo?.estimateUsd || 0;
  const images = data.assets.filter((a) => a.kind === "image").slice(0, 12);

  async function generate() {
    setBusy("Generating…");
    setErr(null);
    try {
      const { toBase64Ref } = await import("@/lib/marketing/media-browser");
      const refs = [
        ...(await Promise.all(data.brandReferences.filter((r) => refKeys.includes(r.key)).map((r) => toBase64Ref(r.path)))),
        ...(await Promise.all(ownRefs.map((f) => toBase64Ref(f)))),
      ];
      const r = await fetch(`${API}/images`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ prompt, aspect, model, count, size: sizeNow || undefined, brand: brandOn ? brand : "", refs }) });
      const j = await r.json();
      if (!r.ok) throw new Error(j.error || `HTTP ${r.status}`);
      if (j.errors?.length) setErr(j.errors.join(" · "));
      await reload();
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(null);
    }
  }

  async function importFiles(files: FileList | null) {
    if (!files?.length) return;
    setBusy("Importing…");
    setErr(null);
    try {
      const { uploadToLibrary } = await import("@/lib/marketing/media-browser");
      for (const f of Array.from(files)) {
        const dims = await new Promise<{ w: number; h: number }>((resolve) => {
          const img = new Image();
          img.onload = () => resolve({ w: img.naturalWidth, h: img.naturalHeight });
          img.onerror = () => resolve({ w: 16, h: 9 });
          img.src = URL.createObjectURL(f);
        });
        const shape = dims.h > dims.w ? "9:16" : dims.h === dims.w ? "1:1" : "16:9";
        await uploadToLibrary(f, { kind: "image", title: f.name.replace(/\.[a-z]+$/i, ""), aspect: shape, meta: { imported: true, width: dims.w, height: dims.h } });
      }
      await reload();
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(null);
      if (importRef.current) importRef.current.value = "";
    }
  }

  return (
    <div className="grid gap-4 lg:grid-cols-[minmax(0,1fr)_minmax(0,1.1fr)]">
      <Panel title="Make a picture" note={`Nano Banana on ${data.product}'s Gemini key, the brand built into the prompt.`}>
        <div className="space-y-4">
          <div className="flex flex-col gap-1.5">
            <label htmlFor="st-prompt" className="text-[13px] font-medium">What should the picture show?</label>
            <textarea id="st-prompt" value={prompt} onChange={(e) => setPrompt(e.target.value)} rows={4} className={field} placeholder="An estate agent with a couple at an empty plot near Évora at golden hour, showing them a tablet with a 3D house on that plot…" />
          </div>
          <Ideas ready={data.pictureIdeas} kind="picture" onPick={setPrompt} label="Ideas, click one to use it:" hasKey={data.hasKey} />
          <div className="flex flex-wrap items-center gap-2">
            <Seg label="Shape" options={data.aspects.map((a) => ({ value: a, label: a }))} value={aspect} onChange={setAspect} />
            <select aria-label="Model" value={model} onChange={(e) => setModel(e.target.value)} title={`Prices: ${data.pricesSource.url}, checked ${data.pricesSource.checked}`} className={select}>
              {data.imageModels.map((m) => (
                <option key={m.key} value={m.key}>{m.label}{m.key === data.defaultImageModel ? " (default)" : ""} · {unitUsd(m.estimateUsd)}/picture{m.size ? ` (${m.size})` : ""}</option>
              ))}
            </select>
            {!!modelInfo?.sizes.length && (
              <select aria-label="Size" value={sizeNow} onChange={(e) => setSize(e.target.value)} title="Bigger = sharper, for print and big screens" className={select}>
                {modelInfo.sizes.map((s) => <option key={s} value={s}>{s} · {unitUsd(modelInfo.sizePrices[s] ?? 0)}</option>)}
              </select>
            )}
            <select aria-label="How many" value={count} onChange={(e) => setCount(Number(e.target.value))} className={select}>
              {[1, 2, 3, 4].map((n) => <option key={n} value={n}>{n} picture{n > 1 ? "s" : ""}</option>)}
            </select>
          </div>
          <p className="text-[11.5px] text-[var(--mh-muted)]">Prices from <a href={data.pricesSource.url} target="_blank" rel="noopener noreferrer" className="underline">Google&apos;s pricing page</a>, checked {data.pricesSource.checked}.</p>
          <div className="space-y-2 rounded-lg border border-[var(--mh-border)] p-3">
            <div className="flex items-center justify-between gap-2">
              <label className="flex items-center gap-2 text-[13px] font-medium">
                <input type="checkbox" checked={brandOn} onChange={(e) => setBrandOn(e.target.checked)} className="accent-[var(--mh-accent)]" /> {data.product} brand built in
              </label>
              <button type="button" className="text-[12px] text-[var(--mh-link)] hover:underline" onClick={() => setShowBrand((v) => !v)}>{showBrand ? "Hide preset" : "Edit preset"}</button>
            </div>
            {showBrand && (
              <div className="space-y-1.5">
                <textarea aria-label="Brand preset" value={brand} onChange={(e) => setBrand(e.target.value)} rows={9} className={cx(field, "w-full text-[12px] sm:text-[12px]")} />
                <button type="button" className="text-[12px] text-[var(--mh-muted)] hover:text-[var(--mh-fg)]" onClick={() => setBrand(data.brandPreset)}>Reset to the default preset</button>
                <p className="text-[11.5px] text-[var(--mh-muted)]">From docs/MARKETING.md, app/globals.css and public/brand (lib/marketing/brand.ts).</p>
              </div>
            )}
            <div className="flex flex-wrap items-center gap-3 pt-1">
              {data.brandReferences.map((r) => (
                <label key={r.key} className="flex items-center gap-2 text-[12px]">
                  <input type="checkbox" className="accent-[var(--mh-accent)]" checked={refKeys.includes(r.key)} onChange={(e) => setRefKeys((k) => (e.target.checked ? [...k, r.key] : k.filter((x) => x !== r.key)))} />
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img src={r.path} alt="" className="h-6 max-w-[90px] rounded bg-white object-contain p-0.5" /> {r.label}
                </label>
              ))}
              <label className="flex cursor-pointer items-center gap-1.5 text-[12px] text-[var(--mh-link)] hover:underline">
                Add a reference
                <input type="file" accept="image/png,image/jpeg,image/webp" multiple className="hidden" onChange={(e) => setOwnRefs((r) => [...r, ...Array.from(e.target.files ?? [])].slice(0, 2))} />
              </label>
              {ownRefs.map((f, i) => (
                <Badge key={i}>{f.name} <button type="button" aria-label={`Remove ${f.name}`} onClick={() => setOwnRefs((r) => r.filter((_, j) => j !== i))}>×</button></Badge>
              ))}
            </div>
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <button type="button" className={btnPrimary} onClick={generate} disabled={!prompt.trim() || !!busy || !data.hasKey}>
              {busy === "Generating…" ? <Spinner /> : }
              Generate · ~{usd(each * count)}
            </button>
            <button type="button" className={btn} onClick={() => importRef.current?.click()} disabled={!!busy}>
              Import pictures
            </button>
            <input ref={importRef} type="file" accept="image/png,image/jpeg,image/webp" multiple className="hidden" onChange={(e) => importFiles(e.target.files)} />
            {busy && <span className="text-[13px] text-[var(--mh-muted)]" role="status">{busy}</span>}
          </div>
          {err && <Note tone="bad">{err}</Note>}
        </div>
      </Panel>

      <Panel title="Latest pictures" note={`Downloads carry “${data.indicativeLabel}” unless you pick the plain file.`}>
        {!images.length && <p className="text-[13px] text-[var(--mh-muted)]">Nothing yet. Generate or import a picture.</p>}
        <div className="grid grid-cols-2 gap-2">
          {images.map((a) => (
            <figure key={a.id} className="overflow-hidden rounded-lg border border-[var(--mh-border)]">
              <Preview a={a} className="aspect-video w-full" />
              <figcaption className="flex items-center justify-between gap-2 p-2 text-[12px]">
                <span className="truncate" title={a.prompt ?? a.title ?? ""}>{a.title}</span>
                <span className="flex shrink-0 items-center gap-2">
                  <span className="mono text-[var(--mh-muted)]">{usd(a.cost_usd, 3)}</span>
                  {a.status === "ready" && <button type="button" onClick={() => toEdit(a.id)} className="text-[var(--mh-muted)] hover:text-[var(--mh-fg)]" aria-label={`Edit ${a.title ?? "picture"}`} title="Edit"></button>}
                  <DownloadLink a={a} label={data.indicativeLabel} className="text-[var(--mh-muted)] hover:text-[var(--mh-fg)]">↓</DownloadLink>
                </span>
              </figcaption>
            </figure>
          ))}
        </div>
        {!!images.length && <button type="button" className={cx(btn, "mt-3")} onClick={toClips}>Turn pictures into clips</button>}
      </Panel>
    </div>
  );
}

function ClipsTab({ data, reload, pick, toEdit }: { data: StudioData; reload: () => Promise<void>; pick: ClipPick | null; toEdit: (id: string) => void }) {
  const images = data.assets.filter((a) => a.kind === "image" && a.status === "ready");
  const clips = data.assets.filter((a) => a.kind === "clip");
  const m = data.clipModel;
  const [picked, setPicked] = useState<string[]>([]);
  const [seconds, setSeconds] = useState(data.defaultClipSeconds);
  const [resolution, setResolution] = useState<"720p" | "1080p">("720p");
  const [prompt, setPrompt] = useState(data.motionPrompt);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const [gifBusy, setGifBusy] = useState<Record<string, string>>({});
  const [endImageId, setEndImageId] = useState("");
  const [toolsId, setToolsId] = useState<string | null>(null);
  const formRef = useRef<HTMLDivElement>(null);
  const rawSecs = Math.min(m.seconds.max, Math.max(m.seconds.min, Math.round(seconds) || data.defaultClipSeconds));
  // Ending on a second picture: Omni does 3–10 s.
  const secs = endImageId ? Math.min(data.omniLimits.endFrameMaxSeconds, rawSecs) : rawSecs;
  const toolsClip = clips.find((c) => c.id === toolsId && c.status === "ready");

  // Another tab (or "New motion" / "Clip from it") asked for a picture: pick it and bring the form into view.
  const [seenPick, setSeenPick] = useState<number | undefined>(undefined);
  if (pick && pick.n !== seenPick) {
    setSeenPick(pick.n);
    setPicked([pick.imageId]);
    if (pick.prompt) setPrompt(pick.prompt);
  }
  const pickN = pick?.n;
  useEffect(() => { if (pickN) formRef.current?.scrollIntoView({ behavior: "smooth", block: "start" }); }, [pickN]);
  const redoMotion = (imageId: string, p: string) => {
    setPicked([imageId]);
    setPrompt(p);
    setToolsId(null);
    formRef.current?.scrollIntoView({ behavior: "smooth", block: "start" });
  };
  const each = m.usdPerSecond[resolution] * secs;

  async function start() {
    setBusy(true);
    setErr(null);
    try {
      for (const imageId of picked) {
        const r = await fetch(`${API}/clips`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ imageId, endImageId: endImageId || undefined, seconds: secs, resolution, prompt }) });
        const j = await r.json();
        if (!r.ok) throw new Error(j.error || `HTTP ${r.status}`);
      }
      setPicked([]);
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      await reload();
      setBusy(false);
    }
  }

  async function makeGif(a: Asset) {
    const blob = blobCache.get(a.id);
    if (!blob) return;
    setGifBusy((g) => ({ ...g, [a.id]: "0%" }));
    try {
      const { clipToGif, uploadToLibrary } = await import("@/lib/marketing/media-browser");
      const gif = await clipToGif(await blob, { width: a.aspect === "9:16" ? 360 : 480, fps: 12, label: data.indicativeLabel, onProgress: (d, t) => setGifBusy((g) => ({ ...g, [a.id]: `${Math.round((d / t) * 100)}%` })) });
      await uploadToLibrary(gif, { kind: "gif", title: a.title ?? "clip", sourceIds: [a.id], seconds: a.seconds ?? undefined, aspect: a.aspect ?? undefined, meta: { fps: 12, label: data.indicativeLabel } });
      await reload();
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setGifBusy((g) => { const n = { ...g }; delete n[a.id]; return n; });
    }
  }

  return (
    <div className="space-y-4">
      <div ref={formRef} className="scroll-mt-4 space-y-4">
      <Panel title="1. Pick pictures" right={<span className="mono text-[12px] text-[var(--mh-muted)]">{picked.length} picked</span>}>
        {!images.length && <p className="text-[13px] text-[var(--mh-muted)]">No pictures yet. Make or import some under Pictures.</p>}
        <div className="grid grid-cols-3 gap-2 sm:grid-cols-4 lg:grid-cols-6">
          {images.map((a) => {
            const on = picked.includes(a.id);
            return (
              <button key={a.id} type="button" aria-pressed={on} onClick={() => setPicked((p) => (on ? p.filter((x) => x !== a.id) : [...p, a.id]))} className={cx("relative overflow-hidden rounded-md border-2", on ? "border-[var(--mh-accent)]" : "border-transparent hover:border-[var(--mh-border-2)]")} title={a.title ?? ""}>
                <Preview a={a} className="aspect-video w-full" />
                {on && <span className="absolute right-1 top-1 rounded-full bg-[var(--mh-accent)] px-1.5 text-[10px] font-semibold text-white">{picked.indexOf(a.id) + 1}</span>}
              </button>
            );
          })}
        </div>
      </Panel>
      <Panel title="2. How it moves" note={`${m.label}: ${m.note}`}>
        <div className="space-y-3">
          <div className="flex flex-wrap items-center gap-3">
            <label className="flex items-center gap-2 text-[13px]">
              Length
              <input type="number" min={m.seconds.min} max={m.seconds.max} step={1} value={seconds} onChange={(e) => setSeconds(Number(e.target.value))} className={cx(field, "h-9 w-20 py-1 sm:h-8")} />s
            </label>
            <Seg label="Resolution" options={[{ value: "720p", label: `720p · ${unitUsd(m.usdPerSecond["720p"])}/s` }, { value: "1080p", label: `1080p · ${unitUsd(m.usdPerSecond["1080p"])}/s` }]} value={resolution} onChange={(v) => setResolution(v as "720p" | "1080p")} />
            <select aria-label="End on a picture" value={endImageId} onChange={(e) => setEndImageId(e.target.value)} title={`Omni moves from the picked picture to this one (3–${data.omniLimits.endFrameMaxSeconds} s)`} className={cx(select, "max-w-[18rem]")}>
              <option value="">Ends wherever the motion goes</option>
              {images.map((a) => <option key={a.id} value={a.id}>Ends on: {a.title ?? a.id.slice(0, 8)}</option>)}
            </select>
          </div>
          <textarea aria-label="Motion prompt" value={prompt} onChange={(e) => setPrompt(e.target.value)} rows={3} className={cx(field, "w-full")} />
          <Ideas ready={data.motionIdeas} kind="motion" imageId={picked[0]} onPick={setPrompt} label={picked.length ? "Motion ideas (Suggest motion looks at picture 1):" : "Motion ideas, click one to use it:"} hasKey={data.hasKey} />
          <div className="flex flex-wrap items-center gap-3">
            <button type="button" className={btnPrimary} onClick={start} disabled={!picked.length || busy || !data.hasKey}>
              {busy ? <Spinner /> : }
              Make {picked.length || ""} clip{picked.length === 1 ? "" : "s"} · ~{usd(each * Math.max(1, picked.length))}
            </button>
            <span className="text-[12px] text-[var(--mh-muted)]">{secs}s each, {usd(each)} a clip.{endImageId ? " Starts on the picked picture, ends on the chosen one." : ""} Takes a minute or two.</span>
          </div>
          {err && <Note tone="bad">{err}</Note>}
        </div>
      </Panel>
      </div>
      {toolsClip && <ClipTools key={toolsClip.id} clip={toolsClip} data={data} reload={reload} onClose={() => setToolsId(null)} redoMotion={redoMotion} toEdit={toEdit} />}
      <Panel title="Clips">
        {!clips.length && <p className="text-[13px] text-[var(--mh-muted)]">No clips yet.</p>}
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
          {clips.map((a) => {
            const gif = data.assets.find((g) => g.kind === "gif" && g.source_ids.includes(a.id));
            return (
              <div key={a.id} className="overflow-hidden rounded-lg border border-[var(--mh-border)]">
                <Preview a={a} className={cx("w-full", a.aspect === "9:16" ? "aspect-[9/16] max-h-80" : "aspect-video")} />
                <div className="space-y-2 p-3 text-[12px]">
                  <div className="flex items-center justify-between gap-2">
                    <span className="truncate font-medium">{a.title}</span>
                    {typeof a.meta?.mode === "string" && <Badge>{CLIP_MODE[a.meta.mode] ?? a.meta.mode}</Badge>}
                    {a.status === "ready" ? <Badge tone="ok">{Math.round(Number(a.seconds) * 10) / 10}s · {usd(a.cost_usd)}</Badge> : a.status === "failed" ? <Badge tone="bad">Failed</Badge> : <Badge tone="warn">Making…</Badge>}
                  </div>
                  <p className="text-[var(--mh-muted)]">{m.label}{a.meta?.resolution ? ` · ${String(a.meta.resolution)}` : ""}{a.meta?.render_ms ? ` · ${Math.round(Number(a.meta.render_ms) / 1000)}s to make` : ""}</p>
                  {a.error && <p className="text-[var(--mh-bad)]">{a.error}</p>}
                  {a.status === "ready" && (
                    <div className="flex flex-wrap gap-2">
                      <button type="button" className={cx(btn, toolsId === a.id && "border-[var(--mh-fg)]")} aria-pressed={toolsId === a.id} onClick={() => setToolsId(a.id)}>Trim · extend · change</button>
                      <DownloadLink a={a} className={btn}>↓MP4</DownloadLink>
                      {gif ? (
                        <DownloadLink a={gif} className={btn}>↓GIF</DownloadLink>
                      ) : (
                        <button type="button" className={btn} onClick={() => makeGif(a)} disabled={!!gifBusy[a.id]}>
                          {gifBusy[a.id] ? <><Spinner />GIF {gifBusy[a.id]}</> : "Make GIF (free)"}
                        </button>
                      )}
                    </div>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      </Panel>
    </div>
  );
}

function JoinTab({ data, reload }: { data: StudioData; reload: () => Promise<void> }) {
  const clips = data.assets.filter((a) => a.kind === "clip" && a.status === "ready");
  const videos = data.assets.filter((a) => a.kind === "video");
  const [seq, setSeq] = useState<{ id: string; caption: string }[]>([]);
  const [endCard, setEndCard] = useState(true);
  const [endLine, setEndLine] = useState("See what can be built, before anyone buys.");
  const [labelOn, setLabelOn] = useState(true);
  const [title, setTitle] = useState("");
  const [progress, setProgress] = useState<string | null>(null);
  const [err, setErr] = useState<string | null>(null);
  const byId = new Map(clips.map((c) => [c.id, c]));
  const aspect = byId.get(seq[0]?.id ?? "")?.aspect ?? "16:9";
  const move = (i: number, d: number) => setSeq((s) => { const n = [...s]; const [x] = n.splice(i, 1); n.splice(Math.max(0, Math.min(n.length, i + d)), 0, x); return n; });

  async function join() {
    setErr(null);
    setProgress("Starting…");
    try {
      const { joinClips, uploadToLibrary } = await import("@/lib/marketing/media-browser");
      const parts = await Promise.all(seq.map(async (s) => {
        const p = blobCache.get(s.id);
        if (!p) throw new Error("A clip hasn't loaded yet. Wait a moment and try again.");
        return { url: await p, caption: s.caption };
      }));
      const { blob, seconds } = await joinClips(parts, { aspect, label: labelOn ? data.indicativeLabel : null, colors: { ground: data.endCard.ground, ink: data.endCard.ink }, endCard: endCard ? { logoUrl: data.brandReferences.find((r) => r.key === "logo")?.path ?? "", line: endLine, ...data.endCard } : null, onProgress: (d, t, stage) => setProgress(`${stage} · ${Math.round((d / Math.max(1, t)) * 100)}%`) });
      setProgress("Saving to the library…");
      await uploadToLibrary(blob, { kind: "video", title: title.trim() || `${seq.length} clips joined`, sourceIds: seq.map((s) => s.id), seconds, aspect, meta: { captions: seq.map((s) => s.caption), end_card: endCard ? endLine : null, label: labelOn ? data.indicativeLabel : null } });
      setSeq([]);
      await reload();
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setProgress(null);
    }
  }

  return (
    <div className="space-y-4">
      <div className="grid gap-4 lg:grid-cols-2">
        <Panel title="Clips · click to add">
          {!clips.length && <p className="text-[13px] text-[var(--mh-muted)]">No ready clips yet. Make some under Clips.</p>}
          <div className="grid grid-cols-2 gap-2 sm:grid-cols-3">
            {clips.map((a) => (
              <button key={a.id} type="button" onClick={() => setSeq((s) => [...s, { id: a.id, caption: "" }])} className="overflow-hidden rounded-md border border-[var(--mh-border)] text-left hover:border-[var(--mh-accent)]" title="Add to the video">
                <Preview a={a} className="aspect-video w-full" />
                <span className="block truncate px-2 py-1 text-[12px]">{a.title}</span>
              </button>
            ))}
          </div>
        </Panel>
        <Panel title="Order and captions" note="No AI cost: made in this browser.">
          <div className="space-y-3">
            {!seq.length && <p className="text-[13px] text-[var(--mh-muted)]">Add clips from the left. They play top to bottom.</p>}
            <ol className="space-y-2">
              {seq.map((s, i) => {
                const a = byId.get(s.id);
                if (!a) return null;
                return (
                  <li key={`${s.id}-${i}`} className="flex items-center gap-2 rounded-md border border-[var(--mh-border)] p-2">
                    <span className="mono w-5 text-center text-[12px] font-semibold text-[var(--mh-muted)]">{i + 1}</span>
                    <Preview a={a} className="h-10 w-16 shrink-0 rounded" />
                    <input aria-label={`Caption for clip ${i + 1}`} value={s.caption} onChange={(e) => setSeq((q) => q.map((x, j) => (j === i ? { ...x, caption: e.target.value } : x)))} placeholder="Caption (optional)" className={cx(field, "h-9 flex-1 py-1 sm:h-8")} />
                    <button type="button" onClick={() => move(i, -1)} disabled={i === 0} className="p-1 text-[var(--mh-muted)] disabled:opacity-30" aria-label="Move up">↑</button>
                    <button type="button" onClick={() => move(i, 1)} disabled={i === seq.length - 1} className="p-1 text-[var(--mh-muted)] disabled:opacity-30" aria-label="Move down">↓</button>
                    <button type="button" onClick={() => setSeq((q) => q.filter((_, j) => j !== i))} className="p-1 text-[var(--mh-muted)] hover:text-[var(--mh-bad)]" aria-label="Remove">×</button>
                  </li>
                );
              })}
            </ol>
            <label className="flex items-center gap-2 text-[13px]">
              <input type="checkbox" className="accent-[var(--mh-accent)]" checked={labelOn} onChange={(e) => setLabelOn(e.target.checked)} /> “{data.indicativeLabel}” in the corner
            </label>
            <label className="flex items-center gap-2 text-[13px]">
              <input type="checkbox" className="accent-[var(--mh-accent)]" checked={endCard} onChange={(e) => setEndCard(e.target.checked)} /> End card with the {data.product} logo
            </label>
            {endCard && <input aria-label="Line under the logo" value={endLine} onChange={(e) => setEndLine(e.target.value)} placeholder="Line under the logo" className={cx(field, "w-full")} />}
            <input aria-label="Title for the library" value={title} onChange={(e) => setTitle(e.target.value)} placeholder="Title for the library" className={cx(field, "w-full")} />
            <div className="flex flex-wrap items-center gap-3">
              <button type="button" className={btnPrimary} onClick={join} disabled={!seq.length || !!progress}>
                {progress ? <Spinner /> : }Join into one MP4 · no AI cost
              </button>
              {progress && <span className="text-[12px] text-[var(--mh-muted)]" role="status">{progress}</span>}
            </div>
            <p className="text-[12px] text-[var(--mh-muted)]">No sound track (add music in your editor). Fades between clips, {aspect}.</p>
            {err && <Note tone="bad">{err}</Note>}
          </div>
        </Panel>
      </div>
      {!!videos.length && (
        <Panel title="Longer videos">
          <div className="grid gap-3 sm:grid-cols-2">
            {videos.map((a) => (
              <div key={a.id} className="overflow-hidden rounded-lg border border-[var(--mh-border)]">
                <Preview a={a} className="aspect-video w-full" controls />
                <div className="flex items-center justify-between gap-2 p-3 text-[12px]">
                  <span className="truncate font-medium">{a.title}</span>
                  <span className="flex items-center gap-2">
                    <Badge>{a.seconds ? `${Math.round(Number(a.seconds))}s · ` : ""}{a.source_ids.length} clips</Badge>
                    <DownloadLink a={a} className={btn}>↓MP4</DownloadLink>
                  </span>
                </div>
              </div>
            ))}
          </div>
        </Panel>
      )}
    </div>
  );
}

function LibraryTab({ data, reload, counts, toEdit }: { data: StudioData; reload: () => Promise<void>; counts: Record<string, number>; toEdit: (id: string) => void }) {
  const [kind, setKind] = useState("all");
  const items = data.assets.filter((a) => kind === "all" || a.kind === kind);
  async function remove(a: Asset) {
    if (!confirm(`Remove “${a.title ?? KIND_LABEL[a.kind]}” from the library?`)) return;
    await fetch(`${API}/assets/${a.id}`, { method: "DELETE" });
    await reload();
  }
  return (
    <div className="space-y-3">
      <Seg label="Library filter" value={kind} onChange={setKind} options={[{ value: "all", label: `All ${data.assets.length}` }, ...(["image", "clip", "gif", "video"] as const).map((k) => ({ value: k, label: `${KIND_LABEL[k]}s ${counts[k] ?? 0}` }))]} />
      {!items.length && <p className="text-[13px] text-[var(--mh-muted)]">Nothing here yet.</p>}
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4" data-testid="marketing-library">
        {items.map((a) => (
          <div key={a.id} className="overflow-hidden rounded-lg border border-[var(--mh-border)] bg-[var(--mh-panel)]">
            <Preview a={a} className="aspect-video w-full" />
            <div className="space-y-1 p-2.5 text-[12px]">
              <div className="flex items-center justify-between gap-2">
                <StatusBadge a={a} />
                <span className="mono text-[var(--mh-muted)]">{usd(a.cost_usd, a.kind === "image" ? 3 : 2)}</span>
              </div>
              <p className="truncate font-medium" title={a.prompt ?? a.title ?? ""}>{a.title ?? "—"}</p>
              <p className="text-[var(--mh-muted)]">{when(a.created_at)} · {a.model}{a.bytes ? ` · ${(a.bytes / 1e6).toFixed(1)} MB` : ""}</p>
              <div className="flex items-center gap-3 pt-1">
                <DownloadLink a={a} label={data.indicativeLabel} className="flex items-center gap-1 text-[var(--mh-link)] hover:underline">↓Download</DownloadLink>
                {a.kind === "image" && <DownloadLink a={a} className="text-[var(--mh-muted)] hover:underline">plain</DownloadLink>}
                {a.kind === "image" && a.status === "ready" && <button type="button" onClick={() => toEdit(a.id)} className="flex items-center gap-1 text-[var(--mh-link)] hover:underline">Edit</button>}
                <button type="button" onClick={() => remove(a)} className="ml-auto p-1 text-[var(--mh-muted)] hover:text-[var(--mh-bad)]" aria-label={`Remove ${a.title ?? KIND_LABEL[a.kind]}`}>Delete</button>
              </div>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}
