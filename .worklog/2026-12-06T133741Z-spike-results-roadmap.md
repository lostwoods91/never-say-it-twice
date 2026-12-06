# Spike results recorded in the roadmap

## Their words

> <!-- reply 1 -->
> > The spike runner makes two short Claude sessions in a throwaway folder, prints yes/no for each open question, and gives the path of a full report. Send me that path and I'll fill in the roadmap.
>
> check the log here: /tmp/tmp.bpmzYEHUp4

## What I did

- I read the spike report they ran from a signed-in shell. It shows what reached Claude, the logged hook events, sample payloads and the answers of both Claude sessions.
- **What I found:**
  - `additionalContext` reaches Claude from UserPromptSubmit, PreToolUse, PostToolUse and PostToolUseFailure.
  - Both kinds of deny reach Claude. The exit-2 deny also shows Claude the plugin's command line, so blocks will use the JSON deny.
  - PostToolUseFailure fires on a failing Bash command.
  - Path-scoped rules load when a matching file is read, and so does a rule file created mid-session.
  - `bin/` is on PATH, and `CLAUDE.local.md` loads.
  - Claude does not see HTML comments in `CLAUDE.md`: they are stripped.
- **The "plain stdout" NO was my bug.** The spike's `case` stopped at its first match, so the stdout word was never printed. It doesn't matter, since every message will be JSON.
- **ROADMAP.md:**
  - I ticked the six open 0a boxes, with short answers.
  - I added the findings under "Spike answers", and updated the input and output notes.
  - I added a note on the line format: the key comment is for the hooks only, and the visible text carries everything Claude needs.
  - I added two phase 1 checks: where a key comment can go so that it is stripped, and whether the SessionStart primer reaches Claude.
  - I recorded the changes under "Changes to the plan".
- I added two test fixtures shaped like the logged payloads, with generic paths: an InstructionsLoaded from a path match, and a PostToolUse with `tool_response`. I also added 20 checks: `tests/run.sh` now passes 126 of 126. `./check` has no FAIL; the one WARN is the uncommitted work log.
- No personal paths from the report went into the repo.

## Files changed

- `ROADMAP.md`
- `tests/run.sh`
- `tests/fixtures/hooks/instructions-loaded-glob.json` (new)
- `tests/fixtures/hooks/post-bash.json` (new)

## Where it stands

Phase 0 is done, apart from two things: mawk and BSD awk wait for CI after a push, and the hook timing on their Unreal project is still to run if they want it. Nothing is committed yet. I'm waiting for their OK on the phase 0 commit and their go for phase 1.
