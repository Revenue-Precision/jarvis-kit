# Your first 10 minutes with Jarvis

Open **Jarvis Chat** (tap `SUPER`, type `Jarvis Chat`) or run `jarvis` in a terminal. Type to it like you'd message a
smart colleague. Plain sentences are fine.

## 1. Tell it who you are

> Add to my Jarvis persona (~/.config/jarvis/persona.md): I'm a partner. I handle sales, proposals and client calls. Keep answers short. I'm not a
> developer, so explain tech things in plain words.

Or, for a developer:

> Add to my Jarvis persona (~/.config/jarvis/persona.md): I'm a developer on PDM and the Hub. Be terse, show commands, don't explain basics.

It remembers this from now on. Change it the same way.

## 2. Try the quick box

Press `SUPER + ALT + J` and type one of these. It does the thing and answers in a line.

- `open Spotify`
- `focus for 25 minutes`
- `remind me to call the accountant tomorrow`
- `what's on my list?`

Or hold `SUPER + ALT + V` and say it. The quick box is for one-liners. Anything longer goes in Jarvis Chat.

## 3. Real work: pick your list

**If you're a partner or in sales**

- What's on my calendar today, and what should I prepare for each meeting?
- Find my last emails with *(client)* and tell me where things stand.
- Draft a follow-up to *(name)* after today's call: thank them, recap the three points, suggest Tuesday.
  *(It drafts. It only sends when you say "send it".)*
- Here are my call notes *(paste or drop a file)*. Turn them into a one-page proposal outline.
- What changed in our products this week? Plain words, no tech.
- Ask the PDM agent to change the button on the pricing page to say "Book a demo".
  *(It opens a proposed change. A developer reviews it before it goes live.)*

**If you're a developer**

- Set up an agent for `~/Work/<repo>`. *(Adds it to `agents.json` and has it read the repo.)*
- Tell the *(name)* agent to fix *(bug)* and open a PR into dev.
- What PRs are waiting for my review?
- Explain how login works in *(repo)*, with the files involved.
- Run the tests in *(repo)* and fix what fails, on a branch.
- Add to the night list: tidy the unused components in *(repo)*. *(Runs at 02:00.)*

Watch background work with `jarvis-jobs`, or open an agent with `jarvis-agent open <name>`.

## 4. What happens on its own

- **Morning brief:** the first time you unlock after 07:00 it reads you your day (calendar, email, tasks).
- **Meetings:** a heads-up before each one with a Join button. Music pauses and Jarvis stays quiet during the call.
- **Day wrap:** at 18:00.
- When a background job finishes, you get a notification. Click it to read the report.

Turn any of these off by asking: "turn off the day wrap".

## Good to know

- **It acts, not just answers.** It can open apps, edit files and run commands. Ask for what you want done.
- **It sends emails or messages only when you say "send".**
- **Stop it:** `SUPER + .` (the mute key) stops it talking; say "mute" or press `SUPER + SHIFT + H` to keep it quiet. `jarvis pause` stops every Claude call until `jarvis resume`.
- **Something off?** Run `jarvis doctor`. It ends with a numbered list of fixes.
