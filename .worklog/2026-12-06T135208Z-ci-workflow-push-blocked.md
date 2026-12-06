# CI workflow added and committed; push blocked by token scope

## Their words

> Yes, add and push

## What I did

- **The CI workflow.** I added `.github/workflows/tests.yml`. It runs `tests/run.sh` on three systems: Ubuntu, where awk is mawk; macOS, with its own `/bin/bash` 3.2 and awk; and Windows, with Git Bash. Before the tests it prints the bash version and the awks it finds.
- **`tests/run.sh`.** It now starts the dispatcher with the same bash that runs the tests, `$BASH`, so that on macOS the hooks really run under bash 3.2. It also prints that bash's version. 126 of 126 still pass here.
- **README.md.** The Development section now mentions the CI.
- **The commit.** `./check` found no FAIL and no secrets. I committed on main as `531df66`, "Phase 0: Unreal timings and CI on Linux, macOS and Windows", the message they approved. It also holds the earlier uncommitted changes: the timings, the time-hooks fix, the manifest checkbox and two work-log entries.
- **The push was refused.** GitHub won't let the token create a workflow file without the `workflow` scope. This repo's git uses the GitHub CLI's token, which has `repo` but not `workflow`. I didn't change any credentials.

## Files changed

- `.github/workflows/tests.yml` (new)
- `tests/run.sh`
- `README.md`

## Where it stands

Blocked on them. They need to add the `workflow` scope to their GitHub CLI login. Then I push `d51ccc7` and `531df66` and read the CI results. Neither commit is on GitHub yet.
