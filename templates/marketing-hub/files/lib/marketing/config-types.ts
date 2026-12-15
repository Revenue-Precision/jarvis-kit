/**
 * Marketing hub (jarvis-kit templates/marketing-hub): the shape of `marketing.config.ts`, the ONE file that differs
 * between products (with the content in docs/marketing). Everything else in lib/marketing, app/api/admin/marketing
 * and components/marketing-hub is the kit's code, the same in every app (scripts/check-marketing-hub).
 *
 * The config is server-only: the hub's page gets what it needs from GET /api/admin/marketing, never by importing it.
 */
import type { SupabaseClient } from "@supabase/supabase-js";

/** A service-role client on the app's schema (the marketing tables have RLS on and no policies). */
export type MarketingDb = SupabaseClient;

/** The gate every hub route calls first: a signed-in admin, or the response to send back (401/403). */
export type MarketingAdmin = { ok: true; userId: string; db: MarketingDb } | { ok: false; res: Response };

/** One Studio AI call, as handed to the app's AI log (the config writes it there with purpose = 'marketing'). */
export interface MarketingAiRow {
  feature: "marketing_image" | "marketing_image_edit" | "marketing_clip" | "marketing_ideas";
  model: string;
  user_id: string;
  input_tokens?: number | null;
  output_tokens?: number | null;
  image_count?: number | null;
  /** From Google's own token counts × lib/marketing/prices.ts. */
  cost_usd: number | null;
  /** false when the cost couldn't be worked out (recorded as unpriced). */
  cost_known: boolean;
  duration_ms?: number | null;
  ok: boolean;
  error?: string | null;
  meta?: Record<string, unknown>;
}

/** One utm_campaign's numbers for a period, from the app's own first-party events (no cookies, no pixels). */
export interface ResultsRow {
  campaign: string;
  /** utm_source of the first visit in the campaign ("linkedin", "saashub", "share" …), null when none. */
  source: string | null;
  /** utm_medium ("social", "directory", "email", "cpc" …), null when none. */
  medium: string | null;
  visits: number;
  signups: number;
  /** The product's key action (first render, first report …): `funnel.activated` names it. */
  activated: number;
  paid: number;
}

export type ThemeKey = "bg" | "fg" | "muted" | "panel" | "panel-2" | "border" | "border-2" | "hover" | "accent" | "on-accent" | "ok" | "warn" | "bad" | "link" | "font" | "font-display" | "font-mono";

export interface MarketingConfig {
  /** "PlotRender": shown in the hub and used in prompts. */
  product: string;
  /** "plotrender": file names of downloads, the bucket's prefix. */
  slug: string;
  site: { url: string };
  /** Dates ("today", past their date) are worked out in this time zone. */
  timezone: string;
  languages: { code: string; label: string }[];
  channels: { key: string; label: string; short: string }[];
  audiences: string[];
  /** Who posts, submits and sends (the owner filter). */
  owners: string[];
  /** Who gives the written OK for paid listings and ads. */
  approver: string;
  /** Terrain-style products: one hub, country as a field and a filter. Empty = one market. */
  countries: string[];
  brand: {
    /** The visual rules: palette, mark, style, what never to show. Fed to every picture prompt and idea. */
    guardrails: string;
    /** What the product is, in one paragraph, so a prompt can show it in use. */
    product: string;
    /** Brand pictures that can ride along with a prompt or an edit (served from public/). */
    references: { key: string; label: string; path: string }[];
    /** Drawn on downloaded AI pictures when the product needs it ("Indicative image · example.com"); null = none. */
    indicativeLabel: string | null;
    /** Ready picture and motion ideas (clickable prompts). */
    pictureIdeas: string[];
    motionIdeas: string[];
    /** The end card of a joined video: the wordmark text and its colours. */
    endCard: { wordmark: string; ground: string; ink: string; accent: string };
  };
  db: { bucket: string };
  /**
   * The hub's colours and type, mapped onto the app's own tokens so its fonts, colours and dark mode carry through:
   * a CSS value per name, e.g. { fg: "var(--fg)", accent: "hsl(var(--primary))", font: "var(--font-sans)" }.
   * Anything left out falls back to components/marketing-hub/hub.css's neutral defaults (light and dark).
   */
  theme: Partial<Record<ThemeKey, string>>;
  /** The funnel's names, as the Results tab shows them. */
  funnel: { signups: string; activated: string; paid: string };
  /** Built a share loop (a caption or link on what users export)? A constant: flip it in the PR that builds it. */
  shareLoop: boolean;
  /** Lifecycle / onboarding email files in docs/marketing/emails, shown in Kit → Emails. */
  emailFiles: string[];
  /** The admin's own tabs that Results links to instead of copying them. */
  adminLinks: { label: string; href: string }[];

  /* ---- server functions (the per-app adapters) ---- */

  /** The admin gate: the app's own auth and admin list, and its service client on the app's schema. */
  admin(): Promise<MarketingAdmin>;
  /** The Gemini key the Studio runs on ("" = Studio off). */
  geminiKey(): string;
  /** Write one Studio call into the app's AI log table with purpose = 'marketing'. Never throws. */
  logAi(row: MarketingAiRow): Promise<void>;
  /** Visits → sign-ups → key action → paid by utm_campaign, between two instants. null = events not available here. */
  results(db: MarketingDb, from: Date, to: Date): Promise<ResultsRow[] | null>;
  /** The site's live article slugs (Growth → Keywords works out "live" from these). */
  articleSlugs(): Promise<string[]> | string[];
}
