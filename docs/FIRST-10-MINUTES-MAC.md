# Your first 10 minutes with Jarvis on a Mac

Jarvis lives in the menu bar: the **dot in two rings** at the top right of your screen. Click it and you have everything
Jarvis can do. The keys below are all **Control + Option (⌃⌥) plus one more key**.

Not set up yet? Click the J and choose **Set Up Jarvis…**. It lists three things macOS has to allow, each with a
button. Two minutes.

## 1. Tell it who you are

Open Jarvis to talk to: click the J and choose **Open Jarvis Chat** (or run `jarvis` in Terminal). Type to it like
you'd message a smart colleague. Plain sentences are fine. (If the Jarvis Chat app isn't built on this Mac, the item
says **Open Jarvis** and opens Jarvis in a terminal window instead; `jarvis apps` builds the app.)

> Add to my Jarvis persona (~/.config/jarvis/persona.md): I'm a partner. I handle sales, proposals and client calls. Keep answers short. I'm not a
> developer, so explain tech things in plain words.

Or, for a developer:

> Add to my Jarvis persona (~/.config/jarvis/persona.md): I'm a developer on PDM and the Hub. Be terse, show commands, don't explain basics.

It remembers this from now on. Change it the same way.

## 2. Say it, or type it

**Hold ⌃⌥V, speak, let go.** A small black island under the notch says *Listening…*, then shows your words, then the
answer. Try:

- "open Safari"
- "put this window on the left"
- "focus for 25 minutes"
- "remind me to call the accountant tomorrow"
- "what's on my list?"
- "dark mode", "sound off"

**Rather type? ⌃⌥H** opens a box. Type the same things and press Return.

**⌃⌥.** stops Jarvis talking at once, the way ⌘. stops things on a Mac.

These are for one-liners. Anything longer goes in Jarvis Chat.

## 3. Let it look, and let it work in your apps

- **⌃⌥L, "look at this":** Jarvis reads the window in front and tells you the useful thing: what the error means,
  what the email is asking, what to do next.
- **Inside an app:** "press Send", "put *quarterly numbers* in the search field", "File, Export as PDF". Jarvis
  presses the button itself. Your pointer and keyboard stay yours; a blue ring shows where it pressed.

## 4. Real work: pick your list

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

Background work is in the Jarvis menu under **Jobs**, your agents under **Agents**, and every Claude Code session on
this Mac under **Sessions**.

**Things you do most days, done for you.** In Jarvis Chat open **Agents** and choose **Templates**: ready-made
agents you switch on in one click. Slack to tasks, Email to tasks, Email replier (it drafts, you send), Call report
after a meeting, Meeting prep, a weekly review, a watch on the topics you follow, and more. Each shows the services
it works with, when it runs and what it needs; **Customise…** gives it your own name, times and notes. They read,
draft and list; none sends, posts, pays or deletes without asking you. From Terminal: `jarvis-routine templates`.

## 5. Needs you

**⌃⌥N** opens *Needs you*: one list of everything waiting for your yes. An agent that stopped on a question, a
draft Jarvis wants your OK for before it sends, a finished report, a pull request to review. One click each:
Approve, Reject, Open, Read. A small dot on the Jarvis icon in the menu bar means something is waiting.

Nothing goes out without your yes.

**Routines** are jobs that repeat. Say it in a sentence: "every Monday at 9, chase late invoices", or "when a file
lands in my Contracts folder, summarise it". They are in the Jarvis menu under **Routines**.

## 6. What happens on its own

- **Morning brief:** the first time you unlock after 07:00 it reads you your day (calendar, email, tasks).
- **Meetings:** a heads-up before each one with a Join button. Jarvis stays quiet during the call.
- **Day wrap:** at 18:00.
- When a background job finishes, it tells you and puts the report in *Needs you*.

Turn any of these off by asking: "turn off the day wrap".

## Good to know

| Key | What it does |
|---|---|
| ⌃⌥V (hold) | Talk: speak, let go |
| ⌃⌥H | Type to Jarvis |
| ⌃⌥L | Look at this window |
| ⌃⌥N | Needs you |
| ⌃⌥. | Stop talking |
| ⌃⌥⇧M | Mute or unmute the voice |
| ⌃⌥⇧P | Camera and mic listening off or on |

- **Your keys may differ** if you changed them: the Jarvis menu lists them under Settings › Keyboard Shortcuts, and
  Settings › Advanced › Edit Settings is where you change one.
- **It acts, not just answers.** It can open apps, press buttons, edit files and run commands. Ask for what you want done.
- **It sends emails or messages only when you say "send"**, or when you click Approve in *Needs you*.
- **Stop it:** ⌃⌥. stops it talking; say "mute" or press ⌃⌥⇧M to keep it quiet. **Pause Jarvis** in the menu stops
  every Claude call until you choose Resume.
- **Something off?** Click the J and choose **Check Jarvis**. It ends with a numbered list of fixes.
- **More:** the Jarvis menu's Help › **Jarvis Guide** (docs/MAC.md) has the install steps, the permissions and what differs
  from the Omarchy version.
