**Their words:**

good. but I'd add few things:
- until: claude writes block=edit:src/checkout/** right at capture. the plan says we only block a rule after it's broken twice, so the skill shouldn't write block= when saving. or if you think an explicit freeze should block right away, tell me and we write it in the readme. i lean to no block at capture
- the nudge fires on "never" inside the plugin name. take this into account before matching cues; - a little clean up: it often says "I didn't save anything to the instruction files". if there's nothing to keep, don't mention it;
- controls only cover fix and never mind. add one or two task prompts with words like "instead of", "anymore", "next time", so we see the nudge firing;
- add a note in the roadmap: comments on their own line are hidden from claude, so nsit:begin/end are invisible to it and only the scripts should rely on them;

**What I did:**
- No block at capture: I renamed the key from `block=` to `watch=` in the skill, its examples, the README and the roadmap. The key is still written at capture, because the hooks need a pattern to count breaks. They warn on the first two breaks and deny from the third.
- The plugin's name was already removed before cue matching (last round). I added the spaced spelling and tests showing a real cue next to the name still counts.
- "I didn't save anything": the primer and the skill already said to say nothing (last round). I also made the nudge say "ignore this note and don't mention it".
- I added two task controls to the capture runner: "the test doesn't pass anymore" and "list the files as a table instead of a list; I'll look at the parser next time". I also added a report line counting `block=` against `watch=` in the freeze runs. A first stand-in check picked the real `claude` (my PATH was wrong), which stopped at "Not logged in", so no session ran. The second stand-in run showed the summary works. I deleted both temp folders.
- I moved "instead of", "anymore", "no longer" and "next time" to the weak (nudge-only) tier. With Claude now quiet when it keeps nothing, those words would have triggered the backstop on every plain task.
- Roadmap: a note that comments on their own line (`nsit:begin`/`nsit:end`) never reach Claude in loaded instructions, so only the hooks rely on them. Also an updated "Done when" for the new controls, a new unticked box for a third capture run, and a "7 Dec, review" entry.
- Tests: 188 passed. `./check`: no FAIL. Nothing committed.

**Files changed:**
- solution/skills/remember/SKILL.md
- solution/lib/hooks.sh
- tests/run.sh
- tests/capture/run-capture.sh
- README.md
- ROADMAP.md
- .worklog/2026-12-07T103308Z-review-watch-key-cue-controls.md

**Where it stands:** Not finished. Waiting for the person to run the third capture run from a signed-in shell.
