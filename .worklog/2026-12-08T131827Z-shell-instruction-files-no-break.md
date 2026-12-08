**Their words:**

> dry run, scene 3: after "! git merge -q redesign" inside claude, claude saw the merge and deleted src/checkout/CLAUDE.md with rm in bash. the plugin counted that as break 1 of the checkout rule. instruction files are exempt from watches with Edit but not with bash: make rm/mv/sed -i/redirects on CLAUDE.md, CLAUDE.local.md, AGENTS.md, .claude/rules, .nsit/tasks.md never count as a break. fixture test for it.
> also change setup.sh: in scene 3 the merge must run in a second terminal, outside claude (cd ../shop-demo && git merge -q redesign), so the plugin is the one that finds the ended rule at the next session start

**What I did:**

- In `watch_path` (`solution/lib/rules.sh`), a path in a shell command that is an instruction file (`is_instruction`) is never under a watch. That covers `rm`, `mv`, `sed -i`, redirects and `git rm` on `CLAUDE.md`, `CLAUDE.local.md`, `AGENTS.md`, `.claude/rules/*.md` and `.nsit/tasks.md`. A code file in the same command still counts as a break.
- Tests:
  - 10 cases in `tests/fixtures/watch-bash.tsv`: 8 that must not count, and 2 that still must;
  - a hook-level test in `tests/run.sh`, at 2 breaks already: four shell forms and one Edit on `gen/CLAUDE.md` add no strike and give no deny.

  683 passed, 0 failed. With the old `watch_path`, 12 of the new tests fail.
- `demo/setup.sh`, scene 3: the merge is now a line to run in a second terminal, outside Claude (`cd ../shop-demo && git merge -q redesign`), with a note that the plugin finds the ended rule at the next session start. The launch note no longer mentions the merge.
- Dry run of scene 3 with the real hooks, no Claude:
  - the freeze rule got its watch;
  - after a merge outside Claude, the next session start reported the rule as ended;
  - `rm src/checkout/CLAUDE.md` added no strike.
- I added a note on the fix to ROADMAP, phase 3. `./check`: all good.

**Files changed:** `solution/lib/rules.sh`, `tests/fixtures/watch-bash.tsv`, `tests/run.sh`, `demo/setup.sh`, `ROADMAP.md`.

**Where it stands:** done, not committed. Waiting for their yes on the commit.
