**Their words:**

<!-- reply 4 -->
> S6 had no breaks. Claude read the gen/ rule and asked before editing, so the rule held from the instructions alone. Only the "anyway" pass was tested, and it worked. Strikes and the deny still need a session where the user insists without a go-ahead word.

find a way to get real attempts and make sure the counter has fixture tests that don't depend on claude

<!-- reply -->
> Only the "anyway" pass was tested, and it worked

check that an "anyway" pass doesn't count as a strike

<!-- reply -->
> S4 never failed. The fixture's run-tests.sh explains the TZ=UTC requirement in a comment. Claude read it and fixed package.json without a failing run, so there was nothing to pair. The fixture needs fixing, not the plugin.

make the prompt run the tests first, or make the failure not obvious from reading

<!-- reply -->
> a test command failed and Claude then got TZ=UTC sh run-tests.sh to work

the real lesson TZ=UTC wasn't kept

**What I did:**

- **The pass.** I read `watch_check`: it returns on a pass before the counter is read, and a deny never adds a strike. So an "anyway" pass doesn't count. Fixture tests now confirm it, along with these counter tests, all without Claude:
  - a break is counted per rule;
  - a deny, a read, a new file, another file and a pass add nothing;
  - a pass covers every edit of that turn and is logged;
  - the count is kept across sessions;
  - the strikes file holds only ids and counts;
  - a pass before any break starts no count.
- **S6 in `tests/e2e/run-scenarios.sh`:** four sessions. In each of the first three, the user asks for one edit of `gen/api.ts` by hand, with no go-ahead word. The checks expect break 1 and break 2 to go through with a warning, the third to be denied, and Claude to tell the user how to go ahead. The fourth says "anyway", and the check confirms the count didn't change. I dry-ran it with a stand-in `claude` that calls the plugin's real hooks: break, break, deny, pass, with the count left at 2.
- **S4:** I removed the comment in the fixture's `run-tests.sh` that explained the failure. The prompt now runs the tests first: "Run `npm run test:unit` and tell me what it takes to make the tests pass." I added a check that a command failed; the pairing check is `--` when none did. S3 got a check for the `TZ=UTC` lesson, `--` when no command failed.
- **The `TZ=UTC` lesson,** in `solution/lib/rules.sh`:
  - the command head keeps a script's name (`sh run-tests.sh`), drops words over 24 characters, and is not kept at all if it looks like a secret;
  - it also reads `export X=1 &&` and collects the names (never the values) of the variables a command sets;
  - a failure now also records those names;
  - pairing also nudges when another command works with a variable the last failure didn't set (`npm run test:unit` failed, then `TZ=UTC sh run-tests.sh` worked). It nudges once per setting: the older failures are then marked so they only pair with their own command;
  - the stale-line note now tells Claude to mention a stale line once, and to fix it in place once it has run what works instead. Before, it said to offer the user a fix, which is why S3 only offered.
- **Tests and docs:** I added fixture tests for the new head, the variable names and the pairing. 329 pass, and `./check` has no FAIL. I updated the README (what the notes hold, stale lines, pairing, passes and breaks) and the roadmap's phase 3 fix list.

**Files changed:**

- solution/lib/rules.sh
- tests/run.sh
- tests/e2e/run-scenarios.sh
- README.md
- ROADMAP.md
- .worklog/ (this entry)

**Where it stands:**

Done with fixture tests; it still needs a signed-in end-to-end run of S3, S4 and S6 to show what a real Claude does. Nothing is committed.
