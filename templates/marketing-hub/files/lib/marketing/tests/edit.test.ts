/** Marketing hub kit: Studio → Edit and the clip follow-ups: requests, prices, masks (no network: fetch is mocked; needs sharp). */
import { describe, expect, it, vi } from "./harness";
import sharp from "sharp";
import { IMAGE_TOKEN_RATES, OMNI_INPUT_USD_PER_SECOND, usageCostUsd } from "../prices";
import { IMAGE_MODELS } from "../brand";
import { EDIT_OPS, INTERACTIONS_URL, aspectLabel, editBody, editEstimateUsd, editInstruction, editModel, fitForMask, maskedImages, outpaintImages, outpaintLayout, parseImageInteraction, runEdit } from "../edit";
import { END_FRAME_LINE, OMNI_LIMITS, followUpEstimateUsd, omniUsageCostUsd, startFirstLast, startFollowUp } from "../video";
import { VIDEO_MODEL, pollVideo } from "../omni";

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
const png = (w: number, h: number, bg = "#3366aa") => sharp({ create: { width: w, height: h, channels: 3, background: bg } }).png().toBuffer();

describe("edit prices", () => {
  it("every edit model has token rates; usage → USD from Google's counts", () => {
    for (const op of Object.values(EDIT_OPS)) for (const k of op.models) expect(IMAGE_TOKEN_RATES[IMAGE_MODELS[k].id], k).toBeTruthy();
    // 2,240 in (picture + mask) at $1.5, 1,120 image out at $30, 1,000 thinking at $7.5.
    const usage = { total_input_tokens: 2240, output_tokens_by_modality: [{ modality: "IMAGE", tokens: 1120 }], total_thought_tokens: 1000 };
    expect(usageCostUsd(IMAGE_TOKEN_RATES["gemini-nano-banana-3"], usage)).toBe(0.0445);
    expect(usageCostUsd(IMAGE_TOKEN_RATES["gemini-nano-banana-3"], null)).toBeNull();
  });
  it("estimates an edit as the picture out + pictures in + thinking (none on an upscale)", () => {
    expect(editEstimateUsd("edit", "nb3", "1K", 1)).toBeCloseTo(0.0336 + (1120 * 1.5 + 1300 * 7.5) / 1e6, 4);
    expect(editEstimateUsd("upscale", "nb3", "2K", 1)).toBeCloseTo(0.0504 + (1120 * 1.5) / 1e6, 4);
    expect(editEstimateUsd("edit", "nb3", "1K", 1)).toBeLessThan(0.05);
  });
  it("Omni follow-ups: extend bills the new seconds, a change the whole clip, plus the clip sent back in", () => {
    expect(OMNI_INPUT_USD_PER_SECOND).toBeCloseTo(0.0087, 4);
    expect(followUpEstimateUsd("extend", 8, 3)).toBeCloseTo(0.0695 * 3 + 0.008688 * 8, 4);
    expect(followUpEstimateUsd("edit", 8, 3)).toBeCloseTo(0.0695 * 8 + 0.008688 * 8, 4);
    expect(omniUsageCostUsd({ total_input_tokens: 46336, output_tokens_by_modality: [{ modality: "video", tokens: 17376 }] })).toBeCloseTo((46336 * 1.5 + 17376 * 12) / 1e6, 4);
  });
});

describe("edit requests", () => {
  it("a painted edit is Nano Banana 3 only; a plain change may use another model", () => {
    expect(editModel("edit", "pro", true)).toBe("nb3");
    expect(editModel("edit", "pro", false)).toBe("pro");
    expect(editModel("edit", "lite", false)).toBe("nb3");
    expect(editModel("upscale", "pro", false)).toBe("nb3");
  });
  it("a masked edit sends the base and the mask annotated, then references, then the words", () => {
    const b = editBody({ op: "edit", modelId: "gemini-nano-banana-3", base: { mimeType: "image/png", data: "AAA" }, mask: { data: "BBB" }, refs: [{ mimeType: "image/png", data: "CCC" }], prompt: "Make the car white", size: "1K" }) as { input: Record<string, unknown>[]; response_format: Record<string, string> };
    expect(b.input.map((x) => x.type)).toEqual(["image", "image", "image", "text"]);
    expect((b.input[0].annotations as { reference_type: string }[])[0].reference_type).toBe("base_image");
    expect((b.input[1].annotations as { reference_type: string }[])[0].reference_type).toBe("mask");
    expect(b.input[3].text).toMatch(/^Make the car white.*next picture is a reference/);
    expect(b.response_format).toEqual({ type: "image", mime_type: "image/png", image_size: "1K" });
  });
  it("an upscale sends the picture only; a cut-out asks for a transparent background", () => {
    const up = editBody({ op: "upscale", modelId: "gemini-nano-banana-3", base: { mimeType: "image/png", data: "AAA" }, prompt: "ignored", size: "4K" }) as { input: unknown[]; generation_config: unknown; response_format: Record<string, string> };
    expect(up.input).toHaveLength(1);
    expect(up.generation_config).toEqual({ image_config: { task: "upscale" } });
    expect(up.response_format.image_size).toBe("4K");
    const cut = editBody({ op: "cutout", modelId: "gemini-nano-banana-3", base: { mimeType: "image/png", data: "AAA" } }) as { response_format: Record<string, string> };
    expect(cut.response_format.background).toBe("transparent");
    expect(editInstruction({ op: "edit", prompt: "Remove the person" })).toMatch(/keep everything else/);
  });
  it("reads only the model's pictures (never ours from the user_input step), and says why when none came", () => {
    const r = parseImageInteraction({ steps: [{ type: "user_input", content: [{ type: "image", mime_type: "image/png", data: "OURS" }] }, { type: "model_output", content: [{ type: "image", mime_type: "image/png", data: "NEW" }, { type: "text", text: "Done." }] }], usage: { total_input_tokens: 1 } });
    expect(r.images).toEqual([{ mimeType: "image/png", data: "NEW" }]);
    expect(r.notes).toEqual(["Done."]);
    expect(parseImageInteraction({ steps: [], status: "blocked" }).error).toMatch(/blocked/);
  });
  it("runs an edit on the Interactions API with the key in a header, priced from Google's usage", async () => {
    const fetchFn = vi.fn(async () => json({ steps: [{ type: "model_output", content: [{ type: "image", mime_type: "image/png", data: "NEW" }] }], usage: { total_input_tokens: 2240, output_tokens_by_modality: [{ modality: "image", tokens: 1120 }], total_thought_tokens: 1000 } }));
    const r = await runEdit("k", { op: "edit", modelId: "gemini-nano-banana-3", base: { mimeType: "image/png", data: "AAA" }, mask: { data: "BBB" }, prompt: "x", size: "1K" }, fetchFn as unknown as typeof fetch);
    expect(r.ok && r.costUsd).toBe(0.0445);
    const [url, init] = fetchFn.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe(INTERACTIONS_URL);
    expect((init.headers as Record<string, string>)["x-goog-api-key"]).toBe("k");
    expect(url).not.toContain("k=");
    const bad = await runEdit("k", { op: "edit", modelId: "gemini-nano-banana-3", base: { mimeType: "image/png", data: "AAA" }, prompt: "x" }, (async () => json({ error: { message: "quota" } }, 429)) as unknown as typeof fetch);
    expect(bad).toMatchObject({ ok: false, error: "quota" });
  });
});

describe("masks and new shapes", () => {
  it("fits a picture within 512–2048 px for a mask edit", () => {
    expect(fitForMask(4000, 2000)).toEqual({ w: 2048, h: 1024 });
    expect(fitForMask(300, 300)).toEqual({ w: 512, h: 512 });
    expect(aspectLabel(1080, 1920)).toBe("9:16");
  });
  it("a new shape keeps the whole picture in the middle and grows the short side", () => {
    const L = outpaintLayout(1600, 900, "9:16");
    expect(L.W / L.H).toBeCloseTo(9 / 16, 2);
    expect(L.w).toBe(L.W);
    expect(L.left).toBe(0);
    expect(L.top).toBeGreaterThan(0);
  });
  it("makes the outpaint base and mask: black (kept) over the picture, white in the new border", async () => {
    const o = await outpaintImages(await png(1600, 900), "1:1");
    expect([o.w, o.h]).toEqual([1600, 1600]);
    const raw = await sharp(o.mask).greyscale().raw().toBuffer();
    expect(raw[0]).toBe(255); // a corner: new
    expect(raw[800 * 1600 + 800]).toBe(0); // the middle: kept
    await expect(outpaintImages(await png(1000, 1000), "1:1")).rejects.toThrow(/already/);
  });
  it("turns a painted mask into pure black and white the picture's size, and refuses an empty one", async () => {
    const base = await png(1024, 576);
    const paint = await sharp({ create: { width: 1024, height: 576, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 1 } } }).composite([{ input: await png(100, 100, "#ffffff"), left: 10, top: 10 }]).png().toBuffer();
    const m = await maskedImages(base, paint);
    expect([m.w, m.h]).toEqual([1024, 576]);
    const meta = await sharp(m.mask).metadata();
    expect([meta.width, meta.height]).toEqual([1024, 576]);
    await expect(maskedImages(base, await png(1024, 576, "#000000"))).rejects.toThrow(/empty/);
  });
});

describe("clip follow-ups", () => {
  it("first → last frame sends both pictures in order and says so, at most 10 s", async () => {
    const fetchFn = vi.fn(async () => json({ id: "int_1" }));
    const r = await startFirstLast({ key: "k", first: { mimeType: "image/png", data: "A" }, last: { mimeType: "image/jpeg", data: "B" }, prompt: "slow push-in", seconds: 15, aspect: "16:9", resolution: "720p" }, fetchFn as unknown as typeof fetch);
    expect(r).toEqual({ ok: true, interactionId: "int_1" });
    const body = JSON.parse(String((fetchFn.mock.calls[0] as unknown as [string, RequestInit])[1].body));
    expect(body.model).toBe(VIDEO_MODEL);
    expect(body.input.map((x: { data?: string }) => x.data ?? null)).toEqual(["A", "B", null]);
    expect(body.input[2].text).toBe(`${END_FRAME_LINE} slow push-in`);
    expect(body.response_format.duration).toBe(`${OMNI_LIMITS.endFrameMaxSeconds}s`);
  });
  it("extend and change point at the clip's interaction, with no video task (Google refuses one)", async () => {
    const fetchFn = vi.fn(async () => json({ id: "int_2" }));
    await startFollowUp({ key: "k", previousId: "int_1", mode: "extend", prompt: "the camera rises", aspect: "16:9", resolution: "720p", seconds: 30 }, fetchFn as unknown as typeof fetch);
    const ext = JSON.parse(String((fetchFn.mock.calls[0] as unknown as [string, RequestInit])[1].body));
    expect(ext.previous_interaction_id).toBe("int_1");
    expect(ext.generation_config).toBeUndefined();
    expect(ext.response_format.duration).toBe("10s");
    expect(ext.input[0].text).toMatch(/^Extend this video/);
    await startFollowUp({ key: "k", previousId: "int_1", mode: "edit", prompt: "Make it dusk.", aspect: "9:16", resolution: "720p" }, fetchFn as unknown as typeof fetch);
    const ed = JSON.parse(String((fetchFn.mock.calls[1] as unknown as [string, RequestInit])[1].body));
    expect(ed.response_format.duration).toBeUndefined();
    expect(ed.response_format.aspect_ratio).toBe("9:16");
    expect(await startFollowUp({ key: "k", previousId: "../x", mode: "edit", prompt: "x", aspect: "16:9", resolution: "720p" }, fetchFn as unknown as typeof fetch)).toMatchObject({ ok: false });
  });
  it("the poll hands back Google's usage so a follow-up is priced from it", async () => {
    const usage = { total_input_tokens: 10, output_tokens_by_modality: [{ modality: "video", tokens: 20 }] };
    const r = await pollVideo({ key: "k", interactionId: "int_2" }, (async () => json({ status: "completed", usage, steps: [{ type: "model_output", content: [{ type: "video", mime_type: "video/mp4", data: "AAAA" }] }] })) as unknown as typeof fetch);
    expect(r.state === "done" && r.usage).toEqual(usage);
  });
});
