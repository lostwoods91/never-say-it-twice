# Repo on lostwoods91; CI passes on Linux, macOS and Windows

## Their words

> the correct github account is my personal one, lostwoods91. push there.

## What I did

- **There was nothing left to push.** I checked GitHub first. `lostwoods91/never-say-it-twice` already existed: public, not a fork, created a few minutes earlier, with both phase 0 commits (`d51ccc7` and `531df66`) on main. The local `origin` already pointed there, and main matched `origin/main`. I didn't create the repo, change the remote or push; I don't know which way that was done.
- **The CI run.** That push had already started the CI workflow, and it passed on all three systems:
  - Ubuntu, bash 5.3: gawk, mawk, nawk and busybox awk, 213 checks;
  - macOS, the system `/bin/bash` 3.2.57 and BSD awk, 68 checks;
  - Windows, Git Bash with gawk, 126 checks.
- **Where the owner is named.** I changed it from `loris-demarchi` to `lostwoods91` in `.claude-plugin/marketplace.json` and in the README install command.
- **ROADMAP.md.** I ticked the last phase 0 box ("Results match on every awk") with these results, and added a 6 Dec note about the CI under "Changes to the plan".
- **Checks.** `tests/run.sh` passes 126 of 126 locally, and `./check` has no FAIL.
- I didn't commit these changes: that waits for their OK.

## Files changed

- `.claude-plugin/marketplace.json`
- `README.md`
- `ROADMAP.md`

## Where it stands

Phase 0 is done, with every box ticked. Waiting for their OK to commit and push the owner change, the roadmap update and the work-log entries, and for their go on phase 1. The old `loris-demarchi/never-say-it-twice` repo still exists, with only the starter commits.
