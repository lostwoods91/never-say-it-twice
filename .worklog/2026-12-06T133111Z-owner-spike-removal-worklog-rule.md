# Owner name, spike-removal checkbox, one work-log entry per reply

## Their words

> before the first commit:
> - set the owner to loris-demarchi in marketplace json and in the readme;
> - add a roadmap checkbox to remove spike.sh and NSIT_DEBUG_LOG payload dump before hand-in (no secret risk);
> - worklog: the planning got only one entry, from now on write one after every reply as CLAUDE.md says. add this to the documentation.

## What I did

- I set the marketplace owner to `loris-demarchi` in `.claude-plugin/marketplace.json`, replacing the template's "Your name". In the README install command, `<owner>` became `loris-demarchi`, which matches the repo's GitHub remote.
- I added a phase 4 checkbox to ROADMAP.md: before hand-in, remove `lib/spike.sh`, the `NSIT_SPIKE` and `NSIT_DEBUG_LOG` code in `bin/nsit`, `tests/spike/`, the spike checks in `tests/run.sh`, and their README lines. That way the plugin can never write raw payloads, which can hold secrets, to disk.
- I added the work-log rule to ROADMAP.md, next to the other working rules: one new entry per reply, as the repo's CLAUDE.md asks. I also added a dated note under "Changes to the plan", saying the planning and phase 0 got a single entry that covers several replies. I didn't touch that earlier entry.
- I ran `tests/run.sh` (106 passed, 0 failed) and `./check` (no FAIL; the one WARN is that the work log isn't committed yet).

## Files changed

- `.claude-plugin/marketplace.json`
- `README.md`
- `ROADMAP.md`

## Where it stands

Done. Nothing is committed yet: I'm waiting for their test results and their yes on the phase 0 commit.
