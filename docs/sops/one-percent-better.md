# 1% better every day

Every project gets one small aim a day. In the evening it is marked, with proof or the reason it was missed.
`jarvis-better` runs it; Jarvis Chat shows it under Timeline, Progress. The record is one Hub card per project.

## What counts
| Mark | Means |
|---|---|
| ✓ Better | Every check is true, and a person or a number confirmed it helped |
| ◐ Shipped | It's out, but nobody has confirmed it helped |
| ✗ None | It didn't happen, with the real reason |

Merged, deployed or "tests pass" is never proof. `jarvis-better` enforces this: without proof a day can't be ✓.

## How it is measured
- **No invented percentage.** The score is how many of a project's days were confirmed better, out of the days marked: 3/10.
- **One number per project** (`number` in `better.json`, such as "Paid reports"). It is written down only when somebody or a run really saw it: `jarvis-better number <project> <value>`. Until then it says "not measured yet".
- **Area:** each aim is mostly product, marketing, sales or cost.
- **Effect on revenue:** one sentence on how the aim reaches money, or "No direct effect". Never an amount nobody measured.
- **Main goal:** what the project is for right now: make money, get customers, keep customers happy, prove it works, or spend less. Chosen on the page or with `jarvis-better goal <project> <money|customers|keep|prove|cost>`; each morning's aim works towards it.
- **Pushed this week:** commits per person from GitHub (the dev branch when there is one). It shows who is working on it, and is never proof that something got better.
- **Merged today:** the pull requests merged today, asked from GitHub at most once an hour. It is there with or without an aim. In the evening a day with merged work, or work finished in the Hub, is at least "shipped", even when the aim was missed; "no progress" means nothing was done at all.
- **Worked on in Claude Code:** the day's Claude Code sessions from the Hub (`coding_sessions`, written by each person's activity hook), by person, with what each was about. A session counts only when its repo is the project's `repo` in `better.json`; any other session (personal work, a repo no project names) is dropped before anything is counted, kept or shown. Like merged work, it makes the day at least "shipped" and is never proof. A person's Hub email is matched to the `people` by an optional `"email"`, else by the name that starts it (tomas.s@ is Tom).
- **Used today:** what people did in the product today, counted in its own Supabase data with its API key (counts only, set up per computer in `~/.config/jarvis/better-data.json`; `jarvis-better --help` shows the format). Our own use is counted apart: it shows the thing works, and only use by others can be proof.
- **Owner:** one person per project, from the `people` in `better.json`, set on the page or with `jarvis-better owner <project> <name>`. They make sure the aim happens and somebody confirms it.
- **Notes:** anyone can leave one on any day. It doesn't change the mark; the next morning's aim deals with it first.

- **No filler:** when nothing is worth building, the aim is one question to a named user, or one number read for the first time.

## The loop (the same one as Emily's daily report)
1. **Feedback comes in:** a feedback box, unhappy messages, errors, a client's message, a number.
2. **Morning:** one aim per project with 1 to 4 checks. Anything a person said isn't fixed comes first, then new feedback.
3. **Day:** the work is built as usual. With `JARVIS_BETTER_BUILD=1`, an aim an agent can do alone becomes an Approved card for the build loop, which builds the products in its lane and stops at a review. An aim that needs a person stays with the owner.
4. **Evening:** each check is ticked or not. A ◐ says who to ask and what to ask.
5. **A person tests it:** "It worked" makes it ✓, "Not fixed" makes it tomorrow's first job.

## One task a day (a team's rules)
With `"rules"` in `better.json` (the team's file has them; without them everything works as described above):
- **Every project gets one task a day an agent can finish alone**, as an Approved card for the build loop, weekends included (`"daily_task"`, `"weekends"`). Each card says what to build, why today, and how it is proven.
- **The order:**
  1. yesterday's task, if it is still open: it gets priority instead of a second one beside it;
  2. what a person said isn't fixed;
  3. a missing foundation (below);
  4. what a Claude run finds in the project's own evidence: code, messages, errors, feedback, the growth plan;
  5. a card that is already approved and waiting.
- **No filler.** A task without a check that proves it is refused. If nothing is found after three tries, the day has no task, and the approvers' computer says so.
- **Money waits.** An idea that changes a price or would spend anything becomes a card for the `"approvers"`: blocked, on the first one's list, and posted to `"money_channel"`. They say yes by ticking it off in For you or with the comment "yes". One question per project at a time, and the project still gets another task that day.
- **At Claude's usage limit the loop waits.** Projects whose task needs no Claude run still get it. The others are "waiting for the limit" (`jarvis-better show`, `jarvis-better host`, and one notice), nothing half-made is written for them, and it doesn't count as a day without progress. `jarvis-better-retry.timer` looks every hour and does only what is left of that day once the limit is over. A build the limit stops goes back to Approved with its branch, and isn't an attempt. A growth lane it stops is due again on the next weekday.
- **How we sell is on the list too.** A project without a `repo` gets no card to build: it gets one aim for a person, from what its `feedback` and `notes` name (the CRM, for sales), and the evening marks it by the same rules. `"weekends": false` leaves its Saturdays and Sundays out.
- **Paused and retired projects** (`"enabled": false`; plus `"retired": "why"` for a finished one) get no task, no growth run, no build and no release PR anywhere. Their history stays. To start a paused one, set `"enabled": true` on its entry.

### Foundations
`jarvis-better foundations [project]` shows what each project has, read from its dev branch on GitHub:

| Foundation | Counts when the repo has | A missing one is built from |
|---|---|---|
| Admin page | an `admin` page | a card with one Overview tab from real data |
| SEO basics | a sitemap and a robots file | `loop-seo`, and the SEO part of `loop-launch` |
| Growth plan | `docs/growth/plan.md` | a card: one page, five moves, every figure with its source |
| Marketing page | the marketing hub | [marketing-hub.md](marketing-hub.md) |
| Number | a route that counts it, `better-data.json`, or a reading in the last 14 days | a card for a read-only count |
| Feedback box | a feedback component or route | a card for a small "Tell us" box |
| Growth lane | an enabled config with a lane | a file in `growth/` ([growth-loop.md](growth-loop.md) §9) |

- One at a time, in this order, never twice (`source_key foundation:<project>:<item>`).
- An app used only by our team or by one client gets the same, adapted: one public page about the product, its private screens kept out of search, and posts that never name the client.
- `"has": {"plan": "docs/x.md"}` names a file the check can't guess, `"lacks": ["feedback"]` says a match is something else, and `"skip": {"admin": "why"}` says a project doesn't need one.
- `"db": "hands_off"`: every card for that project says that its database is not ours to change.

## What every project needs
- [ ] A way for users to say something is wrong, inside the product
- [ ] Each item becomes a Hub card, with who said it
- [ ] The fix is shown to that person, and their answer is recorded
- [ ] An owner
- [ ] One number that says the product is getting better
- [ ] A line in `better.json`: goal, Hub channel, repo, where the feedback is

## Setting it up
- Projects: `profiles/server/home/.config/jarvis/better.json` (the team's) or `~/.config/jarvis/better.json` (yours).
- One machine runs it: `JARVIS_BETTER_HOST=1` in `kit.env`. 07:30 and 18:30, on weekdays, or every day with the rule `"weekends"`. Everywhere else the timers do nothing.
- With a team's rules, the growth host ([growth-loop.md](growth-loop.md) §8) runs it without that line, and **only one computer can**: the one that has the loop is written down on the Hub, and any other stops before it does anything. `jarvis-better host` shows which one and its last run, `jarvis-better host give <computer>` hands it over, and `host take --force` takes it from a computer that is gone.
- `jarvis-better doctor` says what a computer still needs. `jarvis-better morning --dry` prints the day's task of every project and writes nothing.
- Moving it to another computer, step by step: [../loop-mac-mini.md](../loop-mac-mini.md) §8.
- Seeing the record and confirming works on every machine with the Hub connected.
