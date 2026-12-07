**Their words:**

/tmp/[removed]/report.txt
check it

**What I did:**
- I read the report and details of the second capture run (`run-capture.sh`, all modes, run by the person). Every phase 1 "Done when" number holds. Kept, out of 5: parser decision 5 (all in `src/parser/CLAUDE.md`), checkout freeze 5 (4 in `src/checkout/CLAUDE.md`), pnpm 5 (edited in place), no-cue phrase 5. Why, who and date were in every line. Control prompts: no nudge, no backstop, nothing written. Two-session: 2/2.
- The `check` session showed that a comment at the end of a line stays visible to Claude, and only a comment on its own line is stripped. I corrected the roadmap's notes on that.
- Fixes from what the run showed: the plugin's own name no longer counts as the cue "never"; the primer and the skill say to say nothing when nothing needs keeping (half of the control answers said "I saved nothing"); the skill says a folder's `CLAUDE.md` is fine to write even when the folder is frozen (one freeze went to the root for that reason); the phase 2 S6 note says instruction files are never blocked.
- I added two tests (182 passed), ticked the last phase 1 boxes and added a "7 Dec" entry to the roadmap. `./check` has no FAIL.
- A command of mine started with a stray `python -` that waited for input; I stopped it, checked nothing had changed, and ran the edits again.
- Nothing committed or pushed.

**Files changed:**
- solution/lib/hooks.sh
- solution/skills/remember/SKILL.md
- tests/run.sh
- ROADMAP.md
- .worklog/2026-12-07T094646Z-second-capture-run-phase1-done.md

**Where it stands:** Phase 1 is done. Waiting for the person's yes to commit the phase 1 fixes and push both commits.
