## Their words

(none since the last entry, which logged the commit and push of "commit and push first, then build both options". This entry covers the build part of that request.)

## What I did

- Built same-call pairing: when a call that worked runs the same command twice in a different form (split at `;`, `||`, `&&`, newlines), the PostToolUse hook gives a conditional note ("if the first form failed... keep the lesson; otherwise ignore this note"), once per command and session, event `pair-call`. No note for `&&`, an identical form, a piped last form, or a trailing echo. I found that `a || b` is not stronger than `;` as I had said: a call that exits 0 doesn't show whether `b` ran, so it gets the same note.
- Built S4b in the e2e runner: S4 with `CLAUDE.md` naming `npm run test:unit`, so no stale-line note can help. Its first check is the premise (no `audit` event). S4 and S4b share the lesson checks, and the pairing check accepts `pair` or `pair-call`.
- Dry-ran S4 and S4b with a stand-in `claude` that drives the real hooks, once with separate calls and once with both forms in one call. Both pass. In the one-call mode, S4's "the tests ran first" says NO, as it should.
- The dry run showed a bug: in a project with no state folder yet, the session start's `audit` event was lost, because `event` wrote into a missing folder. `event` now creates the folder. Added tests.
- The same command with a new variable now says which one ("it worked with TZ set"). Added tests.
- Timed the hook side by side with the committed version: a plain call costs the same (about 65 ms). A call with two forms costs about 10-15 ms more. The 158 ms I had seen earlier was machine noise.
- Updated README (pairing paragraph, S4b, 16 sessions) and ROADMAP (both items ticked, with notes).
- Ran `bash tests/run.sh` (370 passed) and `./check` (all good). Checked CI once: the pushed commit's run passed.

## Files changed

- solution/lib/rules.sh
- solution/lib/hooks.sh
- tests/run.sh
- tests/e2e/run-scenarios.sh
- README.md
- ROADMAP.md

## Where it stands

Done, not committed. A run of S4 and S4b with a real Claude is still to do; it needs the user's usage. Waiting for them to run it, and for a yes before any commit.
