import { json, marketingAdmin } from "@/lib/marketing/studio";
import { isPostId, isUuid } from "@/lib/marketing/studio-shared";
import { cleanUrl } from "@/lib/marketing/validate";

/**
 * PUT /api/admin/marketing/posts/:postId → a post's Posted tick, the live post's URL and the Studio picture or clip it
 * uses (marketing_posts). Body: { posted?: boolean, postedUrl?: string | null, assetId?: string | null }; a field left
 * out is kept. Nothing is posted anywhere: a person posts by hand and ticks it here. Admins only.
 */
export const runtime = "nodejs";

export async function PUT(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const { id } = await params;
  if (!isPostId(id)) return json({ error: "Not a post id." }, 400);
  const b = await req.json().catch(() => ({}));
  const row: Record<string, unknown> = { post_id: id, updated_at: new Date().toISOString() };
  if (typeof b.posted === "boolean") Object.assign(row, b.posted ? { posted_at: new Date().toISOString(), posted_by: gate.userId } : { posted_at: null, posted_by: null, posted_url: null });
  if (b.postedUrl !== undefined) {
    const u = b.postedUrl === null || b.postedUrl === "" ? null : cleanUrl(b.postedUrl);
    if (b.postedUrl && !u) return json({ error: "That isn't a web address (https://…)." }, 400);
    row.posted_url = u;
  }
  if (b.assetId === null) row.asset_id = null;
  else if (b.assetId !== undefined) {
    if (!isUuid(b.assetId)) return json({ error: "Not a library item." }, 400);
    const { data } = await gate.db.from("marketing_assets").select("id").eq("id", b.assetId).eq("status", "ready").is("deleted_at", null).maybeSingle();
    if (!data) return json({ error: "Not a ready library item." }, 400);
    row.asset_id = b.assetId;
  }
  const { data, error } = await gate.db.from("marketing_posts").upsert(row, { onConflict: "post_id" }).select("post_id, posted_at, posted_url, asset_id").single();
  if (error) return json({ error: error.message }, 500);
  return json(data);
}
