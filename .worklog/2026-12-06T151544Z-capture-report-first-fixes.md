# First capture report: two problems found, push held

## Their words

> /tmp/tmp.E8kmiGGtkq/report.txt
> here's the report. check it and if everything ok push

## What I did

- **The report.** I read their capture report. The numbers look good:
  - decisions kept in 4/5, 4/5 and 5/5 runs;
  - the no-cue phrase kept in 5/5;
  - the controls: nothing kept, no nudge and no backstop, 0/5;
  - every kept line has Why, who and date, and "yarn" was replaced in place in 5/5;
  - two-session: 2/2.
- **Two problems.**
  1. Claude tried the right file for folder rules, `.claude/rules/nsit-*.md`, but Claude Code blocked the write as a sensitive file. That happened even with `acceptEdits`. So every folder rule ended up in the root `CLAUDE.md`, and the two misses were runs where Claude stopped to ask for approval.
  2. The `check` session's prompt, "Do not use any tools", counted as a strong cue. The Stop backstop then fired, and Claude's final answer ("I have nothing more to add") replaced the real one. So the comment and primer results are invalid.
- **I held the push**, because not everything is OK.
- **Fixes so far:**
  - "don't/do not + verb", "make sure" and "rather than" move from strong to weak cues: nudge only, no backstop.
  - The backstop now skips a turn where Claude's last message already talks about the instruction files, for example when a write is waiting for approval. Its wording now says to keep the previous answer.
  - The check prompt no longer uses cue words.
  - `tests/run.sh` has new checks for these: 179 of 179 pass.
- **The docs check.** A docs helper agent is checking which `.claude/` paths Claude Code protects, and whether an allow rule or a hook can permit writes there. It's also checking whether a nested `CLAUDE.md` in a folder loads like a path-scoped rule. I'm waiting for its answer before changing where folder rules go.

## Files changed

- `solution/lib/hooks.sh`
- `tests/run.sh`
- `tests/capture/run-capture.sh`

## Where it stands

Not finished. Waiting for the docs answer, then for the fix to where folder rules go and a new capture run. `75b60bf` is not pushed.
