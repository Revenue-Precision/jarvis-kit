<!-- 2026-12-15T14:56:35+00:00 -->
# Marketing hub kit

The copy-in kit for **Admin → Marketing** in every Next.js + Supabase product. The standard it builds is
`docs/sops/marketing-hub.md`. All apps share the same code, tables and screens. Only `marketing.config.ts` and the
markdown in `docs/marketing/` differ between them.

Tabs: **Studio** (pictures, edits, clips, joined video, library, spend), **Calendar** (posts by week, filters,
the posted tick and link), **Growth** (directories, outreach, ads, keywords, communities, share loop, each with
a status), **Results** (visits, then sign-ups, then paid, by `utm_campaign`, from the app's own events), and
**Kit** (the other docs and the email templates).

## What's here
| Path | Goes to | What it is |
|---|---|---|
| `files/lib/marketing/` | `lib/marketing/` | parsers (`content.ts`, `growth.ts`), Results (`results.ts`), Studio server (`studio.ts`, `brand.ts`, `edit.ts`, `omni.ts`, `video.ts`, `ideas.ts`), the price table (`prices.ts`), `hub-server.ts`, tests |
| `files/app/api/admin/marketing/` | same | admin-only routes: hub data, posts, listings, outreach, spend, results, studio |
| `files/components/marketing-hub/` | same | the UI: plain CSS (`hub.css`, `mh-` classes), so it works with Tailwind 3 or 4 |
| `migration/marketing_hub.sql` | the repo's migrations | adds the `purpose` column, the four tables, the private bucket and one spend function. Additive only |
| `docs/` | `docs/MARKETING.md`, `docs/marketing/` | templates with `[FILL]` markers, which the parsers read |
| `marketing.config.example.ts` | `marketing.config.ts` | the one file per app: admin gate, AI log, events adapter, brand, theme |
| `MARKETING_HUB_VERSION` | `.marketing-hub.json` | the kit version. Each copy records it, along with a hash for each file |

## Add it to an app
```bash
scripts/add-marketing-hub ~/Work/<app> --schema <schema> --ai-table <ai log table> \
  [--ai-at created_at] [--ai-cost cost_usd] [--product-filter "<sql>"] \
  [--migrations supabase/migrations] [--product <Name>] [--bucket <slug>-marketing] [--no-branch]
```
Then finish these by hand. The script prints the same list:
1. Fill in every `FILL` in `marketing.config.ts`: the admin gate, `logAi`, `results` (the app's own events,
   counted by `utm_campaign`), `articleSlugs`, the theme tokens and the brand.
2. Mount the hub on the admin page, for admins only:
   `import { MarketingHub } from "@/components/marketing-hub/hub"` and `import "@/components/marketing-hub/hub.css"`.
3. Install the packages it lists (`react-markdown`, `remark-gfm`, `sharp`).
4. Make the docs readable on the server. In `next.config`, set `outputFileTracingIncludes` for
   `/api/admin/marketing/**` to `./docs/**`.
5. Back up the schema, then apply the migration (for apps whose DB a person runs, list it as a DB step).
6. Write `docs/marketing/` (the agents' job). Use PlotRender's as the model.
7. Run the checks, take screenshots of all five tabs at 1280 and 390 px, and open the PR.

## Keep copies the same
- `scripts/add-marketing-hub <repo> --update` re-copies the kit files and leaves config, docs and migration alone.
- `scripts/check-marketing-hub <repo>` exits 1 and names each file that differs from the kit.
- Each app also runs `lib/marketing/tests/drift.test.ts`, which checks its files against `.marketing-hub.json`.
- Make fixes in the kit first, bump `MARKETING_HUB_VERSION`, then run `--update` in each app. Never fix one
  copy on its own.

## Tests
`bash tests/marketing-hub.sh` runs the unit tests and then a scaffold and drift check on a throwaway repo.
The Edit tests need `sharp`. To run them, point `MH_NODE_MODULES` at an app's `node_modules`.
Inside an app: `npx tsx --test lib/marketing/tests/*.test.ts`.

## Rules the code keeps
- Content lives in files and state lives in the DB. The hub records what a person did (posted, submitted, sent, spent).
- Nothing posts, sends or spends from the hub.
- Each AI call is logged with `purpose = 'marketing'`, so spend has a single function.
- Outreach stores organisations only. It has no personal names, emails or phone numbers, and it enforces do-not-contact and a single follow-up.
