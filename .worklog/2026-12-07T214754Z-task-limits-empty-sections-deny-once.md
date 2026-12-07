**Their words:**

(the plan approval; no new message since the last entry)

**What I did:**

- Task limits: in `cue_check`, a weak "don't + verb" no longer counts when the clause before it is a request ("Run the tests and make them pass. Don't change run-tests.sh"). It still counts when it opens the message, follows a statement or has a subject ("We don't use yarn"). The primer, the nudge and the skill now say that a limit on the task at hand is part of the task. I added a `control-limit` prompt to the capture test, and 10 cue tests.
- Empty sections: the format check after a write now reports a kept section with no rule left, and the ended-rule message and the skill say to delete its heading and markers. 6 tests.
- Improvement #1: when the same command worked with a new variable, the failed form is kept in `state/fixed` (head, hash, variable names, date) and denied once, in this or a later session. Run again, it goes ahead; if it then works, the entry is dropped and Claude is told the failure may have been flaky. Once a command has worked unchanged in a session, its later failures there pair with nothing. Entries expire after 30 days, with at most 20. 26 tests, flaky cases included; two older test groups now clear the flaky list, because the new rule silenced their later `npm test` pairs.
- I timed PreToolUse Bash against HEAD side by side: no measurable difference (about 47 ms either way).
- README: the third block in "Warn or block", the new "Extensions and limits" section, and notes on task limits, empty sections and flaky commands. ROADMAP: the two fixes and improvement #1 ticked, with what was done.
- `bash tests/run.sh`: 418 passed, 0 failed. `./check`: no FAIL, one WARN for uncommitted log entries.
- I didn't do the dry run with a stand-in `claude` from the plan: the fixture tests drive `bin/nsit` across sessions s-2 to s-9 instead. No real-Claude run of these changes yet.

**Files changed:**

- solution/lib/hooks.sh
- solution/lib/rules.sh
- solution/skills/remember/SKILL.md
- tests/run.sh
- tests/capture/run-capture.sh
- README.md
- ROADMAP.md

**Where it stands:** done and tested locally, not committed. Waiting for the user's yes on the commit, then their capture runs on Sonnet and Haiku, the try-plugin plays and the video.
