# Growth loop: agents that keep reviewing and improving every product

Agreed by Alex on 15 Dec 2026. **CRO is the main concern, and SEO is part of it.** The loop is the same for every product. A product only adds a small config file (§9).

Why it exists. On 14 Dec, no scheduled agent was working on the land tools, and the biggest leaks weren't SEO:
- Only ~8% of people who see the price click unlock.
- Only 41–48% of checkouts get paid.
- In 30 days there were 159 abandoned checkouts and only 2 recovery emails.
- 117 buyers got the receipt and nothing else.

The full review is in `~/Work/briefs/land-agents-review-2026-12-15.md`.

What we keep from the "SEO daily → autopilot" process (48 items became PRs in Nov–Dec):
- Every item starts from a number.
- Items are ranked by traffic × conversion.
- What works in one country is ported to the others.

What's new:
- The agents read every admin tab, not just Search Console.
- Every item names the metric that will prove it.
- Changes are A/B tested where we can, so we know what caused what.
- Results are read on a planned date and written back, so the next item learns from them.

## 1. The loop

```
 observe ──► diagnose ──► queue ──► build ──► review ──► release ──► measure ──► learn ─┐
 (all tabs,   (numbers,    (Hub      (PR into  (fresh      (Fil's      (on the      (notes,  │
  GSC,         biggest      cards,    dev, one  reviewer    Jarvis      planned      readouts,│
  funnel)      leak first)  ranked)   builder   agent)      dev→main)   date)        log)     │
     ▲                                per repo)                                             │
     └──────────────────────────────────────────────────────────────────────────────────────┘
```

| Stage | Who | What happens | Where it's written |
|---|---|---|---|
| Observe | daily lane agent (one per country or site) | Reads **every admin tab** listed in the product config, Search Console, and the funnel per step (7 and 28 days, bots out, sample sizes stated) | the lane's report |
| Diagnose | same agent | Finds the biggest leak (step → next step vs baseline). Also: Quality errors, what Questions and Feedback asked for, places and pages ranking 2nd–10th, searches with no page or no result, channels that convert | the lane's report |
| Queue | same agent | 3–5 Hub cards ranked by expected extra paid conversions per month (the arithmetic is shown). Each card has a hypothesis, the metric that will prove it (with baseline), a read date, a size and a definition of done | Hub cards, `source_key growth:<product>:<slug>` |
| Build | `jarvis-loop` (existing) | Takes `Approved` cards and builds each as a PR into `dev`. **One card in Building/Checking per product at a time, so one builder per repo.** Terrain is one codebase, so PT, ES, DE and FR all feed one Terrain queue | PR, card stage |
| Review | `jarvis-loop` check step (existing) | Guard (secrets, database changes), then a **fresh reviewer agent** with no edit tools and no memory of the build, then the tests. What passes merges into `dev`; what doesn't goes back to the builder. No person reviews ([agent-loop.md](../agent-loop.md), "Without reviewers") | card comments |
| Release | Fil's Jarvis, `jarvis-release` (existing) | One "dev → main" PR a week per project, on Tuesday ([DEPLOYS.md](../DEPLOYS.md)) | card stage Releasing → Measuring |
| Measure | measurement step (weekdays) | On each card's read date: reads the metric exactly as defined before the start, writes the result, and moves the card on: Done (kept), Reverted (a removal card is queued), or still Measuring (new date) | card `readouts`, comment; test-log result via a card |
| Learn | every step | Appends dated learnings to the product's notes, which every later run reads first. The weekly review re-ranks the queue from the results | `~/.local/share/jarvis/growth/<product>/notes.md` |

It's **recursive**: each result changes the next diagnosis. A test that wins in Portugal becomes a replication test in the next country. A test that loses becomes a removal card plus a note on why.

## 2. Roles and schedule

All of it runs on **Fil's Jarvis (his Mac mini)**, from one timer: `jarvis-growth.timer`, weekdays at 06:30. It does nothing at weekends or while Jarvis is paused (the daily task of [one-percent-better.md](one-percent-better.md) runs every day). A product, or one lane, with `"days": [0, 3]` runs only on those days (0 is Monday), and one with `"steps"` runs only those steps, so the runs are spread over the week. The loop's builds then run through the day in `jarvis-loop`.

| Role | When | Reads | May do by itself | Needs a person |
|---|---|---|---|---|
| **Daily lane** (SEO + CRO), one per country or site (§10) | weekdays, or the config's `days`, after the measurement step | every admin tab of its site, Search Console, funnel, Quality, Questions, Feedback | Hub cards: `Approved` for code, copy, content, SEO, bug fixes and legal wording (written with the `loop-legal` checklist) | prices, paywall rules, refunds and anything that spends money: the card waits, blocked, for a yes from Alex or Fil. The first send to a new email segment |
| **Measurement** | weekdays, first. It only starts Claude when a card's read date has come | the cards in Measuring, the test log, the data | readouts, card stage, removal and rollout cards, notes | calling a test early (never) |
| **Weekly growth review** | Monday, after the lanes | the week's lane reports, results, cards by stage, every tab at product level | owns the test log; starts the next test per funnel step (writes its card); re-ranks the queue; closes stale cards; the admin audit (every tab ✓/✗); **posts the weekly report to the Hub #development channel** | checkout, price or paywall tests (card stays `Idea`) |
| **Follow-up agent** | Tuesday and Thursday | Sales, Demand (abandoned checkouts), Feedback, Resend (read-only) | cards for the email flows: abandoned checkout, signed up but never bought, after purchase (review ask, PlotRender cross-sell). Each card covers templates in every language, the code, the tests and our own server's schedule; each flow is measured against a holdout | the first send to a segment |
| **Builder / reviewer / checker / QA** | the `jarvis-loop` lanes, all day | the card, the repo, the skills (`loop-growth`, `loop-experiments`, `loop-seo`, `loop-ux`, `loop-copy`, `loop-legal` …) | the PR into dev; the test-log entry | nothing, except a price or spending. Additive migrations are applied by the loop; others go back to the builder |

The commands: `jarvis-growth status | doctor | config | run <step> [product] [lane] [--dry] | prompt <step> <product>`. The reports are in `~/.local/state/jarvis/growth/runs/`, the log in `growth.log`.

## 3. Eyes on every tab: the agent's own admin login

- **Each site gets a dedicated agent admin account, never a person's email.** Alex's inbox was once flooded by sign-in links.
  - The address is an agent mailbox: `growth-agent+<site>@…`.
  - It signs in with a password, never magic links.
  - Its credentials live in the vault as `growth-agent-<product>-<lane>`.
- **Plus a read-only agent key for `/api/admin/*` GET endpoints** (`Authorization: Bearer $RP_AGENT_ADMIN_KEY`). Every call is logged; the key can't write anything.
- Both are built by the loop as the first cards ("Agent admin access" for Terrain and for PlotRender).
  - Jarvis creates the account and its row himself (backup first).
  - The key goes into `~/.config/jarvis/secrets/growth.env` on the growth host (chmod 600).
- **Until that exists,** agents read the same numbers from the database. Every session is read-only: the script sets `PGOPTIONS=-c default_transaction_read_only=on`. They say in the report which tab they couldn't open.
- **Never:** tabs that spend money or touch clients (Terrain `/admin/render-lab`, any "generate" button, Emily's ERP tests).

## 4. A/B tests and the test log

The full rules are in the `loop-experiments` skill (`modules/loop/skills/loop-experiments/SKILL.md`). In short:
1. **One live test per funnel step** (landing, price page, checkout, emails). Nothing else on that page changes meanwhile.
2. **The test is written in the test log before it starts**, in the same PR that builds the variant. The entry has: id, hypothesis, the change, **one deciding metric = the step right after the change**, baseline, minimum sample per arm, start, planned end, guard metrics, what is frozen.
3. **A real 50/50 visitor split in code**: a cookie bucket, the test as a constant, the arm stamped on every event. Bots get the control.
4. **Results are read on the end date**, never early. Short of sample? Extend once.
5. **Portugal first**, then roll out country by country, each as its own replication test.

**The test-log file convention:** `docs/growth/test-log.md` in each product repo (Terrain and PlotRender first). It's created by a loop card, never edited by hand outside a PR. The Hub card holds the live readouts; the log in the repo is the permanent record.

**First tests (Terrain, Portugal first, in this order):**

| # | Step | Test | Deciding metric |
|---|---|---|---|
| 1 | landing | The map page as the main page. Landing text kept below it; `/pdm` 308s to `/` and keeps the query string | visitor → saw price |
| 2 | price page | A real report preview on the price page vs today's | paywall → unlock click |
| 3 | checkout | Shaped by the weekly review from Journeys and Demand. A person approves it | checkout → paid |
| 4 | emails | Follow-up emails vs a holdout | recovered sales per eligible person |

Plus: example reports of real, less-searched places as SEO pages, built from readings customers already paid for. These pages are zone-level only: no buyer data, Bavaria excluded, a noindex fallback. Measured on impressions, clicks, example → paid, and the 👎 rate.

Sample sizes are honest. At ~2 sales a day per site, expect one or two real tests a month. So test big changes, not button colours.

## 5. How results are measured and fed back

- Every card's `metric` field says: the one number, its baseline with the date range, the expected move, where it's read (event names and tables) and "read N days after release".
- `not_before` stays empty while a card waits to be built, because in jarvis-loop it holds the build back. The measurement step sets it to the read date (release + N days) once the card reaches Measuring.
- On the read date, the measurement step:
  - reads it exactly as written;
  - writes `readouts` (metric, baseline, result, per-arm counts, verdict, `read_at`) and a plain comment;
  - moves the card on (see §1).
- A finished test gets a small card that records the result in `docs/growth/test-log.md`, and, if it won, a rollout card for the next country.
- Notes: each run appends what it learned, dated. Every later run reads them first, so the agents don't repeat a test that lost or forget why something was kept.
- Before/after (no split) is allowed only when a split is impossible. It is labelled "before/after, not causal".

## 6. Guardrails (in every prompt; a rule that blocks means stop and ask)

- **No AI spend** in product code or bulk jobs without a $ estimate that Alex accepts. The agents run on our Claude subscriptions.
- **No pre-reading of zones with AI, ever.** Example pages use only readings customers already paid for.
- **Scheduled work runs on our own servers or Fil's Mac mini.** Never Vercel crons, never paid Vercel add-ons.
- **Proposals for Alex:** price changes and anything that spends money. These are `Idea` cards marked "*Alex decides*".
- **Weekdays only.**
- **Never test on or email real customers** outside the product's own normal flows. Never request sign-in links or start checkouts with real addresses. Follow-up emails go only within consent and unsubscribe rules per country (each product config has its consent rules).
- **Agents only read live data.** No writes to databases, Stripe, Resend, Vercel or DNS. Code changes only as cards built into `dev`, and a person releases them.
- **Never print secrets. Never invent a number:** "we don't know" plus a card to get the data.
- **The house rules** (`loop-house-rules`) apply to every build.

## 7. Weekly report (Monday, Hub #development)

One post per Monday, one section per product. Tables come first:
- the product's one number (Terrain: revenue per visitor-day per country) this week, last week and 4 weeks ago;
- the funnel per step per lane;
- tests: running, finished (with result) and next;
- what shipped and what it did;
- the top 5 queued;
- **what a person must decide**, with card codes.

The script posts it itself (no AI in the post). If posting fails, the file stays in `~/.local/state/jarvis/growth/weekly/`.

## 8. Where it runs, and installing it

- **Host:** the machine where `jarvis-release` is on, i.e. Fil's Jarvis, which already merges dev → main.
  - `JARVIS_GROWTH_HOST=1` in `kit.env` makes any machine the host; `=0` turns it off.
  - On every other install, the timer fires and does nothing.
- **Install:** `jarvis-kit update` brings the script, the timer, the product configs (`profiles/server/home/.config/jarvis/growth/*.json` in the kit clone; a file of the same name in `~/.config/jarvis/growth/` overrides it) and the skill. It also switches the timer on by itself (it's in the work module's `UNITS_ENABLE`).
  - The first run links the loop skills (`modules/loop/link.sh`) and makes its folders.
  - It never edits `loop.json`, `agents.json` or a repo.
- **One-off steps on the host** (`jarvis-growth doctor` lists them; a missing checkout is also a notice in Jarvis's notifications once a week):
  1. Clone the product repos it names (`gh repo clone …`).
  2. Make sure `~/.config/jarvis/secrets/db-urls.env` holds read-only DB URLs (`RP_DB_URL`, `LAND_TOOLS_POOLER_URL`, …).
  3. Use the lane that builds every project (`loop-lanes/alex.json`), so `Approved` cards get built.
- **Laptops:** remove these products from `autopilot.json` so two loops don't build the same thing. The old `jarvis-seo-daily` lines for pdm, pgou and de stay off; this loop replaces them and the Monday metrics review for these products.

## 9. How to add a product (checklist)

The core (process, roles, test log, measurement, guardrails) is the same everywhere. A product adds only its config.

- [ ] **Data is ready:**
  - first-party funnel events (visit → key action → price seen → checkout → paid), bots filtered;
  - a purchases or payments table;
  - Search Console stored or readable;
  - an `/admin` with the standard tabs (Overview, Journeys, Demand, Acquisition, SEO/Search, Quality, Feedback, Questions where it fits, Sales).
- [ ] **A dedicated agent admin account and a read-only agent key** (§3), never a person's email.
- [ ] **`profiles/server/home/.config/jarvis/growth/<product>.json`** in jarvis-kit, made from `_template.json` (pushed to main, every host gets it with the next update). It names:
  - `product` and `loop_product` (the jarvis-loop and Hub key), `repo`, `checkout`, `base`, `owner`, `reviewer`, and optionally `builder` (the Hub name build cards are assigned to; default Jarvis);
  - `conversion`: what counts, in data terms;
  - `revenue_metric`: the one number the product is judged on;
  - `lanes`: per country or site, with the site, language, read-only DB env var and schema, the Search Console property, and which lane tests first;
  - `admin`: path, every tab, tabs never to touch, read API, agent login;
  - `tables`;
  - `funnel`: the steps and their event names;
  - `test_log` (`docs/growth/test-log.md`);
  - `test_order`;
  - `consent`: rules per country;
  - `follow_up_flows`;
  - `scheduler` (our servers).
  - `jarvis-growth config` must show ✓ complete.
- [ ] **The product is in a jarvis-loop lane** (`loop.json` products), and it has an entry in `better.json`. Its checkout is on the growth host.
- [ ] **A card creates `docs/growth/test-log.md`** in its repo, via the loop.
- [ ] **The first week's cards are seeded from a review:** biggest leak first, each with its metric.
- [ ] **No other agent builds it** (laptop `autopilot.json`, old `jarvis-seo-daily` lines).
- [ ] **The first Monday report shows it.** If not, `jarvis-growth doctor`.

## 10. Products: status and what each needs

The list of projects is `better.json` ([one-percent-better.md](one-percent-better.md)); a project that is paused or retired there is off here too. What each one still lacks: `jarvis-better foundations`. What nobody has checked yet says "unknown" in its config, and the agents are told not to guess it.

| Product | Config | Status | Lanes | Runs | Steps |
|---|---|---|---|---|---|
| **Contratos** | `contratos.json` | on | pt | weekdays | all |
| **Citius** | `citius.json` | on | all | Wed | measure, lane |
| **PlotRender** | `plotrender.json` | on | all | weekdays | all |
| **Terrain** | `terrain.json` | on | PT, ES, DE, FR, LU (Tue), IE (Wed), US (Thu) | weekdays | all |
| **Atilia** | `atilia.json` | on | all | Mon | measure, lane |
| **Emily** | `emily.json` | on | all | weekdays | all |
| **Amparo** | `amparo.json` | on | all | Tue | measure, lane |
| **Senhorio** | `senhorio.json` | on | all | Thu | measure, lane |
| **The Hub** | `hub.json` | on | all | Fri | measure, lane |
| **Jarvis** | `jarvis.json` | on | all | Mon | measure, lane |
| **Secrets Manager** | `secrets.json` | on | all | Tue | measure, lane |
| **ClaimKeep** | `claimkeep.json` | on | all | Wed | measure, lane |
| **A4U** | `a4u.json` | on | all | Thu | measure, lane |
| **Tupuca support** | `tupuca.json` | on | all | Fri | measure, lane |
| **Interpreter** | `interpreter.json` | on | all | Mon | measure, lane |
| **Warren Pabrais** | `warren.json` | on | all | Tue | measure, lane |
| **Alta Portugal** | `alta-portugal.json` | on | all | Wed | measure, lane |
| **RP website** | `website.json` | on | all | Thu | measure, lane |
| **Huub** | `huub.json` | on | all | Fri | measure, lane |
| **Proposal Builder** | `proposal.json` | on | all | Tue | measure, lane |
| **Customer Success** | `customer-success.json` | on | all | Thu | measure, lane |
| **Vyve** | `vyve.json` | paused (`better.json`) | all | Mon | measure, lane |

## 11. Starting state (15 Dec 2026)

The first cards were seeded from the 15 Dec review and the live checks, CRO first.

| Card | Product | Stage | What |
|---|---|---|---|
| T26-664 | terrain | Approved | Experiments: 50/50 split in code, arm on events, admin readout, `docs/growth/test-log.md` |
| T26-665 | terrain | Approved | Agent admin access: dedicated agent account per site + read-only key |
| T26-666 | terrain | Approved | Abandoned checkout: email + consent before Stripe, recovery at 1 h / 24 h, 4 languages |
| T26-667 | terrain | Approved | After purchase: day-2 "was it useful?", review link, 👎 → refund proposal, PlotRender line |
| T26-668 | terrain | Bet | Test T-PT-001: map page as the main page |
| T26-669 | terrain | Bet | Test T-PT-002: real report preview on the price page |
| T26-670 | terrain | Idea (Alex) | Test T-PT-003: checkout |
| T26-671 | terrain | Bet | Test T-PT-004: follow-up emails vs holdout |
| T26-672 | terrain | Approved | Example reports of real places: pilot 20 towns |
| T26-673 | terrain | Measuring (24 Dec) | Read the PDM town-title test |
| T26-674 | terrain | Approved | FR checkout polish (payment methods, French API-plan text, area mismatch) |
| T26-675 | terrain | Approved | Small SEO fixes (canonical, robots) |
| T26-659, T26-656, T26-658, T26-653 | terrain | Approved | Live-check code bugs: map LCP on phones, unknown URLs → login, payment monitor field, DE sign-in |
| T26-676 | plotrender | Approved | Agent admin access |
| T26-677 | plotrender | Approved | Experiments split + test log |
| T26-678 | plotrender | Approved | Lifecycle emails on our own scheduler, with consent and a holdout |
| T26-679 | plotrender | Approved | Store Search Console daily + digest line |

`Bet` = decided and queued; the Monday review moves a test card to `Approved` once what it needs is on dev. They're on the Hub with product `terrain` or `plotrender` and `source_key growth:…`. The weekly review re-ranks them. The Terrain live-check code bugs (T26-653, T26-656, T26-658, T26-659) were put on the same queue. The person-side items stay with their people:
- T26-654: Supabase auth (Fil).
- T26-655: FR digest cron.
- T26-657: Stripe webhook events (Fil).
- T26-643: no-rules towns and refunds, a paywall change (Alex decides).

Hub tasks: T26-660 (autopilot on Fil's Jarvis), T26-661 (weekly growth agent + test log), T26-662 (follow-up agent).
