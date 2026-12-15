/**
 * Marketing hub (jarvis-kit templates/marketing-hub): the Studio's ONE price table. What Google charges for each
 * picture, each second of clip, each edit and the ideas text model. Read by brand.ts, studio.ts, edit.ts, video.ts and
 * ideas.ts. A product's own AI price tables are separate and untouched.
 *
 * Source: Google's Gemini API pricing page (standard paid tier, not batch), checked 2026-12-14:
 *   https://ai.google.dev/gemini-api/docs/pricing
 * Gone from the Gemini API, so not here: Imagen, the Nano Banana previews, every Veo model (the 3.1 previews shut down
 * 2026-10-22; GA Veo is only on Vertex AI, which takes a Cloud project's logins, not an API key), gemini-omni-1.1-flash
 * and gemini-omni-flash-preview.
 */

/** The one image-to-video model on the Gemini API with an API key (checked 2026-12-14). */
export const VIDEO_MODEL = "gemini-omni-1.2-flash";

export const PRICES_SOURCE = { url: "https://ai.google.dev/gemini-api/docs/pricing", checked: "2026-12-14" };

/** USD per output picture by imageSize (a model with one fixed size lists it under "1K"), and $/1M input tokens. */
export const IMAGE_PRICES: Record<string, { perImage: Record<string, number>; inPerM: number }> = {
  "gemini-nano-banana-3": { perImage: { "1K": 0.0336, "2K": 0.0504, "4K": 0.113, "8K": 0.3402 }, inPerM: 1.5 },
  "gemini-nano-banana-2.1": { perImage: { "1K": 0.0336, "2K": 0.0504, "4K": 0.113 }, inPerM: 1.5 },
  "gemini-3.1-flash-image": { perImage: { "512": 0.045, "1K": 0.067, "2K": 0.101, "4K": 0.151 }, inPerM: 0.5 },
  "gemini-3-pro-image": { perImage: { "1K": 0.134, "2K": 0.134, "4K": 0.24 }, inPerM: 2 },
  "gemini-3.1-flash-lite-image": { perImage: { "1K": 0.0336 }, inPerM: 0.25 },
  "gemini-2.5-flash-image": { perImage: { "1K": 0.039 }, inPerM: 0.3 },
};

/** USD per second of clip by resolution. Omni bills output tokens at $12/1M (5,792 tokens a second at 720p). */
export const VIDEO_PRICES: Record<string, Record<"720p" | "1080p", number>> = {
  "gemini-omni-1.2-flash": { "720p": 0.0695, "1080p": 0.1043 },
};

/** The ideas text model ("Suggest ideas" / "Suggest motion"), $/1M tokens; doubles on 2027-01-01. */
export const TEXT_PRICES: Record<string, { inPerM: number; outPerM: number; steps?: { from: string; inPerM: number; outPerM: number }[] }> = {
  "gemini-3.8-flash": { inPerM: 0.75, outPerM: 3.75, steps: [{ from: "2027-01-01", inPerM: 1.5, outPerM: 7.5 }] },
};

/** Price of one picture at a size (its 1K price when that size isn't listed). 0 for an unknown model. */
export function imagePriceUsd(modelId: string, size?: string): number {
  const row = IMAGE_PRICES[modelId]?.perImage;
  if (!row) return 0;
  if (size && row[size] != null) return row[size];
  return row["1K"] ?? Math.min(...Object.values(row));
}

/** What a picture call cost: the pictures plus the prompt's input tokens (Google's count when given, else ~chars/4). */
export function imageCallUsd(modelId: string, size: string | undefined, images: number, promptTokens: number | null, promptChars = 0): number {
  const inTok = promptTokens ?? Math.ceil(promptChars / 4);
  const inPerM = IMAGE_PRICES[modelId]?.inPerM ?? 0;
  return Math.round((imagePriceUsd(modelId, size) * images + (inTok * inPerM) / 1e6) * 1e6) / 1e6;
}

/** What a clip costs (USD, 4 dp). */
export const clipUsd = (modelId: string, seconds: number, resolution: "720p" | "1080p" = "720p") =>
  Math.round((VIDEO_PRICES[modelId]?.[resolution] ?? 0) * seconds * 1e4) / 1e4;

/** What a text call cost (USD, 6 dp), at the price on that day. */
export function textUsd(modelId: string, inTokens: number, outTokens: number, day = new Date().toISOString().slice(0, 10)): number {
  const m = TEXT_PRICES[modelId];
  if (!m) return 0;
  let p = { inPerM: m.inPerM, outPerM: m.outPerM };
  for (const s of m.steps ?? []) if (day >= s.from) p = s;
  return Math.round(((inTokens * p.inPerM + outTokens * p.outPerM) / 1e6) * 1e6) / 1e6;
}

/**
 * What an EDIT is billed (Admin → Marketing → Studio → Edit). Google bills edits, upscales and cut-outs by tokens, not
 * per picture: USD per 1M tokens of input (text, the pictures sent), picture output, and text + thinking output. Same
 * pricing page, standard tier, checked 2026-12-14. Measured on Nano Banana 3: a ~1–2K picture sent in = 1,120 input tokens (a mask is one more picture), a 1K
 * picture out = 1,120 tokens, 2K = 1,680; thinking ~700–1,300 tokens. So a 1K masked edit ≈ $0.047, a 1K cut-out
 * ≈ $0.041, an upscale to 2K ≈ $0.052 (no thinking).
 */
export const IMAGE_TOKEN_RATES: Record<string, { input: number; imageOut: number; textOut: number }> = {
  "gemini-nano-banana-3": { input: 1.5, imageOut: 30, textOut: 7.5 },
  "gemini-nano-banana-2.1": { input: 1.5, imageOut: 30, textOut: 7.5 },
  "gemini-3.1-flash-image": { input: 0.5, imageOut: 60, textOut: 3 },
  "gemini-3-pro-image": { input: 2, imageOut: 120, textOut: 12 },
  "gemini-3.1-flash-lite-image": { input: 0.25, imageOut: 30, textOut: 1.5 },
  "gemini-2.5-flash-image": { input: 0.3, imageOut: 30, textOut: 2.5 },
};

/**
 * Omni's other rates (USD per 1M tokens): input $1.50 (text / image / video), text + thinking out $9, video out $12.
 * A clip that is extended or changed is sent back in as input: 5,792 tokens a second at 720p ≈ $0.0087 a second.
 * Extending bills only the NEW seconds as video output (the reply is the whole longer clip); a change bills the
 * whole clip's length as output.
 */
export const OMNI_TOKEN_RATES = { input: 1.5, textOut: 9, videoOut: 12 };
export const OMNI_INPUT_USD_PER_SECOND = Math.round(5792 * 1.5) / 1e6;

/**
 * A call's real cost from Google's Interactions usage block (total_input_tokens, output_tokens_by_modality,
 * total_thought_tokens). USD, 4 dp; null when there is no usage block.
 */
export function usageCostUsd(rates: { input: number; imageOut?: number; videoOut?: number; textOut: number }, usage: unknown): number | null {
  if (!usage || typeof usage !== "object") return null;
  const u = usage as { output_tokens_by_modality?: unknown; total_thought_tokens?: unknown; total_input_tokens?: unknown };
  const by = (Array.isArray(u.output_tokens_by_modality) ? u.output_tokens_by_modality : []) as { modality?: unknown; tokens?: unknown }[];
  const out = (m: string) => by.filter((x) => String(x?.modality).toLowerCase() === m).reduce((s, x) => s + (Number(x?.tokens) || 0), 0);
  const media = out("image") + out("video");
  const text = out("text") + (Number(u.total_thought_tokens) || 0);
  const mediaRate = rates.imageOut ?? rates.videoOut ?? 0;
  const usd = ((Number(u.total_input_tokens) || 0) * rates.input + media * mediaRate + text * rates.textOut) / 1e6;
  return Math.round(usd * 1e4) / 1e4;
}
