# Running the agent loop on the Mac mini

For Fil, who sets it up. One macOS user per lane, each signed in to that person's own Claude subscription, so each lane spends its own person's usage. Nothing here needs `sudo` except creating the users.

| macOS user | Lane | Builds | Reviews |
|---|---|---|---|
| `jarvis-alex` | `alex` | every project in `better.json` | nobody: what passes merges into `dev` ([agent-loop.md](agent-loop.md), "Without reviewers") |
| `jarvis-sam` (optional) | `sam` | Amparo, Citius Express, Contratos na Hora, on a second subscription | nobody, the same rules |

Alex or Fil is asked only about a price or spending.

## 1. Create the users (once, as Fil)
- System Settings → Users & Groups → Add User. Create `jarvis-alex` and `jarvis-sam` (standard users), each with its own password, kept in the team's password manager.
- **Keep each user logged in.** LaunchAgents only run while their user's session exists. Log in to each one once, then use **fast user switching** (or log in through Screen Sharing) and leave them logged in.
- **Keep the Mac awake:**
  - System Settings → Energy: prevent automatic sleeping and start up after a power failure;
  - or run `sudo pmset -a sleep 0 disksleep 0`.

## 2. Tools (once per user, signed in as that user)
```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"   # if brew isn't there
brew install bash coreutils util-linux jq gh python node git
npm install -g @anthropic-ai/claude-code
```
- **Why GNU tools:** the scripts use GNU `date`, `flock`, `timeout` and bash 4+. The LaunchAgent puts `coreutils/libexec/gnubin`, `util-linux/bin` and Homebrew first on PATH.
- **In your own shell:** do the same in `~/.zprofile`:
  ```sh
  export PATH="/opt/homebrew/opt/coreutils/libexec/gnubin:/opt/homebrew/opt/util-linux/bin:/opt/homebrew/bin:$HOME/.local/bin:$PATH"
  ```

## 3. The person's logins (once per user, with that person at the keyboard or on a call)
- **Claude:** run `claude` and log in with **the person's own** claude.ai account. `jarvis-loop doctor` checks that the account matches the lane.
- **GitHub:** `gh auth login` (HTTPS) as the person, then `gh auth setup-git`.
- **Git identity:** `git config --global user.name "<Name>"` and `git config --global user.email "<their GitHub email>"`. Vercel builds previews only for commits by a deploying team member, so use the person's own identity.
- **The Hub:** the person needs a personal Hub MCP key (`rpmcp_…`). There's no page for keys yet: Alex makes one with
  `newMcpKey()` (rp-builder `lib/builder/mcp-keys.ts`) and stores only its sha256 in `rp_builder.mcp_keys` for that
  person. Then:
  ```sh
  claude mcp add --scope user --transport http hub https://hub.revenueprecision.com/api/mcp \
    --header "Authorization: Bearer rpmcp_…"
  ```
- **Antigravity (optional, for the Gemini second opinion):** install `agy` and log in as the person.

## 4. The kit's scripts (once per user; again after kit updates)
```sh
git clone https://github.com/Revenue-Precision/jarvis-kit ~/Work/jarvis-kit   # or: gh repo clone Revenue-Precision/jarvis-kit
mkdir -p ~/.local/bin ~/.config/jarvis ~/.local/state/jarvis
K=~/Work/jarvis-kit/modules
cp $K/work/home/.local/bin/{jarvis-loop,jarvis-loop-check,jarvis-backlog} \
   $K/agents/home/.local/bin/jarvis-agent \
   $K/core/home/.local/bin/{jarvis-claude,jarvis-trust,jarvis-human,jarvis-notify,jarvis-log} ~/.local/bin/
chmod +x ~/.local/bin/jarvis-*
cp ~/Work/jarvis-kit/profiles/server/home/.config/jarvis/loop-lanes/<lane>.json ~/.config/jarvis/loop.json
echo 'JARVIS_USER_NAME="<Name>"' > ~/.config/jarvis/kit.env
echo 'JARVIS_NOTIFIER="file"' >> ~/.config/jarvis/kit.env     # no desktop popups on the mini; see "Notifications" below
```
- **Updating:** `git -C ~/Work/jarvis-kit pull`, then repeat the `cp` lines.
- **Fix the Linux-only parts:** `jarvis-agent run … --now` is all the loop uses, and it doesn't need systemd. Check with `jarvis-loop doctor`.

## 5. The product repos and their agents (once per product)
```sh
cd ~/Work && gh repo clone Revenue-Precision/consultaelpgou
# the agent's entry in ~/.config/jarvis/agents.json, then its session (it reads the repo once, read-only)
f=~/.config/jarvis/agents.json; [ -f $f ] || echo '{}' > $f
jq '.pgou = {"title": "Consulta el PGOU", "product": "Consulta el PGOU (pgou.es, Spain)", "repo": "~/Work/consultaelpgou", "base": "dev"}' $f > $f.tmp && mv $f.tmp $f
jarvis-agent seed pgou
```
- **Each `products` key in `loop.json`** is the agent's name in `~/.config/jarvis/agents.json` unless it sets `agent`; the repo and base come from that agent's checkout. `jarvis-loop config` shows what it worked out.
- **Node projects:** run `npm ci` once in each repo, so the Stop hook can run typecheck, lint and tests.
- **Protected previews:** if the Vercel previews are protected, add the product's bypass secret to `~/.config/jarvis/secrets.env` (`chmod 600`):
  ```sh
  VERCEL_BYPASS_CONSULTAELPGOU=…   # Vercel → project → Settings → Deployment Protection → Protection Bypass for Automation
  ```

## 6. Check, simulate, then switch on
```sh
jarvis-loop doctor           # every line ✓ (· lines are optional); fix any ✗ first
jarvis-loop config           # the lane's config with the defaults filled in: no ✗ problems
jarvis-loop simulate         # the whole loop on a fake world: must end "✓ every scenario ended where it should"
jarvis-loop rehearse         # the next two weeks over a copy of the real cards: where would the waiting be?
jarvis-loop tick --dry       # one real pass against the Hub that writes nothing and starts nothing
jarvis-loop on
jarvis-loop launchd --install   # ~/Library/LaunchAgents/com.jarvis.loop.<lane>.plist: every 10 min, builds outlive the pass
```
- **Logs:** `~/Library/Logs/jarvis-loop.log` (each pass), `jarvis-loop log` (each step), and `~/.local/state/jarvis/loop/runs/` (each build).
- **Stop for a while:** `jarvis-loop pause "holiday"` / `jarvis-loop resume`.
- **Stop for good:**
  ```sh
  jarvis-loop off
  launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.jarvis.loop.<lane>.plist
  ```

## 7. Turn the laptops' autopilot off for these products
- **The problem:** a laptop's `jarvis-autopilot` works from BACKLOG.md, not the Hub. Two loops on the same product would double the work. (Claims make a double start on the same *card* harmless, but autopilot doesn't claim.)
- **The fix:** remove the lane's products from `~/.config/jarvis/autopilot.json` on the laptops (`"agents"`).

## 8. The 1% loop (`jarvis-better`) on this machine
It gives every project its one task a day, so it runs where the growth loop runs, 7 days a week, and on one computer only. Do this once, in this order. `<mini>` is the id that `jarvis-better host` prints on the Mac mini.

**On the mini:**
```sh
jarvis-kit update
jarvis-better host                              # prints this computer's id, and which one has the loop now
jarvis-better checkouts --make                  # clones the repos that are missing and adds their agents
jarvis-better checkouts                         # what is left: run `jarvis-agent seed <name>` for each one it names
# the lane that builds every project, keeping whether the loop is on or off here
f=~/.config/jarvis/loop.json; cp $f $f.before
jq -s '.[0] * .[1] * {enabled: .[0].enabled}' $f.before ~/Work/jarvis-kit/profiles/server/home/.config/jarvis/loop-lanes/alex.json > $f
jarvis-loop config && jarvis-loop doctor        # no ✗
systemctl --user enable --now jarvis-better-morning.timer jarvis-better-evening.timer jarvis-better-retry.timer jarvis-loop.timer
jarvis-better doctor                            # everything ✓ except "it has the loop"
jarvis-better morning --dry                     # today's task of every project; writes nothing
```
- Copy `~/.config/jarvis/better-data.json` from the computer that ran the loop until now, with the keys it names. Without it, those projects' numbers are "not measured yet".
- `gh`, `claude` and the `hub` server in `~/.claude.json` must be signed in for the user the timers run as.

**On the computer that has the loop now** (only when the mini's Claude is not at its usage limit; until then this computer keeps the loop):
```sh
jarvis-better host give <mini>                  # from this moment only the mini may run it
```

**The first good run** is the next 07:30. On any computer:
- `jarvis-better host` shows the mini and today's run;
- `jarvis-better show` has an aim today for every project;
- on the Hub, each project has one Approved card, and the loop starts building them.
- `jarvis-better host` says "waiting for Claude's usage limit until …" instead when the limit stopped it: that isn't a good run yet. It goes on by itself after the reset, so look again then.

**Then, on the old computer,** once that has been seen: `JARVIS_BETTER_HOST=0` in `kit.env`, take out `JARVIS_BETTER_BUILD`, and run `systemctl --user disable --now jarvis-better-morning.timer jarvis-better-evening.timer jarvis-better-retry.timer`. If it runs a build lane of its own, switch it off (`jarvis-loop off`) or give its `loop.json` the same rules, else its PRs still wait for a reviewer.

If the mini goes wrong: `jarvis-better host give <the old computer>` on the mini, or `jarvis-better host take --force` on the old one when the mini is off.

## Notifications
- **On the mini, nothing pops up.** With `JARVIS_NOTIFIER="file"`, notices go to `~/.local/state/jarvis/inbox.md`.
- **What reaches people is the Hub:**
  - the card is assigned to them;
  - the card's comments;
  - their **For you** on their own laptop (`jarvis-human`, Jarvis Chat), which reads the cards that need them.

  Nothing on the mini needs a human looking at it.

## When something's off
| Symptom | Look at |
|---|---|
| Nothing happens | `jarvis-loop status`: on? paused (why)? budget used up? Is the user still logged in (LaunchAgents)? Is `~/Library/Logs/jarvis-loop.log` growing? |
| "Claude's usage limit until …" | That person's subscription is out for now. The lane waits by itself and nothing counts as failed. |
| A card stuck in Building | `jarvis-loop log T26-5` and `runs/T26-5-*.log`. A build is stopped after `build_timeout_min`. |
| "can't read the Hub" | The key, or the Hub itself. After 3 passes the person gets one notice. |
| Previews "not checked" | The commit author isn't a Vercel deploying member, or the bypass secret is missing (see `doctor`). |
