---
name: loop-design
description: Design direction and taste bar for any screen or app (references from best-in-class products, a written direction, premium macOS-level finish, settings and dark mode, real chart and component libraries). Use when planning, building or reviewing anything a user sees.
---

# Design direction and taste

The bar (Alex, 9 Dec 2026): premium, macOS-level quality, top-tier apps. "Fine" is a fail. The finances v1
dashboard was correct, accessible and responsive, and still "chunky, bland, vibecodey, very AI 2025": nobody
decided what great looked like before building.

## 1. Before building: references and a direction (planner, or a design part before the first build part)
- Study 3 best-in-class products in the same space (for finance: ClearScore, Monzo, Copilot Money, Apple Wallet;
  ask the request for named favourites first and always include them). Use their public sites, app-store
  screenshots and design write-ups. For each: what makes it feel premium (hierarchy, type, colour, density,
  motion, charts, empty states), in specific, checkable words, with the URL.
- Write `RUN/DESIGN.md` (part of the spec, built against, reviewed against):
  - **Feel** in one line (e.g. "calm, confident, like Apple Wallet with ClearScore's friendly scores").
  - **Layout:** the first screen, what the eye lands on first, second, third; density; what is NOT on it.
  - **Type:** font (a real one: Inter, Geist, SF-like system stack), the scale (sizes and weights for display,
    title, body, caption), tabular numbers for money.
  - **Colour:** neutrals, one accent, semantic colours (up, down, warning) in light AND dark; no default
    shadcn grey-on-grey; no gradient blobs or decorative glows.
  - **Components:** shadcn base, plus a real chart library (shadcn charts / Recharts, or visx) with proper
    tooltips, crosshair and keyboard support. Never hand-drawn SVG charts. Icons from one set.
  - **Motion:** small, purposeful (number tick-ups, chart draw-in, sheet transitions), respects reduced motion.
  - **Product thinking:** the views a real user expects (for money: week, month, year; trends; "where did it go";
    what changed since last time) and the one insight each screen gives. Add them to the criteria, don't leave
    them as ideas.
  - **Settings page and a dark-mode switch (light / dark / system)** in every app. Settings hold the app's
    preferences (currency, start of month or week, AI provider, data export).
- No request is too small for this: a small app gets a short DESIGN.md, not none.

## 2. While building (builder)
- Build to DESIGN.md. Where it is silent, copy what the best reference does, not the framework default.
- Real data shapes: seed believable demo data so screens are judged full, not empty; plus the empty states.
- Polish is part of the part: hover and focus states, tooltips, loading skeletons, number formatting, alignment
  on a grid, consistent radii and spacing.

## 3. Taste review (ui-ux, after the defect checklist)
Judge the screenshots side by side with the references' screenshots and DESIGN.md. Score each 1-5, with the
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
Any score under 4 is a BLOCK with the smallest change that lifts it (file, what to change, which reference to
copy). "Looks generic / AI template" is a valid blocker when the scores back it.
