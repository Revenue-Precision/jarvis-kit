---
name: loop-seo
description: SEO checklist for a page or site change (titles, meta, canonical, hreflang, sitemaps, structured data, internal links, IndexNow, Core Web Vitals). Use when building or reviewing anything a search engine will see.
---

# SEO checklist

Check every page the job adds or changes, on the real rendered HTML (preview or local build), not the source alone.

**Titles and meta**
- [ ] One `<title>` per page, unique on the site, about 50–60 characters, the main search term first, the brand last.
- [ ] One meta description, unique, about 120–155 characters, says what the page gives and to whom.
- [ ] One `<h1>`, matching the page's intent. Headings in order.
- [ ] `lang` on `<html>` matches the page's language.

**Canonical and indexing**
- [ ] A self-referencing absolute `rel=canonical` (https, final host, no tracking parameters).
- [ ] No `noindex` on pages meant to rank; `noindex` on thin, test, preview and duplicate pages.
- [ ] `robots.txt` doesn't block the page, its CSS/JS or the sitemap; it names the sitemap.
- [ ] Previews and staging are not indexable.

**Languages (hreflang)**
- [ ] Every language version lists all the others and itself, with correct codes (`fr-FR`, `de-DE`, `x-default`).
- [ ] Links are two-way and point at canonical URLs.

**Sitemaps**
- [ ] New pages are in the sitemap, removed pages are out, `lastmod` is real.
- [ ] The sitemap is generated from files in the repo, never from a database at build time.

**Structured data**
- [ ] JSON-LD fits the page (`Organization`, `Product`, `FAQPage`, `BreadcrumbList`…), matches visible content, and parses.
- [ ] No claims in markup that the page doesn't show (prices, ratings).

**Links**
- [ ] The new page is linked from at least one relevant indexed page, with descriptive anchor text.
- [ ] No broken internal links; redirects are single 301s.

**IndexNow**
- [ ] Added, changed or removed URLs are queued for IndexNow (key file in place) after release, not on previews.

**Core Web Vitals (mobile)**
- [ ] LCP under 2.5 s, INP under 200 ms, CLS under 0.1 (lab run on the preview, PageSpeed or Lighthouse saved to evidence).
- [ ] Images sized, modern format, the LCP image not lazy-loaded; fonts don't shift layout.

**Evidence:** the fetched `<head>` (`evidence/seo-head-<page>.txt`), sitemap and robots fetches, the structured-data parse, the CWV run.
