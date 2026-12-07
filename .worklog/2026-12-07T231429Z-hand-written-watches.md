# Watches from rules people wrote by hand

**Their words:**

> Yes, start it

**What I did:**

- I started on phase 3 improvement 3: watches from rules people wrote by hand. In `solution/lib/rules.sh` I added `hand_watch`, which reads a line with no nsit key and takes only clear forms: "never/don't edit|modify|change|touch… `<path>`", "leave `<path>` alone", and "never/don't run|use `<command>`". A command needs arguments or must be a known tool, so "Don't use `any`" is not a watch.
- A condition in the same clause ("until", "unless", "if", "without", "once"…) means no watch. The path must exist or be a glob, and instruction files are left out.
- I wired it into `rules_scan`. The watch id is `hand-` plus a hash of the rule's text, so its break count survives a moved line; the warn, deny and "anyway" steps are the same as for kept rules.
- I added 34 fixture tests to `tests/run.sh` (21 lines read by the detector, 10 watches and 11 not, and a project where a hand-written rule warns twice, keeps its count when moved, is denied the third time and lets a go-ahead through). All 527 pass.
- I timed the session start side by side with the last commit on a 583-line instruction file: about 60 ms more, and no watch came out of that text.
- I updated the README (watch line, the block table row, the limit about hand-written lines, and removed the extension it was, renumbering the rest) and ticked the item in ROADMAP. `./check` shows no FAIL; its one WARN is the work log entries not committed yet.
- It has not been run with a real Claude.

**Files changed:**

- `solution/lib/rules.sh`
- `tests/run.sh`
- `README.md`
- `ROADMAP.md`
- this entry

**Where it stands:** done on my side, not committed. Waiting for their yes on the commit message.
