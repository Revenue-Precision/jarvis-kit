/** Marketing hub kit: the price table, the brand prompt, the Nano Banana shapes, ideas and the pure checks (no network). */
import { describe, expect, it, vi } from "./harness";
import { IMAGE_PRICES, PRICES_SOURCE, TEXT_PRICES, VIDEO_PRICES, clipUsd, imageCallUsd, imagePriceUsd, textUsd } from "../prices";
import { IMAGE_MODELS, brandPreset, brandedPrompt, estimateUsd, imageModelKey, imagePayload, parseImageResponse } from "../brand";
import { IDEAS_MODEL, IDEAS_PER_CALL, ideasPrompt, parseIdeas, suggestIdeas } from "../ideas";
import { CLIP_MODEL, assetPath, cleanRef, clipSeconds, isPostId, isUuid } from "../studio-shared";
import { VIDEO_MODEL, imageSize, aspectOf, pollVideo, startVideo } from "../omni";

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

describe("one price table", () => {
  it("prices every picker model, the clip model and the ideas model, with Google's page and the check date", () => {
    for (const m of Object.values(IMAGE_MODELS)) expect(IMAGE_PRICES[m.id], m.id).toBeTruthy();
    expect(VIDEO_PRICES[VIDEO_MODEL]).toBeTruthy();
    expect(CLIP_MODEL.id).toBe(VIDEO_MODEL);
    expect(TEXT_PRICES[IDEAS_MODEL]).toBeTruthy();
    expect(PRICES_SOURCE.url).toMatch(/^https:\/\/ai\.google\.dev\//);
    expect(PRICES_SOURCE.checked).toMatch(/^\d{4}-\d{2}-\d{2}$/);
  });
  it("no Veo, Imagen or retired preview models", () => {
    const ids = [...Object.keys(IMAGE_PRICES), ...Object.keys(VIDEO_PRICES), ...Object.keys(TEXT_PRICES)].join(" ");
    expect(ids).not.toMatch(/veo|imagen|preview/i);
  });
  it("prices a picture by size, falling back to 1K, and adds input tokens", () => {
    expect(imagePriceUsd("gemini-nano-banana-3", "4K")).toBe(0.113);
    expect(imagePriceUsd("gemini-nano-banana-3", "nope")).toBe(0.0336);
    expect(imagePriceUsd("unknown")).toBe(0);
    expect(imageCallUsd("gemini-nano-banana-3", "1K", 2, 1000)).toBeCloseTo(0.0672 + 0.0015, 6);
    expect(imageCallUsd("gemini-nano-banana-3", "1K", 1, null, 4000)).toBeCloseTo(0.0336 + 0.0015, 6);
    expect(estimateUsd("nb3")).toBe(0.0336);
  });
  it("prices a clip per second and text by the day's price", () => {
    expect(clipUsd(VIDEO_MODEL, 8)).toBe(0.556);
    expect(clipUsd(VIDEO_MODEL, 8, "1080p")).toBe(0.8344);
    expect(textUsd(IDEAS_MODEL, 1_000_000, 0, "2026-12-14")).toBe(0.75);
    expect(textUsd(IDEAS_MODEL, 1_000_000, 0, "2027-01-02")).toBe(1.5);
  });
});

const BRAND = { name: "Acme", product: "About the product: Acme does one thing well.", guardrails: "Brand guidelines for Acme: ink #111111, one accent #1F55C0. Never sparkles.", audiences: ["shop owners", "accountants"] };

describe("brand", () => {
  it("builds the product's brand into the prompt, and leaves it out when off", () => {
    const preset = brandPreset(BRAND);
    expect(preset).toBe(`${BRAND.guardrails}\n\n${BRAND.product}`);
    expect(brandedPrompt(" a shop ", preset)).toBe(`a shop\n\n${preset}`);
    expect(brandedPrompt("a shop", "")).toBe("a shop");
  });
  it("only takes a known model key", () => {
    expect(imageModelKey("pro")).toBe("pro");
    expect(imageModelKey("veo")).toBe("nb3");
    expect(imageModelKey(undefined)).toBe("nb3");
  });
  it("sends refs then the prompt, with the shape and size", () => {
    const p = imagePayload({ prompt: "x", aspect: "4:5", size: "2K", refs: [{ mimeType: "image/png", data: "AAA" }] });
    expect(p.contents[0].parts).toEqual([{ inlineData: { mimeType: "image/png", data: "AAA" } }, { text: "x" }]);
    expect(p.generationConfig.imageConfig).toEqual({ aspectRatio: "4:5", imageSize: "2K" });
  });
  it("reads pictures and notes, or says why there is none", () => {
    const ok = parseImageResponse({ candidates: [{ content: { parts: [{ text: "here" }, { inlineData: { mimeType: "image/png", data: "QUJD" } }] } }] });
    expect(ok).toEqual({ images: [{ mimeType: "image/png", data: "QUJD" }], notes: ["here"] });
    expect(parseImageResponse({ candidates: [{ finishReason: "SAFETY", content: { parts: [] } }] }).error).toMatch(/SAFETY/);
    expect(parseImageResponse(null).error).toMatch(/no image/);
  });
});

describe("ideas", () => {
  it("asks for the product's ideas in JSON, with its audiences and rules, and lists what to avoid", () => {
    const p = ideasPrompt("picture", BRAND, ["one idea"]);
    expect(p).toMatch(/pictures of Acme/);
    expect(p).toMatch(/shop owners; accountants/);
    expect(p).toMatch(/Never sparkles/);
    expect(p).toMatch(/JSON only/);
    expect(p).toMatch(/- one idea/);
    expect(ideasPrompt("motion", BRAND, [], true)).toMatch(/attached marketing picture/);
    expect(ideasPrompt("motion", BRAND)).toMatch(/still of Acme/);
  });
  it("parses JSON, a bare array or fenced JSON; dedupes and caps", () => {
    const many = Array.from({ length: 9 }, (_, i) => `A long enough idea number ${i}`);
    expect(parseIdeas(JSON.stringify({ ideas: many }))).toHaveLength(IDEAS_PER_CALL);
    expect(parseIdeas('```json\n["A long enough idea", "a long enough idea", "short"]\n```')).toEqual(["A long enough idea"]);
    expect(parseIdeas("not json")).toEqual([]);
  });
  it("calls the text model on the key and prices it from Google's token counts", async () => {
    const f = vi.fn(async () => json({ candidates: [{ content: { parts: [{ text: "thinking", thought: true }, { text: '{"ideas":["An estate agent at a plot"]}' }] } }], usageMetadata: { promptTokenCount: 1000, candidatesTokenCount: 200, thoughtsTokenCount: 100 } }));
    const r = await suggestIdeas({ kind: "picture", brand: BRAND, key: "k" }, f as unknown as typeof fetch);
    expect(r.ideas).toEqual(["An estate agent at a plot"]);
    expect(r.inputTokens).toBe(1000);
    expect(r.outputTokens).toBe(300);
    expect(r.costUsd).toBe(textUsd(IDEAS_MODEL, 1000, 300));
    const [url, init] = f.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toContain(`/models/${IDEAS_MODEL}:generateContent`);
    expect((init.headers as Record<string, string>)["x-goog-api-key"]).toBe("k");
  });
});

describe("pure checks", () => {
  it("clamps a clip's length to what Omni takes", () => {
    expect(clipSeconds(undefined)).toBe(8);
    expect(clipSeconds(1)).toBe(3);
    expect(clipSeconds(99)).toBe(15);
    expect(clipSeconds("6.4")).toBe(6);
  });
  it("makes library keys server-side only", () => {
    const id = "123e4567-e89b-12d3-a456-426614174000";
    expect(assetPath("image", id, "image/jpeg")).toBe(`image/${id}.jpg`);
    expect(assetPath("clip", id, "video/mp4")).toBe(`clip/${id}.mp4`);
    expect(assetPath("gif", id, "image/gif")).toBe(`gif/${id}.gif`);
    expect(() => assetPath("image", "../x", "image/png")).toThrow();
  });
  it("takes only small PNG/JPEG/WebP references", () => {
    expect(cleanRef({ mimeType: "image/png", data: "QUJD" })).toEqual({ mimeType: "image/png", data: "QUJD" });
    expect(cleanRef({ mimeType: "image/svg+xml", data: "QUJD" })).toBeNull();
    expect(cleanRef({ mimeType: "image/png", data: "<script>" })).toBeNull();
    expect(cleanRef(null)).toBeNull();
  });
  it("checks ids", () => {
    expect(isUuid("123e4567-e89b-12d3-a456-426614174000")).toBe(true);
    expect(isUuid("x")).toBe(false);
    expect(isPostId("w1-linkedin-pt-01")).toBe(true);
    expect(isPostId("w12-hn-en-01")).toBe(true);
    expect(isPostId("w1-linkedin-pt")).toBe(false);
    expect(isPostId("../etc")).toBe(false);
  });
});

describe("Omni clips", () => {
  it("reads a picture's size from its header and picks the clip's shape", () => {
    const png = new Uint8Array(32);
    png.set([0x89, 0x50, 0x4e, 0x47], 0);
    png.set([0, 0, 2, 0], 16); // width 512
    png.set([0, 0, 4, 0], 20); // height 1024
    expect(imageSize(png)).toEqual({ w: 512, h: 1024 });
    expect(aspectOf(imageSize(png))).toBe("9:16");
    expect(aspectOf(null)).toBe("16:9");
  });
  it("polls once: processing on a 5xx, failed on a bad id, the bytes when done", async () => {
    const busy = vi.fn(async () => json({}, 503));
    expect(await pollVideo({ key: "k", interactionId: "int_1" }, busy as unknown as typeof fetch)).toEqual({ state: "processing" });
    expect((await pollVideo({ key: "k", interactionId: "../x" }, busy as unknown as typeof fetch)).state).toBe("failed");
    const done = vi.fn(async () => json({ status: "completed", steps: [{ type: "model_output", content: [{ type: "video", data: "QUJD", mime_type: "video/mp4" }] }], usage: { total_input_tokens: 10 } }));
    const r = await pollVideo({ key: "k", interactionId: "int_1" }, done as unknown as typeof fetch);
    expect(r.state).toBe("done");
  });
  it("asks for the length and resolution when given, and leaves them out otherwise", async () => {
    const f = vi.fn(async () => json({ id: "int_1" }));
    await startVideo({ key: "k", image: "data:image/jpeg;base64,/9j/AAAA", seconds: 6, resolution: "1080p" }, f as unknown as typeof fetch);
    await startVideo({ key: "k", image: "data:image/jpeg;base64,/9j/AAAA" }, f as unknown as typeof fetch);
    const [a, b] = f.mock.calls.map((c) => JSON.parse(String((c as unknown as [string, RequestInit])[1].body)).response_format);
    expect(a).toMatchObject({ type: "video", duration: "6s", resolution: "1080p" });
    expect(b).not.toHaveProperty("duration");
    expect(b).not.toHaveProperty("resolution");
  });
});
