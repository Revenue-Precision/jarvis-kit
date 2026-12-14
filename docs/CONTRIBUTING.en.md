[Português](../CONTRIBUTING.md)

# Contributing to Jarvis

Jarvis is open source ([MIT](../LICENSE) licence) and gets better through the people who use it. There is no paid
version: everything that lands in this repository stays open to everyone. Write in Portuguese or English.

## Ways to help

- **Say what doesn't work**: open an [issue](https://github.com/Revenue-Precision/jarvis-kit/issues/new/choose) with your computer (Mac, Windows, Linux) and what happened.
- **Ask or propose an idea**: use [Discussions](https://github.com/Revenue-Precision/jarvis-kit/discussions).
- **Send an improvement**: a pull request from your fork. Issues labelled `good first issue` are good places to start.
- **A security problem**: privately, as [SECURITY.md](../SECURITY.md) says.

## Sending an improvement

### The simplest way: ask your Jarvis

If you improved Jarvis on your computer, it can send the change for you:

```bash
jarvis-contribute status                       # what changed in your copy
jarvis-contribute send "What the change does"  # checks it, shows it, asks, and opens the pull request
```

The command checks that nothing secret is in the change, makes your fork on GitHub if you have none, pushes the change
on its own branch and opens the pull request. Nothing leaves your computer without your yes. It needs `git` and `gh`,
signed in (`gh auth login`).

Want Claude to offer this whenever it improves Jarvis? `jarvis-ctl set contribute on` (off until you switch it on; it
always asks before sending).

### By hand

1. Fork the repository and branch from `main` (or from `mac` / `windows` if the change is only for that system).
2. Change the file under `modules/<module>/home/...`, which mirrors the installed path. New apps go in `modules/desktop/apps/<name>/`.
3. Run `bash tests/scrub.sh` and `bash tests/run.sh`.
4. Open the pull request and say what changes for the person using Jarvis and how you tested it.

## What we ask of every change

- **Nothing personal**: no names, emails, keys, tokens, hostnames or paths from your machine. Settings go in `kit.env`.
- **What is only yours stays optional**: anything that only suits your hardware or taste goes behind a setting or a profile, with today's behaviour as the default. Don't change what other people's machines do by default, and don't remove someone else's feature.
- **A line in `CHANGELOG.md`** for anything a person would notice.
- **A plain one-line commit message** saying what changes for the person using it.

## What happens next

Every pull request runs automatic checks (personal data, syntax, tests) and is reviewed by someone on the team before
it goes in. A failure that was already there doesn't block you; a new one does. Contributors are named in
`CHANGELOG.md`.

By contributing you agree that your contribution is under the project's MIT licence.

## The branches

`main` is the reference version; `mac`, `windows` and `linux` are the branches for each system. Changes reach `main`
through a pull request.
