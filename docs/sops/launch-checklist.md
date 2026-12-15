# Product launch checklist

See also the lessons in ~/Work/real-estate-explorer/docs/launch-ops-playbook.md (Consulta o PDM).

The "usual stuff" every RP product has before it goes live (from Consulta o PDM / Terrain). Agents check each line on a production build in a real browser, not from source alone, and record evidence (URL, screenshot, command output). Tick only what was seen working.

## Brand
- [ ] Logo (SVG + PNG), favicon.ico, icon.png, apple-icon.png, maskable PWA icons, theme colour
- [ ] Web manifest (`manifest.webmanifest`) with name, icons, colours
- [ ] Brand used the same in header, footer, emails, PDFs, OG images
- [ ] Design passes the taste bar in the loop-design skill (Alex's words: unique, modern, clean, premium, nothing standard; the generic-AI tells absent; DESIGN.md, refs and a mock exist)

## Pages
- [ ] Landing page per language, clear offer, one main call to action, screenshots/visuals of the real product
- [ ] Pricing page matching the real plans and checkout (VAT shown as the law requires)
- [ ] Use-case / audience pages, About, Contact
- [ ] FAQ: a real FAQ page plus short FAQ blocks on landing and pricing, in every language, answering what buyers actually ask (price, cancel, refund, data, accuracy, who it's for)
- [ ] Comparison / alternatives pages ("X vs Y", "best tools for …") where honest, and a guides/blog hub for long-tail search
- [ ] Help/docs or getting-started guide; support email or contact form that reaches a person
- [ ] Legal: terms, privacy, cookies (or "no cookies" statement), imprint / legal notice, withdrawal/refund policy, mediator where required
- [ ] 404 and error pages in the page language, on brand
- [ ] The 404 is prerendered once: take its language from the path on the client (useSyncExternalStore), or non-English 404s hydrate wrong (PlotRender, 10 Dec)
- [ ] Every page works on a phone first, light and dark

## SEO
- [ ] Unique `<title>` and meta description per page; one `<h1>`; `lang` on `<html>`
- [ ] Self-referencing canonical on the final host; previews/staging `noindex`
- [ ] hreflang for every language plus `x-default`, two-way
- [ ] `sitemap.xml` (or sitemap index) with every indexable page and real `lastmod`; named in `robots.txt`
- [ ] `robots.txt` allows pages/CSS/JS, blocks admin/account/api
- [ ] Structured data (JSON-LD), valid in Google's Rich Results Test and the Schema.org validator: Organization (logo, sameAs social profiles, contactPoint), WebSite, SoftwareApplication/Product with Offer per plan (price, currency), BreadcrumbList, Article on guides
- [ ] FAQPage JSON-LD on every page with a FAQ, matching the visible questions and answers word for word, per language. (Google now shows FAQ rich results mainly for authoritative sites, but Bing, AI search and assistants still read it.)
- [ ] Validate JSON-LD offline on the build before deploy (PlotRender `scripts/validate-structured-data.mjs`: schema.org vocabulary, Google required fields, FAQ text visible word for word), then the Rich Results Test on the live URL
- [ ] Ratings/reviews markup only from real, visible reviews; never invented
- [ ] OG + Twitter images per page type (1200×630), with alt text; `og:title`, `og:description`, `og:url`, `og:locale`
- [ ] IndexNow key file and a ping on deploy
- [ ] Google Search Console and Bing Webmaster Tools verified, sitemap submitted (for Fil)
- [ ] Internal links between landing, use cases, pricing, FAQ
- [ ] Core Web Vitals: LCP < 2.5 s, CLS < 0.1, INP < 200 ms on a phone profile; images sized and lazy
- [ ] `sharp` installed wherever `next start` runs (self-hosting, the local audit): without it `/_next/image` serves the original file at every width (PlotRender home LCP 3.6 s → 1.85 s)

## AI / LLM discoverability
- [ ] `/llms.txt` (summary + links) and `/llms-full.txt` (full product text, plans, FAQ)
- [ ] Markdown versions of key pages where we offer them (`/page.md` or `Accept: text/markdown`)
- [ ] `robots.txt` stance on AI crawlers decided and stated

## Accounts and payments
- [ ] Sign up / sign in with email + password first, magic link secondary; forgot + reset + change password
- [ ] A full test-mode purchase for each plan: checkout → webhook/confirm → entitlement on → receipt email → customer portal → cancel → entitlement off
- [ ] One-off purchases / credits granted and spent correctly
- [ ] Prices in config, matching the pricing page; Stripe products created by script
- [ ] Checkout charges exactly the advertised price and currency: Stripe Adaptive Pricing off per session (`adaptive_pricing: { enabled: false }`), or a UK buyer sees €29 as £25.14 + 4% fee
- [ ] Portal cancel shows as "ends on …": the current Customer Portal sets `cancel_at` and leaves `cancel_at_period_end` false, so read both
- [ ] The setup script is idempotent for everything, the portal configuration included (find it by `metadata.site`, update, deactivate duplicates)
- [ ] Test purchases run with `stripe listen --api-key … --forward-to …/api/billing/webhook` (the CLI binary from GitHub releases works without login), so the real webhook path is exercised, not only the confirm route
- [ ] Spend caps per user on anything that calls paid AI

- [ ] VAT/tax correct per country (Stripe Tax or fixed VAT-inclusive prices), invoices/receipts downloadable
- [ ] Abandoned-checkout and welcome/onboarding emails; email capture for people not ready to buy
- [ ] One-off purchases get an invoice too: Checkout in `payment` mode only makes a receipt unless `invoice_creation: { enabled: true }` (PlotRender credit packs, 10 Dec)
- [ ] Stripe's `consent_collection.promotions` is not available to EU merchants ("not available in your country"): collect marketing consent yourself (time + wording stored) before any abandoned-checkout email; use `after_expiration.recovery` for the reopen link
- [ ] Supabase merges `app_metadata` on update: to remove a key set it to null; leaving it out keeps it (PlotRender data deletion, 10 Dec)

## Accessibility and data rights
- [ ] WCAG 2.2 AA: contrast, keyboard use, focus visible, labels, alt text (European Accessibility Act applies to EU consumer services)
- [ ] Accessibility statement page
- [ ] Account deletion and data export in the account page; GDPR contact; cookie banner only if non-essential cookies exist
- [ ] Run axe (scripts/a11y-audit.mjs in PlotRender) after entrance animations finish, or it reports text mid-fade as low contrast; and number focused elements in the keyboard pass, or two same-text links look like a trap
- [ ] Scroll-reveal animations must never hide a block taller than the screen (a 12% threshold is never reached on a phone, so the block stays invisible)
- [ ] A global unlayered rule like `a{color:…}` beats Tailwind v4 utilities (they live in `@layer utilities`): put element defaults in `@layer base` (PlotRender app's Sign in link was 1.04:1 in dark mode)

## Admin and analytics
- [ ] `/admin` for the admins list: users, sales, AI cost per feature, funnel, errors
- [ ] First-party events (no cookies) for the funnel: visit → sign-up → key action → checkout → paid
- [ ] Errors reported somewhere someone sees them
- [ ] Admin at Terrain's standard, not just 5 panels: each headline number against the period before (shown only once that period was tracked), journeys, time on page and scroll, link clicks, Web Vitals p75, searches that found nothing, channels/campaigns/landings, buyers by channel, abandoned checkouts, Google Search, site health, growth by week/month, marketing kit. Bot visits left out; team traffic and non-production hosts as toggles (PlotRender, Dec 2026)
- [ ] Admin read with real rows, not only demo data: check the event prop names the client sends match what the admin reads (PlotRender grouped errors by `message` while the client sent `msg`, so every error read "(no message)")
- [ ] Demo mode never visible in production: the "Demo data" badge waits for the server to confirm it, and an e2e test checks every admin route refuses a signed-out visitor with `no-store`
- [ ] Uptime check on the home page, checkout and key API, alerting a person
- [ ] Backups of the database confirmed

## Growth loop (standard for every app, Alex 15 Dec 2026)
- [ ] The product is on the growth loop (`docs/sops/growth-loop.md`, "How to add a product"): daily SEO + CRO lane agents read every admin tab, queue ranked cards with the metric that will prove them, jarvis-loop builds them, and each result is measured on its date and fed back
- [ ] `profiles/server/home/.config/jarvis/growth/<product>.json` in jarvis-kit filled from `_template.json` (sites, admin tabs, funnel steps and events, repo, languages, consent rules, what counts as a conversion); `jarvis-growth config` shows ✓ complete
- [ ] A dedicated agent admin account and a read-only agent key for `/api/admin/*` (never a person's email)
- [ ] `docs/growth/test-log.md` in the repo and a 50/50 split in code (skill `loop-experiments`): one live test per funnel step, written in the log before it starts
- [ ] Follow-up emails (abandoned checkout, signed up but never bought, after purchase) on our own scheduler, within consent and unsubscribe rules per country, each measured against a holdout

## Launch assets
- [ ] Product screenshots and a short demo video/GIF for the landing page and social posts
- [ ] Social profiles created and linked (sameAs); launch post copy ready

## Marketing
- [ ] **Admin → Marketing hub** (standard in every site and app, Alex 14 Dec 2026): Studio (on-brand pictures, picture → clip, longer video, ideas, library, spend tagged `marketing`) + Calendar and posts (calendar, ready posts with images, posted ticks) + Kit. Spec: `docs/sops/marketing-hub.md`; references: Emily (studio), PlotRender (calendar/posts)
- [ ] `docs/MARKETING.md` guide: positioning in one sentence, who it's for (per country), the problem and the promise, proof points, competitors and how we differ, pricing story, tone of voice, words to use and avoid
- [ ] Launch plan: first 30 days, week by week, channel by channel, with the metric each step should move
- [ ] Content calendar for 8 weeks after launch
- [ ] Ready-to-post social posts per language and channel (LinkedIn, Instagram, X, Facebook groups, Reddit/forums where allowed), with the image or clip each one uses
- [ ] Blog posts / guides written and published on the site (at least 5 per main language), each aimed at a real search term
- [ ] Email sequences: welcome, onboarding tips, trial-to-paid nudge, win-back, newsletter template
- [ ] Outreach: target list types (architects, developers, agents, landowners), outreach email and DM templates in the repo for a person to send, partnership ideas
- [ ] Directory and listing submissions list (product directories, Product Hunt, local business/industry directories, app/tool lists)
- [ ] Paid ads plan as a proposal only (audiences, keywords, creatives, a suggested test budget for approval); no spend without approval
- [ ] Demo video script and a 30-second clip; before/after visuals
- [ ] Referral or share loop (share a design/report link that brings new users), if it fits
- [ ] Every product claim in marketing copy checked against the code, not against earlier copy or docs: e.g. "plots on the map come with the plan's rules" was true only for sample plots (address search places the view, not the rules), and "images carry an indicative caption" was true on screen but not in the downloaded file. Fix the site copy, help and llms.txt in every language when you find one
- [ ] Use-case pages are full landing pages per audience (problem, steps with real screenshots, an example project, outcomes, an FAQ with FAQPage markup, a pricing teaser, a CTA), and the hub shows each audience with a pitch, an image and a link; never a list of cards
- [ ] Comparisons name the closest real alternatives, with prices read on their own sites (date and link shown), a table, when the other is the better choice, and who should pick which; the test that blocks hard-coded prices must target only our own amounts
- [ ] Screenshots for marketing taken from the running app with a manifest (file, size, alt text per language), and small frames zoom into the part the text is about; full-window shots are unreadable at card size
- [ ] Each step and each page gets its own screenshot that shows what the text says (find the plot, the rules form, the options, the export); keep a small library and vary it. The same app shot reused for 3 of 4 steps, and across pages and the hub, reads as filler (PlotRender, 11 Dec)
- [ ] Look at every new screenshot at full size for render faults before using it: geometry clipping through other geometry, gizmos or selections left on, focus rings, stale data. If the fault is in the app (PlotRender: OSM neighbours that straddle the plot line were drawn whole through the design), fix the app, since users see the same
- [ ] When a screenshot's content changes, give it a new file name: image optimisers and CDNs cache by URL, so a re-used name keeps showing the old picture
- [ ] Every promise on the hero is a real thing the visitor can get (e.g. "a full study" → a downloadable study PDF in their language), not just a sample page; if it's free, say so on the features page
- [ ] Generated documents (PDF studies, reports): checked page by page as images (pdftoppm) in every language, with real data from the browser, not only fixtures; look for orphan lines, overflowing table headers in long languages, glyphs the brand font lacks (✓ ≤ ≥ ²), and data from another context leaking in (e.g. a zone's conditions on a free plot)
- [ ] AI-made images carry a small "indicative image · domain" label drawn on the pixels when downloaded
- [ ] Before writing that a migration/table "isn't applied", check the real database (or ask); a test run with the env blanked proves nothing about production

## Email
- [ ] Resend: sending domain (or a `mail.` subdomain) verified; SPF, DKIM and DMARC records live (DMARC at least `p=quarantine` once it's clean); from name and address on brand
- [ ] Supabase Auth sends through Resend SMTP (the built-in sender only reaches team addresses and is rate-limited to a few an hour, so sign-ups silently fail without this)
- [ ] Supabase Auth: Site URL and redirect URLs set for the live domain (and previews); confirm, magic link, reset and change-email templates on brand, in each language
- [ ] Reply-to goes to an inbox a person reads (support@), with an auto-reply; support@ actually receives mail (MX records)
- [ ] Transactional and marketing mail separated (different streams/subdomains); marketing has an unsubscribe link and `List-Unsubscribe` header; consent recorded
- [ ] Bounces and complaints handled (Resend webhooks → suppress)
- [ ] Every template has a plain-text version and is checked in Gmail and Outlook, light and dark mode, on a phone
- [ ] Security notices: "password changed" and "new sign-in" emails
- [ ] Stripe customer emails: receipts and failed-payment emails on, branded (logo, colour), in the customer's language

## Often forgotten
- [ ] Domain: apex ↔ www redirect, HTTPS everywhere, domain auto-renew on, obvious typo/country domains bought if cheap, social handles reserved
- [ ] Previews and staging password-protected or `noindex`, never in the sitemap
- [ ] Company details (legal name, address, NIF/VAT number, registration) in the footer, legal notice, invoices and emails
- [ ] EU digital content: at checkout, the customer agrees to start now and loses the 14-day withdrawal right (checkbox + confirmation email); terms acceptance logged with version and time
- [ ] B2B: collect VAT IDs at checkout, reverse charge, invoices with both parties' details
- [ ] Stripe: statement descriptor recognisable, branding set, customer portal configured (cancel, switch plan, update card, invoices), live webhook endpoint with the right events, Radar on, payout account checked
- [ ] Google shows the favicon (≥48px, square, crawlable) and the right site name (WebSite `name` structured data)
- [ ] `/.well-known/security.txt` with a contact
- [ ] Dates, numbers and currencies formatted per locale; time zones right in emails and reports
- [ ] Storage buckets backed up too, not only the database
- [ ] Admins list and alert recipients are real people who'll see them

## Security and ops
- [ ] Security headers (CSP, HSTS, X-Content-Type-Options, Referrer-Policy, frame-ancestors)
- [ ] CSP checked in a real browser on every page, the app included (securitypolicyviolation events): it finds run-time third-party fetches such as drei `preset=` HDRIs from raw.githack.com; self-host them
- [ ] Rate limits and bot guard on forms, auth and paid endpoints
- [ ] No secrets in the client bundle; env vars documented in `.env.example`
- [ ] `docs/GO-LIVE.md` for Fil: Vercel, env vars, Supabase (migrations, auth URLs, templates), Stripe (script, webhook events, live keys), domain/DNS, Google Search Console, Bing Webmaster Tools, IndexNow, email sender, admins, smoke test
