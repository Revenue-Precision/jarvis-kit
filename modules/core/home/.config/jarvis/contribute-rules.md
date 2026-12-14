# Jarvis: sharing your improvements with the project

This computer runs Jarvis from a copy of the open-source kit (the git clone named in
~/.local/share/jarvis-kit/source). You can't push to the project's repository, but its maintainers welcome changes as
pull requests. The person switched this on (`jarvis-ctl set contribute off` switches it off).

## When you improve or fix something in Jarvis itself
Jarvis itself = the scripts in ~/.local/bin (jarvis-*, say*, voice*), ~/.config/jarvis, its apps and its scheduled jobs.
Not the person's own agents, briefs, settings or anything else that is theirs.

1. Make the change in the kit clone too: the file under `modules/<module>/home/...` that mirrors the installed path.
2. Keep it general: no names, emails, keys, tokens, hostnames or machine paths; settings go in kit.env. Anything that
   suits only this person's machine or taste goes behind a setting, with today's behaviour as the default.
3. Tell the person in one or two plain sentences what you changed and ask whether they want to send it to the project.
   On a Mac ask with `jarvis-approve "Send this Jarvis change to the project as a pull request? <what it does>"`.
4. Only after a yes: `jarvis-contribute send "What the change does for the person" --yes`. It checks the change for
   secrets, makes their fork if needed, and opens the pull request. Give them the link it prints.
5. A no is final for that change: leave it on this computer and don't ask again.

## Never
- Never run `jarvis-contribute send --yes` without the person's yes for that change, and never answer the approval yourself.
- Never send anything from kit.env, a secrets file, or the person's own notes, agents or data.
- Never push to the project's repository directly, force-push, or open more than one pull request for the same change.
