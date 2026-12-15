import { isDemo, json } from "@/lib/admin/server";
import { geminiKey, listAssets, listPostStates, marketingAdmin, marketingSpend, json } from "@/lib/marketing/studio";
import { BRAND_REFERENCES, DEFAULT_IMAGE_MODEL, IMAGE_MODELS, INDICATIVE_LABEL, PLOTRENDER_BRAND_PRESET, STUDIO_ASPECTS, estimateUsd, type ImageModelKey } from "@/lib/marketing/brand";
import { IMAGE_TOKEN_RATES, OMNI_INPUT_USD_PER_SECOND, PRICES_SOURCE } from "@/lib/marketing/prices";
import { EDIT_OPS, MAX_EDIT_IMAGES, OUTPAINT_ASPECTS, TOKENS_PER_IMAGE_IN, editEstimateUsd, type EditOp } from "@/lib/marketing/edit";
import { OMNI_LIMITS } from "@/lib/marketing/video";
import { CLIP_MODEL, DEFAULT_CLIP_SECONDS, DEFAULT_MOTION_PROMPT } from "@/lib/marketing/studio-shared";

/**
 * GET /api/admin/marketing/studio → the Studio's whole state: the library (signed links), the marketing spend, the
 * models and prices, the brand preset, the ideas, and each post's "posted" tick and chosen asset. Admin only.
 */
export const runtime = "nodejs";

const statics = (hasKey: boolean) => ({
  hasKey,
  imageModels: (Object.keys(IMAGE_MODELS) as ImageModelKey[]).map((k) => ({ key: k, id: IMAGE_MODELS[k].id, label: IMAGE_MODELS[k].label, sizes: IMAGE_MODELS[k].sizes, size: IMAGE_MODELS[k].defaultSize ?? null, estimateUsd: estimateUsd(k), sizePrices: Object.fromEntries(IMAGE_MODELS[k].sizes.map((sz) => [sz, estimateUsd(k, sz)])) })),
  // Edits: per op, the models that may do it and an estimate per size for ONE picture sent in (two for a new shape:
  // the picture and its mask); each extra picture (a painted mask, a reference) adds perImageInUsd.
  editOps: (Object.keys(EDIT_OPS) as EditOp[]).map((op) => ({
    op,
    label: EDIT_OPS[op].label,
    needsPrompt: EDIT_OPS[op].needsPrompt,
    sizes: EDIT_OPS[op].sizes,
    models: EDIT_OPS[op].models.map((k) => ({
      key: k,
      label: IMAGE_MODELS[k].label,
      prices: Object.fromEntries(EDIT_OPS[op].sizes.map((sz) => [sz, editEstimateUsd(op, k, sz, op === "outpaint" ? 2 : 1)])),
      perImageInUsd: (TOKENS_PER_IMAGE_IN * (IMAGE_TOKEN_RATES[IMAGE_MODELS[k].id]?.input ?? 0)) / 1e6,
    })),
  })),
  outpaintAspects: OUTPAINT_ASPECTS,
  maxEditImages: MAX_EDIT_IMAGES,
  omniLimits: OMNI_LIMITS,
  omniInputUsdPerSecond: OMNI_INPUT_USD_PER_SECOND,
  defaultImageModel: DEFAULT_IMAGE_MODEL,
  pricesSource: PRICES_SOURCE,
  clipModel: CLIP_MODEL,
  defaultClipSeconds: DEFAULT_CLIP_SECONDS,
  motionPrompt: DEFAULT_MOTION_PROMPT,
  brandPreset: brandPreset(config.brand),
  brandReferences: config.brand.references,
  indicativeLabel: config.brand.indicativeLabel,
  endCard: config.brand.endCard,
  product: config.product,
  slug: config.slug,
  aspects: STUDIO_ASPECTS,
  pictureIdeas: config.brand.pictureIdeas,
  motionIdeas: config.brand.motionIdeas,
});

export async function GET() {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  try {
    const [assets, spend, posts] = await Promise.all([listAssets(gate.db), marketingSpend(gate.db), listPostStates(gate.db)]);
    return json({ assets, spend, posts, ...statics(!!geminiKey()) });
  } catch (e) {
    console.error("marketing studio", e);
    return json({ error: e instanceof Error ? e.message : String(e) }, 500);
  }
}
