"use client";

/**
 * Marketing hub (jarvis-kit templates/marketing-hub) → Studio's editing (from Emily's studio-edit.tsx, PR #601):
 *  - the Edit tab: select and edit a picture (paint or box the part to change, say what it becomes), references
 *    (combine pictures, keep the same person or product), new shape, upscale, cut-out, with versions and Undo / Redo;
 *  - the clip tools under the Clips grid: trim and save a frame (in this browser, no AI cost), extend or change a clip
 *    Omni made, or new motion from the same picture.
 * Server side: POST /api/admin/marketing/studio/edits (lib/marketing/edit.ts) and POST …/studio/clips (mode extend /
 * edit). Every AI call is logged with purpose = marketing.
 */
import { useEffect, useMemo, useRef, useState } from "react";
import type { Asset } from "@/lib/marketing/studio";
import { Badge, Note, Panel, Spinner, cx } from "./ui";
import { API, CHECKER, DownloadLink, Preview, Seg, btn, btnPrimary, field, select, unitUsd, usd, useBlobUrl, type EditOpInfo, type StudioData } from "./studio-parts";

type Op = EditOpInfo["op"];
type Tool = "brush" | "box" | "erase";
/** The painted part, shown over the picture (a clear blue that reads on any photograph). */
const PAINT = "#2F6BFF";

/** Ready-made changes; one click fills the box. The mark one also ticks the mark as a reference. */
const changeIdeas = (product: string) => [
  "Remove the person",
  `Put the ${product} mark on the screen, small, bottom right`,
  "Add a short headline in clean sans-serif, top left, perfectly legible",
  "Restyle it as a warm 35mm film photograph",
  "Make it golden hour, long soft shadows",
  "Same person, same clothes, now in a different setting that fits the brand",
  "Put the object from the reference picture into this scene, same light and shadows",
];

/** A picture's versions: the original, then every edit made from it (or from its edits), oldest first. */
export function versionsOf(images: Asset[], current: Asset | undefined): Asset[] {
  if (!current) return [];
  const rootId = editOf(current)?.root_id ?? current.id;
  const root = images.find((a) => a.id === rootId);
  const edits = images.filter((a) => editOf(a)?.root_id === rootId).sort((a, b) => a.created_at.localeCompare(b.created_at));
  return [...(root ? [root] : []), ...edits];
}

type EditMeta = { op: Op; parent_id: string; root_id: string; prompt?: string; masked?: boolean; size?: string; aspect?: string | null; transparent?: boolean };
const editOf = (a: Asset | undefined) => (a?.meta?.edit ?? null) as EditMeta | null;

export function EditTab({ data, reload, editId, setEditId, toClip }: { data: StudioData; reload: () => Promise<void>; editId: string | null; setEditId: (id: string | null) => void; toClip: (id: string) => void }) {
  const images = useMemo(() => data.assets.filter((a) => a.kind === "image" && a.status === "ready"), [data.assets]);
  const current = images.find((a) => a.id === editId);
  const currentUrl = useBlobUrl(current);
  const versions = versionsOf(images, current);
  const [redo, setRedo] = useState<string[]>([]);

  const [op, setOp] = useState<Op>("edit");
  const opInfo = data.editOps.find((o) => o.op === op)!;
  const [prompt, setPrompt] = useState("");
  const [model, setModel] = useState("nb3");
  const [size, setSize] = useState("1K");
  const [aspect, setAspect] = useState("9:16");
  const [refIds, setRefIds] = useState<string[]>([]);
  const [brandKeys, setBrandKeys] = useState<string[]>([]);
  const [pickRefs, setPickRefs] = useState(false);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const [last, setLast] = useState<number | null>(null);

  // The mask painter: a canvas the picture's size over the picture.
  const imgRef = useRef<HTMLImageElement>(null);
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const [natural, setNatural] = useState<{ w: number; h: number } | null>(null);
  const [tool, setTool] = useState<Tool>("brush");
  const [brush, setBrush] = useState(6);
  const [painted, setPainted] = useState(false);
  const drag = useRef<{ x: number; y: number; snapshot: ImageData | null } | null>(null);

  const masked = op === "edit" && painted;
  const modelKey = masked || op !== "edit" ? "nb3" : model;
  const m = opInfo.models.find((x) => x.key === modelKey) ?? opInfo.models[0];
  const sz = opInfo.sizes.includes(size) ? size : opInfo.sizes[0];
  const extraImages = (masked ? 1 : 0) + (op === "edit" ? refIds.length + brandKeys.length : 0);
  const estimate = (m?.prices[sz] ?? 0) + extraImages * (m?.perImageInUsd ?? 0);
  const tooMany = 1 + extraImages > data.maxEditImages;
  const eightKOk = !natural || Math.max(natural.w, natural.h) >= 2048;

  function onImgLoad() {
    const img = imgRef.current, c = canvasRef.current;
    if (!img || !c) return;
    // A new current picture: the canvas resizes to it (which also wipes the old mask) and the size follows it.
    setNatural({ w: img.naturalWidth, h: img.naturalHeight });
    setPainted(false);
    c.width = img.naturalWidth;
    c.height = img.naturalHeight;
    setSize(Math.max(img.naturalWidth, img.naturalHeight) > 1600 ? "2K" : "1K");
  }

  const point = (e: React.PointerEvent) => {
    const c = canvasRef.current!;
    const r = c.getBoundingClientRect();
    return { x: ((e.clientX - r.left) / r.width) * c.width, y: ((e.clientY - r.top) / r.height) * c.height };
  };
  const radius = () => ((canvasRef.current?.width ?? 1000) * brush) / 200;
  function dab(x: number, y: number, from?: { x: number; y: number }) {
    const ctx = canvasRef.current!.getContext("2d")!;
    ctx.globalCompositeOperation = tool === "erase" ? "destination-out" : "source-over";
    ctx.strokeStyle = ctx.fillStyle = PAINT;
    ctx.lineCap = "round";
    ctx.lineWidth = radius() * 2;
    ctx.beginPath();
    if (from) { ctx.moveTo(from.x, from.y); ctx.lineTo(x, y); ctx.stroke(); }
    else { ctx.arc(x, y, radius(), 0, Math.PI * 2); ctx.fill(); }
  }
  function onDown(e: React.PointerEvent) {
    if (op !== "edit" || !natural) return;
    (e.target as Element).setPointerCapture(e.pointerId);
    const p = point(e);
    const ctx = canvasRef.current!.getContext("2d")!;
    drag.current = { ...p, snapshot: tool === "box" ? ctx.getImageData(0, 0, canvasRef.current!.width, canvasRef.current!.height) : null };
    if (tool !== "box") dab(p.x, p.y);
    if (tool !== "erase") setPainted(true);
  }
  function onMove(e: React.PointerEvent) {
    const d = drag.current;
    if (!d) return;
    const p = point(e);
    if (tool === "box") {
      const ctx = canvasRef.current!.getContext("2d")!;
      if (d.snapshot) ctx.putImageData(d.snapshot, 0, 0);
      ctx.globalCompositeOperation = "source-over";
      ctx.fillStyle = PAINT;
      ctx.fillRect(Math.min(d.x, p.x), Math.min(d.y, p.y), Math.abs(p.x - d.x), Math.abs(p.y - d.y));
      return;
    }
    dab(p.x, p.y, d);
    drag.current = { ...p, snapshot: null };
  }
  function onUp() {
    drag.current = null;
    if (tool === "erase") setPainted(hasPaint());
  }
  function hasPaint() {
    const c = canvasRef.current;
    if (!c || !c.width) return false;
    const px = c.getContext("2d")!.getImageData(0, 0, c.width, c.height).data;
    for (let i = 3; i < px.length; i += 16) if (px[i] > 0) return true;
    return false;
  }
  function clearMask() {
    const c = canvasRef.current;
    if (c) c.getContext("2d")!.clearRect(0, 0, c.width, c.height);
    setPainted(false);
  }
  /** The mask Google wants: the picture's size, white where painted, black elsewhere (PNG, base64). */
  async function maskPng(): Promise<string> {
    const c = canvasRef.current!;
    const out = document.createElement("canvas");
    out.width = c.width;
    out.height = c.height;
    const ctx = out.getContext("2d")!;
    const src = c.getContext("2d")!.getImageData(0, 0, c.width, c.height);
    const dst = ctx.createImageData(c.width, c.height);
    for (let i = 0; i < src.data.length; i += 4) {
      const v = src.data[i + 3] > 0 ? 255 : 0;
      dst.data[i] = dst.data[i + 1] = dst.data[i + 2] = v;
      dst.data[i + 3] = 255;
    }
    ctx.putImageData(dst, 0, 0);
    const blob = await new Promise<Blob>((res, rej) => out.toBlob((b) => (b ? res(b) : rej(new Error("No mask"))), "image/png"));
    const { toBase64Ref } = await import("@/lib/marketing/media-browser");
    return (await toBase64Ref(blob)).data;
  }

  async function apply() {
    if (!current) return;
    setBusy(true);
    setErr(null);
    try {
      const { toBase64Ref } = await import("@/lib/marketing/media-browser");
      const refs = op === "edit" ? await Promise.all(data.brandReferences.filter((r) => brandKeys.includes(r.key)).map((r) => toBase64Ref(r.path))) : [];
      const body = {
        sourceId: current.id,
        op,
        prompt,
        model: modelKey,
        size: op === "upscale" && sz === "8K" && !eightKOk ? "4K" : sz,
        aspect,
        refIds: op === "edit" ? refIds : [],
        refs,
        mask: masked ? await maskPng() : null,
      };
      const r = await fetch(`${API}/edits`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
      const j = await r.json();
      if (!r.ok) throw new Error(j.error || `HTTP ${r.status}`);
      setLast(j.costUsd ?? null);
      await reload();
      setRedo([]);
      if (j.ids?.[0]) setEditId(j.ids[0]);
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }

  const parentId = editOf(current)?.parent_id;
  const undo = () => { if (current && parentId) { setRedo((r) => [current.id, ...r]); setEditId(parentId); } };
  const redoOne = () => { const [next, ...rest] = redo; if (next) { setRedo(rest); setEditId(next); } };

  if (!current) {
    const originals = images.filter((a) => !editOf(a));
    return (
      <Panel title="Pick a picture to edit" note="Paint over what to change and say what it should become, give it a new shape, upscale it or cut the subject out. Every edit is a new version; the original stays." testId="edit-pick">
        {!images.length && <p className="text-[13px] text-[var(--mh-muted)]">No pictures yet. Make or import some under Pictures.</p>}
        <div className="grid grid-cols-2 gap-2 sm:grid-cols-4 lg:grid-cols-6">
          {originals.map((a) => {
            const n = images.filter((x) => editOf(x)?.root_id === a.id).length;
            return (
              <button key={a.id} type="button" onClick={() => setEditId(a.id)} className="overflow-hidden rounded-md border-2 border-transparent text-left hover:border-[var(--mh-accent)]" title={a.title ?? ""}>
                <Preview a={a} className="aspect-video w-full" />
                <span className="block truncate px-1.5 py-1 text-[11.5px]">{a.title}{n ? ` · ${n} edit${n === 1 ? "" : "s"}` : ""}</span>
              </button>
            );
          })}
        </div>
      </Panel>
    );
  }

  const opLabel = (a: Asset) => {
    const e = editOf(a);
    if (!e) return "Original";
    return ({ edit: e.masked ? "Painted edit" : "Change", outpaint: `New shape ${e.aspect ?? ""}`, upscale: `Upscale ${e.size ?? ""}`, cutout: "Cut out" } as Record<string, string>)[e.op] ?? "Edit";
  };
  const transparent = !!editOf(current)?.transparent;

  return (
    <div className="space-y-4" data-testid="edit-tab">
      {/* Versions: original → edit 1 → edit 2 …; Undo / Redo walk the line. */}
      <Panel testId="edit-versions">
        <div className="flex flex-wrap items-center gap-2">
          <button type="button" className={btn} onClick={undo} disabled={!parentId || busy} title="Back to the version this one was made from">↶Undo</button>
          <button type="button" className={btn} onClick={redoOne} disabled={!redo.length || busy}>↷Redo</button>
          <span className="text-[12px] text-[var(--mh-muted)]">{versions.length} version{versions.length === 1 ? "" : "s"}. Nothing is overwritten.</span>
          <button type="button" className={cx(btn, "ml-auto")} onClick={() => setEditId(null)}>Another picture</button>
        </div>
        <div className="mt-3 flex gap-2 overflow-x-auto pb-1">
          {versions.map((a, i) => (
            <button key={a.id} type="button" aria-pressed={a.id === current.id} onClick={() => { setRedo([]); setEditId(a.id); }} className={cx("w-32 shrink-0 overflow-hidden rounded-md border-2 text-left", a.id === current.id ? "border-[var(--mh-accent)]" : "border-transparent hover:border-[var(--mh-border-2)]")}>
              <Preview a={a} className="aspect-video w-full" />
              <span className="block truncate px-1.5 pt-1 text-[11.5px] font-medium">{i === 0 ? "Original" : `Edit ${i}`}</span>
              <span className="block truncate px-1.5 pb-1 text-[11px] text-[var(--mh-muted)]" title={editOf(a)?.prompt || ""}>{opLabel(a)}{editOf(a) ? ` · ${usd(a.cost_usd, 3)}` : ""}</span>
            </button>
          ))}
        </div>
      </Panel>

      <div className="grid gap-4 lg:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)]">
        <section className="min-w-0 space-y-2">
          <div className="relative overflow-hidden rounded-lg border border-[var(--mh-border)] bg-[var(--mh-panel-2)]" style={transparent ? CHECKER : undefined}>
            {currentUrl ? (
              // eslint-disable-next-line @next/next/no-img-element -- a private library file, shown from a blob: URL
              <img ref={imgRef} src={currentUrl} alt={current.title ?? ""} onLoad={onImgLoad} className="block w-full select-none" draggable={false} />
            ) : (
              <div className="flex aspect-video items-center justify-center"><Spinner /></div>
            )}
            <canvas
              ref={canvasRef}
              data-testid="mask-canvas"
              aria-label="Paint over the part to change"
              onPointerDown={onDown}
              onPointerMove={onMove}
              onPointerUp={onUp}
              onPointerCancel={onUp}
              className={cx("absolute inset-0 h-full w-full touch-none opacity-50", op === "edit" ? "cursor-crosshair" : "pointer-events-none opacity-0")}
            />
            {busy && <div className="absolute inset-0 flex items-center justify-center bg-black/30 text-[13px] text-white" role="status"><Spinner />Editing…</div>}
          </div>
          {op === "edit" && (
            <div className="flex flex-wrap items-center gap-2 text-[12px]">
              <Seg label="Paint tool" options={[{ value: "brush", label: <>Brush</> }, { value: "box", label: <>Box</> }, { value: "erase", label: <>Eraser</> }]} value={tool} onChange={(v) => setTool(v as Tool)} />
              {tool !== "box" && <input type="range" min={1} max={20} value={brush} onChange={(e) => setBrush(Number(e.target.value))} className="w-24 accent-[var(--mh-accent)]" aria-label="Brush size" />}
              <button type="button" className={cx(btn, "h-8 sm:h-7")} onClick={clearMask} disabled={!painted}>×Clear</button>
              <span className="text-[var(--mh-muted)]">{painted ? "Only the blue part will change (Nano Banana 3)." : "Paint or box what to change. Nothing painted: the model decides."}</span>
            </div>
          )}
          <div className="flex flex-wrap items-center gap-2 text-[12px] text-[var(--mh-muted)]">
            <span>{natural ? `${natural.w} × ${natural.h}` : ""} · {current.model}</span>
            {editOf(current)?.prompt && <span className="truncate">“{editOf(current)!.prompt}”</span>}
            <span className="ml-auto flex gap-2">
              <DownloadLink a={current} label={data.indicativeLabel} className={btn}>↓Download</DownloadLink>
              <button type="button" className={btn} onClick={() => toClip(current.id)}>Make a clip</button>
            </span>
          </div>
        </section>

        <Panel>
          <div className="space-y-3">
            <Seg label="Kind of edit" options={data.editOps.map((o) => ({ value: o.op, label: o.label }))} value={op} onChange={(v) => { setOp(v as Op); setErr(null); }} />
            {op === "edit" && (
              <>
                <textarea aria-label="What to change" value={prompt} onChange={(e) => setPrompt(e.target.value)} rows={3} className={cx(field, "w-full")} placeholder="Remove the person · make the car white · add the headline…" />
                <div className="flex flex-wrap gap-1.5">
                  {changeIdeas(data.product).map((s) => (
                    <button key={s} type="button" title={s} onClick={() => { setPrompt(s); if (/ mark on the screen/.test(s)) setBrandKeys((k) => (k.includes("mark") ? k : [...k, "mark"])); if (/reference picture/.test(s)) setPickRefs(true); }} className="max-w-full rounded-full border border-[var(--mh-border)] px-2.5 py-0.5 text-left text-[11.5px] hover:border-[var(--mh-accent)] hover:bg-[var(--mh-hover)]">
                      <span className="line-clamp-1">{s}</span>
                    </button>
                  ))}
                </div>
                <div className="space-y-2 rounded-lg border border-[var(--mh-border)] p-2.5">
                  <p className="text-[12px] font-medium">References <span className="font-normal text-[var(--mh-muted)]">(combine pictures, keep the same person, house or product)</span></p>
                  <div className="flex flex-wrap items-center gap-3">
                    {data.brandReferences.map((r) => (
                      <label key={r.key} className="flex items-center gap-1.5 text-[12px]">
                        <input type="checkbox" className="accent-[var(--mh-accent)]" checked={brandKeys.includes(r.key)} onChange={(e) => setBrandKeys((k) => (e.target.checked ? [...k, r.key] : k.filter((x) => x !== r.key)))} />
                        {/* eslint-disable-next-line @next/next/no-img-element */}
                        <img src={r.path} alt="" className="h-5 max-w-[70px] rounded bg-white object-contain p-0.5" /> {r.label}
                      </label>
                    ))}
                    <button type="button" className="text-[12px] text-[var(--mh-link)] hover:underline" onClick={() => setPickRefs((v) => !v)}>{pickRefs ? "Done" : `Library pictures${refIds.length ? ` (${refIds.length})` : ""}`}</button>
                  </div>
                  {pickRefs && (
                    <div className="grid max-h-48 grid-cols-4 gap-1.5 overflow-y-auto">
                      {images.filter((a) => a.id !== current.id).map((a) => {
                        const on = refIds.includes(a.id);
                        return (
                          <button key={a.id} type="button" aria-pressed={on} onClick={() => setRefIds((r) => (on ? r.filter((x) => x !== a.id) : [...r, a.id]))} className={cx("relative overflow-hidden rounded border-2", on ? "border-[var(--mh-accent)]" : "border-transparent")} title={a.title ?? ""}>
                            <Preview a={a} className="aspect-video w-full" />
                            {on && <span className="absolute right-0.5 top-0.5 rounded-full bg-[var(--mh-accent)] px-1 text-[9px] font-semibold text-white">{refIds.indexOf(a.id) + 1}</span>}
                          </button>
                        );
                      })}
                    </div>
                  )}
                  {tooMany && <p className="text-[12px] text-[var(--mh-bad)]">At most {data.maxEditImages} pictures in one edit (this one, the mask and the references).</p>}
                </div>
              </>
            )}
            {op === "outpaint" && (
              <div className="space-y-2">
                <p className="text-[12px] text-[var(--mh-muted)]">The picture stays as it is in the middle; Nano Banana 3 draws the new edges to fill the new shape.</p>
                <Seg label="New shape" options={data.outpaintAspects.map((a) => ({ value: a, label: a, disabled: a === current.aspect }))} value={aspect} onChange={setAspect} />
                <input aria-label="In the new space" value={prompt} onChange={(e) => setPrompt(e.target.value)} placeholder="In the new space (optional): more sky, room for a headline…" className={cx(field, "w-full")} />
              </div>
            )}
            {op === "upscale" && <p className="text-[12px] text-[var(--mh-muted)]">Nano Banana 3 redraws the picture at a higher resolution: sharper detail, same picture. No words needed.{!eightKOk && " 8K needs a 2K picture first."}</p>}
            {op === "cutout" && (
              <div className="space-y-2">
                <p className="text-[12px] text-[var(--mh-muted)]">The subject on a transparent background (PNG), for slides, posts and the website.</p>
                <input aria-label="What to keep" value={prompt} onChange={(e) => setPrompt(e.target.value)} placeholder="What to keep: the house and its garden (default: the main subject)" className={cx(field, "w-full")} />
              </div>
            )}
            <div className="flex flex-wrap items-center gap-2">
              {op === "edit" && (
                <select aria-label="Model" value={modelKey} onChange={(e) => setModel(e.target.value)} disabled={masked} title={masked ? "A painted edit is Nano Banana 3 only" : `Prices: ${data.pricesSource.url}, checked ${data.pricesSource.checked}`} className={select}>
                  {opInfo.models.map((x) => <option key={x.key} value={x.key}>{x.label}</option>)}
                </select>
              )}
              <Seg label="Size" options={opInfo.sizes.map((s) => ({ value: s, label: `${s} ${unitUsd(m?.prices[s] ?? 0)}`, disabled: op === "upscale" && s === "8K" && !eightKOk }))} value={sz} onChange={setSize} />
            </div>
            <div className="flex flex-wrap items-center gap-3">
              <button type="button" className={btnPrimary} onClick={apply} disabled={busy || !data.hasKey || tooMany || (opInfo.needsPrompt && !prompt.trim()) || (op === "outpaint" && aspect === current.aspect)} data-testid="edit-apply">
                {busy ? <Spinner /> : op === "cutout" ? : op === "upscale" ? : }
                {op === "edit" ? (masked ? "Edit the painted part" : "Apply") : op === "outpaint" ? `Make it ${aspect}` : op === "upscale" ? `Upscale to ${sz}` : "Cut out"} · ~{usd(estimate, 3)}
              </button>
              {last != null && !busy && <span className="text-[12px] text-[var(--mh-muted)]">Last edit {usd(last, 3)} (Google&apos;s token count)</span>}
            </div>
            <p className="text-[11.5px] text-[var(--mh-muted)]">Estimate = the picture at that size + {unitUsd(m?.perImageInUsd ?? 0)} for each picture sent + thinking. Prices: <a className="underline" href={data.pricesSource.url} target="_blank" rel="noopener noreferrer">Google</a>, {data.pricesSource.checked}. Recorded as marketing in AI cost.</p>
            {err && <Note tone="bad">{err}</Note>}
          </div>
        </Panel>
      </div>
    </div>
  );
}

/**
 * One clip's tools, under the Clips grid: trim and save a frame (in this browser, no AI cost), extend it or change it
 * with words (Omni, priced), or start again from its picture with new motion. Mount with key = the clip id.
 */
export function ClipTools({ clip, data, reload, onClose, redoMotion, toEdit }: { clip: Asset; data: StudioData; reload: () => Promise<void>; onClose: () => void; redoMotion: (imageId: string, prompt: string) => void; toEdit: (id: string) => void }) {
  const url = useBlobUrl(clip);
  const videoRef = useRef<HTMLVideoElement>(null);
  const panelRef = useRef<HTMLDivElement>(null);
  useEffect(() => { panelRef.current?.scrollIntoView({ behavior: "smooth", block: "start" }); }, []);
  const [duration, setDuration] = useState(Number(clip.seconds) || 0);
  const [start, setStart] = useState(0);
  const [end, setEnd] = useState(Number(clip.seconds) || 0);
  const [busy, setBusy] = useState<string | null>(null);
  const [err, setErr] = useState<string | null>(null);
  const [frameId, setFrameId] = useState<string | null>(null);
  const [extendSecs, setExtendSecs] = useState(5);
  const [extendPrompt, setExtendPrompt] = useState("");
  const [editPrompt, setEditPrompt] = useState("");
  const omni = clip.continuable;
  const resolution = clip.meta?.resolution === "1080p" ? "1080p" : "720p";
  const rate = data.clipModel.usdPerSecond[resolution] ?? 0;
  const L = data.omniLimits;
  const secs = Number(clip.seconds) || duration;
  const extendUsd = rate * extendSecs + data.omniInputUsdPerSecond * secs;
  const editUsd = rate * secs + data.omniInputUsdPerSecond * secs;
  const sourcePicture: string | undefined = clip.meta?.mode ? undefined : clip.source_ids?.[0];
  const mode = typeof clip.meta?.mode === "string" ? clip.meta.mode : null;

  const fmt = (t: number) => `${t.toFixed(1)}s`;
  const now = () => videoRef.current?.currentTime ?? 0;

  async function trim() {
    if (!url) return;
    setBusy("Cutting 0%");
    setErr(null);
    try {
      const { trimClip, uploadToLibrary } = await import("@/lib/marketing/media-browser");
      const { blob, seconds } = await trimClip(url, start, end, (p) => setBusy(`Cutting ${Math.round(p * 100)}%`));
      setBusy("Saving…");
      await uploadToLibrary(blob, { kind: "clip", title: clip.title ?? "clip", sourceIds: [clip.id], seconds, aspect: clip.aspect ?? undefined, meta: { mode: "trim", trimmed_from: clip.id, start, end, resolution: clip.meta?.resolution } });
      await reload();
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(null);
    }
  }

  async function saveFrame() {
    if (!url) return;
    setBusy("Saving the frame…");
    setErr(null);
    try {
      const at = now();
      const { clipFrame, uploadToLibrary } = await import("@/lib/marketing/media-browser");
      const f = await clipFrame(url, at);
      const id = await uploadToLibrary(f.blob, { kind: "image", title: `${clip.title ?? "clip"} · frame ${fmt(at)}`, sourceIds: [clip.id], aspect: f.h > f.w ? "9:16" : "16:9", meta: { frame_of: clip.id, at, width: f.w, height: f.h } });
      setFrameId(id);
      await reload();
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(null);
    }
  }

  async function followUp(m: "extend" | "edit") {
    setBusy(m === "extend" ? "Starting the extension…" : "Starting the change…");
    setErr(null);
    try {
      const r = await fetch(`${API}/clips`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ clipId: clip.id, mode: m, prompt: m === "extend" ? extendPrompt : editPrompt, seconds: extendSecs }) });
      const j = await r.json();
      if (!r.ok) throw new Error(j.error || `HTTP ${r.status}`);
      await reload();
      onClose();
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(null);
    }
  }

  const rangeCls = "pointer-events-none absolute inset-0 w-full appearance-none bg-transparent accent-[var(--mh-accent)] [&::-webkit-slider-runnable-track]:bg-transparent [&::-webkit-slider-thumb]:pointer-events-auto [&::-moz-range-thumb]:pointer-events-auto";
  return (
    <div ref={panelRef} className="scroll-mt-4" data-testid="clip-tools">
      <Panel title={clip.title ?? "Clip"} note={`${fmt(secs)} · ${clip.model}`} right={<span className="flex items-center gap-2">{mode && <Badge>{({ extend: "Extended", edit: "Changed", trim: "Trimmed", first_last: "First → last" } as Record<string, string>)[mode] ?? mode}</Badge>}<button type="button" className="p-1 text-[var(--mh-muted)] hover:text-[var(--mh-fg)]" onClick={onClose} aria-label="Close the clip tools">×</button></span>}>
        <div className="grid gap-4 lg:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)]">
          <div className="min-w-0 space-y-2">
            <video ref={videoRef} src={url ?? undefined} controls playsInline className={cx("w-full rounded-md bg-black", clip.aspect === "9:16" && "max-h-[28rem]")} onLoadedMetadata={(e) => { const d = e.currentTarget.duration; if (Number.isFinite(d)) { setDuration(d); setEnd((x) => (x > 0 && x <= d ? x : d)); } }} />
            {/* Trim: drag both ends, or set them from where the video is. */}
            <div className="space-y-2 rounded-lg border border-[var(--mh-border)] p-3" data-testid="clip-trim">
              <p className="flex items-center gap-1.5 text-[13px] font-medium">Trim <span className="text-[12px] font-normal text-[var(--mh-muted)]">in this browser, sound kept, no AI cost</span></p>
              <div className="relative h-6">
                <div className="absolute top-1/2 h-1.5 w-full -translate-y-1/2 rounded bg-[var(--mh-panel-2)]" />
                <div className="absolute top-1/2 h-1.5 -translate-y-1/2 rounded bg-[var(--mh-accent)]" style={{ left: `${(start / Math.max(0.01, duration)) * 100}%`, right: `${100 - (end / Math.max(0.01, duration)) * 100}%` }} />
                <input type="range" aria-label="Start" min={0} max={duration} step={0.1} value={start} onChange={(e) => { const v = Math.min(Number(e.target.value), end - 0.5); setStart(v); if (videoRef.current) videoRef.current.currentTime = v; }} className={rangeCls} />
                <input type="range" aria-label="End" min={0} max={duration} step={0.1} value={end} onChange={(e) => { const v = Math.max(Number(e.target.value), start + 0.5); setEnd(v); if (videoRef.current) videoRef.current.currentTime = v; }} className={rangeCls} />
              </div>
              <div className="flex flex-wrap items-center gap-2 text-[12px]">
                <span className="mono">{fmt(start)} → {fmt(end)} · keeps {fmt(Math.max(0, end - start))}</span>
                <button type="button" className={cx(btn, "h-8 sm:h-7")} onClick={() => setStart(Math.min(now(), end - 0.5))}>Start here</button>
                <button type="button" className={cx(btn, "h-8 sm:h-7")} onClick={() => setEnd(Math.max(now(), start + 0.5))}>End here</button>
                <button type="button" className={cx(btn, "ml-auto h-8 sm:h-7")} onClick={trim} disabled={!!busy || !url || end - start < 0.5 || (start < 0.05 && end > duration - 0.05)}>Save trimmed copy · free</button>
              </div>
            </div>
          </div>
          <div className="min-w-0 space-y-3">
            <div className="space-y-2 rounded-lg border border-[var(--mh-border)] p-3">
              <p className="text-[13px] font-medium">This frame</p>
              <p className="text-[12px] text-[var(--mh-muted)]">Pause where you want, then save that frame as a picture: edit it, or start a new clip from it. Free.</p>
              <div className="flex flex-wrap gap-2">
                <button type="button" className={btn} onClick={saveFrame} disabled={!!busy || !url}>Save frame as picture</button>
                {frameId && <button type="button" className={btn} onClick={() => toEdit(frameId)}>Edit it</button>}
                {frameId && <button type="button" className={btn} onClick={() => redoMotion(frameId, data.motionPrompt)}>Clip from it</button>}
              </div>
            </div>
            {sourcePicture && (
              <div className="space-y-2 rounded-lg border border-[var(--mh-border)] p-3">
                <p className="text-[13px] font-medium">New motion, same picture</p>
                <p className="text-[12px] text-[var(--mh-muted)]">Fills the form above with this clip&apos;s picture and motion, ready to change and make again.</p>
                <button type="button" className={btn} onClick={() => redoMotion(sourcePicture, clip.prompt ?? data.motionPrompt)}>New motion</button>
              </div>
            )}
            <div className={cx("space-y-2 rounded-lg border border-[var(--mh-border)] p-3", !omni && "opacity-60")} data-testid="clip-extend">
              <p className="text-[13px] font-medium">Extend <span className="text-[12px] font-normal text-[var(--mh-muted)]">Omni carries on after the last frame (up to {L.extendTotalMax}s in all)</span></p>
              <input aria-label="What happens next" value={extendPrompt} onChange={(e) => setExtendPrompt(e.target.value)} placeholder="What happens next: the camera rises over the roof…" className={cx(field, "w-full")} disabled={!omni} />
              <div className="flex flex-wrap items-center gap-2 text-[12px]">
                <label className="flex items-center gap-1.5">+<input type="number" aria-label="Seconds to add" min={L.extendSeconds.min} max={L.extendSeconds.max} value={extendSecs} onChange={(e) => setExtendSecs(Math.min(L.extendSeconds.max, Math.max(L.extendSeconds.min, Number(e.target.value) || L.extendSeconds.min)))} className={cx(field, "h-9 w-16 py-1 sm:h-8")} disabled={!omni} />s</label>
                <button type="button" className={btnPrimary} onClick={() => followUp("extend")} disabled={!omni || !!busy || !data.hasKey || !extendPrompt.trim() || secs + extendSecs > L.extendTotalMax + 0.5}>Extend · ~{usd(extendUsd)}</button>
              </div>
            </div>
            <div className={cx("space-y-2 rounded-lg border border-[var(--mh-border)] p-3", (!omni || secs > L.editMaxSeconds + 0.5) && "opacity-60")} data-testid="clip-edit">
              <p className="text-[13px] font-medium">Change with words <span className="text-[12px] font-normal text-[var(--mh-muted)]">same clip, changed (clips up to {L.editMaxSeconds}s)</span></p>
              <input aria-label="What to change in the clip" value={editPrompt} onChange={(e) => setEditPrompt(e.target.value)} placeholder="Make it dusk · remove the van · make the shutters green" className={cx(field, "w-full")} disabled={!omni} />
              <button type="button" className={btnPrimary} onClick={() => followUp("edit")} disabled={!omni || !!busy || !data.hasKey || !editPrompt.trim() || secs > L.editMaxSeconds + 0.5}>Change · ~{usd(editUsd)}</button>
            </div>
            {!omni && <p className="text-[12px] text-[var(--mh-muted)]">Extend and Change work on clips Omni made. Trimmed or uploaded clips can&apos;t be sent back (Google refuses edits of uploaded video in the EU).</p>}
            <p className="text-[11.5px] text-[var(--mh-muted)]">Omni bills the new video at {unitUsd(rate)}/s ({resolution}) plus {unitUsd(data.omniInputUsdPerSecond)}/s for the clip sent back. Recorded as marketing in AI cost.</p>
            {busy && <p className="flex items-center gap-1.5 text-[12px] text-[var(--mh-muted)]" role="status"><Spinner />{busy}</p>}
            {err && <Note tone="bad">{err}</Note>}
          </div>
        </div>
      </Panel>
    </div>
  );
}
