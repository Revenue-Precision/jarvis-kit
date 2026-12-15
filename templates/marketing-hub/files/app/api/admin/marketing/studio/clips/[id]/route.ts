import { ASSET_COLUMNS, geminiKey, marketingAdmin, logMarketingAi, type AssetRow, json, bucket } from "@/lib/marketing/studio";
import { pollVideo } from "@/lib/marketing/omni";
import { clipUsd } from "@/lib/marketing/prices";
import { omniUsageCostUsd } from "@/lib/marketing/video";
import { CLIP_MODEL, assetPath, isUuid, type VideoResolution } from "@/lib/marketing/studio-shared";

/**
 * GET /api/admin/marketing/studio/clips/:id → how a clip is doing. Asks Google once; when it's done, saves the video to
 * the library and records its cost in the app's AI log (purpose = marketing), exactly once: the row is leased
 * processing → finishing first, so two polls never both save it. Admin only.
 */
export const runtime = "nodejs";
export const maxDuration = 60;

export async function GET(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const { id } = await params;
  if (!isUuid(id)) return json({ error: "Not found" }, 404);
  const { data } = await gate.db.from("marketing_assets").select(ASSET_COLUMNS).eq("id", id).eq("kind", "clip").maybeSingle();
  const row = data as unknown as AssetRow | null;
  if (!row) return json({ error: "Not found" }, 404);
  if (row.status !== "processing") return json({ id, status: row.status, error: row.error });

  const key = geminiKey();
  if (!key || !row.job_id) return json({ error: "Can't check this clip." }, 500);
  const elapsedMs = Date.now() - Date.parse(String(row.meta?.started_at ?? row.created_at));
  const now = () => new Date().toISOString();

  const r = await pollVideo({ key, interactionId: row.job_id }, fetch);
  if (r.state === "processing") {
    // Twenty minutes with nothing: give up rather than poll forever (nothing is billed for a clip that never came).
    if (elapsedMs > 20 * 60_000) {
      await gate.db.from("marketing_assets").update({ status: "failed", error: "Timed out", updated_at: now() }).eq("id", id).eq("status", "processing");
      return json({ id, status: "failed", error: "Timed out" });
    }
    return json({ id, status: "processing", elapsedMs });
  }
  if (r.state === "failed") {
    const { data: leased } = await gate.db.from("marketing_assets").update({ status: "failed", error: r.error, updated_at: now() }).eq("id", id).eq("status", "processing").select("id");
    if (leased?.length) await logMarketingAi({ feature: "marketing_clip", model: CLIP_MODEL.id, user_id: gate.userId, cost_usd: 0, cost_known: true, duration_ms: elapsedMs, ok: false, error: r.error, meta: { asset_id: id } });
    return json({ id, status: "failed", error: r.error });
  }

  const { data: leased } = await gate.db.from("marketing_assets").update({ status: "finishing", updated_at: now() }).eq("id", id).eq("status", "processing").select("id");
  if (!leased?.length) return json({ id, status: "finishing" });

  const resolution = (row.meta?.resolution as VideoResolution) || "720p";
  const seconds = r.seconds ?? (Number(row.seconds) || 8);
  // Google's own token counts when it sends them (an extend or change also bills the old clip as input); else the
  // estimate the row was started at for a follow-up; else seconds × the per-second price.
  const fromUsage = omniUsageCostUsd(r.usage);
  const estimate = Number(row.meta?.estimate_usd);
  const followUp = row.meta?.mode === "extend" || row.meta?.mode === "edit";
  const costUsd = fromUsage ?? (followUp && Number.isFinite(estimate) && estimate > 0 ? estimate : clipUsd(CLIP_MODEL.id, seconds, resolution));
  let bytes: Uint8Array;
  try {
    bytes = r.body instanceof Uint8Array ? r.body : new Uint8Array(await new Response(r.body).arrayBuffer());
  } catch (e) {
    bytes = new Uint8Array();
    console.error("marketing clip download", e);
  }
  const path = assetPath("clip", id, r.mime);
  const up = bytes.length ? await gate.db.storage.from(bucket()).upload(path, bytes, { contentType: r.mime, upsert: true }) : { error: { message: "empty download" } };
  // Google has billed it whether or not our save worked: record the cost either way.
  await logMarketingAi({
    feature: "marketing_clip",
    model: CLIP_MODEL.id,
    user_id: gate.userId,
    image_count: 1,
    cost_usd: costUsd,
    cost_known: fromUsage != null || r.seconds != null,
    duration_ms: elapsedMs,
    ok: !up.error,
    error: up.error?.message ?? null,
    meta: { asset_id: id, seconds, resolution, bytes: bytes.length, seconds_from: r.seconds != null ? "google" : "asked", mode: row.meta?.mode ?? "image_to_video", priced: fromUsage != null ? "usage" : followUp ? "estimate" : "per_second", usage: r.usage ?? null },
  });
  const { error } = await gate.db
    .from("marketing_assets")
    .update(
      up.error
        ? { status: "failed", error: `Saving the clip failed: ${up.error.message}`, cost_usd: costUsd, updated_at: now() }
        : { status: "ready", storage_path: path, mime: r.mime, bytes: bytes.length, seconds, cost_usd: costUsd, meta: { ...row.meta, render_ms: elapsedMs }, updated_at: now() },
    )
    .eq("id", id);
  if (error || up.error) return json({ id, status: "failed", error: error?.message ?? up.error?.message }, 500);
  return json({ id, status: "ready", seconds, costUsd, renderMs: elapsedMs });
}
