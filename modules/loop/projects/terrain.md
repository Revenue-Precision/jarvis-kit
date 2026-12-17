# Project profile: Terrain (land-baseplate), for agent-loop roles

What every role needs to know to work on Terrain without rediscovering it. Facts for 8 Dec 2026.
`$LOOP` is `~/.claude/loop-bin` (the kit's `modules/loop/bin`).

## Repo and delivery
- Checkout: `~/Work/land-baseplate`. One checkout, no worktrees or clones.
- No GitHub remote yet (`pdm-upstream` is PDM, push disabled). Delivery = local commits on the job branch.
  Job branches start from the previous job's branch; never commit to `main`.
- Countries: `countries/pt` (Portugal, live as PDM) and `countries/fr` (France, consultezleplu.fr, not live).
  The country is picked at build time: `TERRAIN_COUNTRY=fr` (default pt).

Country-only paths for land-baseplate: countries/fr/, countries/pt/, supabase/fr/, *.fr.test.ts, *.fr.test.tsx
(`loop-run shared RUN` lists diff files outside these. "none": the other country's build and "Portugal unchanged"
are skipped. Any shared file: run them. App routes under `app/` count as shared: Portugal compiles them too.)

## The gate (run all of it; a step not run is "not met")
- `npx tsc --noEmit`
- `npx vitest run` (no TERRAIN_COUNTRY in the env; no network; model calls are mocked)
- A builder part that skips the full suite runs `npx vitest related --run $(git diff --name-only <base>...HEAD)`:
  job B-1's parts ran only their own test files and missed 4 failures elsewhere (country-shape test, journey mocks).
- `npx eslint <changed files>`
- `TERRAIN_COUNTRY=fr npm run build` and, when shared code changed, `npm run build` (Portugal). One at a time;
  `rm -rf .next` after each. A build takes several minutes and a lot of memory.
- `npm run pdm:parity`: CLEAN from `loop/fr-parity-1-sync` (8c3cdef) on; every file kept different is on
  `scripts/pdm-parity-divergence.txt` with a reason. A job that makes it NOT CLEAN lists each new file there or
  explains it. (Main and branches before fr-1 are not clean: PDM #216/#217 were merged but not listed.)
- Evidence names for the gate, so specs and checkpoints can link them: `<role>-tsc.txt`, `<role>-vitest.txt`,
  `<role>-eslint.txt`, `<role>-build-fr.txt`, `<role>-build-pt.txt`, `<role>-parity.txt`, `<role>-pt-unchanged.txt`
  (round 2: `<role>-r2-…`). Put the country in the command (`loop-run cmd … -- env TERRAIN_COUNTRY=fr npm run build`)
  so the header shows which build it was.

## Running France locally
- `loop-run cmd` and `loop-baseline` set `NEXT_TELEMETRY_DISABLED=1`; a build run any other way sets it too.
- Build: `TERRAIN_COUNTRY=fr NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:9 NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=loop-dummy npm run build`
  (dummy Supabase so the server's auth lookup fails fast without a network; no real keys exist on this machine).
- A local France server calls IGN's free public APIs (`apicarto.ign.fr`, `data.geopf.fr`) to find a zone, before any
  gate, as production does. That is allowed: free, keyless, not AI. Briefs say "no paid or model calls", not "no
  network"; the guard log lists every host, and checkers name the hosts they saw.
- Start with the model guard and a test cookie secret:
  `UNLOCK_COOKIE_SECRET=loop-test-secret NODE_OPTIONS="--require $LOOP/no-model-guard.cjs" LOOP_GUARD_LOG=RUN/evidence/<role>-outbound.jsonl TERRAIN_COUNTRY=fr npx next start -p 3111`
  Start it as a background command (Bash run_in_background), and stop it when done.
- An owned zone without Stripe or Supabase: a signed device cookie `pdm_unlocks`:
  `node -e 'const c=require("crypto");const b=Buffer.from(JSON.stringify({k:[process.argv[1]]})).toString("base64url");console.log(b+"."+c.createHmac("sha256","loop-test-secret").update(b).digest("base64url"))' '<purchase key>'`
  then `loop-shot.mjs --cookie pdm_unlocks=<value>`. The Salaise seed zone key is
  `DU_38468|U|uxs|0cde918ad7e9134f3006ab14a8df6044` (point 45.339777, 4.807355): its reading comes from the seed,
  so no model is needed.
- States that need the model (en cours, différée, erreur): stub `/api/lecture` with `loop-shot.mjs --stub`.
- `--read-only` on a local build: the report page itself POSTs to `/api/lecture` and `/api/feedback`. Add
  `--allow-write /api/lecture --allow-write /api/feedback`, or the reading never loads (QA in the small job lost a run to this).
- Pages: `/`, `/carte`, `/rapport?lat=…&lon=…` (`lon`, not `lng`: with `lng` it says « Ce lien ne désigne pas de lieu »), `/rapport/exemple`, `/commune/<nom>-<insee>`, `/guide/…`,
  `/solutions/…`, `/professionnels`, `/cgv`, `/confidentialite`, `/mentions-legales`, `/retractation`, `/sitemap.xml`,
  `/robots.txt`, `/llms.txt`. Admin: `/admin` (English, needs a signed-in admin: not reachable locally; use tests).

## Things you can't do here (say so, don't work around)
- A Stripe test-mode purchase: no test keys on this machine. Use the journey test and the device cookie.
- Any database: France's migrations (`supabase/fr/migrations`) are not applied anywhere. Write SQL; never apply.
- A paid model call: none, ever, before a customer pays. The guard log must show no `"bad":true` line.

## "Portugal unchanged" check
- Baseline: `loop-baseline ~/Work/land-baseplate <base> -- sh -c 'npm run build > RUN/evidence/<role>-build-pt-base.txt 2>&1; python3 $LOOP/next-normalise.py .next/server/app /tmp/pt-base RUN/evidence/<role>-pt-base-manifest.txt; rm -rf .next'`
- Then the same on the job branch into `/tmp/pt-head`, and `diff -r /tmp/pt-base /tmp/pt-head > RUN/evidence/<role>-pt-unchanged.txt`.
  Explain every difference (France-only pages that 404 on Portugal, build offsets), or it's not met.
  Measured 2026-12-08: two Portugal builds of one commit give identical `.next/server/app/**/*.js` (0 of 294 differ),
  and only `.meta` files differ by the `postponed` length prefix. A differing route entry (a ~500-byte wrapper) means
  a shared chunk it loads changed, e.g. France code that the country registries bundle into every build. Name the
  shared file in the diff that explains it.

## Design
- `CLAUDE.md` asks for the rp-design quick path (`rp-ui-change`) for anything users see. If the plugin isn't
  installed, follow its steps by hand (real content in every state, 2–3 references, two rounds of screenshots, a
  screen sheet) and say so. `docs/design/decisions.md` doesn't exist yet.

## People
- The CTO asks for the work. The product owner releases and owns Vercel, Stripe and the database. A French speaker on the team reads the French.
- House rule (8 Dec): legal findings never block a job; they go to the next job's list.
