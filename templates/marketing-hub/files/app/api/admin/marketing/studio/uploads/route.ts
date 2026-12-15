import { marketingAdmin, json, bucket } from "@/lib/marketing/studio";
import { MAX_UPLOAD_BYTES, assetPath, isUuid, type AssetKind } from "@/lib/marketing/studio-shared";

const MIMES: Partial<Record<AssetKind, string[]>> = {
  video: ["video/mp4", "video/webm"],
  clip: ["video/mp4"],
  gif: ["image/gif"],
  image: ["image/png", "image/jpeg", "image/webp"],
};

/**
 * POST /api/admin/marketing/studio/uploads → register a file the browser made (a joined video, a GIF) or brings (a
 * picture to import) and get a signed upload URL for it. The file goes straight to Storage; the key is made here, the
 * browser never names it. Then PATCH …/uploads/:id marks it ready. No AI cost. Admin only.
 * Body: { kind: "video"|"gif"|"image"|"clip", mime, title?, sourceIds?, seconds?, aspect?, bytes?, meta? }.
 * "clip" = a clip trimmed in the browser (no AI); an "image" with meta.frame_of = a frame saved from a clip.
 */
export const runtime = "nodejs";

export async function POST(req: Request) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const b = await req.json().catch(() => ({}));
  const kind = String(b.kind ?? "") as AssetKind;
  const mime = String(b.mime ?? "");
  if (!MIMES[kind]?.includes(mime)) return json({ error: "Unsupported file." }, 400);
  if (Number(b.bytes) > MAX_UPLOAD_BYTES) return json({ error: "File too large." }, 413);
  const sourceIds = (Array.isArray(b.sourceIds) ? b.sourceIds : []).filter(isUuid).slice(0, 50);

  const id = crypto.randomUUID();
  const path = assetPath(kind, id, mime);
  const signed = await gate.db.storage.from(bucket()).createSignedUploadUrl(path);
  if (signed.error || !signed.data) return json({ error: signed.error?.message ?? "No upload URL" }, 500);
  let meta: Record<string, unknown> = {};
  try {
    const s = JSON.stringify(b.meta && typeof b.meta === "object" ? b.meta : {});
    meta = s.length <= 20000 ? JSON.parse(s) : {};
  } catch { /* keep {} */ }
  const { error } = await gate.db.from("marketing_assets").insert({
    id,
    created_by: gate.userId,
    kind,
    status: "uploading",
    title: String(b.title ?? "").slice(0, 120) || null,
    model: kind === "clip" ? "trimmed in the browser (no AI)" : kind === "image" ? (meta.frame_of ? "frame from a clip (no AI)" : "imported") : "made in the browser (no AI)",
    aspect: typeof b.aspect === "string" ? b.aspect.slice(0, 10) : null,
    storage_path: path,
    mime,
    seconds: Number(b.seconds) > 0 ? Number(b.seconds) : null,
    cost_usd: 0,
    source_ids: sourceIds,
    meta,
  });
  if (error) return json({ error: error.message }, 500);
  return json({ id, signedUrl: signed.data.signedUrl });
}
