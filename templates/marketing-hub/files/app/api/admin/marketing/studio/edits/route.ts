import sharp from "sharp";
import { geminiKey, marketingAdmin, logMarketingAi, json, bucket } from "@/lib/marketing/studio";
import { IMAGE_MODELS } from "@/lib/marketing/brand";
import { EDIT_OPS, MAX_EDIT_IMAGES, OUTPAINT_ASPECTS, aspectLabel, editModel, isEditOp, maskedImages, outpaintImages, plainImage, runEdit, type EditOp } from "@/lib/marketing/edit";
import { assetPath, cleanRef, isUuid } from "@/lib/marketing/studio-shared";

/**
 * POST /api/admin/marketing/studio/edits → edit a library picture (lib/marketing/edit.ts) on the product's
 * Gemini key and save the result as a NEW version (the original is never touched): meta.edit = { op, parent_id,
 * root_id, prompt, masked, … }, source_ids = [parent, …reference pictures]. Every call goes to the app's AI log with
 * purpose = marketing, priced from Google's token counts. Admin only.
 * Body: { sourceId, op: "edit"|"outpaint"|"upscale"|"cutout", prompt?, mask? (PNG base64, white = change),
 *         refIds? (library pictures), refs? (brand marks, base64), model?, size?, aspect? (outpaint) }.
 */
export const runtime = "nodejs";
export const maxDuration = 120;

export async function POST(req: Request) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const key = geminiKey();
  if (!key) return json({ error: "No Gemini key on the server." }, 503);

  const b = await req.json().catch(() => ({}));
  const op: EditOp | null = isEditOp(b.op) ? b.op : null;
  if (!op) return json({ error: "Unknown edit." }, 400);
  const prompt = String(b.prompt ?? "").trim().slice(0, 3000);
  if (EDIT_OPS[op].needsPrompt && !prompt) return json({ error: "Write what to change." }, 400);
  const maskData = op === "edit" && typeof b.mask === "string" && b.mask ? b.mask : null;
  if (maskData && (maskData.length > 12 * 1024 * 1024 || !/^[A-Za-z0-9+/=]+$/.test(maskData.slice(0, 200)))) return json({ error: "Bad mask." }, 400);
  const model = editModel(op, b.model, !!maskData);
  const modelId = IMAGE_MODELS[model].id;
  const size = EDIT_OPS[op].sizes.includes(b.size) ? String(b.size) : EDIT_OPS[op].sizes[0];
  const aspect = op === "outpaint" ? (OUTPAINT_ASPECTS.includes(b.aspect) ? String(b.aspect) : null) : null;
  if (op === "outpaint" && !aspect) return json({ error: "Pick the new shape." }, 400);

  // The picture being edited, and any library pictures riding along as references.
  if (!isUuid(b.sourceId)) return json({ error: "Pick a ready picture from the library." }, 400);
  const { data: srcRow } = await gate.db.from("marketing_assets").select("id, kind, status, storage_path, mime, title, meta").eq("id", b.sourceId).is("deleted_at", null).maybeSingle();
  const src = srcRow as { id: string; kind: string; status: string; storage_path: string | null; mime: string | null; title: string | null; meta: Record<string, unknown> | null } | null;
  if (!src || src.kind !== "image" || src.status !== "ready" || !src.storage_path) return json({ error: "Pick a ready picture from the library." }, 400);
  const dl = await gate.db.storage.from(bucket()).download(src.storage_path);
  if (dl.error || !dl.data) return json({ error: "Couldn't read the picture." }, 500);
  const bytes = new Uint8Array(await dl.data.arrayBuffer());

  const refIds: string[] = op === "edit" ? (Array.isArray(b.refIds) ? b.refIds : []).filter((x: unknown) => isUuid(x) && x !== src.id).slice(0, MAX_EDIT_IMAGES - 2) : [];
  const brandRefs = op === "edit" ? ((Array.isArray(b.refs) ? b.refs : []).slice(0, 2).map(cleanRef).filter(Boolean) as { mimeType: string; data: string }[]) : [];
  const refs: { mimeType: string; data: string }[] = [...brandRefs];
  if (refIds.length) {
    const { data: rows } = await gate.db.from("marketing_assets").select("id, kind, status, storage_path, mime").in("id", refIds).is("deleted_at", null);
    const list = (rows ?? []) as { id: string; kind: string; status: string; storage_path: string | null; mime: string | null }[];
    for (const id of refIds) {
      const r = list.find((x) => x.id === id);
      if (!r || r.kind !== "image" || r.status !== "ready" || !r.storage_path) continue;
      const f = await gate.db.storage.from(bucket()).download(r.storage_path);
      if (f.data) refs.push({ mimeType: r.mime || "image/png", data: Buffer.from(await f.data.arrayBuffer()).toString("base64") });
    }
  }
  if (refs.length + (maskData ? 2 : 1) > MAX_EDIT_IMAGES) return json({ error: `At most ${MAX_EDIT_IMAGES} pictures in one edit.` }, 400);

  let base: { mimeType: string; data: string };
  let mask: { data: string } | null = null;
  try {
    if (op === "outpaint") {
      const o = await outpaintImages(bytes, aspect!);
      base = { mimeType: "image/png", data: o.base.toString("base64") };
      mask = { data: o.mask.toString("base64") };
    } else if (maskData) {
      const m = await maskedImages(bytes, Buffer.from(maskData, "base64"));
      base = { mimeType: "image/png", data: m.base.toString("base64") };
      mask = { data: m.mask.toString("base64") };
    } else {
      const p = await plainImage(bytes, src.mime || "image/png");
      base = { mimeType: p.mime, data: p.data.toString("base64") };
    }
  } catch (e) {
    return json({ error: e instanceof Error ? e.message : String(e) }, 400);
  }

  const r = await runEdit(key, { op, modelId, base, mask, refs, prompt, size }, fetch);
  const usage = r.ok ? (r.usage as Record<string, unknown> | null) : null;
  await logMarketingAi({
    feature: "marketing_image_edit",
    model: modelId,
    user_id: gate.userId,
    duration_ms: r.ms,
    ok: r.ok,
    ...(r.ok
      ? { input_tokens: Number(usage?.total_input_tokens) || 0, output_tokens: Number(usage?.total_output_tokens) || 0, thinking_tokens: Number(usage?.total_thought_tokens) || 0, image_count: r.images.length, cost_usd: r.costUsd, cost_known: true }
      : { cost_usd: 0, cost_known: true, error: r.error }),
    meta: { op, source_id: src.id, masked: !!mask, refs: refs.length, size, aspect, priced: usage ? "usage" : "per_picture" },
  });
  if (!r.ok) return json({ error: r.error }, 502);

  const parentEdit = (src.meta?.edit ?? null) as { root_id?: string } | null;
  const rootId = parentEdit?.root_id ?? src.id;
  const made: string[] = [];
  for (const img of r.images) {
    const id = crypto.randomUUID();
    const out = Buffer.from(img.data, "base64");
    const dims = await sharp(out).metadata().catch(() => null);
    const path = assetPath("image", id, img.mimeType);
    const up = await gate.db.storage.from(bucket()).upload(path, out, { contentType: img.mimeType, upsert: false });
    if (up.error) return json({ error: up.error.message }, 500);
    const { error } = await gate.db.from("marketing_assets").insert({
      id,
      created_by: gate.userId,
      kind: "image",
      status: "ready",
      title: src.title,
      prompt: prompt || EDIT_OPS[op].label,
      model: modelId,
      aspect: dims?.width && dims?.height ? aspectLabel(dims.width, dims.height) : null,
      storage_path: path,
      mime: img.mimeType,
      bytes: out.length,
      cost_usd: r.costUsd / r.images.length,
      source_ids: [src.id, ...refIds],
      meta: {
        edit: { op, parent_id: src.id, root_id: rootId, prompt, masked: !!mask, refs: refs.length, size, aspect, transparent: op === "cutout" },
        width: dims?.width ?? null,
        height: dims?.height ?? null,
        notes: r.notes,
        sent_prompt: r.sent,
        usage,
      },
    });
    if (error) return json({ error: error.message }, 500);
    made.push(id);
  }
  return json({ ids: made, costUsd: r.costUsd });
}
