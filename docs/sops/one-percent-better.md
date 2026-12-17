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

## The loop (the same one as Emily's daily report)
1. **Feedback comes in:** a feedback box, unhappy messages, errors, a client's message, a number.
2. **Morning:** one aim per project with 1 to 4 checks. Anything a person said isn't fixed comes first, then new feedback.
3. **Day:** the work is built as usual.
4. **Evening:** each check is ticked or not. A ◐ says who to ask and what to ask.
5. **A person tests it:** "It worked" makes it ✓, "Not fixed" makes it tomorrow's first job.

## What every project needs
- [ ] A way for users to say something is wrong, inside the product
- [ ] Each item becomes a Hub card, with who said it
- [ ] The fix is shown to that person, and their answer is recorded
- [ ] One number that says the product is getting better
- [ ] A line in `better.json`: goal, Hub channel, repo, where the feedback is

## Setting it up
- Projects: `profiles/server/home/.config/jarvis/better.json` (the team's) or `~/.config/jarvis/better.json` (yours).
- One machine runs it: `JARVIS_BETTER_HOST=1` in `kit.env`. Weekdays 07:30 and 18:30. Everywhere else the timers do nothing.
- Seeing the record and confirming works on every machine with the Hub connected.
