# Folder rules move to a CLAUDE.md in the folder

## Their words

(Their answer to my question about where folder rules should go:) "Folder CLAUDE.md (Recommended)".

## What I did

- **The docs check.** The docs helper agent reported back from the Claude Code docs:
  - `.claude/` is a protected folder: writes there ask for approval in default and `acceptEdits` modes, and `permissions.allow` rules don't pre-approve them;
  - a `CLAUDE.md` in a subfolder loads when Claude reads, writes or edits a file in that folder;
  - path-scoped rules load on Read, Write or Edit.

  I asked them where folder rules should go. They chose a `CLAUDE.md` in the folder, with `.claude/rules/` only for patterns that span folders.
- **The skill and the primer.** Folder rules now go in `<folder>/CLAUDE.md`, inside the nsit markers. A pattern rule goes in `.claude/rules/nsit-*.md` and needs the user's approval; if they don't approve it, it goes in the root `CLAUDE.md`. I updated the examples to match.
- **The capture runner.** It now also counts folder `CLAUDE.md` files. Each phrase names the file its rule should go in, and the summary has a "right file" column. I checked the columns with a stand-in for `claude`, then deleted that run's temp folder. Three other old temp folders that weren't mine I left alone.
- **README and ROADMAP.** I updated the "what it writes where" table, the phase 2 S3 item (task rules must live outside `.claude/`), and a 6 Dec note on the first capture run and these changes.
- **Checks.** `tests/run.sh` passes 180 of 180, and `./check` has no FAIL.
- I didn't push: the capture numbers have to be measured again first.

## Files changed

- `solution/skills/remember/SKILL.md`
- `solution/lib/hooks.sh`
- `tests/run.sh`
- `tests/capture/run-capture.sh`
- `README.md`
- `ROADMAP.md`

## Where it stands

Waiting for them. They need to re-run `bash tests/capture/run-capture.sh` from a signed-in shell. Nothing is committed since `75b60bf`, and that commit is not pushed.
