---
name: loop-experiments
description: A/B test rules and the test-log format (one live test per funnel step, the log entry written before the start, a real 50/50 split in code, results read only on the planned end date). Use when proposing, building, starting, reading or rolling out any A/B test or measured change in any product.
---

# A/B tests and the test log

The point: we always know what caused what. Process and roles: `docs/sops/growth-loop.md`.

## The rules
1. **One live test per funnel step at a time** (landing, price page, checkout, emails, or the product's own steps in its growth config). Nothing else on that page changes while it runs: other cards for that page wait (`not_before` = the planned end).
2. **The log entry comes first.** The test is written in the repo's `docs/growth/test-log.md` in the same PR that builds the variant, before anyone sees it.
3. **One deciding metric**, and it's the step right after the change (map page → saw the price; price page → unlock click; checkout → paid; email → recovered sale per eligible person). Guard metrics (e.g. Search Console clicks on `/`, refunds, 👎 rate) can stop a test, never win it.
4. **A real 50/50 split in code**: a first-party cookie bucket per visitor (hash of a random id, stable across visits), the test defined as a constant in code (`lib/experiments.ts` or the product's equivalent), never an env flag or a paid flags add-on. The arm is stamped on every event row. Bots and crawlers always get the control (no cloaking). Email tests use a holdout: a fixed share of eligible people (e.g. 20%) get no email, picked by hash.
5. **Sample size up front.** Minimum per arm to see the expected move (two-proportion, 80% power, 5% two-sided). Rough guide: 8% → 11% needs ~1,400 per arm; 45% → 55% ~400 per arm. The planned end date is when that sample is reached at today's traffic, never earlier than 14 days (two full weeks).
6. **Read on the end date, not before.** No peeking to stop early for a "win". Stop early only for a guard metric breaking or a bug. Not enough sample on the date: extend once, with a new date in the log.
7. **First country, then replication.** Terrain: Portugal first; a winner rolls out country by country, each as its own log entry (same metric), so a win is confirmed, not assumed.
8. **Price and paywall rules are a person's call**: an agent can propose such a test (stage Idea); only a person approves it. No test ever charges different prices to different visitors without that approval, and none uses fake scarcity or timers.

## Test log format (`docs/growth/test-log.md` in each product repo)

The file starts with a one-line pointer to this skill, then one block per test, newest first:

```markdown
## T-PT-001 · Map page as the main page
- Status: planned | running | finished: won | finished: lost | finished: no difference | stopped (why)
- Step: landing · Country/lane: PT · Card: T26-xxx · PR: #nn
- Hypothesis: Opening on the map (with the landing text kept below it) gets more visitors to a price, because they start searching at once.
- Change: `/` renders the map; `/pdm` 308s to `/` keeping the query string. Control: today's landing page.
- Deciding metric: visitor-days → paywall_view, per arm (bots out). Baseline 14 Nov–14 Dec: 1,523 / 3,921 = 38.8%.
- Expected move: +5 points. Minimum sample: 1,500 visitor-days per arm. Split: 50/50 cookie `tl_ab`, bots → control.
- Guards: Search Console clicks on `/` per week (stop if −30% two weeks running); checkout → paid.
- Frozen meanwhile: the home page and the map page (no other changes).
- Start: <release date> · Planned end: <date> · Read on: <date>
- Result: <per arm: n, conversions, rate, difference, confidence> · Read by: <agent/person> on <date>
- Next: <rollout to ES as T-ES-001 / remove the variant / follow-up idea>
```

Ids: `T-<lane>-<nnn>` (`T-ALL-nnn` for a product without lanes).

## What each role does
- **Weekly growth review** (owner of the log): picks the next test per step from the config's `test_order` and the numbers; writes the card with the full entry in its spec.
- **Builder**: builds the variant and the split, adds the log entry (status planned → running when released), stamps the arm on events, adds an Experiments readout in admin if the product has none.
- **Reviewer/checker**: blocks a test PR whose log entry is missing a field, whose split isn't 50/50 in code, whose bots don't get the control, or that changes anything else on that page.
- **Measurement step**: reads it on the end date exactly as written, writes the result back (card readouts, a card to record it in the log), queues the rollout or the removal.

**Evidence:** the log entry diff, the split code and its test (distribution of 10,000 fake ids within 50 ± 1.5%, bots → control), an event row showing the arm.
