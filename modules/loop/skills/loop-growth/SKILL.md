---
name: loop-growth
description: Growth checklist (funnel, pricing clarity, calls to action, tracking events, measuring the change). Use when building or reviewing a landing page, pricing page, checkout or anything meant to convert.
---

# Growth checklist

**Funnel**
- [ ] Name the funnel steps this job touches (land → understand → try → pay → use) and the step it should improve.
- [ ] Each page has one clear next step toward paying; nothing pulls the user out of the funnel before it.
- [ ] The value is shown before the ask (what they get, an example, proof), and asking for an email or card comes as late as it can.

**Pricing clarity**
- [ ] The price, what's included, the currency, taxes and whether it's one-off or recurring are visible before checkout.
- [ ] The same price on the page, in checkout and on the receipt.
- [ ] Refunds, cancellation and the free part (if any) are stated in one sentence each.

**Calls to action**
- [ ] The main button says what happens and stands out; it's above the fold on a phone.
- [ ] Trust near the ask: who we are, secure payment, a real example, contact.

**Tracking**
- [ ] Each funnel step fires one named event (`view_pricing`, `start_checkout`, `purchase`), with the product and market, and no personal data.
- [ ] Events fire once (no double counting on re-render), and bots are filtered.
- [ ] Every event writer has a per-visitor cap.
- [ ] The events are listed in the PR so the analyst can find them.

**Measuring the change**
- [ ] The spec names the metric this job should move, its baseline and when to read it (e.g. day 7 and 14).
- [ ] The change can be told apart in the data (release date noted, or a variant flag that is a constant).
- [ ] An A/B test follows `loop-experiments` (one live test per step, the log entry in `docs/growth/test-log.md` before the start, a 50/50 split in code, bots get the control); the growth loop is `docs/sops/growth-loop.md`.

**Never**
- [ ] No dark patterns: no fake scarcity, fake timers, pre-ticked extras or hidden recurring charges.

**Evidence:** the funnel step screenshots, the events seen firing (network log saved to evidence), the price shown at each step.
