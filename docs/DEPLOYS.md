# Deploys to Vercel (Revenue Precision)

## Why this exists

Fil owns the `revenue-precision` Vercel Pro team. Pro charges $20/month for each member who can deploy, so Fil kept
the only deploying seat and moved everyone else (Alex, Sam, Carolina, Tomás) to **Viewer**, which is free. Since then
every Git push by anyone but Fil, including the Jarvis agents' pushes made as Alex, shows on Vercel as:

> Blocked: the commit author doesn't have permission to create deployments for this project

Merging on GitHub still works. Production just doesn't update.

**The fix:** a **deploy hook** for each project. A deploy hook is a secret URL that Fil, as the owner, creates on
the project. A POST to it makes Vercel build and deploy that project's production branch. No commit author is
involved, so nothing is blocked. A small GitHub Action in each repo POSTs to the hook whenever something is merged
into the production branch. Vercel still does the build, as before. Nothing runs on our own machines.

```
merge into main ──► GitHub Action (main only) ──POST──► Vercel deploy hook ──► build + production deploy
```

## Why an Action and not a plain GitHub webhook

A GitHub repo webhook can't filter by branch. It fires on a push to **any** branch. The deploy hook ignores what it's
sent and always builds its own branch, so each agent push to a `jarvis/*` branch would rebuild production for nothing.
Agents push many branches, and each rebuild costs build minutes. The Action runs **only on pushes to the production
branch**. It's one `curl` and takes seconds, on `main`/`master` only, in line with the "Actions only on main" rule.
`jarvis-deploy setup --webhook` still exists for anyone who prefers the plain webhook despite this.

## Vercel's own Git builds: leave them on

A **Blocked** deployment never starts a build, so it costs nothing. Leave the Git integration as it is:

- Fil's own pushes keep deploying the normal way.
- Don't set Ignored Build Step to "Don't build anything". It can also cancel the builds the deploy hook starts.
- The "Blocked" lines are only noise. If we want them gone later, a repo can add `"git": {"deploymentEnabled": false}`
  to its `vercel.json` (Vercel then makes no deployment from Git pushes). Do that only after the emily-assistant
  test below shows that deploy hooks still build with it.

## The projects

These are the active projects, as of 20 Nov 2026, from `vercel project ls --scope revenue-precision` and each
project's Git link. Check any project with `jarvis-deploy info <project> --team revenue-precision`.

| Vercel project | GitHub repo | Production branch | Root directory |
|---|---|---|---|
| emily-assistant | Revenue-Precision/emily | `main` | (repo root) |
| consultaelpgou | Revenue-Precision/consultaelpgou | `main` | (repo root) |
| real-estate-explorer | Revenue-Precision/real-estate-explorer | `master` | (repo root) |
| rp-builder | Revenue-Precision/rp-builder | `master` | (repo root) |
| call-emily | Revenue-Precision/call-emily | `main` | (repo root) |
| amparo | Revenue-Precision/amparo | `main` | (repo root) |
| rp-doc-flow | Revenue-Precision/rp-doc-flow | `master` | (repo root) |
| torrestir-sales-assistant | Revenue-Precision/torrestir-sales-assistant | `main` | (repo root) |
| project-atillia | Revenue-Precision/project-atillia | `main` | `project-atillia-website/` |
| rp-client-hub | Revenue-Precision/rp-client-hub | `main` | (repo root) |
| rp-contratos-na-hora | Revenue-Precision/rp-contratos-na-hora | `main` | (repo root) |
| citius-express | Revenue-Precision/citius-express | `main` | (repo root) |
| tupuca-apoio | Revenue-Precision/tupuca-apoio | `main` | (repo root) |
| rp-interpreter | Revenue-Precision/rp-interpreter | `main` | (repo root) |
| consult-the-germany | Revenue-Precision/consult-the-germany | `main` | (repo root) |
| alta-portugal | Revenue-Precision/alta-portugal | `master` | (repo root) |
| aromas4u | Revenue-Precision/a4u | `main` | (repo root) |
| leite-do-campo-milk-management-app | Revenue-Precision/leite-do-campo-milk-tracking-app | `main` | `manager/` |
| leite-do-campo-driver-app | Revenue-Precision/leite-do-campo-milk-tracking-app | `main` | `driver/` |
| argus-marketing | Revenue-Precision/Argus-marketing | `main` | (repo root) |

A deploy hook builds with the project's own settings, so the root directory needs nothing extra. The two Leite do
Campo projects share one repo: each gets its own hook, secret and workflow file.

## What Fil does, once

Creating the hooks needs the Vercel owner. Storing them as repo secrets needs a GitHub org admin. Fil is both, and
the rest of us aren't on most repos (we're admin on 8 of the 19 repos). One command does both steps for every project.

**Option A: one command (recommended).** From a clone of jarvis-kit, logged in with `vercel login` and `gh auth login`:

```sh
J=~/Work/jarvis-kit/modules/work/home/.local/bin/jarvis-deploy
$J setup emily-assistant --team revenue-precision --dry-run   # shows what it would do; changes nothing
$J setup emily-assistant --team revenue-precision             # the test project first (see below)
```

For each project, it:

1. creates a deploy hook named `jarvis-main` for the production branch;
2. stores the hook's URL as the repo secret `VERCEL_DEPLOY_HOOK_<PROJECT>` (for example
   `VERCEL_DEPLOY_HOOK_EMILY_ASSISTANT`);
3. opens a PR that adds `.github/workflows/vercel-<project>.yml`.

The URL is never printed or written to disk. Once the test passes, run the same command for all the other projects:

```sh
$J setup consultaelpgou real-estate-explorer rp-builder call-emily amparo rp-doc-flow torrestir-sales-assistant \
  project-atillia rp-client-hub rp-contratos-na-hora citius-express tupuca-apoio rp-interpreter consult-the-germany \
  alta-portugal aromas4u leite-do-campo-milk-management-app leite-do-campo-driver-app argus-marketing --team revenue-precision
```

**Option B: by hand, per project.**

1. Vercel → the project → **Settings → Git → Deploy Hooks**. Name it `jarvis-main`, set the branch to the production
   branch from the table, click **Create Hook** and copy the URL.
2. GitHub → the repo → **Settings → Secrets and variables → Actions → New repository secret**. Name it
   `VERCEL_DEPLOY_HOOK_<PROJECT>`, in capitals with `-` as `_` (for example `VERCEL_DEPLOY_HOOK_REAL_ESTATE_EXPLORER`),
   paste the URL as the value and click **Add secret**.

   You can also collect the URLs in a file, one `project url` per line, and run `$J setup <projects> --hooks
   that-file`. Delete the file afterwards.
3. Merge the workflow PR. Anyone with push access can open these with `$J workflow <projects> --team revenue-precision`.

**Seats.** Keep only Fil's deploying seat. Everyone else stays Viewer.

The workflow PRs are harmless before the secret exists: the job prints "no secret yet" and stops. They can be merged
in any order.

## What everyone else does

Nothing. Merge into `main` (or `master`) as usual, and production deploys a minute later. Watch it in Vercel →
Deployments, or with `vercel ls <project> --scope revenue-precision`. A deploy made by a hook shows as "Deploy Hook".

## Testing on one project first: emily-assistant

1. Fil runs `$J setup emily-assistant --team revenue-precision`.
2. Someone merges the workflow PR in Revenue-Precision/emily into `main`. That merge is itself a push to `main`, so
   it's the first test.
3. In GitHub → emily → Actions, "Vercel deploy (emily-assistant)" should say "Vercel production deploy of
   emily-assistant started."
4. In Vercel → emily-assistant → Deployments, a production deployment from the hook should be **Building**, then
   **Ready**, not **Blocked**.
5. Push a `jarvis/*` branch. No workflow should run and production shouldn't rebuild.

If step 4 shows **Ready**, roll it out to the other projects. If it shows **Blocked**, Vercel applies the
commit-author check to hook deploys as well. Use the fallback below.

## Fallback: one token, deployed by whoever merges

Use this only if hook deploys are blocked too.

1. Fil creates one Vercel token for the team (Vercel → Account Settings → Tokens, scope `revenue-precision`). It lands
   as `JARVIS_VERCEL_TOKEN=` in `~/.config/jarvis/secrets.env` (mode 600) on the laptop that merges. Today that's
   Alex's, where Jarvis merges most PRs. The token is never committed, never printed, and never passed on a command
   line.
2. After a merge, run:

   ```sh
   jarvis-deploy deploy emily-assistant --team revenue-precision   # --dry-run to see what it would do
   ```

   It does a fresh shallow checkout of the production branch and removes `.git`, so Vercel sees no commit author
   (the commit is kept as the deployment meta `jarvisCommit`). It then links the project and runs
   `vercel deploy --prod` as the token's owner. Vercel builds it and the command prints the URL. Every deploy is
   written to the Jarvis audit log.

## Cost

Builds run on Vercel, the same as before the downgrade: one production build per merge into the production branch.
Blocked pushes and previews cost nothing. Expect the $20 base with its $20 usage credit plus whatever the production
builds use (Vercel charges $0.0035 per build CPU-minute). Viewer seats are free.

## Rollback

- `vercel rollback <project> --scope revenue-precision` (or Vercel → Deployments → an older one → **Instant
  Rollback**) puts the previous production deployment back. This needs a seat that can deploy, so Fil does it, or
  the fallback token does: `VERCEL_TOKEN=… vercel rollback …`.
- Or revert the bad commit on `main`. The merge triggers the hook and production rebuilds without it.

## Message to Fil (paste-ready)

> Hi Fil, since the seat change every deploy by the rest of us is "Blocked" on Vercel. The fix keeps you as the only
> paid seat and needs three things from you, once:
>
> 1. **Deploy hooks + secrets.** In a jarvis-kit clone, with `vercel login` and `gh auth login` done, run
>    `modules/work/home/.local/bin/jarvis-deploy setup emily-assistant --team revenue-precision`. It creates a deploy
>    hook on the Vercel project and saves it as a GitHub secret. It never prints it. Clicks instead: docs/DEPLOYS.md,
>    "What Fil does, once".
> 2. **Let us test on emily-assistant.** We merge one PR into emily main and check it deploys. If it does, run the
>    same command for the other projects. The full list is in docs/DEPLOYS.md.
> 3. **Seats.** Keep only your seat. Leave Vercel's Git integration on. Blocked pushes don't build, so they cost
>    nothing.
>
> If hook deploys turn out to be blocked too: create one Vercel token for the team and send it to me privately.
> Thanks!
