import { json, marketingAdmin } from "@/lib/marketing/studio";
import { isSlug } from "@/lib/marketing/studio-shared";
import { LISTING_STATUSES, cleanText, cleanUrl } from "@/lib/marketing/validate";

/**
 * PUT /api/admin/marketing/listings/:slug → a directory, association or community row's state (marketing_listings):
 * { status?: todo|submitted|live|rejected|skipped, owner?, liveUrl?, note? }. The row itself comes from
 * docs/marketing/directories.md. A person submits by hand and records it here. Admins only.
 */
export const runtime = "nodejs";

export async function PUT(req: Request, { params }: { params: Promise<{ slug: string }> }) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const { slug } = await params;
  if (!isSlug(slug)) return json({ error: "Not a listing." }, 400);
  const b = await req.json().catch(() => ({}));
  const now = new Date().toISOString();
  const row: Record<string, unknown> = { slug, updated_by: gate.userId, updated_at: now };
  if (b.status !== undefined) {
    if (!LISTING_STATUSES.includes(b.status)) return json({ error: "Not a status." }, 400);
    row.status = b.status;
    if (b.status === "submitted" || b.status === "live") row.submitted_at = typeof b.submittedAt === "string" && !Number.isNaN(Date.parse(b.submittedAt)) ? b.submittedAt : now;
    if (b.status === "todo") row.submitted_at = null;
  }
  if (b.owner !== undefined) row.owner = cleanText(b.owner, 80);
  if (b.note !== undefined) row.note = cleanText(b.note, 1000);
  if (b.liveUrl !== undefined) {
    const u = b.liveUrl ? cleanUrl(b.liveUrl) : null;
    if (b.liveUrl && !u) return json({ error: "That isn't a web address (https://…)." }, 400);
    row.live_url = u;
  }
  const { data, error } = await gate.db.from("marketing_listings").upsert(row, { onConflict: "slug" }).select("slug, status, owner, submitted_at, live_url, note, updated_at").single();
  if (error) return json({ error: error.message }, 500);
  return json(data);
}
