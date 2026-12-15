import { json, marketingAdmin } from "@/lib/marketing/studio";
import { cleanText } from "@/lib/marketing/validate";

/**
 * POST /api/admin/marketing/spend → money spent outside AI (ads, a paid listing), entered by hand from the ad
 * platform's own bill: { month: "YYYY-MM", channel, utmCampaign?, amountEur, note? } (marketing_spend). Nothing is
 * paid from the hub. Admins only.
 */
export const runtime = "nodejs";

export async function POST(req: Request) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const b = await req.json().catch(() => ({}));
  const month = /^\d{4}-(0[1-9]|1[0-2])$/.test(String(b.month ?? "")) ? `${b.month}-01` : null;
  const amount = Number(b.amountEur);
  if (!month) return json({ error: "Pick the month (YYYY-MM)." }, 400);
  if (!Number.isFinite(amount) || amount <= 0 || amount > 1_000_000) return json({ error: "Enter the amount in euros." }, 400);
  const row = {
    month,
    channel: cleanText(b.channel, 40),
    utm_campaign: cleanText(b.utmCampaign, 80),
    amount_eur: Math.round(amount * 100) / 100,
    note: cleanText(b.note, 500),
    created_by: gate.userId,
  };
  const { data, error } = await gate.db.from("marketing_spend").insert(row).select("id, month, channel, utm_campaign, amount_eur, note, created_at").single();
  if (error) return json({ error: error.message }, 500);
  return json(data);
}
