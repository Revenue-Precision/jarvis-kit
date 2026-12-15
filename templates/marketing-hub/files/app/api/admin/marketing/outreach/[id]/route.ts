import { json, marketingAdmin } from "@/lib/marketing/studio";
import { isUuid } from "@/lib/marketing/studio-shared";
import { OUTREACH_OUTCOMES_KEYS, cleanText } from "@/lib/marketing/validate";

/**
 * PATCH /api/admin/marketing/outreach/:id → record what came back on a logged message: { outcome?, note? }
 * (replied, yes, no, do_not_contact). A follow-up is a new row (POST), so the one-follow-up rule can see it.
 * DELETE → remove a row logged by mistake. Admins only.
 */
export const runtime = "nodejs";

export async function PATCH(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const { id } = await params;
  if (!isUuid(id)) return json({ error: "Not found." }, 404);
  const b = await req.json().catch(() => ({}));
  const row: Record<string, unknown> = { updated_at: new Date().toISOString() };
  if (b.outcome !== undefined) {
    if (!OUTREACH_OUTCOMES_KEYS.includes(b.outcome) || b.outcome === "followed_up") return json({ error: "Not an answer (a follow-up is logged as a new message)." }, 400);
    row.outcome = b.outcome;
    row.follow_up_at = null;
  }
  if (b.note !== undefined) row.note = cleanText(b.note, 1000);
  const { data, error } = await gate.db.from("marketing_outreach").update(row).eq("id", id).select("id, org_name, audience, country, lang, template_id, channel, utm_campaign, sent_at, follow_up_at, outcome, note, updated_at").maybeSingle();
  if (error) return json({ error: error.message }, 500);
  if (!data) return json({ error: "Not found." }, 404);
  return json(data);
}

export async function DELETE(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const { id } = await params;
  if (!isUuid(id)) return json({ error: "Not found." }, 404);
  const { error } = await gate.db.from("marketing_outreach").delete().eq("id", id);
  if (error) return json({ error: error.message }, 500);
  return json({ ok: true });
}
