**Their words:**

> setup.sh looks good, i also simulated scene 3 and the rule ends after the merge. one thing: add a last scene "what it kept and where" with ! git status --short and ! git diff --stat, the rules ask to show that.
> mark the release note in scene 4 as optional, keep "anyway" in scene 6.
> then propose the commit

**What I did:**

- They told me they simulated scene 3 themselves, and that the rule ended after the merge. I didn't see that run.
- In `demo/setup.sh` I added scene 8, "What it kept, and where": `! git status --short` and `! git diff --stat`, with a note saying that new files show as `??` and that `.claude/` holds only the plugin's state.
- The release note in scene 4 was already marked optional. In scene 6, "anyway" is no longer optional: it is printed as "same session, no /clear". The time note now says 13 prompts and 2 commands.
- I checked the printout and the syntax. `./check` gives no FAIL and one WARN, because the work log entries aren't committed yet.
- I proposed the commit and am waiting for their yes.

**Files changed:** `demo/setup.sh`.

**Where it stands:** done. Waiting for their yes on the commit.
