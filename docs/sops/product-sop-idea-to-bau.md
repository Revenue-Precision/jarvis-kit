# Product SOP: idea to business as usual

How an RP product goes from an idea to something that runs itself. Each stage has a goal, what gets made, who decides, and a gate. A product only moves on when its gate is met. Agents do the work; people make the decisions marked **(person)**.

Lessons this is built on: Terrain/France (a second build drifted into a separate UI: reuse the one shared product, never fork), PlotRender (the "usual stuff" kept being re-asked: use checklists), Z Idle (long simulations wasted time: quick checks), Emily/LDC (a 3-day ERP outage nobody saw: alerts and health checks from day one).

---

## 0. Idea (an hour)
**Goal:** decide if it's worth a test.
- One page: the problem, who has it, what they do today, what they'd pay, how we'd reach them, why us (data, code or customers we already have).
- Check: is it really a new product, or a feature/country of something we already run? (Only the land tools share one codebase across countries; other products are their own.)
- Rough unit economics: price, AI/data cost per use, margin.
**Gate (person):** Alex or Fil says "test it". Hub task created.

## 1. Validate (a day or two)
**Goal:** evidence people want it before we build much.
- Search demand: real keywords and volumes per country, competitors and their prices.
- A landing page with the promise, pricing and a waitlist/"get early access" (uses the shared site template).
- Reach 20–50 target people: outreach templates in the repo for a person to send, posts in groups/forums, a small ad test only if approved **(person: spend)**.
- Talk to 3–5 of them if possible.
**Gate (person):** sign-ups or replies above a bar set at stage 0 (e.g. 30 waitlist, 3 people who'd pay). Otherwise park it in the backlog with what we learned.

## 2. Build the core (days)
**Goal:** the smallest version that does the job for one country/one audience.
- Use our standard stack (Next.js, Supabase, Stripe, Resend, Vercel) and reuse proven pieces from earlier products (auth, payments, admin, telemetry, SEO, legal pages) so the boring parts aren't rebuilt each time. A new country of a land tool is a config of Terrain, never a new build.
- Design direction first (loop-design skill), then build; phone first; settings and dark mode.
- Real code for paid features (AI, data); switched off until the cost is approved **(person)**.
- Agents: branch → PR into dev → release PR into main left for Fil.
**Gate:** the core flow works end to end in a browser, checked by an agent that didn't build it.

## 3. Launch-ready (a day)
**Goal:** everything a customer, Google and an AI assistant expect.
- Run `launch-checklist.md` (skill `loop-launch`): brand, pages, FAQ, SEO, structured data, llms.txt, accounts, test purchase, legal, accessibility, admin, alerts, marketing materials, GO-LIVE doc.
- Filled checklist in the repo with evidence.
**Gate (person):** Fil runs GO-LIVE.md (Vercel, domain, Supabase, Stripe live, Search Console/Bing, email sender). Smoke test on the live URL passes.

## 4. Launch (first 30 days)
**Goal:** first paying customers and a working funnel.
- Follow `docs/marketing/launch-plan.md`: posts, directories, Product Hunt, outreach, guides published, email sequences on.
- Daily: funnel numbers (visits → sign-ups → key action → checkout → paid), errors, AI cost. Fix the biggest leak each day.
- Talk to every early customer or churned trial if we can.
**Gate:** paying customers above the stage-0 bar, cost per customer known, no open critical bugs.

## 5. Grow (months 2–3)
**Goal:** a repeatable way to get customers.
- Double down on the channel that worked; drop the ones that didn't.
- Content engine: the 8-week calendar, new guides aimed at search terms, case studies from real customers.
- Pricing experiment, referral/share loop, onboarding improvements from the data.
- New countries/languages as config of the same product.
**Gate (person):** a channel with known cost and return; monthly revenue trend up; decision to keep investing.

## 6. Business as usual (ongoing)
**Goal:** runs itself; people only handle exceptions.
- **Automations (on our own servers, no Vercel crons):** health checks and uptime alerts, nightly backups check, weekly digest (revenue, funnel, AI cost, errors, SEO positions) to the Hub, IndexNow on deploy, dependency/security updates.
- **Support:** inbox or form → Hub task; FAQ updated from repeated questions.
- **Content:** a steady cadence (e.g. 1 guide + 3 posts a week) from the calendar, written by agents, published after a quick review.
- **Quality:** the Hub board is the backlog; product loop picks tasks on weekdays; Jarvis reviews; releases via PR to main for Fil.
- **Money:** monthly check of margins (AI/data cost vs revenue), price review twice a year.
- **Owner:** one named person per product (Fil product owner, Alex technical; Sam for Amparo/Citius/Contratos).
**Exit:** if the numbers stop justifying it, freeze it (keep running, no new work) or sunset it with notice to customers.

---

## Standing rules (all stages)
- Land tools: one shared Terrain product; countries differ only in config and data.
- No spend (AI bulk jobs, ads, paid tools) without a clear estimate a person approves.
- No time estimates up front; progress-based ETAs once running.
- Agents check UI in a real browser before calling anything done; reviewers didn't build it.
- Every recurring kind of work gets an SOP checklist; new lessons become new lines.
