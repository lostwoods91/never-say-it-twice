**Their words:**

> video is up: https://youtu.be/anCbFxt6VTE. add it at the top of the README, then finish phase 4: remove the spike and NSIT_DEBUG_LOG, real descriptions in plugin.json and marketplace.json, drop "work in progress" from the README, run ./check, propose the commit and push

**What I did:**

- I added the video at the top of the README, as a linked thumbnail and a plain link, and removed the "work in progress" status line and the two development lines about the spike and `NSIT_DEBUG_LOG`.
- I deleted `solution/lib/spike.sh` and `tests/spike/run-spike.sh`. In `solution/bin/nsit` I removed the `NSIT_DEBUG_LOG` payload dump, the `NSIT_SPIKE` branch, and the exit-2 passthrough, which only the spike used (the real hooks block with a JSON deny and always exit 0). The header comment now says payloads are never saved.
- In `tests/run.sh` I replaced the spike checks with checks on the real hooks: a secret written into `CLAUDE.md` is denied through both readers (exit 0, JSON deny, nothing on stderr), and a "from now on" prompt gets a JSON context note.
- I wrote real descriptions in `plugin.json` and `marketplace.json`, added the `lostwoods91` author handle to `plugin.json` and a marketplace description, so `claude plugin validate` passes with no warnings.
- I ticked the finished phase 4 items in ROADMAP (spike removed, video up with its link, descriptions, `./check`) and noted that the spike was removed.
- `bash tests/run.sh`: 686 passed, 0 failed. `./check`: all good.

**Files changed:** README.md, ROADMAP.md, solution/bin/nsit, solution/lib/spike.sh (deleted), tests/spike/run-spike.sh (deleted), tests/run.sh, solution/.claude-plugin/plugin.json, .claude-plugin/marketplace.json

**Where it stands:** waiting for them: the commit message is proposed, and nothing is committed or pushed until they say yes. Still open in phase 4: "Final README" and "Work log read through", which are theirs to tick.
