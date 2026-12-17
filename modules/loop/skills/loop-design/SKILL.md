---
name: loop-design
description: Design direction and taste bar for any screen or app (references from best-in-class products, a written direction, premium macOS-level finish, settings and dark mode, real chart and component libraries). Use when planning, building or reviewing anything a user sees.
---

# Design direction and taste

The bar (set 9 Dec 2026): premium, macOS-level quality, top-tier apps. "Fine" is a fail. The finances v1
dashboard was correct, accessible and responsive, and still "chunky, bland, vibecodey, very AI 2025": nobody
decided what great looked like before building.

## 0. The generic AI look (a fail on sight)
Finances v2 (9 Dec) followed every rule below and still looked "basic, plain, bland, AI-typical" to the owner, while
our own ui-ux agent scored it 4/5. Agents rate the default AI aesthetic as "clean". These tells mean generic; two
or more on a screen is a BLOCK, whatever else scores well:
- Inter (or the system stack) everywhere, one weight jump, no display face with character.
- One teal/emerald/indigo accent on white or slate; the "alabaster + obsidian" pair.
- Every surface the same white card: same radius (12-16px), hairline border, same padding, in a uniform grid.
- Lucide/Heroicons outline icons on every row and button; a sparkles icon for anything AI; emoji as icons.
- Left sidebar of icon + label rows, a KPI row or hero card, then a 2x2 of charts and a "recent activity" list.
- Default Recharts look: area fill fading to nothing, dotted grid, grey axis labels.
- Even spacing everywhere, so nothing has rhythm; no texture, depth, material or imagery.
- Pills and badges for every number ("+£768 vs Nov" in a tinted pill).

## 1. Before building: references and a direction (planner, or a design part before the first build part)
- Ask for (or use) the person's own taste references first: apps, sites, X/Dribbble posts they like.
- Study 3 best-in-class products in the same space (for finance: ClearScore, Monzo, Copilot Money, Apple Wallet;
  ask the request for named favourites first and always include them). Use their public sites, app-store
  screenshots and design write-ups. **Save real screenshots** of each to `RUN/refs/` (loop-shot or download);
  prose about a reference is not enough, the reviewer compares pixels. For each: what makes it feel premium (hierarchy, type, colour, density,
  motion, charts, empty states), in specific, checkable words, with the URL.
- Write `RUN/DESIGN.md` (part of the spec, built against, reviewed against):
  - **Signature:** the one or two distinctive ideas that make it unmistakably this app (a type pairing, a
    material, a layout break, a custom chart style, a colour story, illustration). Name which generic tells (§0)
    it avoids and how.
  - **Feel** in one line (e.g. "calm, confident, like Apple Wallet with ClearScore's friendly scores").
  - **Layout:** the first screen, what the eye lands on first, second, third; density; what is NOT on it.
  - **Type:** a characterful sans for display and figures (e.g. Bricolage Grotesque) plus a mono for labels
    and numbers; Inter or Geist only as a quiet UI face, never everywhere; serif is fine for the team
    (the kit's owner dislikes it, so not for their own apps). The scale (sizes and weights for display,
    title, body, caption), tabular numbers for money.
  - **Colour:** neutrals, one accent, semantic colours (up, down, warning) in light AND dark; no default
    shadcn grey-on-grey; no gradient blobs or decorative glows.
  - **Components:** shadcn base, plus a real chart library (shadcn charts / Recharts, or visx) with proper
    tooltips, crosshair and keyboard support. Never hand-drawn SVG charts. Icons: few and chosen; never a sparkles icon for AI, never emoji.
    Radii, padding and surfaces vary by role (hero, list, control), not one card style for everything.
  - **Motion:** small, purposeful (number tick-ups, chart draw-in, sheet transitions), respects reduced motion.
  - **Product thinking:** the views a real user expects (for money: week, month, year; trends; "where did it go";
    what changed since last time) and the one insight each screen gives. Add them to the criteria, don't leave
    them as ideas.
  - **Settings page and a dark-mode switch (light / dark / system)** in every app. Settings hold the app's
    preferences (currency, start of month or week, AI provider, data export).
- **Mock before building:** sketch the first screen as a static mock, screenshot it at 1440 and 390 (light and
  dark), and put it next to `RUN/refs/` honestly. If it could be mistaken for a template, change the direction
  before any app code. This step is what lifted the finances v3 builds.
- No request is too small for this: a small app gets a short DESIGN.md, not none.

## 1b. The owner's taste (finances, 9-10 Dec 2026)
- The bar in his words: **unique, modern, clean, premium, macOS-level; nothing standard.** A designer seeing it
  should ask who made it. Put these words in every brief that has a screen.
- **Research step (always):** a simple search on Dribbble and Behance for the product's space (e.g.
  dribbble.com/search/finance-app, behance.net/search/projects?search=finance+app); they block plain fetches, so
  screenshot them in the browser. Plus any component/inspiration links the owner adds to this list. Domain leaders
  as extra references where they fit (ClearScore for finance).
- **Component and inspiration links** (pull good components from these): _(owner to add)_
- **Worked examples:** the finances v3 builds (9-10 Dec), DESIGN.md + screenshots in `~/Work/briefs/finances-v3-*/`
  and `loop-run-9-finances-v3-opus-loop/` (the owner's laptop). All were good; the team and our own scoring rated the
  Gemini ("neon") build highest, the owner preferred "Margin" (`finances-v3-opus-direct`). What they share:
  - one huge statement or number per screen with a single instrument around it;
  - a custom chart language built from small repeated marks (ticks, hairlines, a needle, hatching), used
    for every chart; no default area fills, donuts or rounded bars; the axis is part of the design;
  - a colour story: a material, ink, and ONE signal colour with one meaning; dark mode is a colour, not grey;
  - few or no icons: typographic glyphs (↗ ↘ + × →); deltas written as words, not pills;
  - rhythm: tight clusters inside groups, big gaps between sections, the hero breaking the grid;
  - commit to the one idea everywhere, including empty and loading states.

## 2. While building (builder)
- Build to DESIGN.md. Where it is silent, copy what the best reference does, not the framework default.
- Real data shapes: seed believable demo data so screens are judged full, not empty; plus the empty states.
- Polish is part of the part: hover and focus states, tooltips, loading skeletons, number formatting, alignment
  on a grid, consistent radii and spacing.

## 3. Taste review (ui-ux, after the defect checklist)
First the §0 tells: list every one you can see, with the screenshot. Two or more is a BLOCK.
Then judge the screenshots side by side with the saved reference screenshots (`RUN/refs/`) and DESIGN.md.
**Calibration:** 5 = could sit in Apple's, Linear's or Copilot's own marketing; 4 = a designer would ask who
made it; 3 = clean, competent, generic (finances v2 was a 3, not a 4); 2 = the default shadcn/AI look (finances
v1); 1 = broken. Score 4 only if you can name what makes it distinctive. Score each 1-5, with the
reason in specific words and the screenshot:
- [ ] **First impression:** would someone who uses the reference apps call this premium? Or "a template"?
- [ ] **Hierarchy:** one clear focal point per screen; secondary info quieter; nothing shouting.
- [ ] **Typography:** follows the scale; numbers tabular and aligned; no more than 3 sizes on a card.
- [ ] **Colour:** restrained; accent used for meaning; dark mode designed, not inverted.
- [ ] **Charts:** library-built, readable, tooltips with exact values and dates, sensible axes.
- [ ] **Density and chunkiness:** no oversized cards, buttons or padding for their content; no wall of
      identical boxes.
- [ ] **Detail:** hover, focus, empty, loading, transitions all feel designed.
- [ ] **Product:** the views and insights in DESIGN.md exist and answer real questions.
Any score under 4 is a BLOCK, so is a Signature that isn't visible in the screenshots, with the smallest change that lifts it (file, what to change, which reference to
copy). "Looks generic / AI template" is a valid blocker when the scores back it.
