Error-fix pass for {{TITLE}}, {{DATE}}.
Jarvis pulled new production runtime errors from Vercel (project {{VERCEL_PROJECT}}) into {{INPUT_DIR}}/errors.md and
errors.json: each with a fingerprint, count, first/last seen, request path, status code and a sample message/stack.
For each error, most frequent first (stop after the 3 most important ones):
1. Find the cause in the code (git log -S / blame helps). Check {{BASE}} hasn't already fixed it.
2. Reproduce it where you can: a failing unit test, or the request in a local dev server, or in the browser.
3. Fix it on its own branch (one branch per root cause) with a regression test when practical; run the checks.
If an error is caused by data, configuration, a third party or the platform, don't paper over it in code: explain it in
your report (and propose a data change if that's the fix). If an error is noise (bots, crawlers probing paths), say so;
Jarvis will mute that fingerprint.
In your report add a line per error: "ERROR <fingerprint>: fixed on <branch> | not a code bug: <why> | noise | couldn't reproduce".
