/**
 * Marketing hub (jarvis-kit templates/marketing-hub): the Studio's ideas. Ready picture and motion ideas come from
 * marketing.config.ts (brand.pictureIdeas / motionIdeas); fresh ones come from the text model on demand ("Suggest
 * ideas" / "Suggest motion", about $0.002 each). The route logs each call with purpose = marketing.
 */
import { textUsd } from "./prices";
import { GEMINI_BASE } from "./studio-shared";

/** What the ideas prompt knows about the product (all from marketing.config.ts). */
export interface IdeasBrand { name: string; product: string; guardrails: string; audiences: string[] }

export type IdeaKind = "picture" | "motion";
export const IDEAS_PER_CALL = 6;
export const IDEAS_MODEL = "gemini-3.8-flash";

/** The instruction for fresh ideas: the product, the brand, what not to repeat. */
export function ideasPrompt(kind: IdeaKind, brand: IdeasBrand, avoid: string[] = [], hasImage = false): string {
  const avoidBlock = avoid.length ? `\n\nAlready shown (write different ones, not rewordings):\n${avoid.slice(0, 30).map((a) => `- ${a}`).join("\n")}` : "";
  if (kind === "motion") {
    return [
      `Write ${IDEAS_PER_CALL} motion prompts for an image-to-video model that turns ${hasImage ? "the attached marketing picture" : `a marketing still of ${brand.name} in use`} into an 8-second clip.`,
      hasImage ? "Fit each to what is actually in the picture (the subject, the people, the setting, the light)." : "",
      "Each one: a single continuous shot, calm and cinematic, mostly camera moves (orbit, push-in, parallax, pan, rise) and subtle natural motion; keep the people, objects, screens, text and composition exactly as they are, add or remove nothing, no new text.",
      "One or two sentences each, in English.",
      `Answer with JSON only: {"ideas": ["...", ...]}.`,
    ].filter(Boolean).join(" ") + avoidBlock;
  }
  return [
    `Write ${IDEAS_PER_CALL} ideas for marketing pictures of ${brand.name}, each a ready prompt for an image model.`,
    brand.product,
    brand.audiences.length ? `Show real moments where it helps the people it is for: ${brand.audiences.join("; ")}.` : "Show real moments where it helps the people it is for.",
    "Vary the setting, the time of day and the framing (wide, aerial, close-up, over the shoulder).",
    `Brand rules the picture will follow (don't repeat them in the idea, just stay inside them): ${brand.guardrails}`,
    "Never promise results the product can't guarantee. One or two concrete sentences each: who, where, what they are doing, the light. In English.",
    `Answer with JSON only: {"ideas": ["...", ...]}.`,
  ].join(" ") + avoidBlock;
}

/** The ideas in a model answer: JSON {ideas:[…]} (or a bare array), trimmed, deduped, at most IDEAS_PER_CALL. */
export function parseIdeas(text: string): string[] {
  const raw = String(text ?? "").replace(/^```(?:json)?\s*|\s*```$/g, "").trim();
  const read = (s: string): unknown => {
    const j = JSON.parse(s);
    return Array.isArray(j) ? j : (j as { ideas?: unknown })?.ideas;
  };
  let list: unknown = null;
  try {
    list = read(raw);
  } catch {
    const m = raw.match(/\{[\s\S]*\}|\[[\s\S]*\]/);
    if (m) try { list = read(m[0]); } catch { /* none */ }
  }
  if (!Array.isArray(list)) return [];
  const seen = new Set<string>();
  const out: string[] = [];
  for (const v of list) {
    const s = typeof v === "string" ? v.replace(/\s+/g, " ").trim().slice(0, 600) : "";
    if (s.length < 12 || seen.has(s.toLowerCase())) continue;
    seen.add(s.toLowerCase());
    out.push(s);
    if (out.length >= IDEAS_PER_CALL) break;
  }
  return out;
}

export interface IdeasResult { ideas: string[]; model: string; inputTokens: number; outputTokens: number; costUsd: number; ms: number }

/** Fresh ideas from the text model, priced from Google's token counts. `image` (motion only) rides along inline. */
export async function suggestIdeas(o: { kind: IdeaKind; brand: IdeasBrand; avoid?: string[]; image?: { mimeType: string; data: string }; key: string }, fetchFn: typeof fetch): Promise<IdeasResult> {
  const prompt = ideasPrompt(o.kind, o.brand, o.avoid ?? [], !!o.image);
  const parts = [...(o.image ? [{ inlineData: { mimeType: o.image.mimeType, data: o.image.data } }] : []), { text: prompt }];
  const t0 = Date.now();
  const res = await fetchFn(`${GEMINI_BASE}/models/${encodeURIComponent(IDEAS_MODEL)}:generateContent`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "x-goog-api-key": o.key },
    body: JSON.stringify({ contents: [{ role: "user", parts }], generationConfig: { responseMimeType: "application/json", temperature: 1, thinkingConfig: { thinkingLevel: "low" } } }),
  });
  const body = (await res.json().catch(() => ({}))) as { error?: { message?: string }; candidates?: { content?: { parts?: { text?: string; thought?: boolean }[] } }[]; usageMetadata?: Record<string, number> };
  if (!res.ok) throw new Error(body?.error?.message || `HTTP ${res.status}`);
  const text = (body?.candidates?.[0]?.content?.parts ?? []).filter((p) => typeof p?.text === "string" && !p.thought).map((p) => p.text).join("");
  const u = body?.usageMetadata ?? {};
  const inputTokens = u.promptTokenCount ?? 0;
  const outputTokens = (u.candidatesTokenCount ?? 0) + (u.thoughtsTokenCount ?? 0);
  return { ideas: parseIdeas(text), model: IDEAS_MODEL, inputTokens, outputTokens, costUsd: textUsd(IDEAS_MODEL, inputTokens, outputTokens), ms: Date.now() - t0 };
}
