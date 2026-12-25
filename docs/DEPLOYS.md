# Deploys to Vercel (Revenue Precision)

## Why this exists

Fil owns the `revenue-precision` Vercel Pro team. Pro charges $20/month for each member who can deploy, so Fil kept
the only deploying seat and moved everyone else (Alex, Sam, Carolina, Tomás) to **Viewer**, which is free. Since then
every Git push by anyone but Fil, including the Jarvis agents' pushes made as Alex, shows on Vercel as:

> Blocked: the commit author doesn't have permission to create deployments for this project

Merging on GitHub still works. Production just doesn't update, because the commit Vercel builds is authored by
whoever merged.

## The primary path: Fil's Jarvis merges releases (`jarvis-release`)

Vercel checks the author of the commit it builds. For production, that commit is the one at the tip of `main`
(or `master`) after the merge. With GitHub's **"Create a merge commit"** method, that merge commit is authored by
**the person who merged**. So when Fil's Jarvis merges a release PR as Fil, the production commit is Fil's and
Vercel builds it. Nobody else needs a seat, and no GitHub Action is involved.

```
dev ──PR "Dev → main" (anyone)──► Fil's Jarvis: gh pr merge --merge (as Fil) ──► main ──► Vercel builds (author = Fil) ──► Ready
```

**Why `--merge` and never squash or rebase.** A squash merge creates a new commit whose author GitHub may set to the
PR's author rather than the person who merged (GitHub's docs don't say which; treat it as unsafe). A rebase merge rewrites the PR's own commits and keeps their original
authors (GitHub's docs: it "creates a modified commit, using the data and content of the original commit", and only the
committer changes). In both cases the commit Vercel builds would be ours, and it would be Blocked. Only a merge commit
carries the merger as author.

**Source.** GitHub docs, [About pull request merges](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/incorporating-changes-from-a-pull-request/about-pull-request-merges)
and [About merge methods on GitHub](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/about-merge-methods-on-github):
the default "Merge pull request" adds the branch's commits to the base "in a merge commit" (`--no-ff`); rebase merges
reuse "the data and content of the original commit". These pages don't spell out the merge commit's author field, so
we checked our own history on 21 Nov 2026. Every "Merge pull request" commit is authored by the GitHub user who
clicked merge, with GitHub as the committer. For example, rp-builder #474 and consultaelpgou #71 were opened by Fil
and merged by Alex, and both merge commits are authored by Alex. Vercel's side is in its docs,
[Troubleshoot a build](https://vercel.com/docs/deployments/troubleshoot-a-build): a build doesn't start when
"commits were made from a contributor that is not a team member".

**What the job does.** `jarvis-release` (work module) runs every 3 minutes on Fil's laptop, as Fil's `gh` login. It
is **off** until Fil runs `jarvis-release enable`. For every repo in `~/.config/jarvis/release.json` (pre-filled with
the project table below), it looks at open PRs into the production branch and merges one only if **all** of these hold:

- it isn't a draft, and its head is the repo's `dev` branch (the normal "Dev → main" release PR), or it has the
  `release` label (for a hotfix branch);
- its author is a collaborator on the repo, so it's someone on the team;
- GitHub says it's `MERGEABLE`, with no conflicts;
- it isn't labelled `hold`, `do-not-merge` or `wip`;
- the repo's `check` command passes, if one is set in release.json (optional; it runs in the clone at `path` itself, on
  the PR head, and the clone's branch and uncommitted work are put back afterwards; busy or dirty-and-unstashable → next round). No GitHub checks gate it, because Actions is broken on billing.

It merges with `gh pr merge --merge --match-head-commit <sha>`, so nothing pushed after it checked gets in. It never
squashes or rebases, never pushes to `main`, and never deletes the `dev` branch. It then watches Vercel for the
production deployment of the merge commit (`vercel ls <project> --meta githubCommitSha=<sha> --scope revenue-precision`,
with Fil's logged-in CLI), and reports:

- **Ready**: a notification ("Released emily-assistant").
- **Error**, **Blocked**, or no deployment after 45 minutes: an error notification and a comment on the PR. It never
- Opt-in: with `"retry_failed_deploys": true` in `~/.config/jarvis/release.json`, a production deploy that ends in
  **Error** is rebuilt once from the same commit (`vercel redeploy`) before anyone is told. Builds that fail on a download
  (Google Fonts, a package) usually pass the second time; a second Error is reported as above. Off by default.
  reverts.
- Opt-in: with `"release_scope": "org"` it also covers every other unarchived repo of the org (its default branch is
  the production branch; no Vercel watch for repos not in the list). `"release_skip"` names repos it must never merge
  (for example one whose main needs a second person's review).
- **Release PRs open by themselves** (`"open_release_prs"`, on by default; set false to stop): every 30 minutes a
  repo whose dev has commits the production branch lacks, and no open dev → production PR, gets one ("Release: dev to production"), which the next pass merges by the same rules.
  A `hold` label on it stops it. With `false`, a release starts with a person opening the PR.
- **Weekly releases** (opt-in): `"release_day": "Tue"` and `"release_hour": 9` in release.json, or the same in the rules of
  `better.json` when its `org` is this one, as the team's file has. Every repo then gets **one** dev → production PR a week from
  that hour on, listing the merged PRs and the database files in it, and it merges by the rules above. A dev PR that is
  already open is taken instead of a second one; one opened on another day waits for the day. If the machine was off, the
  release goes out when it is back, later the same week. Projects in `better.json` are covered even when they aren't in
  release.json, each into its own production branch. Paused and retired ones get none, and one with `"release_merge": false`
  gets the PR but a person merges it. `"release_day": ""` in release.json switches it off on that machine.
- **An urgent release:** `jarvis-release now <repo>`, from any machine. It opens (or takes) the dev → production PR and labels
  it `release`, so the owner's machine merges it within a few minutes.
- **Branch cleanup** (`"prune_branches"`, on by default; set false to stop): once a day it deletes the GitHub branches that
  are fully merged, in every repo of the org (`"prune_scope": "listed"` for only the repos in release.json). A branch goes
  only if its tip is exactly the head of a PR merged into dev or the production branch, or it has no commit outside those and
  is at least a day old (`prune_min_age_hours`). Never dev, main, master, develop, staging, production, prod, gh-pages, the
  default branch, a repo's production branch, a protected branch, a `prune_keep` pattern, or a branch an open PR uses as head
  or base. Just before each deletion its tip and its open PRs are read again; if GitHub doesn't answer, the branch stays.
  Each deletion is logged with the sha and the `gh api` command that brings it back. Local clones are untouched. See what
  would go first with `jarvis-release prune --dry-run`.
- An update never changes a `release.json` that is in use: one that says `false` keeps `false`. To switch either on there,
  set it to `true` or take the line out. Neither runs by itself until `jarvis-release enable`.

Every merge, deploy result and comment goes to `~/.local/state/jarvis/release.log` and to the Jarvis audit log
(`~/.local/state/jarvis/audit.jsonl`). jarvis-kit has no Hub notifier on laptops yet, so nothing is posted to the Hub.
It also refuses to merge if `gh` is logged in as anyone other than the account that ran `enable`, and while
`jarvis-ctl pause` is on.

| Command | What it does |
|---|---|
| `jarvis-release enable` | turns it on (records your gh login as `merge_as`) and starts the 3-minute timer |
| `jarvis-release status` | on/off, gh login, repos, deploys being watched, PRs waiting and why, recent log |
| `jarvis-release run --dry-run` | what it would merge right now, and why each other PR waits; changes nothing |
| `jarvis-release now <repo>` | an urgent release today, instead of waiting for the weekly one |
| `jarvis-release log` | the last 30 log lines |
| `jarvis-release prune [--dry-run]` | deletes branches already merged into dev or the production branch, now |
| `jarvis-release pause` | turns it off (same as `disable`) |

**Fil, to switch it on** (once, on your laptop, with `gh auth login` and `vercel login` done):

```sh
jarvis-kit update                 # gets jarvis-release and ~/.config/jarvis/release.json
jarvis-release run --dry-run      # see what it would merge; nothing happens yet
jarvis-release enable
jarvis-release status
```

If `jarvis-release` isn't found, the work module isn't installed: run `~/Work/jarvis-kit/install.sh --modules
core,agents,work` (add your other modules).

**First real test:** emily. Someone opens a "Dev → main" PR on Revenue-Precision/emily. Within 3 minutes it's merged
as Fil, and Vercel → emily-assistant → Deployments shows a production deployment that goes **Ready**, not
**Blocked**. If it shows Blocked, `jarvis-release` says so and comments on the PR. In that case, use the fallbacks
below.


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

`~/.config/jarvis/release.json` lists the same projects. A new install starts with an empty list: copy the team's from `modules/work/extras/release.team.json.tmpl` in the kit (fill in the org and team). An install that already has the file keeps it. The two Leite do Campo projects share one repo, so one merge
there is watched on both Vercel projects. For fallback 1, a deploy hook builds with the project's own settings, so the
root directory needs nothing extra, and each Leite do Campo project gets its own hook, secret and workflow file. Add a
new project to release.json and to this table.

## Rules for everyone

- **Always go through a PR into `main`** (or `master`). Dev work goes into `dev` first. To release, open a PR from
  `dev` into `main` titled "Dev → main". For a hotfix from another branch, add the `release` label. With weekly releases,
  nobody opens one by hand: it goes out on the day, and `jarvis-release now <repo>` is for what can't wait.
- **Never push straight to `main`.** Those commits are authored by you, and Vercel blocks them. They also skip the release job.
- **Don't merge release PRs yourself.** Leave them open and Fil's Jarvis merges them within a few minutes. If you
  merge one, the merge commit is yours and production is Blocked.
- **Jarvis agents open "Dev → main" PRs instead of merging to main themselves.** (The agent prompt says so.)
- To stop a release PR from going out, label it `hold`, `do-not-merge` or `wip`, or keep it a draft.

## Fallback 1: deploy hooks + a main-only GitHub Action

Use this only if merges by Fil turn out to be blocked too, or Fil's laptop can't run the job. **GitHub Actions is
currently broken on billing**, so this path doesn't work until that's fixed.

A **deploy hook** is a secret URL that Fil, as the owner, creates on the project. A POST to it makes Vercel build and
deploy that project's production branch. No commit author is involved, so nothing is blocked. A small GitHub Action in
each repo POSTs to the hook whenever something is merged into the production branch. Vercel still does the build, as
before.

```
merge into main ──► GitHub Action (main only) ──POST──► Vercel deploy hook ──► build + production deploy
```

### Why an Action and not a plain GitHub webhook

A GitHub repo webhook can't filter by branch. It fires on a push to **any** branch. The deploy hook ignores what it's
sent and always builds its own branch, so each agent push to a `jarvis/*` branch would rebuild production for nothing.
Agents push many branches, and each rebuild costs build minutes. The Action runs **only on pushes to the production
branch**. It's one `curl` and takes seconds, on `main`/`master` only, in line with the "Actions only on main" rule.
`jarvis-deploy setup --webhook` still exists for anyone who prefers the plain webhook despite this.

### Vercel's own Git builds: leave them on

A **Blocked** deployment never starts a build, so it costs nothing. Leave the Git integration as it is:

- Fil's own pushes keep deploying the normal way.
- Don't set Ignored Build Step to "Don't build anything". It can also cancel the builds the deploy hook starts.
- The "Blocked" lines are only noise. If we want them gone later, a repo can add `"git": {"deploymentEnabled": false}`
  to its `vercel.json` (Vercel then makes no deployment from Git pushes). Do that only after the emily-assistant
  test below shows that deploy hooks still build with it.

### What Fil does, once (fallback 1 only)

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

### Testing fallback 1 on one project first: emily-assistant

1. Fil runs `$J setup emily-assistant --team revenue-precision`.
2. Someone merges the workflow PR in Revenue-Precision/emily into `main`. That merge is itself a push to `main`, so
   it's the first test.
3. In GitHub → emily → Actions, "Vercel deploy (emily-assistant)" should say "Vercel production deploy of
   emily-assistant started."
4. In Vercel → emily-assistant → Deployments, a production deployment from the hook should be **Building**, then
   **Ready**, not **Blocked**.
5. Push a `jarvis/*` branch. No workflow should run and production shouldn't rebuild.

If step 4 shows **Ready**, roll it out to the other projects. If it shows **Blocked**, Vercel applies the
commit-author check to hook deploys as well. Use fallback 2 below.

## Fallback 2: one token, deployed by whoever merges

Use this only if both of the paths above are blocked.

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

Builds run on Vercel, the same as before the downgrade: one production build per merge into the production branch. `jarvis-release` runs on Fil's laptop and costs nothing.
Blocked pushes and previews cost nothing. Expect the $20 base with its $20 usage credit plus whatever the production
builds use (Vercel charges $0.0035 per build CPU-minute). Viewer seats are free.

## Rollback

- `vercel rollback <project> --scope revenue-precision` (or Vercel → Deployments → an older one → **Instant
  Rollback**) puts the previous production deployment back. This needs a seat that can deploy, so Fil does it, or
  the fallback token does: `VERCEL_TOKEN=… vercel rollback …`.
- Or revert the bad commit through a PR into `main`. When Fil's Jarvis merges it, production rebuilds without the bad commit. `jarvis-release` never reverts on its own.

## Message to Fil (paste-ready)

> Hi Fil, since the seat change every deploy by the rest of us is "Blocked" on Vercel, because Vercel checks who
> authored the commit it builds. The simplest fix needs nothing from GitHub Actions (which is broken on billing):
> your Jarvis merges our release PRs as you, with a normal merge commit, so the production commit is yours.
>
> 1. On your laptop: `jarvis-kit update`, then `jarvis-release run --dry-run` to see what it would merge.
> 2. `jarvis-release enable`. From then on, every 3 minutes it merges open "Dev → main" PRs from the team (not drafts,
>    no conflicts, not labelled hold / do-not-merge / wip) and watches the Vercel deploy. If a deploy errors, you get a
>    notification and the PR gets a comment. It never reverts and never pushes.
> 3. See what it did: `jarvis-release status` or `jarvis-release log`. Pause it any time: `jarvis-release pause`.
>
> Keep only your seat. Leave Vercel's Git integration on. Blocked pushes don't build, so they cost nothing.
