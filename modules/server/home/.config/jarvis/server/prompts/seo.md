SEO pass for {{TITLE}} ({{SITE}}), {{DATE}}.
Inputs Jarvis fetched for you in {{INPUT_DIR}}:
- gsc.json / gsc.md: Google Search Console, last 28 days vs the 28 before (clicks, impressions, CTR, position; top queries
  and pages, biggest movers). Missing if Search Console isn't set up for this site yet; then work from the live site only.
- robots.txt, sitemap.xml: as the live site serves them right now (may be missing).
- previous.md: what earlier SEO passes did (don't redo or undo them without a reason).

Goal: one or two concrete, safe improvements that should move search traffic, as a PR into {{BASE}}. Look at:
- technical: sitemap completeness and lastmod, robots rules, canonical URLs, hreflang for the languages the site has,
  404s/redirect chains, structured data (JSON-LD) validity, Core Web Vitals problems you can see in the browser;
- on-page: titles and meta descriptions for the pages/queries with high impressions but low CTR, missing or duplicate
  H1s, alt text, internal links to pages ranking on page 2 (positions 8-20);
- content: only where the data shows demand (queries with impressions and no good page). Match the site's language and
  tone; never invent facts, prices, legal or medical claims.
Check every page you change in the browser (desktop and 390x844). Don't change the design or anything behind a login.
If there's nothing worth changing, change nothing and say why.
In your report, add a section "SEO MOVEMENT" with 3-5 bullets on what the Search Console numbers show.
