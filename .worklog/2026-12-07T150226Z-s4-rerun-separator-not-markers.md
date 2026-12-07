**Their words:**

Full report: /tmp/tmp.HykFdqEify/report.txt

**What I did:**

- I checked the S4 rerun: 4 yes, 1 NO ("the tests ran first, and failed"), 1 `--` (pairing). The `TZ=UTC` lesson was kept, with Why, who and date, in place of the stale `make test` line.
- I read the session's transcript, which `claude -p` saved under the user's Claude projects folder. Claude tried PowerShell twice (refused, because the runner allows only Bash), then ran `npm run test:unit; echo "---"; TZ=UTC npm run test:unit`. It printed a separator, not `$?`, so the new marker reader had nothing to read, and the call exited 0. The plugin again saw no failure. The lesson came from the stale-line note, for the third run in a row.
- I updated ROADMAP.md with the result, and added three phase 3 to-dos:
  - pairing both forms in one call by the call's shape (with `a || b` as a sure failure);
  - an S4 variant whose CLAUDE.md has no stale line;
  - the PowerShell gap on Windows.
- I changed no code.

**Files changed:**

- ROADMAP.md
- .worklog/ (this entry)

**Where it stands:**

Done checking. Waiting for Loris to choose the next step. Nothing is committed.
