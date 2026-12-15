import { generateImage, geminiKey, marketingAdmin, logMarketingAi, json, bucket } from "@/lib/marketing/studio";
import { IMAGE_MODELS, STUDIO_ASPECTS, imageModelKey } from "@/lib/marketing/brand";
import { assetPath, cleanRef } from "@/lib/marketing/studio-shared";

/**
 * POST /api/admin/marketing/studio/images → make 1–4 pictures with Nano Banana on the product's Gemini key, save each
 * to the library and record each call in the app's AI log (purpose = marketing). Admin only.
 * Body: { prompt, brand, aspect, model, size?, count?, refs?: [{ mimeType, data }] }.
 */
export const runtime = "nodejs";
export const maxDuration = 120;

export async function POST(req: Request) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const key = geminiKey();
  if (!key) return json({ error: "No Gemini key on the server." }, 503);

  const b = await req.json().catch(() => ({}));
  const prompt = String(b.prompt ?? "").trim().slice(0, 4000);
  if (!prompt) return json({ error: "Write what the picture should show." }, 400);
  const aspect = (STUDIO_ASPECTS as readonly string[]).includes(b.aspect) ? String(b.aspect) : "16:9";
  const model = imageModelKey(b.model);
  const size = (IMAGE_MODELS[model].sizes as readonly string[]).includes(b.size) ? String(b.size) : undefined;
  const count = Math.min(4, Math.max(1, Number(b.count) || 1));
  const brand = String(b.brand ?? "").slice(0, 6000);
  const refs = (Array.isArray(b.refs) ? b.refs : []).slice(0, 4).map(cleanRef).filter(Boolean) as { mimeType: string; data: string }[];

  const made: string[] = [];
  const errors: string[] = [];
  for (let i = 0; i < count; i++) {
    const r = await generateImage({ key, model, prompt, brand, aspect, size, refs }, fetch);
    await logMarketingAi({
      feature: "marketing_image",
      model: r.modelId,
      user_id: gate.userId,
      duration_ms: r.ms,
      ok: r.ok,
      ...(r.ok
        ? { input_tokens: r.inputTokens, output_tokens: r.outputTokens, image_count: r.images.length, cost_usd: r.costUsd, cost_known: true }
        : { cost_usd: 0, cost_known: true, error: r.error }),
      meta: { aspect, size: size ?? IMAGE_MODELS[model].defaultSize ?? null, refs: refs.length, brand: !!brand },
    });
    if (!r.ok) { errors.push(r.error); continue; }
    for (const img of r.images) {
      const id = crypto.randomUUID();
      const path = assetPath("image", id, img.mimeType);
      const bytes = Buffer.from(img.data, "base64");
      const up = await gate.db.storage.from(bucket()).upload(path, bytes, { contentType: img.mimeType, upsert: false });
      if (up.error) { errors.push(up.error.message); continue; }
      const { error } = await gate.db.from("marketing_assets").insert({
        id,
        created_by: gate.userId,
        kind: "image",
        status: "ready",
        title: prompt.slice(0, 80),
        prompt,
        model: r.modelId,
        aspect,
        storage_path: path,
        mime: img.mimeType,
        bytes: bytes.length,
        cost_usd: r.costUsd / r.images.length,
        meta: { brand: !!brand, size: size ?? null, refs: refs.length, notes: r.notes, sent_prompt: r.sentPrompt },
      });
      if (error) errors.push(error.message);
      else made.push(id);
    }
  }
  if (!made.length) return json({ error: errors[0] ?? "No picture came back." }, 502);
  return json({ ids: made, errors });
}
