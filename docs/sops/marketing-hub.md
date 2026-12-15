# Marketing hub: the standard for every site and app

**Decided:** 14 Dec 2026 (Alex): "marketing must become a part of all sites and apps from now on". **Standardised
15 Dec 2026** after comparing Emily's and PlotRender's hubs (review: `~/Work/briefs/marketing-hub-review-2026-12-15.md`).
Every RP product gets one **Admin → Marketing** page, for admins only, with the same five tabs, screens, tables
and code. Only `marketing.config.ts` and the files in `docs/marketing/` differ between products.

**Two rules hold everywhere:**
1. **Content lives in files and state lives in the database.** Posts, directories, templates, plans and keyword
   picks are markdown in `docs/marketing/`, written by agents and reviewed in PRs. The database only records what
   a person did: posted, submitted, sent, spent.
2. **Nothing posts, sends or spends from the hub.** A person posts, submits and sends by hand, then ticks it.
   No social logins, no auto-posting, no ad pixels.

Tabs: **Studio · Calendar · Growth · Results · Kit.** The tab and the open item are in the URL
(`?tab=calendar&post=w1-linkedin-pt-01`).

## 1. Studio (make the pictures and clips)
- **Pictures:** Google's current Nano Banana image models, with an aspect picker (16:9, 1:1, 9:16, 4:5). The product's brand is built into every prompt: colours, logo, product facts and the brand guide, editable as a preset. Nobody has to read the repo to stay on-brand.
- **Clips:** picture → short clip with Gemini Omni (about $0.07 a second). Export MP4 or GIF.
- **Longer video:** pick clips, order them, join them into one MP4, with optional captions and an end card with the logo. Joining has no AI cost. The script comes from `docs/marketing/video-script.md`.
- **Ideas:** clickable ready ideas, plus "Suggest ideas" and "Suggest motion" buttons (text model, about $0.002 each).
- **Library:** everything made, downloadable, kept in Supabase Storage (private bucket, signed links).
- **Spend:** one line at the top: marketing this month · all time (calls) · product this month for comparison. One line, not three cards.
- **Models:** one price table in code (`lib/marketing/prices.ts`), with Google's pricing link and the date it was checked. Retired models are removed. Veo is off: since 22 Oct 2026 it needs Vertex AI project logins, not an API key.
- **Reference:** Emily, `app/(app)/admin/marketing/studio*.tsx`, `lib/marketing/*` (PRs #593, #595, #597, #601).

### Edit (pictures and clips)
- **Select and edit:** pick a picture, paint or box the part to change and type the change ("make the car red", "remove the person"). Only the painted part changes (Nano Banana 3 mask edit). With nothing painted, the model decides what to change. About $0.045 an edit at 1K.
- **References:** add library pictures and the brand marks to combine a product, a person and a scene, or to keep the same person across pictures. Up to 14 pictures in one edit.
- **New shape, upscale, cut-out:** extend a picture to another shape (16:9 → 9:16 …) with the original kept in the middle, upscale to 2K/4K/8K, or cut the subject out onto a transparent PNG. Pictures can also be made at 2K/4K (8K on Nano Banana 3), each with its price.
- **Versions:** every edit is a new version (Original → Edit 1 → Edit 2), with Undo and Redo. Nothing is overwritten.
- **Clips:** trim, and save a frame as a picture, in the browser at no AI cost. Extend a clip by 3–10 s (up to 30 s in all) or change it with words, on clips Omni made: about $0.28 for +3 s or a change at 720p. Make new motion from the same picture, or end a clip on a second picture (first → last frame).
- **Google doesn't offer:** click-to-select (a click paints a dot), a real outpaint call (done with a mask), or editing uploaded or trimmed video in the EU. Costs come from Google's own token counts and are logged as `marketing`.

## 2. Calendar (what goes out, and when)
- **Top: the week table** (Emily's): week, dates, theme, audience, and a chip for each post (channel + language), ticked or not. It covers the 8 weeks after launch, then month by month. Above it, one line: posts · posted · past their date and not ticked · next post.
- **Filters** (PlotRender's): search (id, topic, text), week, channel, language, owner, posted/to post.
- **Post card** (Emily's), open by default: date · week · channel · language, title, id, owner note; the image (its own image, or a Studio picture or clip picked from the library); each paste-ready text with its length and a Copy button (several for a thread); the UTM link and alt text with Copy; "before posting" notes; the **Posted** tick, which shows the date and asks for the live post's URL.
- **Parser** (PlotRender's `lib/admin/marketing.ts`): reads `docs/marketing/content-calendar.md` and `docs/marketing/posts/<id>.md`, handles threads (several texts), flags `[FILL]` templates, and lists files that didn't parse in a warning. Pure functions, tested against the real files.
- **Post id:** `w<week>-<channel>-<lang>-<nn>`. Every link carries `utm_source=<channel>&utm_medium=social&utm_campaign=<post id>`.
- **Writing posts:** the SOP is `plotrender-posts.md` (the same file format for every product). Post images are built with sharp from real screenshots (`docs/marketing/posts/img/_build`), at no AI cost.

## 3. Growth (the channels beyond posts: each one a tracker, not a document)
Each section has a source file in `docs/marketing/` (its table is parsed), a state table, and a Results link.
Every product writes all six files before launch, even if the answer is "skip, and why".

| Section | Source file | What the screen does | State |
|---|---|---|---|
| **Directories** | `directories.md` (product directories, trade associations, local listings, communities) | One row each: name, URL, cost, fit, when, owner, status (to do / submitted / live / rejected / skipped), live URL. Listing copy (taglines ≤ 60, short ≤ 160, long) with Copy buttons; screenshots to upload. Paid rows show "needs Alex's OK" | `marketing_listings` |
| **Outreach** | `outreach.md` | Rules first (GDPR and e-marketing per country, from the doc), then templates by audience and language with Copy. A send log: organisation, audience, template, channel, sent, follow-up due, outcome. It blocks a second follow-up and anything on the do-not-contact list. Business details only (published firm addresses, no personal emails, no bought lists) | `marketing_outreach` |
| **Ads** | `ads-proposal.md` | Status (proposal / approved / running / stopped), the approved budget, spend entered by hand, results per `utm_campaign` with cost per sign-up, the stop/scale rules beside them. UTM only, no pixels, unless a separate decision adds consent | `marketing_spend` |
| **Keywords** | `keyword-research.md` | The picks: term, language, slug, intent. **Live** is worked out from the site's own article slugs (no table). Clicks and position per page come from GSC where the app has it connected. Picks must not clash with the sister sites' articles | none |
| **Share loop** | `share-loop.md` | One card: what people already share, the decision, whether it's built (constant `SHARE_LOOP` in `marketing.config.ts`), and visits from `utm_source=share` / `image`. Default decision: an honest caption or link on what users export. No referral programme without a case in the doc | none |
| **Launch plan** | `launch-plan.md` | Shown in Kit. Its weekly numbers are the Results tab | — |

## 4. Results (does it bring customers?)
- One table, live, from the app's **own first-party events** (no cookies): for each `utm_campaign` (post, listing
  `dir-<slug>`, outreach batch, ad campaign): visits → sign-ups → key action → paid, with the change on last week.
  Grouped by source (social, directory, outreach, ads, share, organic).
- Spend beside it where there is any (`marketing_spend` + Studio AI spend), so you get cost per sign-up.
- The same numbers appear on each post card, listing and ad row once they have any.
- It replaces the manual "every Friday" query. Totals and SEO stay in the admin's own Growth / Acquisition /
  Search tabs; Results links to them and doesn't copy them.
- The per-product part is one adapter: `marketing.config.ts → results(since)` returns rows by `utm_campaign` from
  that app's events table.

## 5. Kit (read the rest)
Doc list on the left and a reader on the right (Emily's layout, react-markdown + remark-gfm, no raw HTML). Every
link opens a new tab, and a post id in a doc opens that post. Order: `MARKETING.md` (positioning, audiences,
claims we may and may never make), launch plan, the Growth source files, video script, posting guide. **Emails**
(lifecycle and onboarding) show one email at a time from a list, with subject, preheader and plain text with
Copy. Markdown only on request, never both stacked.

## 6. Data model (the same in every product; `<s>` = the app's schema)
```sql
-- AI spend split: on the app's existing AI log table (Emily ai_action_logs, PlotRender/Terrain ai_calls)
alter table <s>.<ai_log> add column if not exists purpose text;          -- NULL = product, 'marketing' = hub
create index if not exists <ai_log>_purpose_ix on <s>.<ai_log> (purpose, <at>) where purpose is not null;

create table <s>.marketing_assets (            -- everything the Studio made
  id uuid pk default gen_random_uuid(), created_by uuid → auth.users on delete set null,
  kind text check (kind in ('image','clip','video','gif')),
  status text default 'ready' check (status in ('uploading','processing','finishing','ready','failed')),
  title, prompt, model, aspect, storage_path, mime text, bytes bigint, seconds numeric, cost_usd numeric,
  job_id text, source_ids uuid[] default '{}', meta jsonb default '{}', error text,
  created_at, updated_at, deleted_at timestamptz);                        -- no org_id: admins only

create table <s>.marketing_posts (             -- what a person did with each post file
  post_id text pk check (post_id ~ '^w\d{1,2}-[a-z]+-[a-z]{2}-\d{2}$'),
  posted_at timestamptz, posted_by uuid, posted_url text,
  asset_id uuid → marketing_assets on delete set null, updated_at timestamptz);

create table <s>.marketing_listings (          -- directories, associations, communities
  slug text pk,                                                  -- row key from directories.md
  status text default 'todo' check (status in ('todo','submitted','live','rejected','skipped')),
  owner text, submitted_at timestamptz, live_url text, note text, updated_by uuid, updated_at timestamptz);

create table <s>.marketing_outreach (          -- one row per message sent by a person
  id uuid pk, org_name text not null, audience text, country text, lang text, template_id text,
  channel text check (channel in ('email','linkedin','phone','other')), utm_campaign text,
  sent_at timestamptz, sent_by uuid, follow_up_at timestamptz,
  outcome text check (outcome in ('sent','followed_up','replied','yes','no','do_not_contact')),
  note text, updated_at timestamptz);                            -- business details only, no personal emails

create table <s>.marketing_spend (             -- money spent outside AI: ads, paid listings
  id uuid pk, month date, channel text, utm_campaign text, amount_eur numeric, note text,
  created_by uuid, created_at timestamptz);

-- private bucket '<product>-marketing'; function <s>.marketing_spend_summary(since) → marketing_usd, product_usd,
-- marketing_calls (own-key runs left out where the app has them)
```
All tables: RLS on with no policies, read and written only by admin API routes (service role, platform admins).
Additive, safe to run twice. Agents apply it themselves after a backup (house rules).

## 7. AI-call logging (purpose = marketing)
- Every Studio call (picture, edit, clip, idea, motion) goes through **one function**,
  `logMarketingAi({ feature, model, tokens, images, seconds, costUsd, ok, error })`. It writes to the app's AI log
  table with `purpose = 'marketing'` and the cost from Google's own token counts × the price table.
- Marketing calls use the product's key and still count towards the product's monthly AI budget. The split is for
  reporting only.
- The admin's AI cost tab gets a purpose filter (product / marketing / all).

## 8. What's per product (config only: `marketing.config.ts`)
`brand` (name, colours, logo and mark paths, brand guide text for prompts, the "indicative image" label if needed) ·
`site` (URL, UTM base) · `languages` · `channels` (LinkedIn, X, Instagram, Facebook, Reddit, HN, …) · `audiences` ·
`owners` (who posts) · `timezone` · `db` (schema, AI log table and its column names, bucket) · `results(since)`
(the events adapter) · `SHARE_LOOP` built or not · `countries` (Terrain: one hub, country as a field and a filter,
never per-country screens). Everything else is the same code.

## 9. How a project gets it (repeatable)
**A copy-in kit with a scaffold script, not an npm package and not only a checklist.**
- `jarvis-kit/templates/marketing-hub/`: `lib/marketing/*` (parsers, Studio server, edit, prices, results helpers),
  `app/api/admin/marketing/*`, the hub UI (Tailwind + CSS variables, no app-specific UI kit), the migration with
  `<s>`/`<ai_log>` placeholders, `docs/marketing/` templates (the six Growth files, MARKETING.md, calendar, posts
  README), tests, and `MARKETING_HUB_VERSION`.
- `scripts/add-marketing-hub <repo> --schema <s> --ai-table <t>` copies it into the repo on a branch, fills the
  placeholders, writes `marketing.config.ts` for a person or agent to finish, and prints the steps left (mount
  `<MarketingHub />` in the admin page, packages, file tracing). Then: apply the migration, write the docs, take
  screenshots, open the PR. Details: `templates/marketing-hub/README.md`.
- `scripts/check-marketing-hub <repo>` diffs the copy against the kit version and is run in each repo's local
  checks. Improvements go into the kit first and are then re-copied into every app, so the copies don't drift.
- Why not an npm package: each app has its own auth guard, AI log table, admin layout and schema; the repos
  don't share a workspace; agents need to read and fix the code where it runs. Why not only a checklist: that's
  how Emily and PlotRender ended up different within a day.
- **Seed:** build the kit from PlotRender's parser and docs plus Emily's Studio, Edit and layouts. PlotRender is
  the first app to receive it (launch 5 Jan), then Emily, then Terrain.

## 10. Look (loop-design bar)
- None of the §0 generic tells: no Lucide icon on every tab and button, no sparkles for AI, no KPI row of white
  cards, no bar panels with nothing to say. Use one-line summaries, typographic glyphs (→ ✓ ↗) and the app's own
  type and colour story.
- Density from PlotRender (mono tabular numbers, tight rows), readability from Emily (text open, a reader).
- **Phone first:** every tab works at 390 px with no sideways scroll; the Studio's first screen is the prompt, not
  the spend. Screenshots at 390 and 1280 px, light and dark, of every tab, in the PR.

## Rules
- AI spend outside quick tests needs a $ estimate that Alex accepts first. Paid listings and ads need his written OK.
- Claims are checked against the code and `MARKETING.md`. AI-made pictures carry the "indicative image" label where the product needs it.
- Outreach follows the GDPR section of `outreach.md`: published business addresses only, one follow-up at most, do-not-contact respected.
- Same tabs, screens and tables in every app. Only the config and the content differ.
