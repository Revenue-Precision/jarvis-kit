import { geminiKey, marketingAdmin, readAssetImage, logMarketingAi, json } from "@/lib/marketing/studio";
import { aspectOf, imageSize, startVideo, type StartResult } from "@/lib/marketing/omni";
import { clipUsd } from "@/lib/marketing/prices";
import { OMNI_LIMITS, followUpEstimateUsd, startFirstLast, startFollowUp } from "@/lib/marketing/video";
import { CLIP_MODEL, DEFAULT_MOTION_PROMPT, clipSeconds, isUuid, type VideoResolution } from "@/lib/marketing/studio-shared";

/**
 * POST /api/admin/marketing/studio/clips → turn a library picture into a short clip with Gemini Omni (the product's
 * lib/render/ai-video.ts), optionally ending on a second picture (lib/marketing/video.ts), or extend / change a clip
 * Omni made. Starts the job and returns the new (processing) asset, the original kept; the page polls
 * GET …/clips/:id until it's ready. Admin only.
 * Body: { imageId, endImageId?, seconds?, resolution?, prompt? }
 *    or { clipId, mode: "extend"|"edit", prompt, seconds? (extend: the new seconds), resolution? }.
 */
export const runtime = "nodejs";
export const maxDuration = 60;

export async function POST(req: Request) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const key = geminiKey();
  if (!key) return json({ error: "No Gemini key on the server." }, 503);

  const b = await req.json().catch(() => ({}));
  if (b.mode === "extend" || b.mode === "edit") return followUp(gate, key, b);
  const resolution: VideoResolution = b.resolution === "1080p" ? "1080p" : "720p";
  const ending = isUuid(b.endImageId) && b.endImageId !== b.imageId;
  const seconds = ending ? Math.min(OMNI_LIMITS.endFrameMaxSeconds, clipSeconds(b.seconds)) : clipSeconds(b.seconds);
  const prompt = String(b.prompt ?? "").trim().slice(0, 3000) || DEFAULT_MOTION_PROMPT;
  const src = isUuid(b.imageId) ? await readAssetImage(gate.db, b.imageId) : null;
  if (!src) return json({ error: "Pick a ready picture from the library." }, 400);
  const aspect = aspectOf(imageSize(src.bytes));
  const estimate = clipUsd(CLIP_MODEL.id, seconds, resolution);
  const end = ending ? await readAssetImage(gate.db, b.endImageId) : null;
  if (ending && !end) return json({ error: "Pick a ready picture to end on." }, 400);

  const t0 = Date.now();
  const toB64 = (u: Uint8Array) => Buffer.from(u).toString("base64");
  const started: StartResult = end
    ? await startFirstLast({ key, first: { mimeType: src.mime, data: toB64(src.bytes) }, last: { mimeType: end.mime, data: toB64(end.bytes) }, prompt, seconds, aspect, resolution }, fetch)
    : await startVideo({ key, image: `data:${src.mime};base64,${toB64(src.bytes)}`, prompt, seconds, resolution }, fetch);
  if (!started.ok) {
    await logMarketingAi({ feature: "marketing_clip", model: CLIP_MODEL.id, user_id: gate.userId, cost_usd: 0, cost_known: true, duration_ms: Date.now() - t0, ok: false, error: started.error, meta: { stage: "start", image_id: src.id } });
    return json({ error: started.error }, 502);
  }
  const { data: row, error } = await gate.db
    .from("marketing_assets")
    .insert({ created_by: gate.userId, kind: "clip", status: "processing", title: src.title, prompt, model: CLIP_MODEL.id, aspect, seconds, job_id: started.interactionId, source_ids: end ? [src.id, end.id] : [src.id], meta: { resolution, estimate_usd: estimate, started_at: new Date().toISOString(), ...(end ? { mode: "first_last", end_image_id: end.id } : {}) } })
    .select("id")
    .single();
  if (error) return json({ error: error.message }, 500);
  return json({ id: (row as { id: string }).id, seconds, aspect, estimateUsd: estimate });
}

type Gate = Extract<Awaited<ReturnType<typeof marketingAdmin>>, { ok: true }>;

/** Extend or change a ready Omni clip (lib/marketing/video.ts startFollowUp): a new clip row, the original kept. */
async function followUp(gate: Gate, key: string, b: Record<string, unknown>) {
  const mode = b.mode as "extend" | "edit";
  const prompt = String(b.prompt ?? "").trim().slice(0, 3000);
  if (!prompt) return json({ error: mode === "extend" ? "Say what happens next." : "Say what to change." }, 400);
  if (!isUuid(b.clipId)) return json({ error: "Pick a ready clip." }, 400);
  const { data } = await gate.db.from("marketing_assets").select("id, kind, status, model, job_id, aspect, seconds, title, meta").eq("id", b.clipId).is("deleted_at", null).maybeSingle();
  const src = data as { id: string; kind: string; status: string; model: string | null; job_id: string | null; aspect: string | null; seconds: number | null; title: string | null; meta: Record<string, unknown> | null } | null;
  if (!src || src.kind !== "clip" || src.status !== "ready" || !src.job_id || src.model !== CLIP_MODEL.id) return json({ error: "Pick a ready clip Omni made (trimmed or uploaded clips can't be continued)." }, 400);
  const clipSecs = Number(src.seconds) || 8;
  const resolution: VideoResolution = b.resolution === "1080p" ? "1080p" : b.resolution === "720p" ? "720p" : src.meta?.resolution === "1080p" ? "1080p" : "720p";
  const aspect = src.aspect === "9:16" ? "9:16" : "16:9";
  const L = OMNI_LIMITS;
  const newSecs = Math.min(L.extendSeconds.max, Math.max(L.extendSeconds.min, Math.round(Number(b.seconds) || 5)));
  if (mode === "extend" && clipSecs + newSecs > L.extendTotalMax + 0.5) return json({ error: `Omni stops at ${L.extendTotalMax} s in all; this clip is ${Math.round(clipSecs)} s.` }, 400);
  if (mode === "edit" && clipSecs > L.editMaxSeconds + 0.5) return json({ error: `Omni changes clips up to ${L.editMaxSeconds} s; this one is ${Math.round(clipSecs)} s.` }, 400);

  const estimate = followUpEstimateUsd(mode, clipSecs, newSecs, resolution);
  const t0 = Date.now();
  const started = await startFollowUp({ key, previousId: src.job_id, mode, prompt, aspect, resolution, seconds: newSecs }, fetch);
  if (!started.ok) {
    await logMarketingAi({ feature: "marketing_clip", model: CLIP_MODEL.id, user_id: gate.userId, cost_usd: 0, cost_known: true, duration_ms: Date.now() - t0, ok: false, error: started.error, meta: { stage: "start", mode, source_id: src.id } });
    return json({ error: started.error }, 502);
  }
  const seconds = mode === "extend" ? clipSecs + newSecs : clipSecs;
  const { data: row, error } = await gate.db
    .from("marketing_assets")
    .insert({ created_by: gate.userId, kind: "clip", status: "processing", title: src.title, prompt, model: CLIP_MODEL.id, aspect, seconds, job_id: started.interactionId, source_ids: [src.id], meta: { resolution, mode, parent_clip_id: src.id, new_seconds: mode === "extend" ? newSecs : null, estimate_usd: estimate, started_at: new Date().toISOString() } })
    .select("id")
    .single();
  if (error) return json({ error: error.message }, 500);
  return json({ id: (row as { id: string }).id, seconds, aspect, estimateUsd: estimate });
}
