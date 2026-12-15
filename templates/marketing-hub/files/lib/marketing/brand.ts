/**
 * Marketing hub (jarvis-kit templates/marketing-hub): the Nano Banana (Gemini native image) models, request and
 * response shapes, and the branded prompt. The brand text itself is per product: marketing.config.ts → brand.
 */
import { imagePriceUsd } from "./prices";

/** Every Nano Banana model on the Gemini API, in picker order (prices from ./prices.ts, checked 2026-12-14). */
export const IMAGE_MODELS = {
  nb3: { id: "gemini-nano-banana-3", label: "Nano Banana 3", sizes: ["1K", "2K", "4K", "8K"], defaultSize: "1K" },
  nb21: { id: "gemini-nano-banana-2.1", label: "Nano Banana 2.1", sizes: ["1K", "2K", "4K"], defaultSize: "1K" },
  flash: { id: "gemini-3.1-flash-image", label: "Nano Banana 2 (Flash)", sizes: ["1K", "2K", "4K"], defaultSize: "1K" },
  pro: { id: "gemini-3-pro-image", label: "Nano Banana Pro", sizes: ["1K", "2K", "4K"], defaultSize: "1K" },
  lite: { id: "gemini-3.1-flash-lite-image", label: "Nano Banana 2 Lite", sizes: [], defaultSize: undefined },
  legacy: { id: "gemini-2.5-flash-image", label: "Nano Banana (original, Google ends it 15 Mar 2027)", sizes: [], defaultSize: undefined },
} as const satisfies Record<string, { id: string; label: string; sizes: readonly string[]; defaultSize: string | undefined }>;
export type ImageModelKey = keyof typeof IMAGE_MODELS;

/** The Studio's default: Nano Banana 3, Google's newest, at the lowest 1K price of the family. */
export const DEFAULT_IMAGE_MODEL: ImageModelKey = "nb3";
export const imageModelKey = (k: unknown): ImageModelKey => (typeof k === "string" && k in IMAGE_MODELS ? (k as ImageModelKey) : DEFAULT_IMAGE_MODEL);
export const estimateUsd = (k: ImageModelKey, size?: string) => imagePriceUsd(IMAGE_MODELS[k].id, size ?? IMAGE_MODELS[k].defaultSize);

/** The four the Studio offers (16:9 first: the default). */
export const STUDIO_ASPECTS = ["16:9", "1:1", "9:16", "4:5"] as const;

/** The Studio's default brand preset: the visual rules, then the product paragraph (both from marketing.config.ts). */
export const brandPreset = (b: { guardrails: string; product: string }) => [b.guardrails.trim(), b.product.trim()].filter(Boolean).join("\n\n");

/** The prompt actually sent: the person's words, then the brand preset (when on). */
export function brandedPrompt(prompt: string, brand: string | null | undefined): string {
  const p = String(prompt ?? "").trim();
  const b = String(brand ?? "").trim();
  return b ? `${p}\n\n${b}` : p;
}

/** The generateContent body for one picture. */
export function imagePayload(o: { prompt: string; aspect: string; size?: string; refs?: { mimeType: string; data: string }[] }) {
  const imageConfig: Record<string, string> = { aspectRatio: o.aspect };
  if (o.size) imageConfig.imageSize = o.size;
  return {
    contents: [{ role: "user", parts: [...(o.refs ?? []).map((r) => ({ inlineData: { mimeType: r.mimeType, data: r.data } })), { text: o.prompt }] }],
    generationConfig: { responseModalities: ["TEXT", "IMAGE"], imageConfig },
  };
}

type Part = { inlineData?: { mimeType?: string; data?: string }; text?: string };
/** The pictures (base64) and any text notes in a generateContent response; `error` when there is no picture. */
export function parseImageResponse(body: unknown): { images: { mimeType: string; data: string }[]; notes: string[]; error?: string } {
  const b = body as { candidates?: { content?: { parts?: Part[] }; finishReason?: string }[]; promptFeedback?: { blockReason?: string } } | null;
  const parts = b?.candidates?.[0]?.content?.parts ?? [];
  const images = parts.filter((p) => p?.inlineData?.data && /^image\//.test(p.inlineData.mimeType ?? "")).map((p) => ({ mimeType: String(p.inlineData!.mimeType), data: String(p.inlineData!.data) }));
  const notes = parts.filter((p) => typeof p?.text === "string" && p.text.trim()).map((p) => String(p.text).trim());
  if (images.length) return { images, notes };
  const reason = b?.candidates?.[0]?.finishReason || b?.promptFeedback?.blockReason || "no image returned";
  return { images, notes, error: `No image returned (${reason})${notes.length ? `: ${notes.join(" ")}` : ""}` };
}
