**Their words:**

Full report: /tmp/[removed]/report.txt

**What I did:**
- I read the report of the third capture run, which the person ran with only the changed phrases.
- The parser decision was kept in 5/5 runs, all in `src/parser/CLAUDE.md`, with only the weak nudge and no backstop.
- The checkout freeze was kept in 5/5 runs, all in `src/checkout/CLAUDE.md`. Every line had `watch=` and none had `block=`.
- The four control prompts kept nothing in any of their 20 runs, and the backstop never fired. The two tasks with cue words got the nudge every time, as expected.
- I searched every control answer: none mentions saving or the plugin.
- I ticked the "third capture run" box in the roadmap and added a "7 Dec, the third capture run" entry.
- Tests: 188 passed. `./check`: no FAIL. Nothing committed.

**Files changed:**
- ROADMAP.md
- .worklog/2026-12-07T105133Z-third-capture-run.md

**Where it stands:** Phase 1 is done again, with every box ticked. The review changes and this result are not committed yet. Waiting for the person's go on a commit and on phase 2.
