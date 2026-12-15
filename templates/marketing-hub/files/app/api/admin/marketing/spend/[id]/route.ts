import { json, marketingAdmin } from "@/lib/marketing/studio";
import { isUuid } from "@/lib/marketing/studio-shared";

/** DELETE /api/admin/marketing/spend/:id → remove a spend row entered by mistake. Admins only. */
export const runtime = "nodejs";

export async function DELETE(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const { id } = await params;
  if (!isUuid(id)) return json({ error: "Not found." }, 404);
  const { error } = await gate.db.from("marketing_spend").delete().eq("id", id);
  if (error) return json({ error: error.message }, 500);
  return json({ ok: true });
}
