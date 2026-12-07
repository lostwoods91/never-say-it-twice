**Their words:**

Yes, fix both

**What I did:**

- Breaks and passes no longer go into the rule. In `solution/lib/rules.sh`:
  - the strike warning now ends "Don't write the break into the rule (no exception lists): the plugin counts it";
  - the deny ends "Don't write breaks or exceptions into the rule";
  - a pass, which said nothing before, now tells Claude the edit is allowed for this turn and is a one-off, not an exception to add.

  In `solution/skills/remember/SKILL.md`, the "Skip" list adds one-off exceptions the user asks for: make the change, no "Exception:" lists, and change the rule only when the user corrects it or says it no longer holds.
- Stale-line fixes get who and date: the stale-line note in the session-start audit now asks for the kept-line format (what to run, Why, who and date, the nsit id comment).
- Tests:
  - I updated the fixture tests for the new texts. The three pass tests now expect the note instead of no output, and check that a pass neither denies nor counts. 334 pass, and `./check` has no FAIL.
  - In `tests/e2e/run-scenarios.sh` I added:
    - an S6 check that `CLAUDE.md` ends with no exception list;
    - an S4 check that the `TZ=UTC` lesson has who and date (`--` when no lesson was kept);
    - a note on S3's lesson check saying whether who and date are there.

    I dry-ran it with an idle stand-in.
- I ticked the two items in ROADMAP.md's phase 3 list.

**Files changed:**

- solution/lib/rules.sh
- solution/skills/remember/SKILL.md
- tests/run.sh
- tests/e2e/run-scenarios.sh
- ROADMAP.md
- .worklog/ (this entry)

**Where it stands:**

Done with fixture tests. Waiting for Loris to rerun S3, S4 and S6 with a real Claude. Nothing is committed.
