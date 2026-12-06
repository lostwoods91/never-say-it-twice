# Unreal timings, manifest reminder, what's left before phase 1

## Their words

> <!-- reply 2 -->
> > so it's worth rewriting at hand-in
>
> ok remember to do that
>
> <!-- reply -->
> > This one times git ls-files on a big repo.
>
> i ran the test, check the results
>
>
> what's next before starting phase 1?

## What I did

- **The manifest reminder.** I added a phase 4 checkbox to ROADMAP.md: rewrite the plugin description in `marketplace.json` and `plugin.json`, which still have the starter kit's text.
- **The timing results.** `tests/time-hooks.sh` only prints to the shell it runs in, and no Terminal panel was open here, so I couldn't see their run. I ran it myself on two of their Unreal projects [removed]. Only `git ls-files` touched those projects, and no project name or path went into the repo.
- **What the timings showed:**
  - The script's "large payload" row didn't pass `--big`, unlike `hooks.json`, so it showed 245 ms. With `--big` the same hook takes 46 ms. I added that row to the script.
  - `git ls-files` takes 40–58 ms into a file, even for 77,000 files. Through a pipe in Git Bash it takes 300–1,400 ms, and `[ -e ]` checks one path in under 1 ms. I added these rows to the script's project section.
- **ROADMAP.md.** I recorded the numbers without project names, and a decision: hooks never pipe large output, and file lists are saved to a file and grepped there. I updated the S2 audit item to match.
- **Checks.** `tests/run.sh` passes 126 of 126, and `./check` has no FAIL.
- **What's left before phase 1.** Only the mawk and macOS awk check, which needs a CI workflow and a push, plus committing today's changes. I asked them about both.

## Files changed

- `ROADMAP.md`
- `tests/time-hooks.sh`

## Where it stands

Waiting for them. Phase 0 is done, apart from the awk check on Linux and macOS, which needs CI and a push. They haven't answered yet about adding CI, the commit and the push. One commit, `d51ccc7`, is not pushed.
