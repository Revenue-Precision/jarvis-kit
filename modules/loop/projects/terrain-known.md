# Known issues: Terrain (accepted by a person; QA and the checker list matches as "Known, not counted")

Key `<page>/<width>/<kind>` · reason · who accepted · when (ISO). Notes marked "not useful" go at the end, with the
date; they aren't repeated for 90 days.

| Key | Reason | Who | When |
|---|---|---|---|
| `*/*/pdm-parity` | `npm run pdm:parity` not clean on main and on branches before `loop/fr-parity-1-sync` (PDM #216/#217 merged but not listed). Clean from fr-1 on: a NOT CLEAN there is news, not known | dispatcher, from dry run 1; narrowed after fr-1 | 2026-12-08T16:50:00+00:00 |
| `*/*/stripe-test-purchase` | No Stripe test keys on this machine; the test-mode purchase is a person's step on a preview | Alex (house rule) | 2026-12-08T08:00:00+00:00 |
| `*/*/api-feedback-500-local` | `POST /api/feedback` answers 500 on a local build: no database key (`app/api/feedback/route.ts:17`). Stub it with a 200 `{"ok":true}` file; the write itself is a person's check on a preview | dispatcher, from loop-run-2 | 2026-12-08T14:25:09+00:00 |
| `*/*/build-font-fetch` | `next/font/google` fetches fonts at build time; with a flaky network a build fails ("Failed to fetch font"). Retry once with nothing changed; a second failure is real. Log both tries | dispatcher, from fr-1 and fr-2 (one failure each, both passed on retry) | 2026-12-08T17:08:00+00:00 |

## Not useful
(none yet)
