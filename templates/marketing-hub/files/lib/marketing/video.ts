/**
 * Marketing hub (jarvis-kit templates/marketing-hub): the Studio's clip extras on Gemini Omni, beside ./omni.ts
 * (which starts and polls the plain picture → clip): a clip that runs from one picture to another (first → last
 * frame), and extending or changing a clip Omni made. From Emily's lib/marketing/video.ts (PR #601); Google's Omni
 * guide, checked 2026-12-14: https://aistudio.google.com/docs/omni
 *
 * No env, no database: `fetchFn` is injected, so the tests never reach the network.
 */
import { VIDEO_MODEL, validInteractionId, type StartResult, type VideoAspect } from "./omni";
import { OMNI_INPUT_USD_PER_SECOND, OMNI_TOKEN_RATES, VIDEO_PRICES, usageCostUsd } from "./prices";
import { GEMINI_BASE, type VideoResolution } from "./studio-shared";

/** Omni's limits for the follow-ups. */
export const OMNI_LIMITS = { endFrameMaxSeconds: 10, extendSeconds: { min: 3, max: 10 }, extendTotalMax: 30, editMaxSeconds: 15 };

/** Said before the motion prompt when the clip must run from one picture to another. */
export const END_FRAME_LINE = "Start exactly on the first picture and end exactly on the second picture, moving smoothly from one to the other.";

type Img = { mimeType: string; data: string };
const errText = (j: unknown, status: number) => (j as { error?: { message?: string } } | null)?.error?.message || `HTTP ${status}`;

async function post(key: string, body: unknown, fetchFn: typeof fetch): Promise<StartResult> {
  let res: Response, j: Record<string, unknown> | null;
  try {
    res = await fetchFn(`${GEMINI_BASE}/interactions`, { method: "POST", headers: { "x-goog-api-key": key, "Content-Type": "application/json" }, body: JSON.stringify(body) });
    j = await res.json().catch(() => null);
  } catch (e) {
    return { ok: false, error: e instanceof Error ? e.message : String(e) };
  }
  if (!res.ok) return { ok: false, error: errText(j, res.status) };
  if (!validInteractionId(j?.id)) return { ok: false, error: "The video service gave no job id." };
  return { ok: true, interactionId: j!.id as string };
}

/**
 * First → last frame: a clip that starts on one picture and ends on another (3–10 s). The two pictures go in order and
 * the roles are said in words (Google retired the <FIRST_FRAME> tags).
 */
export async function startFirstLast(a: { key: string; first: Img; last: Img; prompt: string; seconds: number; aspect: VideoAspect; resolution: VideoResolution }, fetchFn: typeof fetch): Promise<StartResult> {
  for (const i of [a.first, a.last]) if (!/^image\/(jpeg|png|webp)$/.test(i.mimeType)) return { ok: false, error: "Expected a PNG, JPEG or WebP picture." };
  const seconds = Math.min(OMNI_LIMITS.endFrameMaxSeconds, Math.max(3, Math.round(a.seconds)));
  return post(a.key, {
    model: VIDEO_MODEL,
    input: [{ type: "image", data: a.first.data, mime_type: a.first.mimeType }, { type: "image", data: a.last.data, mime_type: a.last.mimeType }, { type: "text", text: `${END_FRAME_LINE} ${a.prompt}` }],
    generation_config: { video_config: { task: "image_to_video" } },
    response_format: { type: "video", aspect_ratio: a.aspect, duration: `${seconds}s`, resolution: a.resolution },
    background: true,
  }, fetchFn);
}

/**
 * Extend or change a clip Omni made, by pointing at its interaction (previous_interaction_id):
 *  - extend: the reply is the WHOLE longer clip (8 s + 3 s → 11 s); only the new seconds bill as video output, the old
 *    clip bills as input. At most 30 s in all.
 *  - edit ("make it dusk", "remove the van"): the same clip, changed; bills its full length.
 * Google refuses a `video_config.task` together with previous_interaction_id, so the words say which it is. Uploaded or
 * trimmed videos are never sent: Google refuses editing/extending uploaded video in the EEA/UK.
 */
export async function startFollowUp(a: { key: string; previousId: string; mode: "extend" | "edit"; prompt: string; aspect: VideoAspect; resolution: VideoResolution; seconds?: number }, fetchFn: typeof fetch): Promise<StartResult> {
  if (!validInteractionId(a.previousId)) return { ok: false, error: "This clip has no Omni job to continue." };
  const response_format: Record<string, string> = { type: "video", aspect_ratio: a.aspect, resolution: a.resolution };
  if (a.mode === "extend") response_format.duration = `${Math.min(OMNI_LIMITS.extendSeconds.max, Math.max(OMNI_LIMITS.extendSeconds.min, Math.round(a.seconds ?? 5)))}s`;
  const text = a.mode === "extend"
    ? `Extend this video: continue the same shot after its last frame. ${a.prompt}`.trim()
    : `Edit this video: ${a.prompt} Keep everything else, the timing and the camera exactly the same.`.trim();
  return post(a.key, { model: VIDEO_MODEL, previous_interaction_id: a.previousId, input: [{ type: "text", text }], response_format, background: true }, fetchFn);
}

/** What a follow-up should cost (USD, 4 dp): the new video out (extend: the new seconds; edit: the whole clip) + the old clip sent back in. */
export function followUpEstimateUsd(mode: "extend" | "edit", clipSeconds: number, newSeconds: number, resolution: VideoResolution = "720p"): number {
  const out = mode === "extend" ? newSeconds : clipSeconds;
  return Math.round(((VIDEO_PRICES[VIDEO_MODEL]?.[resolution] ?? 0) * out + OMNI_INPUT_USD_PER_SECOND * clipSeconds) * 1e4) / 1e4;
}

/** A finished Omni job's real cost from its usage block (null when Google sent none). */
export const omniUsageCostUsd = (usage: unknown) => usageCostUsd(OMNI_TOKEN_RATES, usage);
