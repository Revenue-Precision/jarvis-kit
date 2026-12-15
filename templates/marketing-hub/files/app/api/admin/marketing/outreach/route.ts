import { json, marketingAdmin } from "@/lib/marketing/studio";
import { followUpDue, outreachBlock, type OutreachRow } from "@/lib/marketing/growth";
import { OUTREACH_CHANNELS, OUTREACH_OUTCOMES_KEYS, cleanText } from "@/lib/marketing/validate";

/**
 * POST /api/admin/marketing/outreach → log one message a person sent (marketing_outreach). Business details only:
 * the organisation's name, never a personal email or phone. The send rules (lib/marketing/growth.ts outreachBlock)
 * are checked here against the whole log: nothing to anyone marked do not contact, one follow-up at most.
 * Body: { orgName, audience?, country?, lang?, templateId?, channel?, utmCampaign?, outcome?, note? }. Admins only.
 */
export const runtime = "nodejs";

const looksPersonal = (s: string) => /@|\+?\d[\d\s().-]{7,}\d/.test(s);

export async function POST(req: Request) {
  const gate = await marketingAdmin();
  if (!gate.ok) return gate.res;
  const b = await req.json().catch(() => ({}));
  const org = cleanText(b.orgName, 160);
  if (!org) return json({ error: "Name the organisation." }, 400);
  if (looksPersonal(org) || looksPersonal(String(b.note ?? ""))) return json({ error: "Business names only here: no email addresses or phone numbers." }, 400);
  const outcome = OUTREACH_OUTCOMES_KEYS.includes(b.outcome) ? b.outcome : "sent";
  const channel = OUTREACH_CHANNELS.includes(b.channel) ? b.channel : "email";

  const { data: log, error: e1 } = await gate.db.from("marketing_outreach").select("org_name, outcome").limit(5000);
  if (e1) return json({ error: e1.message }, 500);
  const blocked = outreachBlock((log ?? []) as Pick<OutreachRow, "org_name" | "outcome">[], { org_name: org, outcome });
  if (blocked) return json({ error: blocked }, 409);

  const now = new Date().toISOString();
  const row = {
    org_name: org,
    audience: cleanText(b.audience, 80),
    country: cleanText(b.country, 8),
    lang: cleanText(b.lang, 8),
    template_id: cleanText(b.templateId, 160),
    channel,
    utm_campaign: cleanText(b.utmCampaign, 80),
    sent_at: now,
    sent_by: gate.userId,
    follow_up_at: outcome === "sent" ? followUpDue(now) : null,
    outcome,
    note: cleanText(b.note, 1000),
    updated_at: now,
  };
  const { data, error } = await gate.db.from("marketing_outreach").insert(row).select("id, org_name, audience, country, lang, template_id, channel, utm_campaign, sent_at, follow_up_at, outcome, note, updated_at").single();
  if (error) return json({ error: error.message }, 500);
  return json(data);
}
