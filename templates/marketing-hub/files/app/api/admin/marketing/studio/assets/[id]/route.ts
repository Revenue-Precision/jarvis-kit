import { marketingAdmin, json } from "@/lib/marketing/studio";
import { isUuid } from "@/lib/marketing/studio-shared";

/** DELETE /api/admin/marketing/studio/assets/:id → hide an item from the library (soft delete; the file stays private). */
export const runtime = "nodejs";

export async function DELETE(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const { id } = await params;
  if (!isUuid(id)) return json({ error: "Not found" }, 404);
  const { data, error } = await gate.db.from("marketing_assets").update({ deleted_at: new Date().toISOString() }).eq("id", id).is("deleted_at", null).select("id");
  if (error) return json({ error: error.message }, 500);
  if (!data?.length) return json({ error: "Not found" }, 404);
  return json({ ok: true });
}
