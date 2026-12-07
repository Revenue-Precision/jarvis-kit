---
name: loop-ux
description: UI/UX checklist (mobile, contrast, empty, loading and error states, flow, accessibility). Use when building or reviewing any screen or user flow.
---

# UI/UX checklist

Look at the real app (preview or local build), at 390×844 (phone) first, then 1280 wide. Screenshot each state you judge.

**Mobile**
- [ ] Nothing overflows sideways; no text under 16 px in inputs (no zoom on focus).
- [ ] Tap targets at least 44×44 px, not crowded; the main action reachable with a thumb.
- [ ] Sticky bars don't cover content or the keyboard.

**Contrast and readability**
- [ ] Text contrast at least 4.5:1 (3:1 for large text and icons), in light and dark if both exist.
- [ ] Line length and spacing comfortable; no grey-on-grey.

**States**
- [ ] Empty: says what goes here and how to start.
- [ ] Loading: a skeleton or spinner within 300 ms, no layout jump when content lands.
- [ ] Error: plain words, what happened, what to do next; the user's input is kept.
- [ ] Success: confirms what happened and what comes next.
- [ ] Slow network and no network behave.

**Flow**
- [ ] The path from landing to the goal is the shortest it can be; no dead ends; back works.
- [ ] One primary action per screen, visibly primary.
- [ ] Forms: labels (not only placeholders), the right keyboard type, errors next to the field.

**Accessibility**
- [ ] Every control reachable and usable by keyboard, with a visible focus.
- [ ] Images have alt text; icon buttons have labels; headings in order.
- [ ] Respects reduced motion.

**Consistency**
- [ ] Uses the product's existing components, colours and spacing; no one-off styles.

**Evidence:** `screens/<role>-<page>-<state>-<width>.png` for every state judged, plus file:line for each fix.
