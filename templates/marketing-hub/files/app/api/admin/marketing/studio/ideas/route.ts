import { config, geminiKey, marketingAdmin, readAssetImage, logMarketingAi, json } from "@/lib/marketing/studio";
import { IDEAS_MODEL, suggestIdeas, type IdeaKind } from "@/lib/marketing/ideas";
import { isUuid } from "@/lib/marketing/studio-shared";

/**
 * POST /api/admin/marketing/studio/ideas → fresh ideas from the text model for the picture box or the clip's motion
 * box, logged in the app's AI log (purpose = marketing). Admin only.
 * Body: { kind: "picture" | "motion", imageId?: string (motion: the picture the clip starts from), avoid?: string[] }.
 */
export const runtime = "nodejs";
export const maxDuration = 60;

export async function POST(req: Request) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const key = geminiKey();
  if (!key) return json({ error: "No Gemini key on the server." }, 503);

  const b = await req.json().catch(() => ({}));
  const kind: IdeaKind = b.kind === "motion" ? "motion" : "picture";
  const avoid = (Array.isArray(b.avoid) ? b.avoid : []).filter((s: unknown) => typeof s === "string").slice(0, 30).map((s: string) => s.slice(0, 300));
  const src = kind === "motion" && isUuid(b.imageId) ? await readAssetImage(gate.db, b.imageId) : null;
  const image = src ? { mimeType: src.mime, data: Buffer.from(src.bytes).toString("base64") } : undefined;

  const t0 = Date.now();
  try {
    const brand = { name: config.product, product: config.brand.product, guardrails: config.brand.guardrails, audiences: config.audiences };
    const r = await suggestIdeas({ kind, brand, avoid, image, key }, fetch);
    await logMarketingAi({ feature: "marketing_ideas", model: r.model, user_id: gate.userId, input_tokens: r.inputTokens, output_tokens: r.outputTokens, cost_usd: r.costUsd, cost_known: true, duration_ms: r.ms, ok: r.ideas.length > 0, meta: { kind, with_image: !!image, ideas: r.ideas.length } });
    if (!r.ideas.length) return json({ error: "No ideas came back. Try again." }, 502);
    return json({ ideas: r.ideas, costUsd: r.costUsd, model: r.model });
  } catch (e) {
    const msg = e instanceof Error ? e.message : String(e);
    await logMarketingAi({ feature: "marketing_ideas", model: IDEAS_MODEL, user_id: gate.userId, cost_usd: 0, cost_known: true, duration_ms: Date.now() - t0, ok: false, error: msg, meta: { kind } });
    return json({ error: msg }, 502);
  }
}
