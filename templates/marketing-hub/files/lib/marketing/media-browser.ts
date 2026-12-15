/**
 * Marketing hub (jarvis-kit templates/marketing-hub): the Studio's no-AI-cost media work, in the browser:
 * join clips into one longer MP4 (optional caption per clip, an end card with the product's logo, the "Indicative
 * image" label when the product uses one), turn a clip into a GIF, trim a clip (sound kept), save one frame of a clip as a picture, and download a
 * picture with the label drawn on. WebCodecs through mediabunny
 * (as the product's film export) and gifenc. Browser only: import it from client components, lazily.
 */
import { ALL_FORMATS, BlobSource, BufferTarget, CanvasSink, CanvasSource, Conversion, Input, Mp4OutputFormat, Output, canEncodeVideo } from "mediabunny";
import { GIFEncoder, applyPalette, quantize } from "gifenc";
import { drawLabel } from "./label";

export const JOIN_FPS = 30;
/** Output frame size by aspect. */
export const JOIN_SIZES: Record<string, { w: number; h: number }> = {
  "16:9": { w: 1280, h: 720 },
  "9:16": { w: 720, h: 1280 },
  "1:1": { w: 1080, h: 1080 },
  "4:5": { w: 1080, h: 1350 },
};

const FONT = `system-ui, "Helvetica Neue", Arial, sans-serif`;

export interface JoinClip { url: string; caption?: string }
export interface JoinOptions {
  aspect: string;
  /** Seconds of fade through black between clips. */
  fade?: number;
  /** The closing card: the logo (or the wordmark text when the logo won't load), on the brand's ground and colours. */
  endCard?: { logoUrl: string; line?: string; seconds?: number; wordmark: string; ground: string; ink: string; accent: string } | null;
  /** Caption band and text colours (the brand's ground and ink). */
  colors?: { ground: string; ink: string };
  /** Drawn in the corner of every clip frame ("Indicative image · example.com"); null = none. */
  label?: string | null;
  onProgress?: (done: number, total: number, stage: string) => void;
}

const loadImage = (url: string) =>
  new Promise<HTMLImageElement>((resolve, reject) => {
    const img = new Image();
    img.crossOrigin = "anonymous";
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error(`Couldn't load ${url}`));
    img.src = url;
  });

async function openVideo(url: string) {
  const blob = await (await fetch(url)).blob();
  const input = new Input({ source: new BlobSource(blob), formats: ALL_FORMATS });
  const track = await input.getPrimaryVideoTrack();
  if (!track) throw new Error("A clip has no video track.");
  const duration = await input.computeDuration();
  return { input, track, duration };
}

/** A caption, lower third, ink on a band of the brand's ground colour. */
function drawCaption(ctx: CanvasRenderingContext2D, w: number, h: number, text: string, alpha: number, colors: { ground: string; ink: string }) {
  if (!text.trim() || alpha <= 0) return;
  const size = Math.round(Math.min(w, h) * 0.045);
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.font = `600 ${size}px ${FONT}`;
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  const maxW = w * 0.8;
  const lines: string[] = [];
  let line = "";
  for (const word of text.trim().split(/\s+/)) {
    const next = line ? `${line} ${word}` : word;
    if (ctx.measureText(next).width > maxW && line) { lines.push(line); line = word; } else line = next;
  }
  if (line) lines.push(line);
  const lh = size * 1.3;
  const boxW = Math.min(w * 0.88, Math.max(...lines.map((l) => ctx.measureText(l).width)) + size * 1.6);
  const boxH = lines.length * lh + size * 0.8;
  const y0 = h * 0.8 - boxH / 2;
  ctx.fillStyle = colors.ground;
  ctx.globalAlpha = alpha * 0.94;
  ctx.beginPath();
  ctx.roundRect(w / 2 - boxW / 2, y0, boxW, boxH, size * 0.25);
  ctx.fill();
  ctx.globalAlpha = alpha;
  ctx.fillStyle = colors.ink;
  lines.forEach((l, i) => ctx.fillText(l, w / 2, y0 + size * 0.4 + i * lh + lh / 2));
  ctx.restore();
}

/** The end card: the brand's ground, its logo (or wordmark) and an optional line in the accent colour. */
function drawEndCard(ctx: CanvasRenderingContext2D, w: number, h: number, logo: HTMLImageElement | null, card: { line?: string; wordmark: string; ground: string; ink: string; accent: string }, t: number) {
  const line = card.line ?? "";
  ctx.fillStyle = card.ground;
  ctx.fillRect(0, 0, w, h);
  const appear = Math.min(1, t / 0.6);
  ctx.save();
  ctx.globalAlpha = appear;
  if (logo) {
    const lw = Math.min(w * 0.56, h * 0.9 * (logo.naturalWidth / logo.naturalHeight));
    const lh = lw * (logo.naturalHeight / logo.naturalWidth);
    const scale = 0.96 + 0.04 * appear;
    ctx.drawImage(logo, w / 2 - (lw * scale) / 2, h * 0.45 - (lh * scale) / 2, lw * scale, lh * scale);
  } else {
    ctx.fillStyle = card.ink;
    ctx.textAlign = "center";
    ctx.font = `600 ${Math.round(Math.min(w, h) * 0.09)}px ${FONT}`;
    ctx.fillText(card.wordmark, w / 2, h * 0.47);
  }
  if (line.trim()) {
    ctx.fillStyle = card.accent;
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.font = `500 ${Math.round(Math.min(w, h) * 0.042)}px ${FONT}`;
    ctx.fillText(line.trim(), w / 2, h * 0.6);
  }
  ctx.restore();
}

/** Join clips, in order, into one MP4 (H.264, no sound). Returns the file and its length in seconds. */
export async function joinClips(clips: JoinClip[], o: JoinOptions): Promise<{ blob: Blob; seconds: number }> {
  if (!clips.length) throw new Error("Pick at least one clip.");
  const { w, h } = JOIN_SIZES[o.aspect] ?? JOIN_SIZES["16:9"];
  const bitrate = 6_000_000;
  if (!(await canEncodeVideo("avc", { width: w, height: h, bitrate }))) throw new Error("This browser can't encode MP4 (H.264). Try Chrome or Edge.");
  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d")!;
  const output = new Output({ format: new Mp4OutputFormat({ fastStart: "in-memory" }), target: new BufferTarget() });
  const source = new CanvasSource(canvas, { codec: "avc", bitrate, keyFrameInterval: 2 });
  output.addVideoTrack(source, { frameRate: JOIN_FPS });
  await output.start();

  const fade = o.fade ?? 0.35;
  const opened = [];
  for (let i = 0; i < clips.length; i++) {
    o.onProgress?.(i, clips.length, "Loading clips");
    opened.push(await openVideo(clips[i].url));
  }
  const endSeconds = o.endCard ? o.endCard.seconds ?? 3 : 0;
  const totalFrames = Math.round((opened.reduce((s, c) => s + c.duration, 0) + endSeconds) * JOIN_FPS);
  let frame = 0;

  for (let i = 0; i < opened.length; i++) {
    const { track, duration } = opened[i];
    const sink = new CanvasSink(track, { width: w, height: h, fit: "cover" });
    const n = Math.max(1, Math.floor(duration * JOIN_FPS));
    const stamps = Array.from({ length: n }, (_, k) => k / JOIN_FPS);
    let k = 0;
    for await (const wrapped of sink.canvasesAtTimestamps(stamps)) {
      const t = k / JOIN_FPS;
      ctx.fillStyle = "#000";
      ctx.fillRect(0, 0, w, h);
      if (wrapped) ctx.drawImage(wrapped.canvas as CanvasImageSource, 0, 0, w, h);
      // Fade through black at the joins (not before the first clip).
      const fadeIn = i > 0 ? Math.min(1, t / fade) : 1;
      const fadeOut = i < opened.length - 1 || o.endCard ? Math.min(1, (duration - t) / fade) : 1;
      const vis = Math.max(0, Math.min(fadeIn, fadeOut));
      if (vis < 1) { ctx.fillStyle = `rgba(0,0,0,${1 - vis})`; ctx.fillRect(0, 0, w, h); }
      drawCaption(ctx, w, h, clips[i].caption ?? "", Math.min(1, t / 0.5, (duration - t) / 0.5) * vis, o.colors ?? { ground: "#ffffff", ink: "#111111" });
      if (o.label) drawLabel(ctx, w, h, o.label);
      await source.add(frame / JOIN_FPS, 1 / JOIN_FPS);
      frame++;
      k++;
      if (frame % 15 === 0) o.onProgress?.(frame, totalFrames, `Joining clip ${i + 1} of ${opened.length}`);
    }
    opened[i].input.dispose?.();
  }

  if (o.endCard) {
    const logo = await loadImage(o.endCard.logoUrl).catch(() => null);
    const n = Math.round(endSeconds * JOIN_FPS);
    for (let k = 0; k < n; k++) {
      drawEndCard(ctx, w, h, logo, o.endCard, k / JOIN_FPS);
      await source.add(frame / JOIN_FPS, 1 / JOIN_FPS);
      frame++;
    }
  }
  o.onProgress?.(totalFrames, totalFrames, "Finishing");
  await output.finalize();
  const buf = (output.target as BufferTarget).buffer;
  if (!buf) throw new Error("The encoder produced nothing.");
  return { blob: new Blob([buf], { type: "video/mp4" }), seconds: frame / JOIN_FPS };
}

/** A clip as a looping GIF: `fps` frames a second, `width` px wide, one palette for the whole clip (no flicker). */
export async function clipToGif(url: string, opts: { width?: number; fps?: number; label?: string | null; onProgress?: (done: number, total: number) => void } = {}): Promise<Blob> {
  const { input, track, duration } = await openVideo(url);
  const fps = opts.fps ?? 12;
  const width = opts.width ?? 480;
  const height = Math.round((width * track.displayHeight) / track.displayWidth / 2) * 2;
  const sink = new CanvasSink(track, { width, height, fit: "fill" });
  const n = Math.max(1, Math.floor(duration * fps));
  const stamps = Array.from({ length: n }, (_, k) => k / fps);
  const frames: Uint8ClampedArray[] = [];
  const scratch = document.createElement("canvas");
  scratch.width = width;
  scratch.height = height;
  const sctx = scratch.getContext("2d", { willReadFrequently: true })!;
  for await (const wrapped of sink.canvasesAtTimestamps(stamps)) {
    if (!wrapped) continue;
    sctx.drawImage(wrapped.canvas as CanvasImageSource, 0, 0, width, height);
    if (opts.label) drawLabel(sctx, width, height, opts.label);
    frames.push(sctx.getImageData(0, 0, width, height).data);
    opts.onProgress?.(frames.length, n * 2);
  }
  input.dispose?.();
  if (!frames.length) throw new Error("No frames in the clip.");
  // One palette from a sample of frames across the clip.
  const sampleIdx = [0, Math.floor(frames.length / 3), Math.floor((2 * frames.length) / 3), frames.length - 1];
  const sample = new Uint8ClampedArray(sampleIdx.length * frames[0].length);
  sampleIdx.forEach((fi, i) => sample.set(frames[fi], i * frames[0].length));
  const palette = quantize(sample, 256);
  const gif = GIFEncoder();
  const delay = Math.round(1000 / fps);
  frames.forEach((f, i) => {
    gif.writeFrame(applyPalette(f, palette), width, height, { palette: i === 0 ? palette : undefined, delay, repeat: 0 });
    opts.onProgress?.(n + i + 1, n * 2);
  });
  gif.finish();
  return new Blob([gif.bytes() as BlobPart], { type: "image/gif" });
}

/** Download a library picture with the label drawn on its pixels (no AI cost). */
export async function downloadLabelled(url: string, name: string, label: string) {
  const img = await loadImage(url);
  const c = document.createElement("canvas");
  c.width = img.naturalWidth;
  c.height = img.naturalHeight;
  const g = c.getContext("2d")!;
  g.drawImage(img, 0, 0);
  drawLabel(g, c.width, c.height, label);
  const blob = await new Promise<Blob | null>((r) => c.toBlob(r, "image/png"));
  if (!blob) throw new Error("Couldn't draw the label.");
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob);
  a.download = name.replace(/\.(jpg|jpeg|webp)$/i, ".png");
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
}

/**
 * Cut a clip to [start, end] seconds, sound kept: media is copied where it can be and re-encoded only around the cut,
 * so it's quick and costs nothing. 50 ms of slack lets the AAC sound be copied as it is (re-encoding it gives Opus on
 * Chromium, which has no AAC encoder); the picture still cuts on the frame. Returns the MP4 and its length.
 */
export async function trimClip(url: string, start: number, end: number, onProgress?: (p: number) => void): Promise<{ blob: Blob; seconds: number }> {
  if (!(end - start >= 0.5)) throw new Error("Keep at least half a second.");
  const blob = await (await fetch(url)).blob();
  const run = async (copy: { boundaryTolerance: number } | false) => {
    const input = new Input({ source: new BlobSource(blob), formats: ALL_FORMATS });
    const output = new Output({ format: new Mp4OutputFormat({ fastStart: "in-memory" }), target: new BufferTarget() });
    const conversion = await Conversion.init({ input, output, trim: { start, end }, copy, showWarnings: false });
    if (!conversion.isValid) { input.dispose?.(); return null; }
    conversion.onProgress = (p) => onProgress?.(p);
    await conversion.execute();
    input.dispose?.();
    const buf = (output.target as BufferTarget).buffer;
    return buf ? new Blob([buf], { type: "video/mp4" }) : null;
  };
  const out = (await run({ boundaryTolerance: 0.05 })) ?? (await run(false));
  if (!out) throw new Error("This browser can't cut this clip. Try Chrome or Edge.");
  return { blob: out, seconds: Math.round((end - start) * 100) / 100 };
}

/** One frame of a clip, at `t` seconds, as a full-size PNG (to edit, or to start a new clip from). */
export async function clipFrame(url: string, t: number): Promise<{ blob: Blob; w: number; h: number }> {
  const { input, track, duration } = await openVideo(url);
  const sink = new CanvasSink(track, { width: track.displayWidth, height: track.displayHeight, fit: "fill" });
  const wrapped = await sink.getCanvas(Math.max(0, Math.min(t, duration - 0.04)));
  input.dispose?.();
  if (!wrapped) throw new Error("No frame there.");
  const c = wrapped.canvas as HTMLCanvasElement | OffscreenCanvas;
  const blob = "convertToBlob" in c ? await c.convertToBlob({ type: "image/png" }) : await new Promise<Blob>((res, rej) => (c as HTMLCanvasElement).toBlob((b) => (b ? res(b) : rej(new Error("No frame."))), "image/png"));
  return { blob, w: c.width, h: c.height };
}

/** Upload a file the browser made into the library: register → signed PUT → mark ready. Returns the asset id. */
export async function uploadToLibrary(file: Blob, meta: { kind: "video" | "gif" | "image" | "clip"; title?: string; sourceIds?: string[]; seconds?: number; aspect?: string; meta?: Record<string, unknown> }): Promise<string> {
  const reg = await fetch("/api/admin/marketing/studio/uploads", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ ...meta, mime: file.type, bytes: file.size }) });
  const j = await reg.json();
  if (!reg.ok) throw new Error(j.error || "Couldn't start the upload.");
  const put = await fetch(j.signedUrl, { method: "PUT", headers: { "Content-Type": file.type, "x-upsert": "false" }, body: file });
  if (!put.ok) throw new Error(`Upload failed (${put.status}).`);
  const done = await fetch(`/api/admin/marketing/studio/uploads/${j.id}`, { method: "PATCH" });
  if (!done.ok) throw new Error((await done.json().catch(() => ({}))).error || "Upload didn't finish.");
  return j.id as string;
}

/** Read a picture (a File or a URL) as base64 for a reference image. */
export async function toBase64Ref(src: Blob | string): Promise<{ mimeType: string; data: string }> {
  const blob = typeof src === "string" ? await (await fetch(src)).blob() : src;
  const data = await new Promise<string>((resolve, reject) => {
    const r = new FileReader();
    r.onload = () => resolve(String(r.result).split(",")[1] ?? "");
    r.onerror = () => reject(r.error);
    r.readAsDataURL(blob);
  });
  return { mimeType: blob.type || "image/png", data };
}
