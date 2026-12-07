**Their words:**

Yes, build it

**What I did:**

- In `solution/lib/rules.sh` I added `fail_markers`. When a Bash command that worked contains `$?`, the PostToolUse hook reads its output, in memory only:
  - it splits the command into parts at `;`, `&&`, `||` and newlines;
  - it matches each `echo … $?` part to the marker it printed (`exit=1`, `Exit code: 0`, or a bare number);
  - it treats the part before each echo as a command of its own: a non-zero status is recorded as a failure, and a 0 may pair with it;
  - an `export X=1;` part counts for the parts after it.
- `fail_pair` now collects its note with `say`, so two pairings in one call give one hook output. It also skips a piped command, whose exit status is the last program's. That removes a false nudge for `npm test 2>&1 | tail` after a failing `npm test`.
- The command head now ends at `;` and `|`.
- In `solution/lib/hooks.sh`, the PostToolUse Bash path still returns at once unless a failure is pending or the payload holds `$?` (a substring test). Payloads over 128 KB skip the markers.
- Timing:
  - my first version used `${x#*pat}`, which I timed at 46 s on 400 KB of output with no match;
  - I rewrote the search to read only the last 32 KB, match from the last marker backwards, and check a quick `case` first;
  - in Git Bash the hook now takes about 80 ms with no `$?`, and at most about 180 ms with one, in every case I tried (5 KB to 400 KB, markers apart, no marker).
- I added 16 fixture tests: the S4 command itself, a flaky retry in one call, a bare `echo $?`, an export, a failure kept for a later call, piped parts and piped commands, `$?` with no marker, and the head ending at `;` and `|`. 350 pass, and `./check` has no FAIL.
- I updated the README's pairing paragraph and ticked the roadmap item, with the costs.

**Files changed:**

- solution/lib/rules.sh
- solution/lib/hooks.sh
- tests/run.sh
- README.md
- ROADMAP.md
- .worklog/ (this entry)

**Where it stands:**

Done with fixture tests. Waiting for Loris to rerun S4 with a real Claude. Nothing is committed.
