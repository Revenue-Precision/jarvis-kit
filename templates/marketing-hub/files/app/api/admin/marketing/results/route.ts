import { config, json, marketingAdmin, marketingSpend } from "@/lib/marketing/studio";
import { buildResults, periods } from "@/lib/marketing/results";

/**
 * GET /api/admin/marketing/results?days=7|28|90 → visits → sign-ups → key action → paid by utm_campaign, this
 * period and the one before, grouped by source, with spend beside it (marketing_spend for the months the period
 * touches, and the Studio's AI spend this month). The numbers come from the app's own first-party events through
 * marketing.config.ts → results(). Admins only.
 */
export const runtime = "nodejs";
export const maxDuration = 60;

export async function GET(req: Request) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const asked = Number(new URL(req.url).searchParams.get("days"));
  const days = [7, 28, 90].includes(asked) ? asked : 28;
  const { from, to, prevFrom } = periods(days);
  try {
    const [now, prev, spendRows, studio] = await Promise.all([
      config.results(gate.db, from, to),
      config.results(gate.db, prevFrom, from),
      gate.db.from("marketing_spend").select("month, utm_campaign, amount_eur").gte("month", `${from.toISOString().slice(0, 7)}-01`),
      marketingSpend(gate.db).catch(() => null),
    ]);
    if (now == null) return json({ days, available: false, from: from.toISOString(), to: to.toISOString(), groups: [], total: null, studio });
    const spend: Record<string, number> = {};
    for (const r of (spendRows.data ?? []) as { utm_campaign: string | null; amount_eur: number }[]) if (r.utm_campaign) spend[r.utm_campaign] = (spend[r.utm_campaign] ?? 0) + Number(r.amount_eur);
    return json({ days, available: true, from: from.toISOString(), to: to.toISOString(), ...buildResults(now, prev ?? [], spend), studio });
  } catch (e) {
    console.error("marketing results", e);
    return json({ error: e instanceof Error ? e.message : String(e) }, 500);
  }
}
