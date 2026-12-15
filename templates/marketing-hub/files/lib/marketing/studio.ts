import "server-only";
/**
 * Marketing hub (jarvis-kit templates/marketing-hub): the server side shared by every hub route. The admin gate,
 * the one AI-logging function (purpose = marketing), pictures (Nano Banana), the library (marketing_assets + the
 * private bucket), the per-post state (marketing_posts) and the Studio's spend line. From Emily's
 * lib/marketing/studio.ts (PRs #593, #595, #597, #601) by way of PlotRender's port (PR #42, #44).
 *
 * Everything per product comes from marketing.config.ts (auth, the service client on the app's schema, the AI log
 * table, the bucket, the brand). Marketing calls use the product's key and still count towards its monthly AI budget;
 * the purpose split is for reporting only. Never counted against a user's quota.
 */
import { NextResponse } from "next/server";
import config from "@/marketing.config";
import type { MarketingAiRow, MarketingDb } from "./config-types";
import { IMAGE_MODELS, brandedPrompt, imagePayload, parseImageResponse, type ImageModelKey } from "./brand";
import { imageCallUsd } from "./prices";
import { CLIP_MODEL, GEMINI_BASE, SIGNED_URL_SECONDS, type AssetKind } from "./studio-shared";

export { config };
export const geminiKey = () => config.geminiKey();
/** The private bucket the library lives in (marketing.config.ts → db.bucket). */
export const bucket = () => config.db.bucket;

const NO_STORE = { "Cache-Control": "no-store" };
/** Every hub response: JSON, never cached. */
export const json = (body: unknown, status = 200) => NextResponse.json(body, { status, headers: NO_STORE });

/** The hub's gate: a signed-in admin and the service client (the app's own auth, through the config). */
export async function marketingAdmin(): Promise<{ ok: true; userId: string; db: MarketingDb } | { ok: false; res: Response }> {
  try {
    const a = await config.admin();
    if (!a.ok) {
      a.res.headers.set("Cache-Control", "no-store");
      return a;
    }
    return a;
  } catch (e) {
    console.error("marketing admin gate", e);
    return { ok: false, res: json({ error: "The admin check failed." }, 500) };
  }
}

/** THE one function every Studio AI call goes through: the app's AI log, purpose = 'marketing'. Never throws. */
export async function logMarketingAi(row: MarketingAiRow): Promise<void> {
  try {
    await config.logAi(row);
  } catch (e) {
    console.error("marketing ai log", e);
  }
}

export interface ImageRequest {
  key: string;
  model: ImageModelKey;
  prompt: string;
  /** The brand preset text; empty = no brand. */
  brand: string;
  aspect: string;
  size?: string;
  refs: { mimeType: string; data: string }[];
}

export type ImageResult =
  | { ok: true; images: { mimeType: string; data: string }[]; notes: string[]; inputTokens: number; outputTokens: number; costUsd: number; modelId: string; ms: number; sentPrompt: string }
  | { ok: false; error: string; modelId: string; ms: number };

/** One picture from Nano Banana, priced from the Studio's price table (per picture + input tokens). */
export async function generateImage(r: ImageRequest, fetchFn: typeof fetch): Promise<ImageResult> {
  const m = IMAGE_MODELS[r.model];
  const size = r.size ?? m.defaultSize;
  const sentPrompt = brandedPrompt(r.prompt, r.brand);
  const t0 = Date.now();
  let res: Response, body: { error?: { message?: string }; usageMetadata?: Record<string, number> } & Record<string, unknown>;
  try {
    res = await fetchFn(`${GEMINI_BASE}/models/${encodeURIComponent(m.id)}:generateContent`, {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": r.key },
      body: JSON.stringify(imagePayload({ prompt: sentPrompt, aspect: r.aspect, size, refs: r.refs })),
    });
    body = await res.json().catch(() => ({}));
  } catch (e) {
    return { ok: false, error: e instanceof Error ? e.message : String(e), modelId: m.id, ms: Date.now() - t0 };
  }
  const ms = Date.now() - t0;
  if (!res.ok) return { ok: false, error: body?.error?.message || `HTTP ${res.status}`, modelId: m.id, ms };
  const parsed = parseImageResponse(body);
  if (parsed.error) return { ok: false, error: parsed.error, modelId: m.id, ms };
  const u = body?.usageMetadata ?? {};
  const inputTokens = u.promptTokenCount ?? 0;
  const outputTokens = (u.candidatesTokenCount ?? 0) + (u.thoughtsTokenCount ?? 0);
  const costUsd = imageCallUsd(m.id, size, parsed.images.length, inputTokens || null, sentPrompt.length);
  return { ok: true, images: parsed.images, notes: parsed.notes, inputTokens, outputTokens, costUsd, modelId: m.id, ms, sentPrompt };
}

export interface AssetRow {
  id: string;
  kind: AssetKind;
  status: string;
  title: string | null;
  prompt: string | null;
  model: string | null;
  aspect: string | null;
  storage_path: string | null;
  mime: string | null;
  bytes: number | null;
  seconds: number | null;
  cost_usd: number | null;
  job_id: string | null;
  source_ids: string[];
  meta: Record<string, unknown>;
  error: string | null;
  created_at: string;
}
export const ASSET_COLUMNS = "id, kind, status, title, prompt, model, aspect, storage_path, mime, bytes, seconds, cost_usd, job_id, source_ids, meta, error, created_at";
/** `continuable`: a clip Omni made (it has an Omni job), so Extend / Change can carry on from it. The job id stays server-side. */
export type Asset = Omit<AssetRow, "job_id" | "storage_path"> & { url: string | null; continuable: boolean };

/** The library, newest first, each ready file with a short-lived signed link. The job id and key stay server-side. */
export async function listAssets(db: MarketingDb, limit = 300): Promise<Asset[]> {
  const { data, error } = await db.from("marketing_assets").select(ASSET_COLUMNS).is("deleted_at", null).order("created_at", { ascending: false }).limit(limit);
  if (error) throw new Error(`marketing_assets: ${error.message}`);
  const rows = (data ?? []) as unknown as AssetRow[];
  const paths = rows.filter((r) => r.status === "ready" && r.storage_path).map((r) => r.storage_path!);
  const signed = paths.length ? await db.storage.from(bucket()).createSignedUrls(paths, SIGNED_URL_SECONDS) : { data: [] };
  const byPath = new Map((signed.data ?? []).map((s: { path: string | null; signedUrl: string | null }) => [s.path, s.signedUrl]));
  return rows.map((row) => {
    const { job_id, storage_path, ...r } = row;
    return { ...r, url: storage_path ? byPath.get(storage_path) ?? null : null, continuable: r.kind === "clip" && !!job_id && r.model === CLIP_MODEL.id };
  });
}

export interface MarketingSpend {
  allTimeUsd: number;
  allTimeCalls: number;
  monthUsd: number;
  monthProductUsd: number;
  monthStart: string;
}

/** Marketing AI spend (all time and this month) and the product's AI spend this month (marketing_spend_summary). */
export async function marketingSpend(db: MarketingDb, now = new Date()): Promise<MarketingSpend> {
  const monthStart = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1)).toISOString();
  const [month, all] = await Promise.all([
    db.rpc("marketing_spend_summary", { p_from: monthStart }),
    db.rpc("marketing_spend_summary", { p_from: "2000-01-01T00:00:00Z" }),
  ]);
  if (month.error) throw new Error(`marketing_spend_summary: ${month.error.message}`);
  if (all.error) throw new Error(`marketing_spend_summary: ${all.error.message}`);
  const m = ((month.data as unknown[])?.[0] ?? {}) as { marketing_usd?: number; product_usd?: number };
  const a = ((all.data as unknown[])?.[0] ?? {}) as { marketing_usd?: number; marketing_calls?: number };
  return { allTimeUsd: Number(a.marketing_usd ?? 0), allTimeCalls: Number(a.marketing_calls ?? 0), monthUsd: Number(m.marketing_usd ?? 0), monthProductUsd: Number(m.product_usd ?? 0), monthStart };
}

export type PostState = { post_id: string; posted_at: string | null; posted_url: string | null; asset_id: string | null };
/** Every post's "posted" tick, its live URL and chosen Studio asset (marketing_posts). */
export async function listPostStates(db: MarketingDb): Promise<PostState[]> {
  const { data, error } = await db.from("marketing_posts").select("post_id, posted_at, posted_url, asset_id").limit(5000);
  if (error) throw new Error(`marketing_posts: ${error.message}`);
  return (data ?? []) as PostState[];
}

/** A ready library picture's bytes (for a clip or for "Suggest motion"), or null. */
export async function readAssetImage(db: MarketingDb, id: string): Promise<{ id: string; title: string | null; mime: string; bytes: Uint8Array } | null> {
  const { data: src } = await db.from("marketing_assets").select("id, kind, status, storage_path, mime, title").eq("id", id).is("deleted_at", null).maybeSingle();
  const s = src as { id: string; kind: string; status: string; storage_path: string | null; mime: string | null; title: string | null } | null;
  if (!s || s.kind !== "image" || s.status !== "ready" || !s.storage_path) return null;
  const dl = await db.storage.from(bucket()).download(s.storage_path);
  if (dl.error || !dl.data) return null;
  return { id: s.id, title: s.title, mime: s.mime || "image/png", bytes: new Uint8Array(await dl.data.arrayBuffer()) };
}
