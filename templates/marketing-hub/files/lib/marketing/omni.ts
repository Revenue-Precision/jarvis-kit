/**
 * Marketing hub (jarvis-kit templates/marketing-hub): picture → clip on Google's Gemini Omni (Interactions API).
 * Taken from PlotRender's lib/render/ai-video.ts (itself from PDM), with nothing product-specific left in it.
 * `startVideo` and `pollVideo` are the only functions here that talk to Google; `fetchFn` is injected so tests never
 * reach the network. Price: lib/marketing/prices.ts (VIDEO_PRICES).
 */
import { VIDEO_MODEL } from "./prices";
import { DEFAULT_MOTION_PROMPT } from "./studio-shared";

export { VIDEO_MODEL };
const BASE = "https://generativelanguage.googleapis.com/v1beta";

/**
 * The interaction id goes into the path of a request that carries our key: a plain id only (letters, digits, _ . -),
 * never "../" or a query string (PDM's check).
 */
export const validInteractionId = (id: unknown): id is string => typeof id === "string" && /^[\w.-]{1,200}$/.test(id) && !id.includes("..");

/** Length of the clip in seconds, if the interaction says (the field isn't documented: the likely names). */
export function videoSeconds(it: Record<string, unknown> | null | undefined, vid?: Record<string, unknown>): number | undefined {
  const usage = (it?.usage ?? {}) as Record<string, unknown>;
  for (const v of [vid?.duration, vid?.duration_seconds, usage.output_video_seconds, usage.video_seconds, usage.duration_seconds]) if (typeof v === "number" && v > 0) return v;
  return undefined;
}

type Content = { type?: string; data?: string; uri?: string; mime_type?: string } & Record<string, unknown>;
/** The generated video: only a model_output step holds it (the user_input step can hold media too: never return that). */
function outputVideo(it: Record<string, unknown>): Content | undefined {
  const steps = Array.isArray(it.steps) ? (it.steps as { type?: string; content?: Content[] }[]) : [];
  return steps.filter((s) => s?.type === "model_output").flatMap((s) => s.content ?? []).find((c) => c?.type === "video");
}
const errText = (j: unknown, status: number) => (j as { error?: { message?: string } } | null)?.error?.message || `HTTP ${status}`;

export type StartResult = { ok: true; interactionId: string } | { ok: false; error: string };

/** The two shapes Omni makes (Google's Omni guide, "Control aspect ratio": `response_format.aspect_ratio`). */
export type VideoAspect = "16:9" | "9:16";

/** Width and height of a PNG, JPEG or WebP, read from its header; null when it isn't one. */
export function imageSize(b: Uint8Array): { w: number; h: number } | null {
  const u16 = (i: number) => (b[i] << 8) | b[i + 1], le16 = (i: number) => b[i] | (b[i + 1] << 8);
  const u32 = (i: number) => ((b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3]) >>> 0;
  if (b.length > 24 && b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return { w: u32(16), h: u32(20) };
  if (b.length > 4 && b[0] === 0xff && b[1] === 0xd8) {
    for (let i = 2; i + 9 < b.length; ) {
      if (b[i] !== 0xff) return null;
      const marker = b[i + 1];
      if (marker === 0xd8 || marker === 0x01 || (marker >= 0xd0 && marker <= 0xd7)) { i += 2; continue; }
      // Start of frame (baseline, progressive …; not DHT, JPG or DAC): its height then width.
      if (marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 && marker !== 0xcc) return { w: u16(i + 7), h: u16(i + 5) };
      i += 2 + u16(i + 2);
    }
    return null;
  }
  if (b.length > 30 && String.fromCharCode(...b.subarray(0, 4)) === "RIFF" && String.fromCharCode(...b.subarray(8, 12)) === "WEBP") {
    const kind = String.fromCharCode(...b.subarray(12, 16));
    if (kind === "VP8X") return { w: 1 + (b[24] | (b[25] << 8) | (b[26] << 16)), h: 1 + (b[27] | (b[28] << 8) | (b[29] << 16)) };
    if (kind === "VP8 ") return { w: le16(26) & 0x3fff, h: le16(28) & 0x3fff };
    if (kind === "VP8L") { const v = b[21] | (b[22] << 8) | (b[23] << 16) | (b[24] << 24); return { w: (v & 0x3fff) + 1, h: ((v >>> 14) & 0x3fff) + 1 }; }
  }
  return null;
}

/** The clip's shape follows the picture's: portrait only from a portrait picture, else landscape (Omni's default). */
export const aspectOf = (size: { w: number; h: number } | null): VideoAspect => (size && size.h > size.w ? "9:16" : "16:9");

/** Start a clip from a still (data URL). Returns the interaction id to poll; never waits for the video. */
export async function startVideo(c: { key: string; image: string; prompt?: string; seconds?: number; resolution?: "720p" | "1080p" }, fetchFn: typeof fetch): Promise<StartResult> {
  const m = c.image.match(/^data:(image\/(?:jpeg|png|webp));base64,(.+)$/);
  if (!m) return { ok: false, error: "Expected the view as an image." };
  // Asked for explicitly: the real test (11 Dec) came back portrait from a landscape view when it was left out.
  const aspect = aspectOf(imageSize(Buffer.from(m[2], "base64")));
  let res: Response, j: Record<string, unknown> | null;
  try {
    res = await fetchFn(`${BASE}/interactions`, {
      method: "POST",
      headers: { "x-goog-api-key": c.key, "Content-Type": "application/json" },
      body: JSON.stringify({
        model: VIDEO_MODEL,
        input: [{ type: "image", data: m[2], mime_type: m[1] }, { type: "text", text: c.prompt || DEFAULT_MOTION_PROMPT }],
        generation_config: { video_config: { task: "image_to_video" } },
        response_format: { type: "video", aspect_ratio: aspect, ...(c.seconds ? { duration: `${c.seconds}s` } : {}), ...(c.resolution ? { resolution: c.resolution } : {}) },
        // Returns at once with an id to poll, so no request is held open for minutes.
        background: true,
      }),
    });
    j = await res.json().catch(() => null);
  } catch (e) {
    return { ok: false, error: e instanceof Error ? e.message : String(e) };
  }
  if (!res.ok) return { ok: false, error: errText(j, res.status) };
  const id = j?.id;
  if (!validInteractionId(id)) return { ok: false, error: "The video service gave no job id." };
  return { ok: true, interactionId: id };
}

export type PollResult =
  | { state: "processing" }
  /** The clip's bytes (streamed through from Google's file store, so a large clip never sits in a JSON body). */
  | { state: "done"; body: ReadableStream<Uint8Array> | Uint8Array; mime: string; seconds?: number; usage?: unknown }
  | { state: "failed"; error: string };

/** Ask once how a clip is doing. Done: the video's bytes (downloaded from Google's file store when given a uri). */
export async function pollVideo(c: { key: string; interactionId: string }, fetchFn: typeof fetch): Promise<PollResult> {
  if (!validInteractionId(c.interactionId)) return { state: "failed", error: "Not a valid video job." };
  const hdr = { "x-goog-api-key": c.key };
  let it: Record<string, unknown>;
  try {
    const r = await fetchFn(`${BASE}/interactions/${c.interactionId}`, { headers: hdr });
    const j = await r.json().catch(() => null);
    if (!r.ok) return r.status >= 500 || r.status === 429 ? { state: "processing" } : { state: "failed", error: errText(j, r.status) };
    it = (j ?? {}) as Record<string, unknown>;
  } catch {
    return { state: "processing" }; // a dropped poll is retried by the next one
  }
  if (it.status === "failed") return { state: "failed", error: (it.error as { message?: string } | undefined)?.message || "The video service couldn't make this video." };
  const vid = outputVideo(it);
  const seconds = videoSeconds(it, vid);
  // Google's token counts (the admin Marketing Studio prices extends and changes from them).
  const usage = it.usage ?? undefined;
  if (vid?.data) return { state: "done", body: new Uint8Array(Buffer.from(vid.data, "base64")), mime: vid.mime_type || "video/mp4", seconds, usage };
  if (vid?.uri) {
    const fileId = vid.uri.match(/files\/([a-zA-Z0-9_-]+)/)?.[1];
    if (!fileId) return { state: "failed", error: "The video service gave no file." };
    try {
      const dl = await fetchFn(`${BASE}/files/${fileId}:download?alt=media`, { headers: hdr });
      if (!dl.ok || !dl.body) return { state: "processing" };
      return { state: "done", body: dl.body, mime: "video/mp4", seconds, usage };
    } catch {
      return { state: "processing" };
    }
  }
  // Finished with no video: say so instead of polling forever.
  if (it.status === "completed") return { state: "failed", error: "The video service finished without a video." };
  return { state: "processing" };
}
