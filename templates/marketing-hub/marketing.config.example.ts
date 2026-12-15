import "server-only";
/**
 * marketing.config.ts: the ONE file of the marketing hub that differs between products (the standard:
 * jarvis-kit docs/sops/marketing-hub.md § 8). Everything else in lib/marketing, app/api/admin/marketing and
 * components/marketing-hub is the kit's code: change it in jarvis-kit first, then re-copy (scripts/add-marketing-hub
 * --update) so the copies don't drift (scripts/check-marketing-hub).
 *
 * Written by scripts/add-marketing-hub for a person or agent to finish: every `FILL` below.
 */
import type { MarketingConfig, ResultsRow } from "@/lib/marketing/config-types";
// FILL: the app's own admin check and service client on its schema, e.g.:
// import { requireAdmin } from "@/lib/account/access";
// import { adminClient } from "@/lib/supabase/admin";

const config: MarketingConfig = {
  product: "{{PRODUCT}}",
  slug: "{{SLUG}}",
  site: { url: "https://example.com/" }, // FILL
  timezone: "Europe/Lisbon",
  languages: [{ code: "en", label: "English" }],
  channels: [
    { key: "linkedin", label: "LinkedIn", short: "LI" },
    { key: "x", label: "X", short: "X" },
    { key: "instagram", label: "Instagram", short: "IG" },
  ],
  audiences: [], // FILL: from docs/MARKETING.md § 2
  owners: [], // FILL: who posts, submits and sends
  approver: "FILL", // who gives the written OK for paid listings and ads
  countries: [],
  brand: {
    guardrails: "FILL: Brand guidelines for {{PRODUCT}}: palette (hex), the mark and wordmark, style, what never to show.",
    product: "FILL: About the product: what it does, for whom, in one paragraph (docs/MARKETING.md § 1).",
    references: [
      // { key: "mark", label: "{{PRODUCT}} mark", path: "/brand/mark.png" },
      // { key: "logo", label: "{{PRODUCT}} wordmark", path: "/brand/logo.png" },
    ],
    indicativeLabel: null,
    pictureIdeas: [],
    motionIdeas: [],
    endCard: { wordmark: "{{PRODUCT}}", ground: "#ffffff", ink: "#111111", accent: "#1f55c0" },
  },
  db: { bucket: "{{BUCKET}}" },
  // Map the hub's colours and type onto the app's own tokens (values are CSS), so dark mode follows the app.
  theme: {
    // fg: "var(--fg)", bg: "var(--bg)", muted: "var(--muted)", border: "var(--border)", accent: "var(--accent)",
    // font: "var(--font-sans)", "font-mono": "var(--font-mono)",
  },
  funnel: { signups: "Sign-ups", activated: "Key action", paid: "Paid" },
  shareLoop: false,
  emailFiles: [],
  adminLinks: [],

  async admin() {
    // FILL: the app's admin check. Return { ok: false, res } for 401/403, else the service client on the schema.
    return { ok: false, res: Response.json({ error: "marketing.config.ts: admin() isn't set up yet." }, { status: 503 }) };
  },
  geminiKey: () => process.env.GEMINI_API_KEY || "",
  async logAi(row) {
    // FILL: insert into {{SCHEMA}}.{{AI_TABLE}} with purpose = 'marketing', mapping the row onto its columns.
    void row;
  },
  async results(db, from, to): Promise<ResultsRow[] | null> {
    // FILL: visits → sign-ups → key action → paid by utm_campaign from the app's own events, between from and to.
    void db; void from; void to;
    return null;
  },
  articleSlugs: () => [],
};

export default config;
