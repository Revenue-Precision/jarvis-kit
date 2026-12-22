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

## What every project needs
- [ ] A way for users to say something is wrong, inside the product
- [ ] Each item becomes a Hub card, with who said it
- [ ] The fix is shown to that person, and their answer is recorded
- [ ] An owner
- [ ] One number that says the product is getting better
- [ ] A line in `better.json`: goal, Hub channel, repo, where the feedback is

## Setting it up
- Projects: `profiles/server/home/.config/jarvis/better.json` (the team's) or `~/.config/jarvis/better.json` (yours).
- One machine runs it: `JARVIS_BETTER_HOST=1` in `kit.env`. Weekdays 07:30 and 18:30. Everywhere else the timers do nothing.
- Seeing the record and confirming works on every machine with the Hub connected.
