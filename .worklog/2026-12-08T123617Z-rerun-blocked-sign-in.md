**Their words:**

Yes, rerun them

**What I did:**

- I started `ONLY="s4 s4b" bash tests/e2e/run-scenarios.sh` and `JOBS=3 bash tests/capture/run-capture.sh all` in the background.
- Both stopped at their first session: `claude` printed "Not logged in · Please run /login". Both harnesses noticed and skipped every later session, so no usage was spent and there are no new results. I deleted the two empty report folders.
- I looked into why. My shell inherits the desktop app's environment (its own config folder, `.claude-personal`, and its API address), and a `claude -p` started from there isn't signed in. Their earlier runs were made from their own terminal, with the default `~/.claude` sign-in.

**Files changed:** none (only this entry).

**Where it stands:** blocked: the reruns need a signed-in `claude`. Waiting for them to choose between running the two commands in their own terminal, or letting me run them with the app's variables cleared, which would use the `~/.claude` sign-in.
