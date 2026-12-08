**Their words:**

check these full reports:

* [removed]/report.txt
* [removed]/report.txt
I hit my usage limit while you were working, but it has reset now. Please continue from where you left off.

**What I did:**

- I read both reports. The scenario report (S1-S6, S4b, secret) passed everything except S4 "the tests ran first, and failed" and S4b "the plugin saw the failure" and "the lesson TZ=UTC is kept".
- I read the S4 and S4b session transcripts. In both, Claude ran `npm run test:unit 2>&1 | tail -60`. The pipe makes the call exit with `tail`'s status, 0, so the plugin never saw the failure and never paired it with the `TZ=UTC` run that worked.
- I fixed it: a command piped only into a viewer (`tail`, `head`, `cat`, `tee`, `Select-Object`, `Out-String`) or a filter (`grep`, `Select-String`, `findstr`) is now judged by its output. A clear sign of failure in it (`FAIL` at the start of a line, `npm error`, `N failed`, `make: ***`, an exit code, a traceback) records a failure; a viewer showing none counts as the command working. A filter can show a failure, never a fix. A trailing viewer and `2>&1` no longer make a different form of a command, so a retry behind another `tail` counts as flaky, and the kept failed form is still denied next session. Quotes are respected (`grep -E "a|b"`).
- I replayed the real S4 and S4b tool calls through the hooks: both now end in the firm "keep this lesson now" note.
- The capture report: most of its sessions got the usage-limit message instead of an answer, and the harness counted those as "kept nothing", so `moved` showed 2 of 5 (really 2 of 2) and every control and the two-session runs showed results they never earned. I made `tests/capture/run-capture.sh` detect a session with no answer, stop the later ones, leave them out of the counts and list them. I checked it with a fake `claude` that only prints the limit message. The runs that did answer look right: decision 5/5 and until 4/4 kept in the folder CLAUDE.md, with why, who and date.
- README: the S4 paragraph and the pipe limit now describe this.
- Fixture tests for all of it: `bash tests/run.sh` gives 667 passed, 0 failed; `./check` says all good. A 95 KB piped output costs about 0.2 s in the hook, the same as the existing `$?` reader.

**Files changed:** solution/lib/rules.sh, solution/lib/hooks.sh, tests/run.sh, tests/capture/run-capture.sh, README.md

**Where it stands:** done, not committed. The live S4/S4b scenarios and the capture runs have not been rerun yet; that needs their go-ahead because it uses their Claude usage.
