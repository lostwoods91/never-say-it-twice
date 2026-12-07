**Their words:**

> go ahead with the next phase 3 item

**What I did:**

- The next phase 3 items in order, the `./try-plugin` plays and the video, need the user's own Claude and machine, so I took the next item I can build: improvement 2, bringing a rule back when the prompt is sent.
- Folder rules (a `CLAUDE.md` in a folder) now go in the `words` index. At the prompt, the plugin shows them when the message names the folder: its path, its last part as a word (singular or plural, generic names like `src` left out), or one of the rule's `words=`. A rule is shown once per session, and not after Claude Code has loaded that file. The InstructionsLoaded hook, registered but unused until now, notes the folder files it loads. Task rules keep their own message.
- On the way, I found that a one-part folder like `gen` matched "generate" as a substring. I now match it with a word boundary.
- The skill says a folder rule may carry `words=`, and its migrations example has `words=schema,column,table`.
- I timed a prompt with three folder rules against the last commit: about 2 ms more.
- I added 22 fixture tests, 493 in all, and all pass. `./check` is all good. README and ROADMAP updated.
- CI: my background wait for the two earlier pushes had a mistyped commit id, so I stopped it and checked directly. `eb1e884` passed on Ubuntu, Windows and macOS. For `611fdf6` (ROADMAP and logs only), Ubuntu and Windows passed, and its macOS job, queued for a runner, ended as cancelled; I didn't cancel it, and I don't know what did.

**Files changed:**

- solution/lib/rules.sh
- solution/lib/hooks.sh
- solution/bin/nsit
- solution/skills/remember/SKILL.md
- tests/run.sh
- README.md
- ROADMAP.md

**Where it stands:** done and tested locally, not committed, not yet run with a real Claude. Waiting for the user's yes on the commit.
