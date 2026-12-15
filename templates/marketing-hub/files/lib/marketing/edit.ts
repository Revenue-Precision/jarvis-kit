/* eslint-disable @typescript-eslint/no-explicit-any -- Google's replies are read defensively */
/**
 * Marketing hub (jarvis-kit templates/marketing-hub): the Studio's picture EDITS (Admin → Marketing → Studio → Edit), on Nano Banana through Google's
 * Interactions API (the API Google documents image editing on, checked 2026-12-14:
 * https://aistudio.google.com/docs/image-generation and .../docs/models/gemini-nano-banana-3).
 *
 *  - "edit": change a picture with words. With a painted mask (Nano Banana 3 only, Google's "hard mask editing":
 *    a PNG the size of the picture, white = may change, black = kept) only the painted part changes; without one
 *    the model decides what to touch. Library pictures and the brand marks can ride along as references
 *    (combine a product + a person + a scene, keep the same person in a new picture): up to 14 pictures in all.
 *  - "outpaint": a new shape for a picture (16:9 → 9:16 …). Google has no outpaint call, so it is a hard-mask edit:
 *    the picture sits in the middle of a canvas of the new shape and only the new border is drawn (tested
 *    2026-12-14, the middle came back untouched).
 *  - "upscale": Nano Banana 3's direct upsampling (task "upscale") to 2K / 4K / 8K. Picture only, no words, no
 *    aspect ratio (Google refuses both).
 *  - "cutout": the subject on a transparent background (response_format.background = "transparent", PNG).
 *
 * Costs come from Google's own usage block (./prices.ts usageCostUsd), the per-picture price as a fallback.
 * No env, no database: `fetchFn` is injected, so the tests stay offline.
 * From Emily's lib/marketing/edit.ts (PR #601); the route is app/api/admin/marketing/studio/edits.
 */
import sharp from "sharp";
import { IMAGE_MODELS, type ImageModelKey } from "./brand";
import { IMAGE_TOKEN_RATES, imagePriceUsd, usageCostUsd } from "./prices";
import { GEMINI_BASE } from "./studio-shared";

export const INTERACTIONS_URL = `${GEMINI_BASE}/interactions`;
/** The Interactions API revision Google's image docs use. */
export const API_REVISION = "2026-05-20";

export type EditOp = "edit" | "outpaint" | "upscale" | "cutout";
type ModelKey = ImageModelKey;

/** What each edit is, which models may do it, and the sizes it can come back at. */
export const EDIT_OPS: Record<EditOp, { label: string; models: ModelKey[]; sizes: string[]; needsPrompt: boolean }> = {
  edit: { label: "Change", models: ["nb3", "nb21", "flash", "pro"], sizes: ["1K", "2K", "4K"], needsPrompt: true },
  outpaint: { label: "New shape", models: ["nb3"], sizes: ["1K", "2K"], needsPrompt: false },
  upscale: { label: "Upscale", models: ["nb3"], sizes: ["2K", "4K", "8K"], needsPrompt: false },
  cutout: { label: "Cut out", models: ["nb3"], sizes: ["1K", "2K", "4K"], needsPrompt: false },
};
export const isEditOp = (v: unknown): v is EditOp => typeof v === "string" && v in EDIT_OPS;

/** Only Nano Banana 3 takes a mask; it is also the default for every edit. */
export function editModel(op: EditOp, asked: unknown, masked: boolean): ModelKey {
  if (masked || op !== "edit") return "nb3";
  return EDIT_OPS.edit.models.includes(asked as ModelKey) ? (asked as ModelKey) : "nb3";
}

/** Shapes a picture can be extended to. */
export const OUTPAINT_ASPECTS = ["16:9", "9:16", "1:1", "4:5", "3:2", "2:3", "21:9"];
/** Most pictures one edit may send (Google: up to 14 reference images). */
export const MAX_EDIT_IMAGES = 14;
/** Google measured: a ~1–2K picture sent in costs 1,120 input tokens; thinking adds ~1,300 output tokens. */
export const TOKENS_PER_IMAGE_IN = 1120;
const THINKING_TOKENS = 1300;

/** What an edit should cost before it runs (USD): the picture out at its size + the pictures in + thinking. */
export function editEstimateUsd(op: EditOp, model: ModelKey, size: string, imagesIn: number): number {
  const id = IMAGE_MODELS[model].id;
  const rates = IMAGE_TOKEN_RATES[id];
  const out = imagePriceUsd(id, size);
  if (!rates) return out;
  const thinking = op === "upscale" ? 0 : THINKING_TOKENS;
  return Math.round((out + (imagesIn * TOKENS_PER_IMAGE_IN * rates.input + thinking * rates.textOut) / 1e6) * 1e4) / 1e4;
}

/** "16:9" → 1.777… */
export const ratio = (aspect: string) => {
  const [w, h] = aspect.split(":").map(Number);
  return w > 0 && h > 0 ? w / h : 16 / 9;
};

/** The nearest named shape to a width × height (for the library row). */
export function aspectLabel(w: number, h: number): string {
  const all = ["16:9", "9:16", "1:1", "4:5", "5:4", "3:2", "2:3", "4:3", "3:4", "21:9"];
  const r = w / h;
  return all.reduce((best, a) => (Math.abs(Math.log(ratio(a) / r)) < Math.abs(Math.log(ratio(best) / r)) ? a : best), all[0]);
}

/** A mask edit's base picture must be at least 512 px a side and within Google's 2K budget: long side ≤ 2048. */
export const MASK_MIN_SIDE = 512;
export const MASK_MAX_SIDE = 2048;

/** Width × height scaled to fit the mask-edit limits (even numbers). */
export function fitForMask(w: number, h: number): { w: number; h: number } {
  let s = Math.min(1, MASK_MAX_SIDE / Math.max(w, h));
  if (Math.min(w, h) * s < MASK_MIN_SIDE) s = Math.min(MASK_MAX_SIDE / Math.max(w, h), MASK_MIN_SIDE / Math.min(w, h));
  const even = (n: number) => Math.max(2, Math.round((n * s) / 2) * 2);
  return { w: even(w), h: even(h) };
}

/**
 * Where a picture sits on an outpaint canvas of a new shape: the whole picture kept, centred, the canvas grown
 * on the short side only, then the lot fitted to the mask limits.
 */
export function outpaintLayout(w: number, h: number, aspect: string): { W: number; H: number; left: number; top: number; w: number; h: number } {
  const r = ratio(aspect);
  let W = w, H = h;
  if (w / h < r) W = h * r;
  else H = w / r;
  const fit = fitForMask(W, H);
  const s = fit.w / W;
  const pw = Math.round(w * s), ph = Math.round(h * s);
  return { W: fit.w, H: fit.h, w: pw, h: ph, left: Math.round((fit.w - pw) / 2), top: Math.round((fit.h - ph) / 2) };
}

/** The outpaint base (picture on a neutral grey canvas) and its mask (white = draw here; a thin seam overlaps). */
export async function outpaintImages(bytes: Uint8Array, aspect: string): Promise<{ base: Buffer; mask: Buffer; w: number; h: number }> {
  const meta = await sharp(bytes).rotate().metadata();
  const w0 = meta.autoOrient?.width ?? meta.width ?? 0, h0 = meta.autoOrient?.height ?? meta.height ?? 0;
  if (!w0 || !h0) throw new Error("Couldn't read the picture.");
  const L = outpaintLayout(w0, h0, aspect);
  if (L.W === L.w && L.H === L.h) throw new Error(`The picture is already ${aspect}.`);
  const pic = await sharp(bytes).rotate().resize(L.w, L.h).png().toBuffer();
  const base = await sharp({ create: { width: L.W, height: L.H, channels: 3, background: "#808080" } }).composite([{ input: pic, left: L.left, top: L.top }]).png().toBuffer();
  // Keep the picture (black) except a seam a few pixels wide along the new edges, so the join blends.
  const seam = Math.max(4, Math.round(Math.max(L.W, L.H) * 0.004));
  const keepL = L.left > 0 ? L.left + seam : 0, keepT = L.top > 0 ? L.top + seam : 0;
  const keepR = L.left + L.w < L.W ? L.left + L.w - seam : L.W, keepB = L.top + L.h < L.H ? L.top + L.h - seam : L.H;
  const keep = await sharp({ create: { width: keepR - keepL, height: keepB - keepT, channels: 3, background: "#000000" } }).png().toBuffer();
  const mask = await sharp({ create: { width: L.W, height: L.H, channels: 3, background: "#ffffff" } }).composite([{ input: keep, left: keepL, top: keepT }]).png().toBuffer();
  return { base, mask, w: L.W, h: L.H };
}

/**
 * A painted mask from the browser, made ready for Google: the base picture and the mask at the same size within the
 * limits, the mask pure black/white PNG. Refuses a mask with nothing painted (Google needs one white pixel).
 */
export async function maskedImages(bytes: Uint8Array, maskPng: Uint8Array): Promise<{ base: Buffer; mask: Buffer; w: number; h: number }> {
  const meta = await sharp(bytes).rotate().metadata();
  const w0 = meta.autoOrient?.width ?? meta.width ?? 0, h0 = meta.autoOrient?.height ?? meta.height ?? 0;
  if (!w0 || !h0) throw new Error("Couldn't read the picture.");
  const { w, h } = fitForMask(w0, h0);
  const base = await sharp(bytes).rotate().resize(w, h).png().toBuffer();
  const mask = await sharp(maskPng).resize(w, h, { fit: "fill" }).flatten({ background: "#000000" }).greyscale().threshold(128).png().toBuffer();
  const stats = await sharp(mask).stats();
  if (!(stats.channels[0]?.max > 127)) throw new Error("Paint over the part to change first (the mask is empty).");
  return { base, mask, w, h };
}

/** The base picture for an edit without a mask: as it is, unless it is huge (sent at most 2048 px on the long side). */
export async function plainImage(bytes: Uint8Array, mime: string): Promise<{ data: Buffer; mime: string }> {
  const meta = await sharp(bytes).metadata();
  if (Math.max(meta.width ?? 0, meta.height ?? 0) <= 4096 && /^image\/(png|jpeg|webp)$/.test(mime)) return { data: Buffer.from(bytes), mime };
  return { data: await sharp(bytes).rotate().resize(4096, 4096, { fit: "inside" }).png().toBuffer(), mime: "image/png" };
}

export interface EditInput {
  op: EditOp;
  modelId: string;
  /** The picture being edited (base64). For outpaint / masked edits: the prepared base. */
  base: { mimeType: string; data: string };
  mask?: { data: string } | null;
  /** Extra pictures: library pictures, the brand marks. */
  refs?: Array<{ mimeType: string; data: string }>;
  prompt?: string;
  size?: string;
}

/** What each edit says to the model around the person's words. */
export function editInstruction(i: Pick<EditInput, "op" | "prompt" | "refs" | "mask">): string {
  const words = String(i.prompt ?? "").trim();
  const nRefs = i.refs?.length ?? 0;
  if (i.op === "outpaint") {
    return [
      "Extend this photograph into the grey area so it becomes one seamless picture of the new shape.",
      "Continue the scene, light, perspective and style naturally. Keep the existing picture exactly as it is.",
      words ? `In the new area: ${words}` : "",
    ].filter(Boolean).join(" ");
  }
  if (i.op === "cutout") return `Segment and extract only ${words || "the main subject"} onto a transparent background. Keep its edges, colours and details exactly as in the picture.`;
  const refsLine = nRefs
    ? ` The first picture is the one to edit${i.mask ? " (with its mask)" : ""}; the ${nRefs === 1 ? "next picture is a reference" : `next ${nRefs} pictures are references`} to use as described.`
    : "";
  const keep = i.mask ? "" : " Change only what is asked; keep everything else in the picture exactly the same.";
  return `${words}${keep}${refsLine}`.trim();
}

/** The Interactions request for one edit. */
export function editBody(i: EditInput): Record<string, unknown> {
  const annotated = (img: { mimeType: string; data: string }, ref: "base_image" | "mask") => ({ type: "image", mime_type: img.mimeType, data: img.data, annotations: [{ type: "image_metadata", reference_type: ref }] });
  const plain = (img: { mimeType: string; data: string }) => ({ type: "image", mime_type: img.mimeType, data: img.data });
  const input: Array<Record<string, unknown>> = [];
  if (i.mask) {
    input.push(annotated(i.base, "base_image"), annotated({ mimeType: "image/png", data: i.mask.data }, "mask"));
  } else {
    input.push(plain(i.base));
  }
  if (i.op === "upscale") {
    // Picture only: Google refuses words and an aspect ratio on an upscale.
    return { model: i.modelId, input, generation_config: { image_config: { task: "upscale" } }, response_format: { type: "image", mime_type: "image/png", image_size: i.size ?? "2K" } };
  }
  for (const r of i.refs ?? []) input.push(plain(r));
  input.push({ type: "text", text: editInstruction(i) });
  const response_format: Record<string, string> = { type: "image", mime_type: "image/png" };
  if (i.size) response_format.image_size = i.size;
  if (i.op === "cutout") response_format.background = "transparent";
  return { model: i.modelId, input, response_format };
}

/** The picture(s) in an Interactions reply: only model_output steps (the user_input step holds OUR pictures). */
export function parseImageInteraction(j: any): { images: Array<{ mimeType: string; data: string }>; notes: string[]; usage: unknown; error?: string } {
  const steps = Array.isArray(j?.steps) ? j.steps : [];
  const content = steps.filter((s: any) => s?.type === "model_output").flatMap((s: any) => (Array.isArray(s.content) ? s.content : []));
  const images = content.filter((c: any) => c?.type === "image" && typeof c.data === "string" && /^image\//.test(c.mime_type || "")).map((c: any) => ({ mimeType: String(c.mime_type), data: String(c.data) }));
  const notes = content.filter((c: any) => c?.type === "text" && typeof c.text === "string" && c.text.trim()).map((c: any) => String(c.text).trim());
  if (images.length) return { images, notes, usage: j?.usage ?? null };
  const why = j?.error?.message || j?.status || "no picture returned";
  return { images, notes, usage: j?.usage ?? null, error: `No picture came back (${why})${notes.length ? `: ${notes.join(" ")}` : ""}` };
}

export type EditResult =
  | { ok: true; images: Array<{ mimeType: string; data: string }>; notes: string[]; usage: unknown; costUsd: number; ms: number; sent: string }
  | { ok: false; error: string; ms: number };

/** Run one edit. Priced from Google's usage block; the per-picture price when there is none. */
export async function runEdit(key: string, i: EditInput, fetchFn: typeof fetch): Promise<EditResult> {
  const t0 = Date.now();
  const body = editBody(i);
  let res: Response, j: any;
  try {
    res = await fetchFn(INTERACTIONS_URL, { method: "POST", headers: { "Content-Type": "application/json", "x-goog-api-key": key, "Api-Revision": API_REVISION }, body: JSON.stringify(body) });
    j = await res.json().catch(() => ({}));
  } catch (e) {
    return { ok: false, error: e instanceof Error ? e.message : String(e), ms: Date.now() - t0 };
  }
  const ms = Date.now() - t0;
  if (!res.ok) return { ok: false, error: j?.error?.message || `HTTP ${res.status}`, ms };
  const parsed = parseImageInteraction(j);
  if (parsed.error) return { ok: false, error: parsed.error, ms };
  const rates = IMAGE_TOKEN_RATES[i.modelId];
  const fromUsage = rates ? usageCostUsd(rates, parsed.usage) : null;
  const costUsd = fromUsage ?? imagePriceUsd(i.modelId, i.size) * parsed.images.length;
  const sent = i.op === "upscale" ? `upscale to ${i.size ?? "2K"}` : editInstruction(i);
  return { ok: true, images: parsed.images, notes: parsed.notes, usage: parsed.usage, costUsd, ms, sent };
}
