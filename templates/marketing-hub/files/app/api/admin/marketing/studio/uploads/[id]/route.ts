import { marketingAdmin, json, bucket } from "@/lib/marketing/studio";
import { isUuid } from "@/lib/marketing/studio-shared";

/** PATCH /api/admin/marketing/studio/uploads/:id → the browser finished uploading: check the file is there, mark it ready. */
export const runtime = "nodejs";

export async function PATCH(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const { id } = await params;
  if (!isUuid(id)) return json({ error: "Not found" }, 404);
  const { data } = await gate.db.from("marketing_assets").select("id, status, storage_path").eq("id", id).maybeSingle();
  const row = data as { id: string; status: string; storage_path: string | null } | null;
  if (!row || row.status !== "uploading" || !row.storage_path) return json({ error: "Not found" }, 404);
  const slash = row.storage_path.lastIndexOf("/");
  const name = row.storage_path.slice(slash + 1);
  const { data: files } = await gate.db.storage.from(bucket()).list(row.storage_path.slice(0, slash), { search: name, limit: 1 });
  const file = files?.find((f) => f.name === name);
  if (!file) return json({ error: "The upload didn't arrive." }, 409);
  const size = Number((file.metadata as { size?: number } | null)?.size) || null;
  const { error } = await gate.db.from("marketing_assets").update({ status: "ready", bytes: size, updated_at: new Date().toISOString() }).eq("id", id).eq("status", "uploading");
  if (error) return json({ error: error.message }, 500);
  return json({ id, status: "ready" });
}
