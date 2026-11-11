# What the Hub can read from the Jarvis server (and what Jarvis expects from the Hub)

The server Jarvis doesn't talk to people. Everything it has to say is written as files on the server; the Hub
(Revenue-Precision/rp-builder) can read them later. Nothing here requires a change to the Hub today.

All paths are under the jarvis user's data dir, `~/jarvis-data` (`JARVIS_DATA_DIR`). The status page serves the same
files read-only over Tailscale: `/status.json` and `/reports/<date>/<file>.json|.md`.

## status.json (`"schema": "jarvis-status/1"`)

Rewritten every 5 minutes and after every job. Same object as `jarvis-status --json`.

```jsonc
{
  "schema": "jarvis-status/1",
  "generated": "2026-11-14T07:05:00+00:00",
  "host": "jarvis-1",
  "state": "idle | working | paused | limited",
  "paused": null | {"since": "...", "reason": "...", "by": "jarvis"},
  "usage_limit": null | {"until": "2026-11-14T15:02:00+00:00", "reason": "<Claude's message, short>"},
  "agents_running": {"max": 3, "now": [{"feature": "errors:pdm", "since": "..."}]},
  "usage_today": {"calls": 12, "ok": 11, "skipped": 1, "cost_usd_equivalent": 4.2, "tokens_in": 0, "tokens_out": 0},
  "timers": [{"unit": "jarvis-daily-report.timer", "next": "...", "last": "..."}],
  "agents": {
    "pdm": {"title": "PDM", "repo": "Revenue-Precision/real-estate-explorer", "enabled": true, "jobs": ["errors", "seo", "..."],
            "last": {"errors": {"ts": "...", "status": "done|skipped|failed|nothing new|not configured|...", "summary": "...", "report": "<path>"}},
            "queue": {"queued": 2, "running": 0}}
  },
  "jarvis_prs_open": [{"branch": "jarvis/pdm-meta", "agent": "pdm", "pr": "<url>", "kind": "seo", "at": "2026-11-13", "automerge_why": null}],
  "proposals_pending": [{"id": "2026-11-13-pdm-1a2b3c", "agent": "pdm", "repo": "...", "created": "...", "report": "<path>"}],
  "hub_offers": [{"id": "2026-11-13-1", "at": "...", "status": "offered", "message_ref": "...", "item": "...", "agent": "pgou", "task": "..."}],
  "recent_runs": [{"ts": "...", "kind": "queue", "agent": "pgou", "status": "done", "summary": "...", "report": "<path>"}],
  "inbox": [{"ts": "...", "level": "info|ok|warn|error|decision", "source": "pdm", "title": "...", "message": "...", "file": "<path>"}],
  "latest_report": {"date": "2026-11-14", "index": "<path>/reports/2026-11-14/index.json"}
}
```

`cost_usd_equivalent` is what Claude reports as the API price of each call; on a subscription nothing is billed per call.

## Daily report

`reports/<date>/index.json` (`"schema": "jarvis-daily-report-index/1"`): `{date, generated, products: [{agent, title,
repo, summary, shipped, errors, seo, waiting, next_tasks, json, markdown}]}`, plus `README.md` and a `reports/latest` link.

`reports/<date>/<agent>.json` (`"schema": "jarvis-daily-report/1"`):

| Field | Meaning |
|---|---|
| `summary` | 2-3 sentences on the product today (or "facts only: …" when Claude wasn't available) |
| `shipped` | merged PRs / changes in the last 24 h, one line each |
| `errors`, `seo` | a sentence or two each |
| `waiting` | open PRs and who each is waiting on, with age |
| `next_tasks` | `[{kind, task, why}]`: what Jarvis plans to do next on its own (queued; the `queue` job runs them) |
| `feedback_for_agent` | what the agent should do differently; appended to the agent's `feedback.md` and shown in its next prompts |
| `facts` | the raw facts the summary was written from: `merged_24h`, `open_prs[{number, title, url, author, base, jarvis, waiting_on, age_days}]`, `errors`, `seo`, `jarvis_runs_24h`, `proposals_pending`, `planned_yesterday` |

`reports/<date>/<agent>.md` is the same report for humans.

## Other files the Hub may read

- `share/server/queue/<agent>.json`: planned tasks `[{id, planned, kind, task, why, status: queued|running|done|failed, result, prs}]`
- `share/server/proposals/<id>.json`: proposed production data changes waiting for a human (`text` has the SQL and why)
- `state/inbox.jsonl` / `inbox.md`: every message Jarvis would have shown a person
- `state/audit.jsonl`: every action (`{ts, event, detail}`), secrets redacted

## The Hub MCP that the "spare capacity" step expects

Configured in `~/.config/jarvis/mcp-hub.json` (an HTTP MCP server; URL and bearer token come from `JARVIS_HUB_MCP_URL`
and `JARVIS_HUB_TOKEN` in secrets.env) and `server.json` → `hub.tools` (rename the tools there if the Hub names them
differently). Jarvis acts as its own Hub user.

| Role (`hub.tools` key) | Default tool name | Needs to | Jarvis uses it to |
|---|---|---|---|
| `read_board` | `read_board` | list the team board's open items: id, title, description, owner, product/repo if known, status | pick candidates it could do alone as a PR into dev |
| `post_message` | `post_message` | post a message to a person (by name/user id) or a channel, return a message id/URL | post one offer: "Hey Alex, I have spare time and usage: want me to take X off your plate?" |
| `read_replies` | `read_replies` | given a message id/URL, return the replies (author, text, time) | decide whether a human accepted, declined, or hasn't answered |

Rules on the Jarvis side: it only posts when its queue is empty and it hasn't hit a usage limit in the last 6 hours, at
most `max_offers_per_day` (default 1) offers a day, never a new offer while one is unanswered, and it only works on a
Hub item after a reply that clearly says yes. Accepted items go into the product agent's queue like any other task and
end as a PR into dev.
