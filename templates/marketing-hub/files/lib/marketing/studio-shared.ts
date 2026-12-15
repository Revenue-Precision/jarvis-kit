/**
 * Marketing hub (jarvis-kit templates/marketing-hub). The Studio's pure parts, shared by the server routes and the page (no env, no database, no network):
 * the clip model, lengths, storage keys, the reference-image check. Server parts: ./studio.ts.
 */
import { VIDEO_MODEL, VIDEO_PRICES } from "./prices";

export const GEMINI_BASE = "https://generativelanguage.googleapis.com/v1beta";

export const SIGNED_URL_SECONDS = 3600;
/** Biggest file the browser may upload into the library (a joined video or a GIF). */
export const MAX_UPLOAD_BYTES = 200 * 1024 * 1024;

export type AssetKind = "image" | "clip" | "video" | "gif";
export type VideoResolution = "720p" | "1080p";

/** The one image-to-video model on the Gemini API with an API key (checked 2026-12-14). */
export const CLIP_MODEL = {
  id: VIDEO_MODEL,
  label: "Gemini Omni 1.2 Flash",
  usdPerSecond: VIDEO_PRICES[VIDEO_MODEL],
  seconds: { min: 3, max: 15 },
  note: "Veo is off: since 22 Oct 2026 it needs Vertex AI logins, not an API key.",
};
export const DEFAULT_CLIP_SECONDS = 8;

/** Gentle motion, the picture kept as it is: what a marketing still needs to become a clip. */
export const DEFAULT_MOTION_PROMPT = [
  "Bring this exact image to life as a short, calm cinematic shot.",
  "Keep every building, person, object and text, and the composition exactly as in the image; do not add or remove anything.",
  "Subtle natural motion only (light, a breeze in the trees, a slow push-in or orbit), single continuous shot, no cuts. No new text, no watermark.",
].join(" ");

/** A clip's length in whole seconds, clamped to what Omni takes. */
export function clipSeconds(asked: unknown): number {
  const n = Number(asked);
  const s = Number.isFinite(n) && n > 0 ? n : DEFAULT_CLIP_SECONDS;
  return Math.min(CLIP_MODEL.seconds.max, Math.max(CLIP_MODEL.seconds.min, Math.round(s)));
}

/** A library key: server-made only (`<kind>/<asset id>.<ext>`), never taken from the browser. */
export function assetPath(kind: AssetKind, id: string, mime: string): string {
  if (!/^[0-9a-f-]{36}$/.test(id)) throw new Error("bad asset id");
  const ext = mime === "image/jpeg" ? "jpg" : mime === "image/webp" ? "webp" : mime === "image/gif" ? "gif" : mime.startsWith("video/") ? (mime.includes("webm") ? "webm" : "mp4") : "png";
  return `${kind}/${id}.${ext}`;
}

/** A base64 picture the browser sent as a reference: PNG/JPEG/WebP only, at most 8 MB. */
export function cleanRef(r: unknown): { mimeType: string; data: string } | null {
  const o = r as { mimeType?: unknown; data?: unknown } | null;
  if (!o || typeof o.mimeType !== "string" || typeof o.data !== "string") return null;
  if (!/^image\/(png|jpeg|webp)$/.test(o.mimeType)) return null;
  if (o.data.length > 8 * 1024 * 1024 * 1.37 || !/^[A-Za-z0-9+/=]+$/.test(o.data.slice(0, 200))) return null;
  return { mimeType: o.mimeType, data: o.data };
}

export const isUuid = (s: unknown): s is string => typeof s === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(s);
/** A post id: w<week>-<channel>-<lang>-<nn> (the marketing_posts check constraint). */
export const POST_ID = /^w\d{1,2}-[a-z]+-[a-z]{2}-\d{2}$/;
export const isPostId = (s: unknown): s is string => typeof s === "string" && POST_ID.test(s);
/** A listing's row key (a slug from directories.md). */
export const isSlug = (s: unknown): s is string => typeof s === "string" && /^[a-z0-9][a-z0-9-]{0,79}$/.test(s);
