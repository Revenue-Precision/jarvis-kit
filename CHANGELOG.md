# Changelog

## [0.1.0] - 2026-11-11

First packaging of Alex's Jarvis setup as jarvis-kit.

### Added
- Modules **core**, **agents**, **work**, **desktop**, **self** (opt-in), and the **profile-alex** preset.
- `install.sh`: dependency check, questions (name, voice, modules, work settings, optional units), writes
  `~/.config/jarvis/kit.env`, copies files and fills templates, keeps your existing config, backs up whatever it
  replaces, checks the Jarvis keys against your current binds and writes them to their own included
  `~/.config/hypr/jarvis-kit.lua`, enables the HUD/panel plugins, installs and enables user units. Has `--dry-run`, plus
  `--no-systemd`, `--no-hypr`, `--no-plugins` and `--yes`. A HOME that isn't your login home is never allowed to touch
  the live session.
- `jarvis-kit uninstall` (removes and restores from the manifest), `doctor`, `render`, `setup-voice`, `setup-wake`,
  `setup-gestures`, `status`.
- `tests/scrub.sh` (secrets and personal-data check) and `tests/run.sh` (dry run and throwaway-HOME installs).

### Changed (compared with Alex's live scripts)
- Personal values (name, voice name, paths, company, people, repos, GitHub org, Vercel team, Supabase project,
  Discord names, Chrome app ids) now come from `kit.env` or a config file instead of being hard-coded; `/home/<user>`
  paths are `$HOME`.
- **Reader** (`jarvis-brief`): the brief/day-wrap window is titled "Morning brief · DATE" / "Day wrap · DATE" (agent
  reports "Jarvis · NAME") and opens on the workspace you're on, focused. It used to be titled "Omarchy" and could
  appear on another workspace.
- `morning-brief`: without the work module it's a local brief (tasks, yesterday's work, night shift) with no tools.
  The Gmail/Calendar version is `prompt-work.txt` in the work module.
- `voice-command`: fixed an apostrophe in the instruction prompt that made bash drop the whole prompt (see
  `docs/live-fixes.md`); also reads `shortcuts.d/*.md`, so modules can add shortcuts.
- `jarvis-emily-fixer` became `jarvis-report-fixer`, configured by `JARVIS_FIXER_*`.
- `jarvis-backlog` reads section → agent/repo from `~/.config/jarvis/backlog.json`.
- The bar panel's Sessions row is built from `agents.json`. The HUD/panel plugin ids are `jarviskit.hud` / `jarviskit.panel`.
- `jarvis-ctl`'s battery check finds any mains adapter, instead of only `ACAD`.
- `jtask`: tasks that aren't Claude's belong to you, whatever owner name older lists stored.

### Not included
- `jarvis-regen-agueda` (a one-off with a customer address), the flavour-sync and voice-corpus units (they depend on
  `~/Work/omarchy-flavour` and `~/Work/voice`), and anything under `~/.local/share/jarvis`, `~/Work/voice`, Claude
  memory/projects, `.env` files or keys.
