# Which model does what

Jarvis can use more than one model, and pick one per task: a fast one for a quick question, a strong one for a hard
job, and a model that runs on your own computer for small things that should never leave it. It can also use the
other AI tools you pay for (ChatGPT, Gemini, an API key), put each where it fits, and carry on with them when Claude
is at its limit. This page says how to set that up, how a task is judged, and how to see what was picked.

**Status: nothing changes until you switch it on.** The router and everything around it are tested
(`tests/run.sh` section 2f, `tests/mac.sh`) with stand-ins: a pretend `claude`, and a small local server in place of
Ollama. The local model has also been run for real on one Mac (an M3 with 16 GB, Ollama 0.40, `qwen3.5:4b`, December
2026): that is where "The quick way" below comes from. LM Studio and Linux have not been run for real yet; if a step
doesn't do what it says, tell Jarvis ("the local model doesn't answer, fix it") and the fix goes back into the kit.

## The quick way: a model on this computer, to save Claude usage

One command installs it, connects it and measures it:

```sh
jarvis-kit setup-local              # Ollama, a model sized for this computer's memory, connected to Jarvis
jarvis-kit setup-local --routing    # the same, and switch the router on (simple questions go to it)
```

What it does, in order:

1. **Ollama.** On a Mac it installs Ollama with Homebrew if it isn't there and starts it now and at every login. (An
   Intel build of Ollama on an Apple Silicon Mac is skipped: it runs without the GPU.) On Linux it uses the Ollama
   you have; install it from [ollama.com/download](https://ollama.com/download) first.
2. **A model that fits.** By this computer's memory: under 12 GB `qwen3.5:2b`, under 16 GB `qwen3.5:4b`, under 48 GB
   `qwen3.5:9b`, otherwise `qwen3.5:35b`. On 16 GB that is the stronger 9B (see what we measured, below). It then
   measures it, and **when a size it picked writes under 12 tokens a second here it steps down** (9B → 4B → 2B) and
   measures again: what counts is the memory that is free beside your open apps, not the memory the computer has. A
   model you name yourself is kept, with a warning. Another one: `--model NAME` (the list is on ollama.com/library), or
   `JARVIS_LOCAL_MODEL=NAME` in `~/.config/jarvis/kit.env`. It is a download of a few GB.
3. **Room for a conversation.** It makes a copy called `jarvis-local` with a 32,768-token window (Ollama's default is
   4,096).
4. **Connected to Jarvis twice**, in `~/.config/jarvis/models.json`:
   - `ollama`: spoken to directly, with thinking off. This is the one the router uses for **simple questions that
     need nothing but an answer** (reword this, summarise that in a line). It answers in a few seconds.
   - `local`: the same model in Jarvis Chat's model menu, marked `"chat": "plain"`: it only answers (no tools, no
     files, a two-line instruction in place of Claude Code's own).
5. **Measured.** It times one answer and says how many tokens a second you get. Under about 12, it tells you to try
   a smaller model.

With `--routing` it also sends **five calls that are only text** to this computer, with Claude as the fallback when
the model isn't running or fails: `brief-say` (the brief read aloud), `eod` (the day wrap), `whereami` ("where was
I?"), `insights` (usage tips) and `interview` (the daily question). They read your own day (tasks, commits, jobs), so
they also never leave your Mac. A rule you already set for one of them is kept. Everything that uses tools, the web,
your screen or acts on something stays on Claude: the voice's quick brain, jobs, agents, the brief itself (Gmail,
Calendar), routines (a wrong schedule would run at the wrong time), pull request reviews.

Then, unless you passed `--routing`:

```sh
jarvis-models set routing on        # let the router use it (off again: jarvis-models set routing off)
jarvis-models ask "Reword this politely: send me the report today."
jarvis-models savings               # after a few days: how many calls never touched Claude
```

**What goes where once routing is on**

| The call | Goes to |
|---|---|
| A simple question that needs nothing but an answer (no tools, nothing continued) | the model on this computer |
| A chat in Jarvis Chat on Auto, a background job, an agent, anything with tools or files | Claude, as before |
| A spoken question (`voice:*`) | Claude's fast model (`--routing` adds that rule, so speech never waits on a model that is loading) |
| A simple question while Claude is at its usage limit | the model on this computer, instead of waiting |

**What we learned running it for real** (so you don't have to):

- **Memory decides everything.** A model that fits in *free* memory writes 20 tokens a second or more on a 16 GB M3;
  one that doesn't fit writes 1 or 2. Bigger models "squeezed" to fit (flash-split builds that read from the SSD) were
  unusable on that Mac. Pick the size that fits beside your open apps, not the biggest that loads.
- **...but only when it is free.** On a 16 GB M6 running a browser, the scheduled agents and a few services (7% of
  memory free, December 2026), the 9B wrote 4 tokens a second and made the whole Mac swap; a real day wrap took 5½
  minutes. The 4B there: 21 tokens a second, the same 7 of 8 short checks right (both missed the same date sum), the
  day wrap in 6 to 11 seconds, and better Portuguese. That is why a slow pick now steps down by itself.
- **On 16 GB the 9B earns its place.** On that M3, with the usual apps open, `qwen3.5:9b` got 16 of 16 short
  checkable questions right (sums, dates, extraction, translation) where `qwen3.5:4b` got 12, at 19 tokens a second
  against 23, using 7.9 GB against 4.9 GB. That is why 16 GB gets the 9B. `setup-local` tells you the speed it
  measured; if it is slow on yours, `--model qwen3.5:4b`.
- **The window costs nothing here.** With Ollama's MLX runner, a 32,768-token window and an 8,192-token one used the
  same memory and wrote at the same speed, so a smaller window buys nothing.
- **From inside a sandbox it looks switched off.** A tool that runs sandboxed (codex in Jarvis Chat, by default) has
  no network, so `localhost:11434` "isn't running" for it. See `JARVIS_CHAT_CODEX_ACCESS` in Jarvis Chat's README.
- **Thinking off.** A small model that thinks first took a minute to write one line; with thinking off, a second.
  `setup-local` sets that (`"body": {"reasoning_effort": "none"}` for the direct one; for the one in Jarvis Chat,
  `MAX_THINKING_TOKENS=0` and `CLAUDE_CODE_EXTRA_BODY={"thinking":{"type":"disabled"}}` in its `"env"`). It takes
  both: with only the first, Claude Code leaves "thinking" out of what it sends, Ollama then thinks by default, and
  a two-line answer took 60 to 85 seconds where it takes 4 with the second one. A local model you set up before
  this: run `jarvis-kit setup-local` again, or add that line to its `"env"` in `~/.config/jarvis/models.json`.
- **Not through Claude Code's full prompt.** Claude Code sends about 20,000 tokens of instructions and tools with
  every message. A small model takes a minute to read that and then tries to run a command to work out 2x5. That is
  why the router's pick is the direct one, and why the Jarvis Chat entry is `"chat": "plain"`.
- **It is a small model.** Good for rewording, translating, short summaries and quick questions. It gets facts wrong
  more often than Claude and can't do agent work. Everything else stays on Claude.

To stop using it: `jarvis-models local off && jarvis-models disconnect ollama`. To remove the download:
`ollama rm jarvis-local` and `ollama rm <the model>`.

## The short version

```sh
jarvis-models list                          # your models, and which model takes what
jarvis-models explain "summarise this email in two lines"     # which model would get that, and why
jarvis-models set routing suggest           # change nothing yet: only write down what it would pick
jarvis-models log                           # ...and read it, after a day
jarvis-models set routing on                # let it choose
```

And for a model on your own Mac, `jarvis-kit setup-local` (above) does all of this for you; by hand it is:

```sh
brew install ollama                         # once
ollama serve                                # leave it running (or open the Ollama app instead)
ollama pull qwen3-coder                     # in another Terminal window: the model itself, several GB
jarvis-models local on                      # tell Jarvis it is there
jarvis-models test local                    # does it answer?
```

And for the other AI tools you have (see "More than Claude" below):

```sh
jarvis-models connect                       # what is on this computer, and what is connected
jarvis-models connect --all                 # connect what was found
jarvis-models ask "Translate to Portuguese: see you on Monday"     # whichever fits best answers
jarvis-models savings                       # how much never touched Claude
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
| `deep` | the strongest, for hard work | Claude Opus (`claude-opus-5-6`) |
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

## More than Claude: your other AI tools

Claude doesn't have to be the only thing Jarvis can hand work to. If you pay for ChatGPT, have a Google account with
Gemini, run a model on your Mac, or hold an API key somewhere, Jarvis can connect them and choose, call by call, where
a task fits best. The point is twofold: small jobs stop using up Claude's allowance, and Jarvis keeps answering when
Claude is at its limit.

**Status: new, and built with stand-ins.** The commands each tool is run with are the ones its own documentation and
source give today (`codex exec`, Gemini's non-interactive mode, the Antigravity command the way Jarvis Chat already
runs it, the OpenAI chat API that Ollama and LM Studio serve). None of them has been run for real from here: the tests
use pretend versions that write down what they were given. `jarvis-models test <name>` makes one small real call on
your Mac and says what is wrong if it doesn't answer.

### 1. See what is there, and connect it

```sh
jarvis-models connect
```

**You should see** three groups: command-line tools you are signed in to (`codex`, `gemini`, `agy`), a model on this
computer (Ollama, LM Studio), and services paid per use with an API key; each says whether it was found.

```sh
jarvis-models connect --all        # everything found: the command-line tools, and a local server that answers
jarvis-models connect codex        # or one at a time
jarvis-models connect ollama       # the model Ollama already has (--model NAME for another one)
jarvis-models connect openai --model <a model's name>     # paid per use; then: jarvis-models key openai
jarvis-models test codex           # one small call: does it answer?
```

| Tool | What it is | Whose allowance | Takes, as connected |
|---|---|---|---|
| `codex` | ChatGPT, through OpenAI's Codex command line | your ChatGPT plan | simple and standard **code** questions |
| `gemini` | Gemini, through Google's Gemini command line: `gemini-flash` and `gemini-pro` | your Google account or plan | `gemini-flash`: simple and standard **summaries** and **research**; `gemini-pro`: nothing by itself |
| `agy` | Gemini, through the Antigravity command line | your Antigravity sign-in | simple and standard summaries and research |
| `ollama`, `lmstudio` | a model on this computer, spoken to directly | free, and nothing leaves your Mac | **simple** tasks of any kind, up to a few pages of text |
| `openai`, `google`, `mistral`, `groq`, `deepseek`, `openrouter`, `xai`, `api --url ...` | any service that speaks the OpenAI chat API | paid per use, with your key | nothing by itself |

Those starting points are how each tool is commonly used, not a verdict; you say what each takes:

```sh
jarvis-models give gemini-flash summarise research write --up-to standard
jarvis-models give codex code --up-to complex       # ChatGPT takes all code questions
jarvis-models give ollama anything                  # simple tasks of any kind (the default)
jarvis-models give gemini-pro nothing               # only when you name it, or by a rule
jarvis-models list                                  # who takes what, cheapest first
```

An API key is never typed into models.json or shown: `jarvis-models key openai` asks for it (or reads it from
stdin) and keeps it in `~/.config/jarvis/keys/`, a folder only you can read. A variable works too: `"key_env"`
names it (`OPENAI_API_KEY`, in your environment or in `kit.env`).

The key has to be one for that service's API, which is not always the key its other products hand out. xAI is the
usual case: its API takes keys that start with `xai-`, from console.x.ai, and a key or token from Grok Build (they
start with `grok_` or `crsr_`) is refused. When a service refuses a key, `jarvis-models has <tool>`,
`jarvis-models test <name>` and Jarvis Chat's Settings say that it is the key, in the service's own words, and whose
key it is when they can tell. A model is named by its id, the way the service writes it (`grok-4.7`, not "Grok 4.7"):
`jarvis-models has <tool>` lists them once the key is right.

### 2. What the others can take, and what stays Claude's

Your other tools get **a prompt, and give back an answer. Nothing else.** No tools of Jarvis's, no files, no Gmail
or Calendar, no memory of an earlier conversation. So they are offered only calls that need exactly that:
summarise this, translate that, classify, rewrite, explain this snippet, answer this question.

Everything that acts stays on Claude Code, where the permissions, the refused tools and your connectors are:
background jobs, routines, the voice's quick brain, your product agents. For those, the router still chooses among
Claude's own models (a lookup on Sonnet rather than Opus), as before.

Two honest consequences:

- Most of what Jarvis does in a day uses tools, so most of it stays on Claude. What moves is the text work: the
  spoken summary of a brief, the day wrap, anything you or your scripts ask with `jarvis-models ask`.
- A script that names its model keeps it until you say otherwise. To let the text-only calls be judged:

```sh
jarvis-models rule 'brief-say' auto
jarvis-models rule 'eod' auto
```

### 3. How the choice is made

For a call that only needs an answer, with routing on:

1. The task is judged as before: a type (summarise, write, code, research, chat, ops) and a tier (simple, standard,
   complex).
2. **The models that take that kind of task come first, cheapest first:** one on this computer, then a plan you
   already pay for, then one paid per use. Among equals, the one whose list names that type.
3. A model is skipped, and `why` says so, when it is switched off, not installed, not signed in or not answering;
   when the prompt is longer than it reads (`max_chars`); or when its last call failed.
4. If none of them takes it, **Claude's table decides**, exactly as before.

```sh
jarvis-models explain "Summarise this email in two lines: ..."     # which model, and why
```

**When one fails**, the call goes to the next choice and in the end to Claude; the caller gets its answer either
way. The tool is left alone for a few minutes; one that said its own limit was reached, for an hour (all models of
that tool: they share one sign-in).

### 4. When Claude is at its limit

Until now, once Claude answered "usage limit reached", every Jarvis call waited for the reset. With routing on and
another model connected, a call that only needs an answer **goes to one of the others instead** (the one that takes
that kind of task, else the nearest in strength, cheapest first; never one that is paid per use unless you gave it
work). A local model you switched on (`jarvis-models local on`) counts as one of the others here: that run goes to
its server on your computer, not to Anthropic. Calls that need tools, and your product agents, still wait. To keep
the old behaviour: `"spill": false` in models.json.

### 5. Ask it yourself

```sh
jarvis-models ask "Translate to Portuguese: see you on Monday"
git diff | jarvis-models ask "Review this diff for bugs"
jarvis-models ask --model codex "Explain this regex: ^\d{4}-\d\d$"
jarvis-models ask --why "Summarise this in a line: ..."            # only say which model would get it
```

`ask` hands one question to whichever of your models fits (or the one you name), and prints the answer. It works
whatever `routing` is set to: asking is the switch. A model you name is never swapped for another one.

### 6. Let ChatGPT do a code job

Everything above is about calls that need nothing but an answer. One tool can do more: the Codex command line can
edit files and run commands, so a background code job can run on your ChatGPT plan instead of Claude.

```sh
jarvis-do --engine codex --cwd ~/Work/shop "fix the failing checkout test"
```

**You should see** the job id, and later the same spoken line, notification and report as any other job, with
"ChatGPT (codex) made the change; Jarvis committed it" at the end. `jarvis-jobs log <id>` shows its steps.

- It works on the job's own fresh branch, like a Claude job. Nothing is pushed or merged.
- It runs inside Codex's own sandbox: it can write in the repository (and each `--add-dir`) and nowhere else, and it
  has **no network**. A job that has to install packages or fetch something says so in its report instead.
- It has no mail, calendar, Mac control or approvals. It can't commit either (the sandbox keeps `.git` read-only), so
  Jarvis commits what it leaves when it finishes. What a failed or stopped run left is set aside as a git stash.
- It only takes a job in a git repository. `--no-send`, `--only-edit`, `--read-only`, `--tools` and `--deny` are rules
  for Claude's tools, so a job with one of them is refused with `--engine codex` and nothing starts.
- If codex fails (not signed in, its plan's limit), the job fails and says why. It is not run on Claude instead.

To send every code job that fits to ChatGPT without the option, add this to `~/.config/jarvis/kit.env`:

```sh
JARVIS_DO_ENGINE="codex"
```

Research jobs, narrow jobs and jobs outside a repository still go to Claude, and so does everything while ChatGPT
isn't connected. `--engine claude` keeps one job on Claude. Without the setting nothing changes.

### 7. Let another provider's model do the work, through Claude Code

Some providers' servers speak the same language as Anthropic's (the Anthropic Messages API). Claude Code can be
pointed at one of them, and then that provider's model works like a Claude model does: it reads the code in a folder,
edits files, runs commands, uses your MCP servers and keeps a conversation. DeepSeek has such a server; for another
provider, give its address with `--url`.

```sh
jarvis-models connect deepseek --agent --model <its strong model> --small-model <its light model>
jarvis-models key deepseek          # paste the key when asked (or put DEEPSEEK_API_KEY in kit.env)
jarvis-models test deepseek         # one small message to each of the two models
```

**You should see** `deepseek is connected`, then two ✓ lines from `test` and a line that says how it may act by
itself. Then use it, by name:

```sh
jarvis-models code deepseek                                   # Claude Code itself on that model, in this folder
jarvis-do --model deepseek --cwd ~/Work/shop "fix the failing checkout test"     # a background job
jarvis-models rule 'do:routine:tidy' deepseek                 # every run of one feature
```

In Jarvis Chat it is in the model menu, under its label. `--small-model` is the provider's lighter model: Claude Code
uses it for the small requests of a run (a title, a summary), which keeps a run cheap.

- **Nothing goes there by itself.** The router never picks it, not even while Claude is at its usage limit: a call
  names it, or a rule of yours does. `jarvis-models give` refuses it for the same reason.
- **What it is sent leaves this computer and is paid per use:** the prompt, every file it reads and the result of
  every tool it uses go to that provider, under your account with them. So does what Claude Code puts at the start
  of every conversation: your CLAUDE.md files, and the names and descriptions of your skills and agents. Don't point
  it at a folder or a tool whose contents that provider shouldn't see.
- **Your Claude account's connectors aren't there** (Gmail, Calendar, Drive and the others you connected on
  claude.ai): Claude Code switches them off when it isn't talking to Anthropic. The MCP servers set up on this
  computer are there.
- **Nobody checks what it does.** On Claude, the permission mode "auto" has each command looked at before it runs.
  That check is Anthropic's and can't see a run on another provider, so Claude Code refuses every command in that
  mode there. A model connected with `--agent` therefore says itself how it may act, in models.json:

| Key | As connected | What it means |
|---|---|---|
| `permission_mode` | `acceptEdits` | Claude Code's mode for a call that came in "auto" (or with none): edits in the folder of the call are accepted; anything else needs a rule |
| `sandbox` | `true` | its commands run inside the operating system's sandbox (on a Mac and on Linux), so they need nobody to allow them: they write only in the folder of the call, reach no network host, and can't read the kit's settings and keys (`~/.config/jarvis`) or Claude Code's own. Nor any `.env` file under your home folder. The tools that read files (Read, Grep, Glob) are kept out of all of those too, and out of `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.config/gh`, `~/.netrc` and `~/.npmrc`, whatever the call allows. Instead of `true`, Claude Code's own `sandbox` settings, laid over those: `{"network": {"allowedDomains": ["github.com", "registry.npmjs.org"]}}` |
| `allow` | none | tool rules it may use without being asked, as Claude Code writes them: `["mcp__hub", "Bash(gh pr view:*)"]`. An MCP server is allowed by its name (`mcp__<server>`) |
| `deny` | none | tool rules it is never allowed, whoever calls it: `["mcp__vault"]` keeps a whole MCP server away from it |

  A call that names its own mode (a background job has `acceptEdits` and its own list of tools; a read-only job is
  narrower still) has already decided what it may do, so the model's mode and `allow` add nothing to it. It gets
  narrower: its commands go inside the sandbox, and `deny` holds. A job that accepts edits still has its commands
  run by themselves there (they can write nowhere but the job's folders and reach no network); a stricter call
  doesn't. So `jarvis-do --model deepseek` builds and tests in its folder, minus the network, minus what you deny,
  and minus mail and calendar. Give a job an MCP server with `--tools mcp__<server>`.
- **It can still read other folders of yours.** The sandbox keeps it from writing outside the folder of the call
  and from your keys and `.env` files, not from reading another project on this computer, and what it reads goes to
  the provider. Where that matters, close more with Claude Code's own `sandbox` settings (`filesystem.denyRead`).
  To have it look at one project and nothing else, use `jarvis-models review` (below).
- **Without a sandbox it doesn't start.** Where the sandbox can't run (it needs `bubblewrap` and `socat` on Linux, and
  isn't there on Windows), Claude Code refuses to start rather than run commands unchecked. Take `"sandbox"` out of
  the model in models.json if you accept that; then only the tools you `allow` run.
- **Jarvis Chat** runs its chats in the mode `JARVIS_PERMISSION_MODE` says ("auto" when it isn't set). With "auto"
  the model's own way above is what counts; with another mode, that mode is kept and the chat only gets narrower.
- Switch it off and on with `jarvis-models local off --name deepseek` / `on`; take it out with
  `jarvis-models disconnect deepseek`. Built against Claude Code 2.1 and checked with DeepSeek's server.

#### A review of one project, and nothing else

To have such a model read one project without opening the rest of this computer to it:

```sh
jarvis-models review deepseek --cwd ~/Work/shop --dry-run     # what it would be handed; nothing is sent
jarvis-models review deepseek --cwd ~/Work/shop               # the review, printed
jarvis-models review deepseek --cwd ~/Work/shop --base main "the checkout code"   # only what changed since main
jarvis-models review deepseek --cwd ~/Work/shop --out ~/shop-review.md            # also written to that file
```

**You should see** first what it gets (`gets a copy of ~/Work/shop: 412 files git tracks, 3.1 MB`), what was left
out and where it goes, then the review: what must be fixed and what should be, each with its file and line.

- **It gets a copy, not the folder.** The copy holds what git tracks in that folder and the new files git doesn't
  ignore, as they are now. It is made in a temporary folder and deleted when the review is done. For part of a
  project, point `--cwd` at a folder inside it. A folder git doesn't know is copied whole, minus `node_modules` and
  the like.
- **Keys stay behind.** Left out: `.env` files, key files by their name (`*.pem`, `id_rsa`, `credentials.json` ...),
  any file with a private key or a provider's token inside, files over 1 MB, pictures and other files that aren't
  text, links, and what git ignores. The first lines name them. A key written in a way the check doesn't know still
  goes along with its file: `--dry-run` shows what is in the copy before anything is sent.
- **It only reads, and only there.** Claude Code runs in the copy with its three tools that read files, kept to
  that folder: no commands, no edits, no network, no MCP servers. Your own Claude setup isn't sent either (CLAUDE.md,
  memory, skills, agents, plugins, hooks): the model gets the review's brief, your request and the files it opens.
- **Any model Claude Code runs can review this way:** `jarvis-models review deep --cwd ...` is the same review on
  Claude. A model that only answers a prompt can't open files, so it is refused.
- **You can see what it opened.** In a terminal each file is named as the model opens it, and the last line says how
  many of the files it opened. `--json` gives a program the review with what was handed over, what was left out
  and the list of files it opened.
- It is one call, written in the usage file as `review:<name>`. A large project takes a while (a provider's strong
  model took eleven minutes on 229 files); after 30 minutes it is stopped (`--timeout SECONDS` changes that).
- It needs a Claude Code that knows `--restricted` (checked with 2.1.358). An older one is refused with a line that
  says to update it: the review is never run another, wider way.

### 8. See what it saved

```sh
jarvis-models savings          # the last 7 days (jarvis-models savings 30 for a month)
```

**You should see** how many of Jarvis's calls never touched Claude, by model, how many of those ran while Claude was
at its limit, and how many ran on a lighter Claude model than their script asks for. It counts calls (and tokens,
when a tool reports them); it can't know how much of your Claude plan's allowance that is.

### What to know

- **What you connect sees the prompt.** A call that goes to ChatGPT or Gemini goes to that company, under your
  account with them. A model on this computer is the one that keeps everything here; `give` and your rules decide
  who gets what. A call that asks for the local model by name is never sent anywhere else.
- **Each tool runs in an empty folder of its own**, and codex in its read-only mode: it is handed the prompt, not
  your files. The one exception is a code job you hand to ChatGPT yourself (section 6).
- **Jarvis Chat's model menu** still offers Claude, Gemini (Antigravity) and a local model run through Claude Code,
  and now a model Claude Code runs on another provider's server (section 7). The other tools answer one prompt at a
  time, with no thread for a chat to stay on, so they aren't in that menu.
- **A local model, two ways.** `jarvis-models connect ollama` talks to it directly: light and quick, for answers
  only (this section). `jarvis-models local on` (the section above) runs it inside Claude Code, which can let it use
  tools if you say so, but sends it a much longer prompt. You can have both.
- **Any other command-line tool:** `"engine": "cli"` with your own command, for example
  `"mine": {"engine": "cli", "model": "x", "command": ["mytool", "--model", "{model}"]}`. The prompt goes in on
  stdin (or where `{prompt}` is); the answer is what it prints (or the file `{out}`).

## In Jarvis Chat

**Settings › Models** (⌘, on a Mac) is section 1 to 3 of "More than Claude" as a window: every tool, local server and
key service with a Connect button, what each connected model takes, Test, Disconnect, the routing switch, and the
switch that puts your local model in the chat's model menu. A service with a key asks for it in a form; the key is
handed to `jarvis-models key` on its standard input and the app keeps no copy. The window only runs the commands on
this page (`connect`, `disconnect`, `key`, `give`, `test`, `local`, `set routing`), plus two made for it:

```sh
jarvis-models connect --json          # everything the window shows: tools, what was found, each model, the routing
jarvis-models has ollama --json       # which models a server or service offers
jarvis-models has xai --json --key-stdin < keyfile   # the same, asked with a key that is kept nowhere
```

Jarvis Chat's model menu gets three things from this page:

- **Auto.** The router picks the model for each message, the way it does for Jarvis's own calls. Auto works in a chat
  whatever `routing` is set to: picking Auto in the menu is the switch.
- **Your local models that are switched on** (`jarvis-models local on`), by their label. Pick one and that
  conversation runs on it; what you pick by hand is never sent anywhere else.
- **ChatGPT and Gemini**, when `codex` or `gemini` is installed and signed in. Pick one and the whole conversation
  runs on that tool, with its own thread, steps and your plan's allowance (see the Jarvis Chat README); your
  connections stay with Claude. Auto never moves a chat onto them.

Things to know:

- **Auto keeps a chat on the engine it began on.** Claude, Gemini, ChatGPT and the local model each keep their own thread of a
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
- **Your other tools only answer.** Anything that uses tools, files or connectors stays on Claude Code, so the bulk
  of a day's work still runs there (see "More than Claude"). They are built to each tool's documented command line
  and tested with stand-ins, not with the real tools.
- **`routing` is for Jarvis's own calls.** In Jarvis Chat the model menu decides: a model you pick there is what that
  conversation uses, and Auto asks the router (see "In Jarvis Chat").
- **Built with stand-ins.** See the status at the top: tested without a real Ollama.
- **The headless server** doesn't install this yet; it keeps its own model settings (`JARVIS_REPORT_MODEL`).

## models.json, key by key

| Key | What it says |
|---|---|
| `routing` | `off`, `suggest` or `on` |
| `override_callers` | `true`: also judge calls whose script names a model and that no rule covers |
| `models` | name → `engine`, `model`, `label`, `rank` (how strong: higher is stronger), `enabled`. Engines: `claude`; `local` (Claude Code pointed at a server on this computer); and your other tools, which only answer: `api` (a server that speaks the OpenAI chat API: `url`, `key_env`), `codex`, `gemini`, `agy`, `cli` (`command`). Those may have `takes` (`types`, `tiers`: what it is given ahead of Claude), `cost` (`free`, `plan`, `metered`: cheapest first) and `max_chars` (the longest prompt it gets). A local model also has `url`, and may have `token`, `tools` (default false), `images` (default false) and `env` (extra environment for that model) |
| `table` | type → `simple` / `standard` / `complex` → model name; `default` is the row for any other type |
| `local_rule` | when a local model takes a task: `tiers`, `types`, and `tools` (`none`: only calls without tools) |
| `features` | your rules: feature glob → model name, or `auto` |
| `floor` | feature glob → the weakest model the router may pick for those calls by itself (`do:*` → `balanced`); a rule that names a model still wins |
| `pin` | features that never get less than their script asks for |
| `spill` | `false`: while Claude is at its usage limit every call waits, as before. As shipped (true), a call that only needs an answer goes to another of your models |

A models.json with a mistake in it (a missing comma) switches nothing on: routing behaves as off, every call runs as
its script asks, and `jarvis-models list` and `jarvis doctor` say what is wrong.

A model of your other tools is listed the same way, for example Gemini through the Antigravity command:
`"gemini": {"engine": "agy", "model": "gemini-4-neon-high", "rank": 2}` (`jarvis-models connect agy` writes one).
Without `takes` it is given nothing by itself: a rule, its name, or Claude's limit sends work there. Programs can
also ask the router to choose inside one engine (next section).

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
- `--runs all` says the caller can hand this call to any of your tools, because it needs nothing but an answer.
  Only then can the answer be one of them, with `"run": "direct"`: don't start Claude Code for it, pipe the prompt
  to `jarvis-models run <name> [--system-file F] [--json]` instead (`{"ok", "text", "error", "in", "out", "ms"}`).
  Without `--runs all` the answer is always a model Claude Code runs, as before. `--without claude` leaves Claude
  out (it is at its limit). `jarvis-claude` does all of this for Jarvis's own calls.
- `--engine E` keeps the choice inside one engine (`claude`, `local`, or another of yours such as `agy`): the tier is
  still judged per prompt, but only models of that engine are candidates. A chat needs this, because each engine
  keeps its own conversation and a follow-up must not land on one that never saw the earlier messages. If no model
  of that engine is switched on and answering, it is routed as usual and `why` says so. With `--engine` the caller
  says it knows what that engine can do: a model's `tools` and `images` settings don't leave it out.
- `--asked` with the name (or model id) of one of your local models always answers that model, with its `env`: a call
  that asks for the model on this computer is never sent anywhere else, whatever the task, the rules or
  `override_callers` say. `why` says so when it isn't answering.
- `env` is what Claude Code needs in its environment for that model: empty for Claude, and for a local model
  `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN`, an empty `ANTHROPIC_API_KEY` and the model variables. For a model on
  another provider's server the token is your key for it: keep the answer out of logs.
- `args`, only for a model on another provider's server: more options for Claude Code, to put after your own (the
  last one of a kind is the one it takes). They say how it may act there; which ones you get depends on the
  `--permission-mode` you pass (section 7 of "More than Claude"). `--asked` with such a model's name always answers
  that model.
- `changed` says the model to use differs from `asked`. `routing` is the mode in models.json: `route` always answers
  what the router would pick; whether Jarvis's own calls follow it is up to that mode.
- It never fails its caller: on any error it exits 0 with the model that was asked for, and says why.

`jarvis-models list --json` gives `routing`, `models` (each with `name`, `label`, `engine`, `model`, `url` for a
local one, `enabled`, `available`, and now `cost`, `here` and, when it has one, `takes`), `table` and `spill`.
