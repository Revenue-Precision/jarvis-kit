import "server-only";
/**
 * Marketing hub (jarvis-kit templates/marketing-hub): GET /api/admin/marketing's payload. The content of
 * docs/marketing (Calendar, Growth, Kit) parsed, plus what people did (marketing_posts, _listings, _outreach, _spend)
 * and the config the screens need. Results has its own route (it reads the app's events, the slow part).
 */
import { MARKETING_DIR, loadMarketing, reader, todayIn, type MarketingData } from "./content";
import { outreachPlan, parseAds, parseDirectories, parseKeywords, parseShareLoop, type AdsPlan, type Directories, type KeywordPick, type OutreachPlan, type OutreachRow, type ShareLoop } from "./growth";
import type { Block } from "./content";
import type { MarketingDb } from "./config-types";
import { config, listPostStates, type PostState } from "./studio";
import { HUB_VERSION } from "./version";

export interface ListingState { slug: string; status: "todo" | "submitted" | "live" | "rejected" | "skipped"; owner: string | null; submitted_at: string | null; live_url: string | null; note: string | null; updated_at: string | null }
export interface SpendRow { id: string; month: string; channel: string | null; utm_campaign: string | null; amount_eur: number; note: string | null; created_at: string }
export type OutreachLogRow = OutreachRow & { id: string; sent_at: string | null; updated_at: string | null };

export interface HubData {
  version: string;
  config: {
    product: string;
    slug: string;
    site: string;
    timezone: string;
    languages: { code: string; label: string }[];
    channels: { key: string; label: string; short: string }[];
    audiences: string[];
    owners: string[];
    approver: string;
    countries: string[];
    funnel: { signups: string; activated: string; paid: string };
    shareLoop: boolean;
    adminLinks: { label: string; href: string }[];
    theme: Record<string, string>;
  };
  content: MarketingData;
  growth: {
    directories: Directories | null;
    outreach: (OutreachPlan & { templates: (OutreachPlan["templates"][number] & { subject: string | null; blocks: Block[] })[] }) | null;
    ads: AdsPlan | null;
    keywords: { picks: (KeywordPick & { live: boolean })[]; rules: Block[] } | null;
    shareLoop: ShareLoop | null;
  };
  state: { posts: PostState[]; listings: ListingState[]; outreach: OutreachLogRow[]; spend: SpendRow[]; missingTables: string[] };
}

/** A table the migration hasn't created yet reads as empty and is named, so the hub still opens. */
async function rows<T>(db: MarketingDb, table: string, q: (t: ReturnType<MarketingDb["from"]>) => PromiseLike<{ data: unknown; error: { message: string } | null }>, missing: string[]): Promise<T[]> {
  const { data, error } = await q(db.from(table));
  if (error) {
    if (/does not exist|could not find|schema cache/i.test(error.message)) {
      missing.push(table);
      return [];
    }
    throw new Error(`${table}: ${error.message}`);
  }
  return (data ?? []) as T[];
}

export async function loadHub(db: MarketingDb, dir = MARKETING_DIR): Promise<HubData> {
  const today = todayIn(config.timezone);
  const content = loadMarketing({ today, tz: config.timezone, emailFiles: config.emailFiles, dir });
  const { read } = reader(dir);

  const dirMd = read("directories.md");
  const adsMd = read("ads-proposal.md");
  const kwMd = read("keyword-research.md");
  const shareMd = read("share-loop.md");
  const slugs = new Set(await config.articleSlugs());
  const kw = kwMd ? parseKeywords(kwMd) : null;
  const outreachTemplates = content.outreach ? new Map(content.outreach.groups.flatMap((g) => g.templates.map((t) => [t.id, t] as const))) : null;
  const plan = content.outreach ? outreachPlan(content.outreach) : null;

  const missing: string[] = [];
  const [posts, listings, outreach, spend] = await Promise.all([
    listPostStates(db).catch((e: Error) => {
      if (/does not exist|could not find|schema cache/i.test(e.message)) {
        missing.push("marketing_posts");
        return [] as PostState[];
      }
      throw e;
    }),
    rows<ListingState>(db, "marketing_listings", (t) => t.select("slug, status, owner, submitted_at, live_url, note, updated_at").limit(2000), missing),
    rows<OutreachLogRow>(db, "marketing_outreach", (t) => t.select("id, org_name, audience, country, lang, template_id, channel, utm_campaign, sent_at, follow_up_at, outcome, note, updated_at").order("sent_at", { ascending: false }).limit(2000), missing),
    rows<SpendRow>(db, "marketing_spend", (t) => t.select("id, month, channel, utm_campaign, amount_eur, note, created_at").order("month", { ascending: false }).limit(2000), missing),
  ]);

  return {
    version: HUB_VERSION,
    config: {
      product: config.product,
      slug: config.slug,
      site: config.site.url,
      timezone: config.timezone,
      languages: config.languages,
      channels: config.channels,
      audiences: config.audiences,
      owners: config.owners,
      approver: config.approver,
      countries: config.countries,
      funnel: config.funnel,
      shareLoop: config.shareLoop,
      adminLinks: config.adminLinks,
      theme: config.theme as Record<string, string>,
    },
    content,
    growth: {
      directories: dirMd ? parseDirectories(dirMd, read("launch-plan.md")) : null,
      outreach: plan && outreachTemplates ? { ...plan, templates: plan.templates.map((t) => ({ ...t, subject: outreachTemplates.get(t.id)?.subject ?? null, blocks: outreachTemplates.get(t.id)?.blocks ?? [] })) } : null,
      ads: adsMd ? parseAds(adsMd) : null,
      keywords: kw ? { picks: kw.picks.map((p) => ({ ...p, live: !!p.slug && slugs.has(p.slug) })), rules: kw.rules } : null,
      shareLoop: shareMd ? parseShareLoop(shareMd) : null,
    },
    state: { posts, listings, outreach, spend: spend.map((s) => ({ ...s, amount_eur: Number(s.amount_eur) })), missingTables: missing },
  };
}
