---
name: loop-data
description: Data checklist (sources and licences, coverage, correctness against golden points, freshness, no invented values). Use when building or reviewing anything that shows, imports or computes data for customers.
---

# Data checklist

**Sources**
- [ ] Every dataset used has a source, a licence that allows this use, and an as-of date, recorded in the repo's data sources file.
- [ ] Unknown licence: don't ship it; ask a person.
- [ ] The page or report shows the source and the date where the customer relies on it.

**Coverage**
- [ ] Which areas, years or cases are covered, and which aren't, is known and written down.
- [ ] Outside coverage, the product says so plainly instead of showing nothing or something wrong.

**Correctness**
- [ ] Golden tests: a fixed set of points with known answers, recorded once from the live source, pass.
- [ ] Spot-check at least five real cases end to end (input → value shown), including an edge (a border, a missing value, an odd format).
- [ ] Units, projections, encodings and number formats are right.

**Freshness and serving**
- [ ] Captured once and served from our own storage; live calls are cached with a fallback.
- [ ] Builds read files in the repo or a committed manifest, never a database or storage bucket.

**Honesty**
- [ ] No value is invented, interpolated or estimated without saying so on screen.
- [ ] Missing data reads "we don't know" with the next step.

**Load**
- [ ] Imports and backfills are throttled, run off-peak and have a cap; high-volume tables have retention.

**Evidence:** the golden test output, the spot-check table (input, expected, shown, source) in `evidence/data-spotcheck.md`, the licence line.
