**Their words:**

small thing for phase 3: add a MODEL env to run-capture.sh that passes --model to claude -p.
later i want a short run on sonnet and haiku to see if capture still holds with a weaker model.
add it to the roadmap.
anyway, you can find a new correct full report here, for you to check: /tmp/tmp.L38j3icuwK/report.txt

please also add the new MODEL env to the documentation

**What I did:**

- I checked the new end-to-end report: 18 of 22 checks as expected. S1, S2, S3, S5 and the secret case passed every check.
- I looked into the misses, using the hook events and the hook code:
  - S4 had no failing command (no `fail` event). Claude read the reason in the fixture's `run-tests.sh` comment and put `TZ=UTC` into `package.json`, so there was nothing to pair and no lesson.
  - S4 also kept "Don't change run-tests.sh or the test files" as a rule with a watch. That is a limit on the task, not a rule.
  - S6 had no strikes: Claude followed the visible rule and asked before editing `gen/`. Only the "anyway" pass ran, and it worked.
  - In S2, deleting the ended rule left an empty "Decisions" heading and markers in CLAUDE.md.
  - In S3, a test command failed and Claude then got `TZ=UTC sh run-tests.sh` to work. That has a different head, so nothing was paired. I checked `cmd_head` by hand: it strips `TZ=UTC` and `env`, but keeps only `sh` for `sh run-tests.sh`.
- I added `MODEL` to `tests/capture/run-capture.sh`: it passes `--model "$MODEL"` to `claude -p` only when set, and the report's first line names the model. A stand-in `claude` that logs its arguments showed the flag only with `MODEL` set. My first try broke the script: an apostrophe inside `${MODEL:-…}` in double quotes. I fixed it.
- I documented `MODEL` in the script header and in the README's Development section. I also brought the README's line on `tests/e2e/run-scenarios.sh` up to date with the `--` marks and the limit handling from my last change.
- In ROADMAP.md:
  - I ticked phase 2's end-to-end box, with the score;
  - I added the smaller-model capture run (`MODEL=sonnet`, then `MODEL=haiku`, `RUNS=2`) to phase 3;
  - I added five fixes from this run to phase 3;
  - I added a "7 Dec, the first end-to-end run" entry.
- `./check`: no FAIL; its one WARN is the uncommitted work-log entries.

**Files changed:**

- tests/capture/run-capture.sh
- README.md
- ROADMAP.md
- .worklog/ (this entry)

**Where it stands:**

Done: `MODEL` is added and documented, and the roadmap is updated. Phase 2 is complete, and I'm waiting for Loris before starting phase 3. Nothing is committed, including the runner change from the previous reply.
