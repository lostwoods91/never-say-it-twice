# Phase 1: capture built, waiting for a signed-in test run

## Their words

> Start phase 1

## What I did

- **The line format.** One line per rule: `- Rule. Why: reason. (Who, YYYY-MM-DD) <!-- nsit id=slug -->`. The key comment goes at the end of the line, with optional `until=` and `block=` keys. Rules go in two places: a section of the root `CLAUDE.md`, or `.claude/rules/nsit-<topic>.md` with `paths:`. A changed instruction is edited in place.
- **The `remember` skill** (`solution/skills/remember/SKILL.md`): what to keep and what to skip, never a secret, look for an existing line first, where each kind of rule goes, the format, examples.
- **The hooks** (`solution/lib/hooks.sh`, called from `bin/nsit`):
  - a SessionStart primer with the git user, today's date, where things go and the format;
  - a UserPromptSubmit nudge on cue words, in a strong and a weak tier, with exclusions such as "never mind";
  - PostToolUse notes writes to instruction files and checks the format of kept lines;
  - a Stop backstop that blocks once per turn, after a strong cue, when no instruction file was written.

  Their state, in `.claude/nsit/state/`, ignores itself in git and holds no prompt text.
- **Tests.** I added 49 checks to `tests/run.sh`: cue words, and every hook with a throwaway git project, including Windows-style paths, CRLF lines and a check that no prompt text reaches the state. 175 of 175 pass.
- **The capture runner** (`tests/capture/run-capture.sh`), for them to run from a signed-in shell. It has three modes:
  - `check`: which HTML comment placements Claude sees, and whether the primer reaches it;
  - `capture`: 6 phrases × 5 runs, 2 of them control prompts;
  - `two-session`: a decision in session 1, then a new parser in session 2 that must follow it.

  I tested the runner's bookkeeping with a stand-in for `claude`, then deleted those temp folders.
- **Docs.** I wrote the README "How it remembers" section and a line about the runner. In ROADMAP.md I ticked what is built, and noted the phase 1 choices and a phase 2 detail: `block=edit` must not stop new files.
- **Checks.** `./check` has no FAIL, and the plugin with its skill passes `claude plugin validate`.

## Files changed

- `solution/lib/hooks.sh` (new)
- `solution/skills/remember/SKILL.md` (new)
- `solution/bin/nsit`
- `tests/run.sh`
- `tests/capture/run-capture.sh` (new)
- `README.md`
- `ROADMAP.md`

## Where it stands

Phase 1 is built but not finished. Its "Done when" numbers need their signed-in run of `bash tests/capture/run-capture.sh`, followed by tuning. Nothing is committed yet. I'll propose a commit; the macOS CI run will check the new code on bash 3.2 once it's pushed.
