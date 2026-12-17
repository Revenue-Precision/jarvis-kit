# Personal features

Jarvis can help with your own life too: birthdays, school holidays, a child's learning habit, a gentler evening, and
getting to know you a little better each day. **Every one of these is off until you switch it on**, and everything
stays on your laptop: the files below are yours, never part of the kit, and nothing is sent anywhere except the daily
questions, which are written by `claude -p` on your own Claude subscription (no paid API).

They come with the **self** module (`./install.sh --modules ...,self`). The command is `jarvis-personal`;
`jarvis-personal status` shows what's on and where everything lives.

## Switch them on

Create `~/.config/jarvis/personal/settings.env`. Only the words in `JARVIS_PERSONAL` are on:

```sh
JARVIS_PERSONAL="dates review learner winddown interview"   # remove a word to turn that feature off
JARVIS_REMIND_DAYS="7 1"                 # dates: remind this many days before (and on the day)
JARVIS_WINDDOWN_TIMES="20:15 23:40"      # winddown: one quiet line at each time (screen unlocked only)
JARVIS_INTERVIEW_AFTER="18:30"           # interview: first unlocked moment after this time, once a day
JARVIS_INTERVIEW_CHAT=0                  # 1: also ask it once a day at the end of a chat reply (needs the hook below)
JARVIS_INTERVIEW_COUNT=2                 # 1-3 questions a day
JARVIS_INTERVIEW_TOPICS="health|learning|family|goals|hobbies|old side projects|money and admin"
JARVIS_PROFILE_MD="$HOME/.local/share/jarvis/self/profile.md"   # where interview answers are appended
JARVIS_LEARNER_NAME="Robin"              # learner: whose learning minutes to track
JARVIS_LEARNER_DOB=2018-10-02            #   age and UK school year are worked out from this
JARVIS_LEARNER_TARGET="15-30"            #   minutes a day (15 counts as met)
JARVIS_LEARNER_START=2026-11-24          #   the day the target started
JARVIS_LEARNER_CMD="$HOME/.local/bin/my-learning-minutes"   # prints one "YYYY-MM-DD minutes" line per day
JARVIS_LEARNER_PLAN="$HOME/.local/share/jarvis/self/learning-plan.md"
JARVIS_REVIEW_REPOS="my-side-project"    # review: personal repos in ~/Work to count commits in
```

To turn everything off again, empty `JARVIS_PERSONAL` (or delete the file).

## What each one does

| Word | What happens | Where |
|---|---|---|
| `dates` | Reminders in the morning brief **7 days and 1 day before**, and on the day, from `dates.tsv`. Birthdays say the age. If the brief doesn't run one morning, the reminder comes the next. | `## Dates` in the brief |
| `review` | On **Sundays**, a short personal "Your week" in the brief: your goals (`goals.md`) with whatever the week's data says about each, the learner's week, how long the computer was in use each day, personal-project commits, what you told Jarvis, and the next 14 days. Never preachy, never about money or health unless the data says something. | Sunday's brief |
| `learner` | Yesterday's learning minutes vs the target, days on target in the last week, and the streak. | The brief's learner section |
| `winddown` | One quiet line at each time you set: what's still running and what's queued for the night shift. Spoken (quiet when muted, in a meeting or in focus mode). | Voice + notification |
| `interview` | Once a day, 1–3 short questions on a rotating topic, asked aloud. Just answer out loud (no wake word needed: Jarvis listens straight after asking), or type `jarvis-personal answer "..."`. Say **"skip"** to pass one or **"not now"** to stop for the day. Answers are appended to your profile under "Daily questions"; answered questions are never asked again. `jarvis-personal interview --typed` asks in the terminal instead. | Voice; your profile |

**The question in chat.** If you miss the notification, set `JARVIS_INTERVIEW_CHAT=1` and add this Claude Code hook once.
While a question is waiting, your next chat (a terminal session or Jarvis Chat) ends its reply with it and saves your answer.
Background agents never see it. Linux only for now.

```sh
jq '.hooks.UserPromptSubmit += [{"hooks":[{"type":"command","command":"\"$HOME/.local/bin/jarvis-personal\" chat-hook","timeout":3}]}]' \
  ~/.claude/settings.json > /tmp/s.json && cp /tmp/s.json ~/.claude/settings.json
```

**Voice context.** If `~/.config/jarvis/personal/context.md` exists, voice Jarvis gets it with every request (keep it
short: people, dates, likes, routine), plus the learner's age and the dates coming up. Then "when's Robin's birthday?"
or "what did I get my partner?" just work.

## The files

All in `~/.config/jarvis/personal/`:

- `settings.env`: the switches above.
- `dates.tsv`: one date per line, tab-separated: `WHEN  WHAT  OPTIONS`.
  - `WHEN` is `MM-DD` (every year), `YYYY-MM-DD` (once) or `YYYY-MM-DD..YYYY-MM-DD` (a range, e.g. a school holiday;
    reminded before it starts).
  - `OPTIONS` (optional): `born=YYYY` (say the age), `unsure` (adds "date not certain"), `remind=7:1` (this line's
    own reminder days).
  - Lines starting with `#` are notes.

  ```
  10-02	Robin's birthday	born=2018
  06-14	Our anniversary	unsure
  2026-12-18	Last day of the autumn term
  2027-02-15..2027-02-19	February half term
  2027-03-01	Car MOT due	remind=14:3
  ```
- `context.md`: what voice Jarvis should know about you.
- `goals.md`: one goal per line, for the Sunday review.

State: `~/.local/state/jarvis/personal/` (which reminders were given, today's questions). Interview history:
`~/.local/share/jarvis/self/interview.jsonl`. Your profile is backed up to `~/.local/share/jarvis/backups/` once a day
before the first answer is added.

## Check it

```sh
jarvis-personal status            # what's on
jarvis-personal dates 90          # what's coming up
jarvis-personal brief --dry       # what tomorrow's brief would get (records nothing)
jarvis-personal winddown          # hear the wind-down line now
jarvis-personal interview         # ask today's questions now
```
