**Their words:**

round 2 of breaking it. yesterday's fixes all hold (watches, passes, windows paths). new ones:

1. until=merged is wrong in 3 cases:
   - redesign branch just created, no commits of its own: the rule ends right away (the branch is already an ancestor of main). worst one, a judge could hit it
   - merged then branch deleted (normal github flow): never ends
   - squash merge: never ends
   ideas: don't end it if the branch tip was already in HEAD when the rule was kept (check the tip's commit date vs the rule date, or store the sha). if the branch is gone, look for a merge commit mentioning it ("Merge branch 'redesign'", "from x/redesign"). squash can stay a documented limit

2. stale false positives, and the note tells claude to fix the line:
   - `make lint` with "test lint:" (several targets on one line)
   - `make build-api` with a pattern rule build-%:
   - `make -C packages test` reads -C as the target
   - `npm run build -w packages/api` (script is in the workspace package.json)
   when unsure, don't flag

3. hand watch too wide: "Don't run `npm install` in `packages/legacy`" becomes bash:npm install everywhere. if the line names a path after the command, skip it (or scope it)

4. cues: questions get strong cues ("I never understood why we use yarn", "should we stop using moment.js?"). a message ending with ? should be weak at most. maybe add weak cues: "agreed", "only now", "from here", "goes in", "fyi", "heads up"

5. duplicate check: ignore backticks and punctuation when comparing. semantic contradictions (Result vs throw) go in the readme limits

fixture tests for all of it

**What I did:**

- until=merged: the plugin now notes in `state/merged` where the branch stood when the rule was kept (the tip commit if it was already in HEAD, `-` if not, or the time Claude kept it if the branch didn't exist yet). A branch whose reflog holds only its creation, or whose tip is older than the rule, isn't counted as merged. A deleted branch counts as merged when a merge commit since the rule's date names it. Squash merges and fast-forward-then-deleted are written up as limits.
- Stale lines: a new `make_has` reads every target on a rule line, `.PHONY`, pattern rules (`build-%`), and says nothing for an included Makefile or targets built from a variable. `make` options are parsed (`-C dir` uses that folder's Makefile, `-f` and a missing `-C` folder say nothing, `-j 4` is skipped). `npm/pnpm/yarn run x -w <path>` (and `--workspace`, `--prefix`, `--filter`, `--cwd`, `-C`) checks that package's package.json, and says nothing for a workspace named by package name.
- Hand watches: a command rule that names a place in the same clause (another backticked span, a path, or "in/under/inside/from" a folder the project has) is not watched.
- Cues: a strong cue with a question word earlier in its sentence ("why", "should we", "understood"…) is weak, and a message ending with `?` is weak at most. Added the weak cues they listed. I found the new sentence check took 4.5 s on a 600 KB paste (0.5 s before), so prompts over 8 KB keep the old first-match check; timing is back to the baseline.
- Duplicates are compared without case, backticks, punctuation or extra spaces.
- README: the until=merged behaviour, stale "when unsure", the path-scoped watch, questions in the nudge, and two new limits (squash/fast-forward-deleted merges, contradictions by shape only).
- Fixture tests for all five: `bash tests/run.sh` gives 640 passed, 0 failed; `./check` has no FAIL.

**Files changed:** solution/lib/rules.sh, solution/lib/hooks.sh, tests/run.sh, README.md

**Where it stands:** done, not committed: waiting for their yes on the commit.
