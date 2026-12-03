# Which model does what

Jarvis can use more than one model, and pick one per task: a fast one for a quick question, a strong one for a hard
job, and a model that runs on your own computer for small things that should never leave it. This page says how to
set that up, how a task is judged, and how to see what was picked.

**Status: new. Nothing changes until you switch it on.** The router and everything around it are tested
(`tests/run.sh` section 2f, `tests/mac.sh`) with stand-ins: a pretend `claude`, and a small local server in place of
Ollama. It has **not** been run against a real Ollama or LM Studio yet. The settings a local model gets are the ones
Ollama documents for Claude Code; if a step below doesn't do what it says on your Mac, tell Jarvis ("the local model
doesn't answer, fix it") and the fix goes back into the kit.

## The short version

```sh
jarvis-models list                          # your models, and which model takes what
jarvis-models explain "summarise this email in two lines"     # which model would get that, and why
jarvis-models set routing suggest           # change nothing yet: only write down what it would pick
jarvis-models log                           # ...and read it, after a day
jarvis-models set routing on                # let it choose
```

And for a model on your own Mac:

```sh
brew install ollama                         # once
ollama serve                                # leave it running (or open the Ollama app instead)
ollama pull qwen3-coder                     # in another Terminal window: the model itself, several GB
jarvis-models local on                      # tell Jarvis it is there
jarvis-models test local                    # does it answer?
```

## How it fits together

Every call Jarvis makes to a model goes through one door, `jarvis-claude`: the voice, the morning brief, background
jobs, scheduled agents, routines. Each call has a name (its *feature*: `voice:key`, `brief`, `eod`, `do:voice`,
`agent:shop` ...). The router sits at that door. It looks at the call, decides which of your models should take it,
and Claude Code is started with that model.

Your models have names of your own:

| Name | What it is | As shipped |
|---|---|---|
| `fast` | quick and cheap, for small things | Claude Haiku (`claude-haiku-5-5`) |
| `balanced` | the everyday model | Claude Sonnet (`claude-sonnet-5-5`) |
| `deep` | the strongest, for hard work | Claude Opus (`claude-opus-5-5`) |
| `local` | a model on this computer | `qwen3-coder` through Ollama, **switched off** |

A local model is still run by Claude Code: Jarvis points Claude Code at a server on your computer instead of at
Anthropic, for that one call. Ollama (0.14 or newer) and LM Studio (0.4.1 or newer) can be that server.

All of it is one file, `~/.config/jarvis/models.json`. It is yours: the installer writes it once and never replaces
it, and every command on this page only edits that file. You can edit it by hand too.

## How a task is judged

The router reads the prompt and the call. It asks no model and uses no network, so the same prompt always gets the
same answer, and it takes a fraction of a second. It looks at:

- **Length.** A few words is probably small; pages of text is more.
- **Words for heavy work:** refactor, debug, design, architecture, plan, investigate, step by step, why, prove,
  analyse, trade-offs, migrate ... and their Portuguese cousins (refatorar, depurar, desenhar, arquitetura, planear,
  investigar, passo a passo, porquê, provar, analisar, migrar). Each kind adds weight.
- **Words for light work:** summarise, rewrite, translate, classify, extract, format, "in one sentence", a short
  question, a one-line command (resume, reescreve, traduz, classifica, extrai, formata, "numa frase"). Each kind
  takes weight off. A long text to summarise is long, not hard.
- **Whether it may use tools, and act on its own.** A call that edits files without asking each time (a background
  job) is never the smallest kind of task.
- **Attachments:** a screenshot or a PDF to read.

Out come two words. The **type**: `chat`, `summarise`, `write`, `code`, `research` or `ops` (doing something on the
computer). The **tier**: `simple`, `standard` or `complex`. The table in models.json turns the two into a model:

| Type | simple | standard | complex |
|---|---|---|---|
| chat, write, ops | fast | balanced | deep |
| summarise | fast | fast | balanced |
| code, research | balanced | balanced | deep |

Ask it about anything:

```sh
jarvis-models explain "Porque é que o deploy falha? Investiga e corrige."
```

**You should see:** `Model: deep: Deep (Claude Opus)`, `Task: code, complex`, and a `Why:` line that names what it
saw (`heavy work (debug, investigate, why)`).

It is a rule of thumb, not a mind reader. When it gets something wrong for you, change the table, or give that
feature a rule (below).

## Switching it on

```sh
jarvis-models set routing suggest
```

Three settings:

- **`off`** (as shipped): every call uses the model its script asks for, exactly as before this existed.
- **`suggest`**: the same, but each call's line in the usage log also says what the router would have picked.
  `jarvis-models log` shows them. A good first day.
- **`on`**: the router chooses.

With routing **on**, this is what moves, and what doesn't:

- **Background jobs** (`jarvis-do`: "Jarvis, research ...", routines, the night shift) used to run on Opus, all of
  them. Now each job is judged by what you asked: a lookup or a tidy-up runs on `balanced`, a bug hunt or a redesign
  on `deep`. A job never goes below `balanced` and never to a local model, because jobs use tools and edit files.
- **Calls that name no model** are always judged.
- **A script that names its model keeps it** (the voice's quick brain stays on Haiku, the brief on Sonnet), unless
  you give its feature a rule. To have every call judged instead: `jarvis-models set override on`.
- **Pinned features never get less** than their script asks for: your product agents (`agent:*`) and the agents
  review. More is fine.
- **A conversation that is being continued** (`--resume`) stays on Claude.

To go back: `jarvis-models set routing off`.

## A model on your own Mac (Ollama)

**1. Install Ollama and start it.**

```sh
brew install ollama
ollama serve
```

`ollama serve` keeps running in that Terminal window; leave it open (or install the Ollama app from ollama.com, which
runs it for you in the menu bar). You need Ollama 0.14 or newer: `ollama --version`.

**2. Get a model.** This downloads several GB.

```sh
ollama pull qwen3-coder
```

Any model Ollama has works; a small one answers faster. Claude Code sends long prompts, so give the model room:
Ollama's guide for Claude Code recommends a large context window (it has said 64k tokens or more; the setting is in
the Ollama app). Check that guide on ollama.com for what it recommends today.

**3. Tell Jarvis.**

```sh
jarvis-models local on
```

**You should see:** `local is on: qwen3-coder at http://localhost:11434.` and `Something answers there.` For another
model or address: `jarvis-models local on --model llama3.3 --url http://localhost:11434`. LM Studio: load a model,
start its server (Developer › Start Server), then `jarvis-models local on --model <its name> --url http://localhost:1234`.

**4. Check it.**

```sh
jarvis-models test local
```

**You should see** three ticks: a server answers, it has the model, and it answered a message the way Claude Code
talks to it. If not, the line with the cross says what to do (`ollama serve`, `ollama pull qwen3-coder`, or update
Ollama).

**5. Switch routing on**, if it isn't: `jarvis-models set routing on`.

What the local model then gets: **simple tasks that use no tools**, from calls the router is allowed to move (calls
that name no model, and features you gave the rule `auto`). For example, to let the spoken summary of a brief and
the day wrap be judged, so the short ones stay on your Mac:

```sh
jarvis-models rule 'brief-say' auto
jarvis-models rule 'eod' auto
```

Everything else stays on Claude. If Ollama isn't running, or the model fails a call, the task goes to Claude instead
and the reason is written down; nothing breaks because your Mac's model is asleep. (A call that asks for the local
model by name, as a chat does when you pick it in the menu, is the exception: it fails rather than go to Claude.)
`jarvis-models local off` stops using it.

## In Jarvis Chat

Jarvis Chat's model menu gets two things from this page:

- **Auto.** The router picks the model for each message, the way it does for Jarvis's own calls. Auto works in a chat
  whatever `routing` is set to: picking Auto in the menu is the switch.
- **Your local models that are switched on** (`jarvis-models local on`), by their label. Pick one and that
  conversation runs on it; what you pick by hand is never sent anywhere else.

Things to know:

- **Auto keeps a chat on the engine it began on.** Claude, Gemini and the local model each keep their own thread of a
  conversation: one hasn't seen what you said to another. So once a chat has an answer from one of them, Auto only
  chooses among that one's models (a quick question on the fast Claude model, a hard one on the strong one), and the
  thread is kept.
- **A chat can use tools** (files, your connectors), and a local model is weak at that. So Auto only sends a chat
  message to the local model when you have said the model can use tools: `"tools": true` on the model and
  `"tools": "any"` in `local_rule`, both in `~/.config/jarvis/models.json`. Otherwise pick the local model by hand in
  the menu when you want it.
- If the router can't answer, the chat uses Claude's usual model.

## Give one agent its own model

A rule says: calls with this name use that model.

```sh
jarvis-models rule 'eod' fast               # the day wrap on the fast model
jarvis-models rule 'do:routine:*' balanced  # every routine on the balanced one
jarvis-models rule 'do:night' deep          # the night shift always on the strongest
jarvis-models rule 'brief*' auto            # the brief's calls: judge each one
jarvis-models rule 'eod' none               # drop a rule
jarvis-models rule                          # list them
```

The name is the call's feature. `*` stands for anything; when two rules fit, the longer one wins. The names Jarvis
uses:

| What | Feature |
|---|---|
| Voice: the quick brain | `voice:key`, `voice:wake`, `voice:typed` |
| A background job you asked for | `do:voice`, `do:manual`, `do:look` |
| A routine (Mac) | `do:routine:<id>` (the id from `jarvis-routine list`) |
| Night shift | `do:night` |
| Morning brief | `brief`, `brief-email`, `brief-say` |
| Day wrap | `eod` |
| Meeting alerts | `meetings` |
| A product agent | `agent:<name>` (also `agent-seed:<name>`, `agent-compact:<name>`) |
| Agents review, its changes, quick chat | `do:agents-review`, `do:agents-apply`, `agents-chat` |
| Report fixer, PR review, Mac doctor | `report-fixer`, `pr-review`, `mac-doctor` |
| Look at this | `look` |

Not sure what a call is named? Run it once and look: `jarvis-models log` (or the `feature` in
`~/.local/state/jarvis/usage.jsonl`). A rule never sends a call to a model that can't do it: a call with tools isn't
given to a local model, whatever the rule says, and the reason is in the log.

## See what was picked

- **Before:** `jarvis-models explain "<what you'd ask>"`. It takes the call's details too:
  `jarvis-models explain --feature do:voice --tools some --permission-mode acceptEdits "tidy my Downloads folder"`.
- **After:** `jarvis-models log` lists the last calls the router looked at: when, which feature, how it judged the
  task, what it picked and what the script had asked for.
- **The raw record:** each call's line in `~/.local/state/jarvis/usage.jsonl` gains `route` (the model's name),
  `routed_model`, `routed_from` (what the script asked for, when it was moved), `engine`, `tier` and `type`; in
  `suggest` mode, `suggest` and `suggest_model` instead. `jarvis-stats` reads the same file as before.
- **The set-up:** `jarvis-models list`, and one line in `jarvis doctor`.

## Limits, said plainly

- **A local model is weaker with tools and connectors.** That is why it only gets tasks that use none. If yours
  handles tools well, say so in models.json (`"tools": true` on the model, and `"tools": "any"` in `local_rule`);
  expect to check its work.
- **Nothing leaves your Mac when a local model answers:** the prompt and the reply go to `localhost` only, and
  Claude Code's update checks, telemetry and error reports are switched off for that call. Your Claude account's
  connectors (Gmail, Calendar) aren't used on those calls. This is how the call is set up; it hasn't been watched on a
  real network yet (see the status at the top).
- **It is slower than it sounds** on a laptop. A big model can take minutes to load the first time.
- **The judging is rules, not understanding.** It will sometimes send a hard question that is phrased simply to the
  fast model. `explain` shows why; a rule or the table fixes it for good.
- **`routing` is for Jarvis's own calls.** In Jarvis Chat the model menu decides: a model you pick there is what that
  conversation uses, and Auto asks the router (see "In Jarvis Chat").
- **Built with stand-ins.** See the status at the top: tested without a real Ollama.
- **The headless server** doesn't install this yet; it keeps its own model settings (`JARVIS_REPORT_MODEL`).

## models.json, key by key

| Key | What it says |
|---|---|
| `routing` | `off`, `suggest` or `on` |
| `override_callers` | `true`: also judge calls whose script names a model and that no rule covers |
| `models` | name → `engine` (`claude` or `local`), `model`, `label`, `rank` (how strong: higher is stronger), `enabled`. A local model also has `url`, and may have `token`, `tools` (default false), `images` (default false) and `env` (extra environment for that model) |
| `table` | type → `simple` / `standard` / `complex` → model name; `default` is the row for any other type |
| `local_rule` | when a local model takes a task: `tiers`, `types`, and `tools` (`none`: only calls without tools) |
| `features` | your rules: feature glob → model name, or `auto` |
| `floor` | feature glob → the weakest model the router may pick for those calls by itself (`do:*` → `balanced`); a rule that names a model still wins |
| `pin` | features that never get less than their script asks for |

A models.json with a mistake in it (a missing comma) switches nothing on: routing behaves as off, every call runs as
its script asks, and `jarvis-models list` and `jarvis doctor` say what is wrong.

A model of another kind can be listed too, for example Gemini through the Antigravity command:
`"gemini": {"engine": "agy", "model": "gemini-4-neon-high", "rank": 2}`. Jarvis's own calls never go to it (they run
Claude Code); it is there for programs that ask the router to choose inside one engine (next section).

## For programs: `jarvis-models route`

Jarvis Chat and your own scripts can ask the router directly. The prompt goes in on stdin (or `--prompt-file`):

```sh
echo "Summarise this in a line: ..." | jarvis-models route --json --tools none
```

```json
{"name": "fast", "label": "Fast (Claude Haiku)", "engine": "claude", "model": "claude-haiku-5-5", "env": {},
 "type": "summarise", "tier": "simple", "why": "simple summarise task: ... → fast (claude-haiku-5-5)",
 "asked": "", "changed": true, "routing": "on", "feature": ""}
```

- `--feature F`, `--asked MODEL` (what the caller would use by itself), `--tools none|some`, `--permission-mode M`,
  `--images N`, `--resumes`.
- `--engine E` keeps the choice inside one engine (`claude`, `local`, or another of yours such as `agy`): the tier is
  still judged per prompt, but only models of that engine are candidates. A chat needs this, because each engine
  keeps its own conversation and a follow-up must not land on one that never saw the earlier messages. If no model
  of that engine is switched on and answering, it is routed as usual and `why` says so. With `--engine` the caller
  says it knows what that engine can do: a model's `tools` and `images` settings don't leave it out.
- `--asked` with the name (or model id) of one of your local models always answers that model, with its `env`: a call
  that asks for the model on this computer is never sent anywhere else, whatever the task, the rules or
  `override_callers` say. `why` says so when it isn't answering.
- `env` is what Claude Code needs in its environment for that model: empty for Claude, and for a local model
  `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN`, an empty `ANTHROPIC_API_KEY` and the model variables.
- `changed` says the model to use differs from `asked`. `routing` is the mode in models.json: `route` always answers
  what the router would pick; whether Jarvis's own calls follow it is up to that mode.
- It never fails its caller: on any error it exits 0 with the model that was asked for, and says why.

`jarvis-models list --json` gives `routing`, `models` (each with `name`, `label`, `engine`, `model`, `url` for a
local one, `enabled`, `available`) and `table`.
