# Run report: French pricing page for Acme Plots

*(A made-up run, to show the format. The product, people, links and numbers are invented.)*

<!-- summary:start -->
**Job:** J-2026-12-07-03 · Kim, in chat · Acme Plots (FR) · 7 Dec 2026
**Result:** Delivered to dev · [PR #212](https://github.com/example/acme-plots/pull/212) · rounds: 2 (one blocker fixed)

**What changed for the user**
- French visitors get a pricing page at `/fr/tarifs`: one report at 19 €, what's in it, and a "Commander le rapport" button straight to checkout.
- The French checkout now shows the price with VAT and the 14-day withdrawal waiver before payment.
- The page is in the French sitemap, linked from the home page and the footer.

**Acceptance criteria**
| # | Criterion | Met? | Evidence |
|---|---|---|---|
| 1 | `/fr/tarifs` shows the price with VAT and what's included, at 390 wide | yes | [screens/checker-tarifs-390.png](screens/checker-tarifs-390.png) |
| 2 | The button reaches checkout with the same price | yes | [screens/qa-checkout-390.png](screens/qa-checkout-390.png), [CHECK.md](CHECK.md) row 2 |
| 3 | A test-mode purchase unlocks the report | yes | [evidence/checker-purchase.txt](evidence/checker-purchase.txt) |
| 4 | Title, description, canonical, hreflang fr/de/x-default, in sitemap | yes | [SEO.md](SEO.md), [evidence/seo-head-tarifs.txt](evidence/seo-head-tarifs.txt) |
| 5 | Typecheck, lint, tests and build pass | yes | [evidence/checker-tests.txt](evidence/checker-tests.txt) |

**Needs a person**
- **Kim:** approve the withdrawal-waiver wording (legal flagged it as a decision; recommendation: keep the wording the German page already uses, translated). Answer in For you.
- **Robin:** release when ready (dev → main).

**Problems on the way**
- Round 1 was blocked by copy: "rapport officiel" implies government endorsement. Fixed in round 2 ("rapport basé sur les données officielles").
- The preview took 22 minutes to build; the checker used a local build for round 1 and the preview for round 2.

**Spend:** about 1.8M tokens across 10 steps on the subscription (builder 43%, reviewer 15%). No paid AI calls; none planned.
<!-- summary:end -->

## 1. Planner (plan): spec with 5 criteria, 1 part, 3 specialists
- **Started / ended:** 09:02 → 09:09 (7 min)
- **Input:** JOB.md (Kim's request in chat), repo at `dev` 4e1c9a0, the German pricing page
- **What I did:** Wrote SPEC.md. One part (page + checkout text). Specialists: seo, copy, legal (QA covers the screens). Size M, no paid AI.
- **Evidence:** SPEC.md; based on `app/de/preise/page.tsx` and `lib/checkout/summary.tsx:18`
- **Verdict:** PASS
- **Problems:** None. One question for Kim (price 19 € or 24 €), answered "19 €" before the build.
- **Tokens / cost:** 88k in / 6k out, subscription

## 2. Builder (build): French pricing page and checkout text
- **Started / ended:** 09:15 → 09:58 (43 min)
- **Input:** SPEC.md part 1, branch `jarvis/fr-tarifs`
- **What I did:** Added `app/fr/tarifs/page.tsx`, French checkout strings, sitemap and hreflang entries, a route test and a journey test step. Used the copy and SEO checklists.
- **Evidence:** BUILD.md, [evidence/builder-checks.txt](evidence/builder-checks.txt), commit 7b20f13
- **Verdict:** PASS (checks green)
- **Problems:** None.
- **Tokens / cost:** 640k in / 31k out, subscription

## 3. SEO (review): all items pass on the local build
- **Started / ended:** 10:01 → 10:09 (8 min)
- **Input:** SPEC.md, BUILD.md, local build at 7b20f13
- **What I did:** Fetched the rendered head of `/fr/tarifs`, the sitemap and robots; checked hreflang both ways with `/de/preise`.
- **Evidence:** [evidence/seo-head-tarifs.txt](evidence/seo-head-tarifs.txt), SEO.md
- **Verdict:** PASS WITH NOTES
- **Problems:** Note: LCP 2.3 s on mobile, close to the limit; the hero image could be smaller.
- **Tokens / cost:** 95k in / 5k out, subscription

## 4. Copy (review): one false claim
- **Started / ended:** 10:01 → 10:11 (10 min)
- **Input:** BUILD.md, `messages/fr.json`, screens from the checker
- **What I did:** Read every new French string, the meta tags and the checkout text.
- **Evidence:** `messages/fr.json:212` "Votre rapport officiel en 2 minutes"
- **Verdict:** BLOCK
- **Problems:** "rapport officiel" implies government endorsement. Replace with "Votre rapport basé sur les données officielles, en 2 minutes".
- **Tokens / cost:** 71k in / 4k out, subscription

## 5. Legal (review): one decision for a person
- **Started / ended:** 10:01 → 10:13 (12 min)
- **Input:** SPEC.md, BUILD.md, the French checkout at 7b20f13, the German page's waiver text
- **What I did:** Checked the price display, seller identity, pay button and the withdrawal waiver before payment against French consumer rules.
- **Evidence:** LEGAL.md, `messages/fr.json:240-246`, the rule's source on the regulator's site (linked in LEGAL.md)
- **Verdict:** ASK A PERSON
- **Problems:** The waiver wording is a legal call for Kim; recommendation: translate the German page's approved wording. Price, seller and button pass.
- **Tokens / cost:** 110k in / 6k out, subscription

## 6. Builder (build, round 2): copy fix
- **Started / ended:** 10:20 → 10:26 (6 min)
- **Input:** COPY.md blocker
- **What I did:** Replaced the line; checked no other "officiel" claims remain.
- **Evidence:** commit c31d0e8, [evidence/builder-checks-r2.txt](evidence/builder-checks-r2.txt)
- **Verdict:** PASS (checks green)
- **Problems:** None.
- **Tokens / cost:** 120k in / 3k out, subscription

## 7. Checker (check): 5 of 5 criteria met on c31d0e8
- **Started / ended:** 10:50 → 11:08 (18 min)
- **Input:** SPEC.md, preview at c31d0e8
- **What I did:** Ran the checks, loaded the pages at 390 and 1280, made a test-mode purchase, saved headers.
- **Evidence:** CHECK.md, [evidence/checker-tests.txt](evidence/checker-tests.txt), [evidence/checker-purchase.txt](evidence/checker-purchase.txt), [screens/checker-tarifs-390.png](screens/checker-tarifs-390.png)
- **Verdict:** PASS
- **Problems:** None.
- **Tokens / cost:** 150k in / 9k out, subscription

## 8. Reviewer (review): pass with one decision for a person
- **Started / ended:** 11:10 → 11:19 (9 min)
- **Input:** all files in the run, `evidence/diff.patch` at c31d0e8
- **What I did:** Checked each criterion against its evidence, the diff against BUILD.md, the specialist blockers.
- **Evidence:** REVIEW.md
- **Verdict:** PASS WITH NOTES
- **Problems:** The waiver wording is a legal decision (see LEGAL.md); it doesn't block the merge into dev.
- **Tokens / cost:** 260k in / 8k out, subscription

## 9. QA (as a customer): a customer finishes in under 2 minutes
- **Started / ended:** 11:20 → 11:31 (11 min)
- **Input:** preview at c31d0e8, phone 390×844
- **What I did:** Came in from the home page, read the pricing page, bought with a test card, opened the report.
- **Evidence:** QA.md, [screens/qa-checkout-390.png](screens/qa-checkout-390.png)
- **Verdict:** PASS WITH NOTES
- **Problems:** Polish: the "TVA incluse" line is small and grey under the price.
- **Tokens / cost:** 180k in / 7k out, subscription

## 10. Reporter (report): summary written
- **Started / ended:** 11:40 → 11:43 (3 min)
- **Input:** this file, JOB.md, SPEC.md, REVIEW.md, QA.md, PR #212
- **What I did:** Wrote the summary above and the message to Kim.
- **Evidence:** the links in the summary (all present in the run folder)
- **Verdict:** PASS
- **Problems:** None.
- **Tokens / cost:** 45k in / 2k out, subscription
