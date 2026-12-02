# Jarvis server: weekend setup checklist

A Hetzner box that runs Jarvis headless for the whole team, on its own company Claude account. It works on its own:
timers start the passes, its daily report plans the next day's work, and it only ever proposes changes as **pull
requests into `dev`**. It doesn't talk to anyone. Results go to files and a status JSON (for the Hub to show later), plus
a read-only status page you reach over Tailscale.

What it does, per product (PDM and PGOU first; the others are listed in `server.json` but off):

| When (Europe/Lisbon) | Job | What happens |
|---|---|---|
| every hour, :05 | `errors` | pulls new Vercel production runtime errors; if any are new, the product agent reproduces and fixes them on a branch → PR |
| 01:30 | `seo` | Search Console (28 days vs the 28 before) + live robots/sitemap → one or two SEO improvements → PR (sites only) |
| 03:30 | `codecheck` | typecheck, lint, tests, build, npm/pnpm audit, Dependabot alerts → small safe fixes → PR; findings in the report |
| 05:15 | `backup` | tarball of the data dir |
| 07:00 | `report` | daily report per product (shipped, errors, SEO movement, open PRs and who they wait on) → `~/jarvis-data/reports/<date>/` as JSON + Markdown; plans tomorrow's tasks |
| 09:00, 13:00, 16:00 | `queue` | runs the tasks the report planned: the feedback loop |
| :20 and :50 | `automerge` | **off** until you turn it on (see "Auto-merge" below) |
| every hour, :35 | `scripts` | each product's own scheduled scripts, when due (see "Scheduled product scripts"): PDM's orthophoto warm-up weekly and after each production deploy. No Claude |
| weekdays 11:00, 15:30 | `spare` | optional: offers to take work off someone's plate in the Hub (see "Hub") |

## 0. Before the weekend: accounts and tokens

Fil sets these up (accounts, keys and billing aren't Alex's job). Each one goes into `~/.config/jarvis/secrets.env` on the
server (mode 600) or into the server's secrets manager as an environment variable of the same name.

| # | What | Who | Goes into | Notes |
|---|---|---|---|---|
| 1 | **Company Claude account** with its own subscription (Max, or a Team seat) | Fil | `claude` login on the server | This is the spend cap: when it hits its usage limit, Jarvis pauses and resumes after the reset. Not Alex's personal account. |
| 2 | **GitHub bot account** (a machine user, e.g. `rp-jarvis-bot`), member of the Revenue-Precision org with **Write** on the product repos only | Fil | — | Never an org owner or admin. Not in any branch-protection bypass list. |
| 3 | **Fine-grained token** owned by the bot, resource owner Revenue-Precision, only the product repos. Permissions: Contents read/write, Pull requests read/write, Metadata read, Commit statuses read, Dependabot alerts read, Issues read/write (only if issue input is used). **No** Administration, Workflows or Secrets. | Fil (an org owner may need to approve it) | `JARVIS_GITHUB_TOKEN` | Without Workflows permission it can't touch `.github/workflows`. |
| 4 | **Vercel token** for the revenue-precision team | Fil | `JARVIS_VERCEL_TOKEN` | Used only by Jarvis's own error fetcher, never given to an agent. Vercel tokens can't be made read-only; that's why. |
| 5 | **Google Search Console service account**: a Google Cloud project with the Search Console API enabled, a service account, its JSON key; add the service account's e-mail as a (Restricted) user on each Search Console property | Fil | `JARVIS_GSC_SA_FILE=$HOME/.config/jarvis/gsc.json` (that file mode 600 too) | Also tell us the property names (`sc-domain:example.com` or the URL prefix) for PDM and PGOU. |
| 6 | **Read-only Postgres role** per Supabase project (PDM, PGOU first), SQL below | Fil or Alex (an agent can run the SQL; it's additive) | `PDM_DB_RO_URL`, `PGOU_DB_RO_URL` | The only credential an agent holds. Read-only by Postgres, not by prompt. |
| 7 | **Tailscale** account/tailnet access for the server | Fil | `tailscale up` on the box | For SSH and the status page. |
| 8b | **PDM `CRON_SECRET`** (the value already set on Vercel for real-estate-explorer) | Fil | `PDM_CRON_SECRET` | Only for PDM's weekly orthophoto warm-up (the `scripts` job). It lets the script ask the site for its town list; it can't read or change data. |
| 8c | **Germany register refresh**: the Supabase project URL and the same secret key as Vercel's `SUPABASE_SECRET_KEY` for consult-the-germany | Fil | `DE_SUPABASE_URL`, `DE_SUPABASE_SECRET_KEY` | Only for B-Plan einsehen's weekly register refresh (the `scripts` job `registers`, consult-the-germany docs/RECAPTURE.md). It writes only to Storage (the map data bucket and the raw captures). |
| 8 | Optional: **Hub user** for Jarvis + the Hub's MCP endpoint and a token | Hub team (rp-builder) | `JARVIS_HUB_MCP_URL`, `JARVIS_HUB_TOKEN` | Only for the "spare capacity" offers. See `docs/hub-format.md` for the tools it expects. |

Also needed, not secrets: the live domains of PDM and PGOU (for `site` in `server.json`), the Vercel project names (the
kit guesses they equal the repo names), and each repo's check commands (for `checks`, used by auto-merge).

Read-only role (run once per Supabase project, in the SQL editor; generate the password, put the resulting URL in
secrets.env; never commit it):

```sql
create role jarvis_ro with login password '<generated>';
grant connect on database postgres to jarvis_ro;
grant usage on schema public to jarvis_ro;
grant select on all tables in schema public to jarvis_ro;
alter default privileges in schema public grant select on tables to jarvis_ro;
alter role jarvis_ro set default_transaction_read_only = on;
-- Tables with row-level security return no rows to this role unless it bypasses RLS. If that matters, try:
-- alter role jarvis_ro bypassrls;   (check Supabase allows it on your plan; otherwise add read policies for jarvis_ro)
```

Through Supabase's connection pooler the user name is `jarvis_ro.<project-ref>`; check the exact URL in the project's
"Connect" panel. Test it: `psql "$PDM_DB_RO_URL" -c 'select 1'` works, `... -c 'create table x(i int)'` fails.

## 1. The box

- **Hetzner, 8+ cores, 32 GB RAM or more, NVMe, Ubuntu 24.04 LTS.** Three agents in parallel each run `pnpm install`,
  a Next.js build and a Chromium; that's what the cores and RAM are for.
- **Dedicated root server vs cloud server.** A dedicated server (the "AX" line) gives the most cores and RAM for the
  money and has no noisy neighbours, but it's installed through the rescue system, upgrades mean migrating, and it
  can take longer to provision. A cloud server with dedicated vCPUs (the "CCX" line) is up in minutes, can be resized or
  snapshotted, and has a firewall in the console, but costs more per core. Either works; check Hetzner's current
  lineup and prices yourself (they're not quoted here). For a first box, dedicated-vCPU cloud is the easier start.
- Location: Falkenstein/Nuremberg/Helsinki are all fine for Lisbon.
- Add your SSH public key when ordering. No password login, ever.

**Omarchy on the server?** Possible, but not recommended. Omarchy is a desktop distribution (Arch + Hyprland): rolling
updates that sometimes need a human, a Wayland compositor that wants a GPU/monitor, and lots of desktop packages that
widen the attack surface of an always-on, internet-facing box. What you'd actually miss from the laptop is "a real
browser you can look at", and the server has that without the desktop: agents drive a real Chromium (headless by
default), and you can switch on a virtual display and watch it in your own browser over Tailscale (step 8).

## 2. Hardening (as root, once)

```sh
adduser --disabled-password --gecos "" jarvis           # Jarvis runs as this user, never as root
adduser --disabled-password --gecos "" alex && usermod -aG sudo alex   # your admin login (add your key to ~alex/.ssh/authorized_keys)
# SSH: keys only, no root login
sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/; s/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
systemctl restart ssh
apt update && apt full-upgrade -y
apt install -y unattended-upgrades ufw fail2ban && dpkg-reconfigure -f noninteractive unattended-upgrades
timedatectl set-timezone Europe/Lisbon
# Tailscale, then firewall: nothing open to the internet except SSH (and close that too once Tailscale SSH works)
curl -fsSL https://tailscale.com/install.sh | sh && tailscale up --ssh
ufw default deny incoming && ufw default allow outgoing && ufw allow in on tailscale0 && ufw allow OpenSSH && ufw enable
loginctl enable-linger jarvis                           # its timers keep running with nobody logged in
```

Once you can `ssh alex@<tailscale-name>`, remove the public SSH rule (`ufw delete allow OpenSSH`) and use the Hetzner
cloud firewall (if on cloud) to block everything inbound.

## 3. Tools

```sh
apt install -y git jq curl openssl postgresql-client build-essential ca-certificates
# Node LTS + pnpm (NodeSource, or mise/nvm as the jarvis user if you prefer)
curl -fsSL https://deb.nodesource.com/setup_lts.x | bash - && apt install -y nodejs && corepack enable
# GitHub CLI (official apt repo: https://github.com/cli/cli/blob/trunk/docs/install_linux.md), then: apt install -y gh
# Docker (only if a repo's tests need it): https://docs.docker.com/engine/install/ubuntu/
#   Don't add jarvis to the docker group (that's root-equivalent); use rootless Docker for the jarvis user if needed.
# Browser for the agents (as root, so system deps get installed):
npm i -g @playwright/mcp && npx -y playwright install-deps chromium
# Optional "watch the browser" display:
apt install -y xvfb x11vnc novnc websockify
```

As the **jarvis** user (`sudo -iu jarvis`; for `systemctl --user` in that shell also `export XDG_RUNTIME_DIR=/run/user/$(id -u)`):

```sh
npx -y playwright install chromium                # the browser itself, in ~/.cache/ms-playwright
curl -fsSL https://claude.ai/install.sh | bash    # Claude Code (or: npm i -g @anthropic-ai/claude-code)
claude                                             # then /login with the COMPANY account (open the link on your laptop)
```

`claude setup-token` (if your Claude Code version has it) creates a long-lived login for headless machines instead.
Don't run `gh auth login` on the server: Jarvis passes the bot token to `gh` per command, and agents must not find a
stored GitHub login.

## 4. Install

As jarvis:

```sh
git clone <jarvis-kit> ~/jarvis-kit && cd ~/jarvis-kit     # (copy it over with scp/rsync while the kit stays local-only)
./install.sh --profile server --dry-run                      # look first
./install.sh --profile server --yes
nano ~/.config/jarvis/secrets.env                            # fill in the tokens from step 0 (it's mode 600)
nano ~/.config/jarvis/server.json                            # PDM/PGOU: site, gsc_property, vercel_project, checks
jarvis-kit doctor && jarvis-server check
```

What the install did: scripts in `~/.local/bin`, config in `~/.config/jarvis`, user timers in
`~/.config/systemd/user` (enabled), and **one data dir**, `~/jarvis-data` (see "Data and backups").

## 5. First-run smoke test

Do these in order; each one must work before the next.

```sh
jarvis-server repos sync            # clones PDM + PGOU into ~/repos with the bot token
jarvis-server seed                  # each agent orients itself in its repo (read-only); writes its notes
jarvis-server fetch github pdm      # open PRs and who they wait on (tests the GitHub token)
jarvis-server fetch vercel pdm      # recent production errors (tests the Vercel token + project name)
jarvis-server fetch gsc pdm         # Search Console numbers (tests the service account + property)
jarvis-server task pdm "Smoke test: add one sentence to the README saying the Jarvis server can open PRs. Nothing else."
```

The last one should end with a PR into `dev` on real-estate-explorer, opened by the bot, not merged. Check:
- the PR is from `jarvis/pdm-…` into `dev`, and you can't merge it without your review (branch protection, step 6);
- `jarvis-status` shows the run; `~/jarvis-data/state/audit.jsonl` has `agent-run`, `push`, `pr-create`;
- `jarvis-ctl pause` → `jarvis-server task pdm "x"` says paused → `jarvis-ctl resume`.

Then `jarvis-server job report pdm` and read `~/jarvis-data/reports/latest/README.md`. Close the smoke-test PR.

Note: the Vercel runtime-logs endpoint Jarvis uses (`/v1/projects/{id}/deployments/{id}/runtime-logs`) is the least
certain part of this kit; if `fetch vercel` errors, that's where to look.

## 6. GitHub branch protection (Revenue-Precision, per product repo)

Use a ruleset (Settings → Rules → Rulesets) on `main` and on `dev`:
- Require a pull request before merging, **1 approval**, dismiss stale approvals on new commits.
- Require status checks to pass (the repo's CI, if it has one).
- Block force pushes and deletions. Restrict who can push directly.
- **Bypass list: empty** (in particular, not the bot and not "repository admins" if you can avoid it).

That's the hard wall: even if everything else failed, the bot can open PRs but can't merge into `dev` or `main`.
Merging `dev` into `main` and deploying stays with humans.

When you later turn on auto-merge for `dev` (not before the first month is over), change only `dev`'s rule so that PRs
from the bot that pass required checks can merge without a human approval (or add the reviewer agent as the required
approver). `main` never changes.

## 7. Status page

It listens on `127.0.0.1:8787` only. From your laptop, either:
- `ssh -L 8787:127.0.0.1:8787 jarvis@<tailscale-name>` and open http://127.0.0.1:8787, or
- on the server: `tailscale serve --bg 8787` (tailnet-only HTTPS; check `tailscale serve --help`, its syntax has changed
  between versions). Never `tailscale funnel`.

`~/jarvis-data/status.json` is rewritten every 5 minutes and after every job; the Hub can read that and the reports
(`docs/hub-format.md`).

## 8. Optional: watch the agents' browser

```sh
x11vnc -storepasswd ~/.config/jarvis/vnc.passwd && chmod 600 ~/.config/jarvis/vnc.passwd
systemctl --user enable --now jarvis-display jarvis-novnc
tailscale serve --bg --https=6443 http://127.0.0.1:6080      # or: ssh -L 6080:127.0.0.1:6080 ...
```

Open `/vnc.html` on that address. While the display is up, agent runs use a real (headed) Chromium on it; it's view-only
unless you set `JARVIS_VNC_CONTROL=1` in kit.env. Turn it off again with `systemctl --user disable --now jarvis-display jarvis-novnc`.

## 9. Add a repo / agent

Add an entry to `~/.config/jarvis/server.json` under `agents` (order = priority):

```json
"emily": {"repo": "emily", "title": "Emily", "product": "Emily (the app)", "enabled": true,
          "jobs": ["errors", "codecheck", "report", "queue", "automerge"],
          "site": "", "gsc_property": "", "vercel_project": "emily",
          "checks": ["pnpm install --frozen-lockfile", "pnpm typecheck", "pnpm lint", "pnpm test", "pnpm build"],
          "rules": "anything this agent must always respect", "max_next_tasks": 2, "base": "dev"}
```

Then: give the bot Write on that repo (and the token access to it), add `<NAME>_DB_RO_URL` if it has a database, run
`jarvis-server repos sync && jarvis-server seed emily`, and the next timers pick it up. Other fields: `model` (agent
model), `mute_errors` (error fingerprints to ignore), `errors_min_gap_hours` (default 3).

## Guardrails (what is enforced, and where)

| Rule | Enforced by |
|---|---|
| PRs into `dev` only; never merge (unless auto-merge rules say so), never deploy | Agents have no GitHub credentials and a pre-push hook refuses their pushes; Jarvis pushes only `jarvis/*` (same hook) and opens PRs only into bases in `JARVIS_PR_ALLOWED_BASES` (`dev`); branch protection with no bypass on GitHub; no Vercel token or CLI for agents |
| Kill switch | `jarvis-ctl pause [--stop] "why"` → every Claude call refuses (in `jarvis-claude`) and every job skips; `jarvis-ctl resume` |
| Spend | its own subscription; on a usage/rate-limit answer Jarvis pauses until the reset time and logs it (`usage-limit` in the audit log). Cost per call is still logged in `usage.jsonl` |
| At most 3 agents at once | slots in `jarvis-claude` (`JARVIS_MAX_AGENTS`), plus one run per agent at a time |
| Every action logged | `~/jarvis-data/state/audit.jsonl` (key-shaped strings redacted), runs in `server/runs.jsonl`, Claude calls in `usage.jsonl` |
| Secrets | only from the environment or `secrets.env` (refused unless mode 600, owned by jarvis); handed to the one command that needs them; stripped from every agent's environment; never logged or backed up; Claude deny-rules on the file |
| Production data | agents get a Postgres role that is read-only in the database; a needed data change becomes a "proposed data change" for a human (`jarvis-server proposals`), never applied by Jarvis |

**Known gap:** agents run as the same Unix user that owns `secrets.env`. The file is denied to them by Claude
permission rules and its values are never in their environment, but a prompt-injected agent with shell access could
still try to read it. The walls that don't depend on that are GitHub branch protection and the read-only database role.
The next hardening step is a second Unix user for agent runs (agents can't read the orchestrator's files at all).

## Auto-merge (off for the first month)

`~/.config/jarvis/server/automerge.json`. With `"enabled": true` and a category enabled, a Jarvis PR merges itself into
`dev` only if: it came from a job of that category's kinds; every file matches the category's `paths` and none matches
`never_paths` (env files, SQL, migrations, lockfiles, CI, auth, API routes, payments); it's within `max_files`/`max_lines`;
every GitHub check is green; the repo's own `checks` pass again on the server in the repo's checkout (locked, put back afterwards); and the reviewer hook
(if on) approves. `main` (and `master`, `production`) are refused in code whatever the file says.

Suggested safe categories once you trust it (all shipped disabled): **seo-meta** (titles, descriptions,
canonical/hreflang, sitemap, robots), **seo-copy** (marketing copy and translations, no code). **alt-text** and
**lint-format** touch `.tsx`, so only enable them together with the reviewer.

The **reviewer hook** is the interface for a later second agent that reviews every PR before any merge:
`reviewer.command` gets `<pr-url> <agent> <repo-path>` and prints one JSON line
`{"verdict": "approve|request_changes|comment", "notes": "...", "reviewer": "..."}`. Only `approve` lets a PR merge.

## Data and backups

Everything Jarvis remembers lives on the server, under **`~/jarvis-data`**:
`share/` (agent notes and feedback, run reports, the planned-task queue, proposals, Hub offers), `state/` (audit,
usage and notify logs, status of runs, published PRs), `reports/` (daily reports), `status.json`.
`~/.local/share/jarvis` and `~/.local/state/jarvis` are links into it. The agents' Claude sessions live in
`~/.claude/projects` and are part of their memory too. Repos (`~/repos`) are just clones and can be re-cloned.

`jarvis-backup.timer` writes `~/jarvis-backups/jarvis-data-<date>.tar.gz` daily (data dir, Claude sessions, config
without secrets; 14 kept). Copy them off the box, for example to a Hetzner Storage Box:
`rsync -a ~/jarvis-backups/ <storagebox>:jarvis/` (add it as a cron/timer once the Storage Box exists), or snapshot the
volume. Restore: stop the timers, untar into `~`, `jarvis-kit doctor`.

## Scheduled product scripts

Some products need a plain script on a schedule (never a Vercel cron). List them per agent in `server.json`:

```json
"scripts": [{"name": "warm-ortho", "branch": "master", "run": "node scripts/warm-ortho-tiles.mjs --source site",
             "every_days": 7, "env": {"CRON_SECRET": "PDM_CRON_SECRET"}, "timeout_min": 120}]
```

(PDM's warm-up is weekly only: it tops up a durable tile store, which a deploy doesn't empty. Add `"after_deploy": true`
to a script that must run after each production deploy.)

and add `"scripts"` to that agent's `jobs`. `jarvis-scripts.timer` checks every hour at :35 and runs a script when
`every_days` have passed since its last run, or (`after_deploy`, needs `JARVIS_VERCEL_TOKEN`) when the production
deployment changed since then. Each run: a fresh detached checkout of `origin/<branch>`, `npm ci --ignore-scripts` (or
pnpm, by lockfile; `"install"` overrides it, `""` skips it), then `run` with a clean environment plus only the `env`
secrets (script name → `secrets.env` name). No Claude, no agent, nothing pushed. Log: `~/jarvis-data/share/server/scripts/`;
state: `~/jarvis-data/state/server/scripts.json` (delete a key there to force a run); a failure sends a notification.
Run it by hand: `jarvis-server job scripts pdm` (`--dry-run` shows what's due).

A script that finds work for its agent writes it to the file named by `$JARVIS_HANDOFF` (e.g. PDM's `pdm-docs`: "SNIT
changed for these towns: open a data PR"). After a successful run, that text is queued for the agent (kind `script`,
at most once per script per day), and the agent's `queue` job does it on its own branch, with checks and a PR for
review. The script job itself never pushes.

## Optional inputs

- **GitHub issues**: set `"github_issues": true` in server.json and enable `jarvis-issues.timer`. Only issues labelled
  `jarvis` by org members/collaborators are picked up; the result is posted back on the issue.
- **Hub spare capacity**: set `"hub": {"enabled": true, ...}`, fill `JARVIS_HUB_MCP_URL`/`JARVIS_HUB_TOKEN`, enable
  `jarvis-spare.timer`. When the queue is empty and Jarvis hasn't hit a usage limit recently, it reads the board, posts
  one offer ("I have spare time and usage: want me to take X off your plate?") to `offer_to`, and only queues a Hub item
  after a human clearly accepts it. Max `max_offers_per_day` (default 1), and no new offer while one is unanswered.
