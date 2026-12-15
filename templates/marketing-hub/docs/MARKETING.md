# [FILL: Product]: marketing

Written [FILL: date] from the code and the live site. The first document in Admin → Marketing → Kit, and the brand
context the Studio's prompts are built from (marketing.config.ts → brand). Every claim anywhere in docs/marketing is
checked against this file and the code.

## 1. What it is (one paragraph)

[FILL: what the product does, for whom, in plain words. No "AI-powered" for the whole product.]

## 2. Audiences

| Audience | What they need | Where they are | Language |
|---|---|---|---|
| [FILL] | [FILL] | [FILL] | [FILL] |

## 3. Proof points (each checked in the code)

- [FILL: a fact, and the file that proves it]

## 4. Claims we may make

- [FILL]

## 5. Claims we must never make

- No invented numbers (users, customers, ratings, savings).
- No competitor named in an ad.
- [FILL: the product's own limits, e.g. "results are indicative"]

## 6. Words and tone

[FILL: the words we use and avoid, per language.]

## 7. Links and tracking

Every link carries `utm_source=<channel>&utm_medium=<social|directory|email|cpc|referral>&utm_campaign=<id>`:
post id for posts, `dir-<slug>` for listings, `out-<audience>-<yyyy-mm>` for outreach batches, `ads-<group>` for
ads, `utm_source=share` for links on what users export. Results (Admin → Marketing → Results) reads them from the
app's own events. No cookies, no ad pixels.
