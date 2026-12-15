import { json, marketingAdmin } from "@/lib/marketing/studio";
import { loadHub } from "@/lib/marketing/hub-server";

/**
 * GET /api/admin/marketing → the hub's content and state (lib/marketing/hub-server.ts): posts and the calendar,
 * the Growth trackers (listings, outreach, ads, keywords, share loop) with what people did, the Kit's documents and
 * emails, and the config the screens need. Read-only: nothing is posted or sent. Admins only. The files in
 * docs/marketing ship with the function (outputFileTracingIncludes in next.config).
 */
export const runtime = "nodejs";

export async function GET() {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  try {
    return json(await loadHub(gate.db));
  } catch (e) {
    console.error("marketing hub", e);
    return json({ error: e instanceof Error ? e.message : String(e) }, 500);
  }
}
