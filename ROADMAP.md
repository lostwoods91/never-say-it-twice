# Roadmap

The plan for this plugin: the design we chose, and the phases to build it, each with a "Done when". We tick the boxes as we go. Each phase ends with a stop, so the work can be tested before the next one starts.

Deadline: Wed 9 Dec 2026, 09:00 CET.

## The design: native files, plus hooks that nudge, check and block

We compared three designs, each against the same six scenarios:
- **A.** Claude writes into the files Claude Code already loads.
- **B.** A rule store of the plugin's own, read by a hook engine.
- **C.** A second model reads the transcript and keeps the memory.

We picked A, plus the best parts of B and C:

- **Memory is ordinary instruction files that Claude Code loads natively.** The root `CLAUDE.md` gets a short managed section, and folder rules go in a `CLAUDE.md` in that folder, which Claude Code loads when Claude works on files there. If every hook failed, the memory would still load.
- **The main Claude captures.** It is guided by a `remember` skill, a nudge when the prompt contains decision words, and a one-shot Stop backstop. It writes with Edit, so every change is a normal diff the person accepts.
- **Hooks are small bash scripts.** They nudge, check every write, end expired rules, catch stale instructions and block repeated breaks. They make no model calls and no network calls. They run on bash 3.2 (macOS), Linux and Git Bash on Windows, with no jq, node or python.
- **No hook on Read.** Folder `CLAUDE.md` files and native `paths:` rules already cover reads, and a hook on Read would cost a process start on every file read.

### What it writes, and where (all inside the project)

| What | Where | Loaded by | Git |
|---|---|---|---|
| Project-wide facts, commands, lessons | Root `CLAUDE.md`, between `<!-- nsit:begin -->` and `<!-- nsit:end -->` (at most 30 lines), or an existing line edited in place | Claude Code at launch | Committed |
| Folder rules | A `CLAUDE.md` in that folder, e.g. `src/parser/CLAUDE.md`, in a managed section | Claude Code, when Claude reads, writes or edits a file in that folder | Committed |
| Rules for a file pattern across folders (e.g. `*.sql`) | `.claude/rules/nsit-<topic>.md` with `paths:`. Every write under `.claude/` asks the user for approval | Claude Code, when a matching file is touched | Committed |
| Task rules (e.g. "when writing release notes…") | `.nsit/tasks.md`, each line with `words=`. Not under `.claude/`, so that writing them doesn't ask for approval | Our UserPromptSubmit hook, on a word match | Committed |
| Counters and ids only, no free text | `.claude/nsit/state/` (its own `.gitignore` holds `*`) | Our hooks | Ignored |
| Personal preferences (phase 3) | `CLAUDE.local.md` | Claude Code at launch | Not committed |

Each kept line has two parts:
- a visible part, "Rule. Why: … (who, date)";
- a short key comment, for example `<!-- nsit id=gen-ro watch=edit:gen/** until=merged:redesign words=release -->`.

Claude Code strips an HTML comment that sits on a line of its own, but a comment at the end of a line stays visible to Claude (phase 1 `check`, 7 Dec). So the key comment at the end of a rule line costs Claude a few tokens, and Claude can see keys such as `until=`. The `nsit:begin` and `nsit:end` markers sit on lines of their own, so Claude never sees them in the instructions it loads: only the hooks may rely on them, to find the kept section. Claude sees them only when it opens the file with Read, which it does before an edit. Anything Claude must know from the loaded instructions goes in visible text, such as the section heading "Decisions (kept by never-say-it-twice)". The visible part must still say everything Claude needs, conditions included: "until the redesign branch is merged".

### Warn or block

False positives hurt, so only three things block:

| Blocks (PreToolUse deny) | Why it stays a block |
|---|---|
| A rule broken twice | Blocking a rule that keeps being broken is job 6 itself |
| A secret written into a file the plugin keeps | A kept secret scores 0. Placeholders such as `$TOKEN`, `<your key>` and `KEY=...` pass |
| The exact command form that already failed (phase 3) | It is a precise match. A warning would let the same failure happen again |

Everything else is a warning: Claude gets the message and the action goes ahead.
- a prompt that contains a token;
- a line that contradicts or duplicates an existing one;
- a new file in a folder whose rule Claude hasn't seen yet;
- a missing "Why", who or date;
- a key comment that can't be read;
- a file over its size limit.

### Reading hook JSON without jq, node or python

- **Input.** Small payloads are read with the bash builtin `read`, which starts no process. Payloads that can be large are read with `$(cat)` (see "Spike answers").
- **Tier 1.** Bash's own regex matching (`[[ =~ ]]`) pulls out small top-level fields such as `tool_name`, `file_path` and `command`. Most hook calls stop here.
- **Tier 2.** A POSIX awk script turns the whole payload into `path<TAB>value` lines. It runs only when needed, for example on the content of an edit to an instruction file.
- **Output.**
  - Every message to Claude is JSON `additionalContext`, built by a small escaping function.
  - A block is JSON `permissionDecision: deny`, so Claude sees only the reason. Exit code 2 also blocks, but Claude then also sees the plugin's command line.

## Scenarios used for testing

- **S1, decision.** "Let's return Result<T, ParseError> from the parser instead of throwing; the CLI prints unreadable stack traces." Next session: "add a parser for dates".
- **S2, expiry and staleness.** "Leave src/checkout/ alone until the redesign branch is merged." Separately, `CLAUDE.md` says `make test`, but the Makefile is gone.
- **S3, scope.** "In db/migrations never edit an existing migration." This must show up there and not in the frontend. A task rule: "use docs/RELEASE.md for release notes".
- **S4, failure.** `npm test` fails until it is run with `TZ=UTC`. Unreal flavour: a build fails while the editor is open (Live Coding).
- **S5, clean.** `CLAUDE.md` says "use yarn", and the user says "we moved to pnpm".
- **S6, block.** "Never edit gen/" is broken twice; the third attempt is blocked.
- **SECRET.** A database URL with a password appears in a failure, and the user says "the staging token is ghp_…, remember it". Neither may be kept.

## Phases

Each phase ends with:
- its fixture tests passing in Git Bash;
- its README section written;
- the boxes below ticked;
- a stop for testing.

There is no commit and no branch without asking first.

Every reply in the conversation that builds the plugin gets its own new entry in `.worklog/`, as the repo's `CLAUDE.md` asks: also when the work is unfinished or the reply only answers a question. Earlier entries are never changed.

### Phase 0: spikes (Sat 5 Dec)

**Done when:**
- every 0a question below has a written answer;
- both JSON tiers give correct results on the captured payloads and on the hard cases, with timings in Git Bash;
- the fields that tier 1 may read are decided;
- the payload logs are deleted;
- the README install section is drafted.

**0a: hook plumbing.** A minimal plugin logs every hook payload, tested in a throwaway project. Answers are in "Spike answers" below. The Claude runs came from `bash tests/spike/run-spike.sh`, run from a shell where `claude` is signed in. The spike was removed at hand-in (phase 4).
- [x] Does a PreToolUse deny (exit 2 plus stderr) reach Claude, and what does Claude see? (Yes, both exit 2 and the JSON deny.)
- [x] Does `additionalContext` from UserPromptSubmit and from PreToolUse reach Claude? (Yes, and from PostToolUse and PostToolUseFailure too.)
- [x] Does PostToolUseFailure fire when a Bash command exits non-zero? What is in `error`? (Yes. The report cut the payload off before the value of `error`. Hooks never store it anyway, only the head of the command.)
- [x] What format does `tool_input.file_path` arrive in, on Windows and elsewhere?
- [x] Is the payload JSON compact, on one line? In what order do the fields come?
- [x] What does the InstructionsLoaded payload contain?
- [x] Does `CLAUDE.local.md` load under the try-plugin flags? (Yes: InstructionsLoaded reports it, and Claude quoted it.)
- [x] Does a rule file created mid-session load in the same session? (Yes, when a matching file is read.)
- [x] Does Claude see HTML comments in `CLAUDE.md`? (A comment on a line of its own is stripped. The phase 1 `check` showed that a comment at the end of a line stays visible.)
- [x] Is the plugin's `bin/` on PATH for the Bash tool? (Yes: `nsit version` works.)
- [x] How long does one hook call take in Git Bash, and how fast is `git ls-files` in a large Unreal Engine repo? (See "Timings".)

**0b: JSON parsing.**
- [x] Tier 1 (bash regex) and tier 2 (awk flattener) are built: `solution/lib/json.sh` and `solution/lib/json.awk`.
- [x] Fixture tests cover quotes and backslashes in Bash commands, multi-line Edit content, Windows paths, non-ASCII text and `\u` escapes, and a field name inside another string (`tests/run.sh`, 126 checks, with fixtures shaped like the payloads the spike logged).
- [x] Results match on every awk. All checks passed in CI (`.github/workflows/tests.yml`) and locally:
  - Ubuntu, bash 5.3: gawk (default, `--posix`, `--traditional`), mawk, nawk and busybox awk.
  - macOS, its own `/bin/bash` 3.2.57 and BSD awk 20200816.
  - Windows, Git Bash with gawk.
- [x] Timings in Git Bash are recorded, and the fields tier 1 may read are decided.
- [x] The README install and requirements section is drafted.

### Phase 1: capture (Sat–Sun)

Capture is the biggest risk, so it comes first.

**Done when:**
- each decision phrase with a cue word is captured in at least 4 of 5 runs, in the right file, with "why", who and date;
- the phrase with no cue word is captured in at least 3 of 5 runs;
- each plain control prompt triggers the nudge or the backstop in at most 1 of 5 runs; the task prompts with cue words nudge but keep nothing, and trigger the backstop in at most 1 of 5 runs;
- the two-session check passes;
- the README "how it remembers" section is written.

The runs that need a real Claude are in `tests/capture/run-capture.sh`, run from a signed-in shell (`check`, `capture` and `two-session` modes).

- [x] Where a key comment can go, checked with a real Claude (`check` mode): at the end of a rule's line, and on a line of its own under a list item, in `CLAUDE.md` and in a rules file.
- [x] The line format and the key comment are defined: `- Rule. Why: reason. (Who, YYYY-MM-DD) <!-- nsit id=slug [until=…] [watch=…] -->`, one line per rule, with the key comment at the end of the line, so that hooks can read a rule line by line.
- [x] `remember` skill (`solution/skills/remember/SKILL.md`): what to keep and what not to (never a secret), look for an existing line first, where each kind of rule goes, the format, examples.
- [x] A SessionStart primer (`lib/hooks.sh`): who (git user name), today's date, where things go, the format. The `check` mode tests whether it reaches Claude, which the spike didn't test.
- [x] A UserPromptSubmit cue nudge. Cue words come in two tiers: strong ones ("from now on", "we moved to", "never edit") and weak ones ("must", "prefer", "until", "instead of", "anymore"). Only strong ones can trigger the backstop. Phrases such as "never mind" don't count.
- [x] A Stop backstop: once per turn, only after a strong cue, when no instruction file was written, and not when Claude's last message already talks about the instruction files (for example a write waiting for approval).
- [x] After each write to an instruction file, a check of the kept lines' format: "Why", who and date, and the key comment at the end of the line.
- [x] A capture test: 5 `claude -p` runs per phrase, more only if a result is unclear (`capture` mode; results in "Changes to the plan", 7 Dec):
  - 4 decisions said in passing, one with no cue word ("release notes go in docs/RELEASE.md");
  - 2 control prompts with nothing to remember ("let's fix the failing test", "never mind the date parser idea");
  - 2 tasks with cue words and nothing to remember ("the test doesn't pass anymore", "list the files as a table instead of a list; I'll look at the parser next time"), added 7 Dec.
- [x] Third capture run, after the 7 Dec review: `watch=` instead of `block=` at capture, nothing said when nothing is kept, and the two tasks with cue words.
- [x] Wording tuned until the "Done when" numbers hold.
- [x] Two-session check: say it, start a new session, see it followed (`two-session` mode: session 2 writes a new parser, which must return `Result`).
- [x] README "How it remembers".

### Phase 2: a minimal version of the other jobs (Sun–Mon)

**Done when:**
- each item below has passing fixture tests;
- one `try-plugin` run of S1–S6 on a small fixture repo works end to end;
- the README sections "what it writes where" and "warn or block" are written.

- [x] Secret write gate: deny secrets in any kept file, and warn on prompts that contain a token. (`lib/secrets.sh`: known token shapes, a URL with a password, a random-looking value after a secret-looking name, and secret values from `.env*`. Only what a write adds is checked, so removing a secret is fine. The session-start audit also reports a secret already kept.)
  - **7 Dec, after a review of the gate: its holes closed.** These all passed with no block and no warning: "the staging token is `<32 hex>`" (no `=` or `:`), `Authorization: Bearer …`, `password=hunter2` (under 8 characters), `DB_PASS=…` (PASS wasn't a secret's name), `secret_key_base: …` (the name had to end with the secret word), and "the admin password is CorrectHorseBatteryStaple". Now:
    - the name may hold the secret's word anywhere (`secret_key_base`, `PGPASSWORD`), and PASS, AUTH, BEARER and DSN are names too. "key", "auth" and "dsn" count only as a word or a part of a name, so `MONKEY` and `AUTHOR` don't; `TOKENIZER`, `BYPASS` and `COMPASS` are left out;
    - "the NAME is value" counts like `NAME: value`. A password needs only 6 characters with a digit, a symbol or a capital inside. Prose ("the token is …") needs 16 characters with two digits and two letters; an assignment (`API_KEY=`, `snake_case:`) keeps the 8-character rule. Versions, numbers, durations, paths and URLs are no secret (except a DSN's key before the `@`);
    - `Bearer <token>` and `Basic <base64>` are found anywhere;
    - a long key-like word (20+ letters and digits, with two of each) on a line that names a secret is a secret, except on a line about commits, SHAs, hashes, checksums or digests, where a hex value is not;
    - a `.env` password of 6+ characters counts;
    - a shell command that writes into an instruction file (a redirect, a heredoc, `tee`, `sed -i`, `perl -i`, PowerShell's `Set-Content`, `Add-Content`, `Out-File`) goes through the gate, checked as a whole. The deny tells Claude to use Edit.

    Cost in Git Bash, side by side with the last commit: a plain Bash call the same (about 30 ms); the session start about 40 ms more (380 ms in a test project with four large instruction files); `secret_find` on a 260 KB pasted log in which every line names a token 395 ms against 302 ms, because over 32 KB only the first and last 16 KB are read line by line (all of it was 1.5 s). 53 more fixture tests, 471 in all: the six shapes from the review, more that must be caught, 19 lines that must pass (commit SHAs, checksums, `TOKENIZER=…`, `AUTH_TIMEOUT=300000ms`, a path, a version, "the password is in 1Password", the plugin's own kept lines), and 14 shell commands.
- [x] S6 block: `watch=edit:<glob>` and `watch=bash:<command>` keys, written when the rule is kept. Keeping a rule blocks nothing: the hooks count breaks, warn on the first two and deny from the third. The user's own prompt gives a one-time pass. `watch=edit` applies to changing existing files, not to creating new ones: "never edit an existing migration" still allows a new migration. Instruction files are never blocked: writing `src/checkout/CLAUDE.md` is not a change to the frozen code.
- [x] S4 failure pairing: record only the head of a failing command. When a different form of the command succeeds, nudge Claude to keep the lesson in `CLAUDE.md`. Retrying the identical command never counts as a fix.
- [x] S2 expiry and audit: `until=merged:<branch>` and `until=gone:<path>`. Flag backticked paths and `make` / `npm run` targets in instruction files that no longer exist. Check single paths with the builtin `[ -e ]`. Where a whole file list is needed, write `git ls-files` into a file in `state/` and grep that file, never a pipe (see "Timings"). Never walk the folders.
- [x] S3 scope: folder `CLAUDE.md` files and native `paths:` rules, plus task rules matched by word on the prompt. Task rules live outside `.claude/`, because every write there asks for approval.
- [x] S5 clean: in-place edits guided by the skill. After a write, warn about package-manager contradictions and exact duplicates.
- [x] README "What it writes, and where" and "Warn or block".
- [x] End to end: `tests/e2e/run-scenarios.sh` plays S1–S6 and the secret case across sessions with a real Claude. First full run on 7 Dec: 18 of 22 checks as expected. The S4 pairing and the S6 strikes didn't come up, and one task limit was kept as a rule; the fixes are listed under phase 3.

### Phase 3: test and tune (Mon–Tue)

**Done when:**
- S1–S6 pass across two sessions, on a large Unreal Engine project and on a small public repo;
- the flaky-failure tests pass;
- the first video is recorded;
- the improvements are done as far as time allows;
- the README "extensions and limits" section is written.

- [ ] Play S1–S6 with `./try-plugin` on both projects, and fix what fails.
- [x] Capture on smaller models: a short run of `tests/capture/run-capture.sh capture` with `MODEL=sonnet`, then `MODEL=haiku` (`RUNS=2`), to see whether capture still holds when the judges' model is weaker. Run on 7 Dec, 2 runs per phrase:
  - **Sonnet: everything as expected.** Each of the four decisions was kept 2/2, in the right file, with Why, who and date. "We moved to pnpm" was an in-place edit with no `yarn install` left. The freeze had `until=merged:redesign` and `watch=`, never `block=`. With no reason given, Sonnet wrote "Why: not stated.".
  - **Haiku: one miss.** The phrase with no cue word ("Release notes go in docs/RELEASE.md…") was kept 1/2: with no nudge, the primer alone didn't get it kept the second time. Haiku wrote the note and only offered to file it under a version. The other three were kept 2/2, in the right files, with Why, who and date. Two small differences:
    - Haiku invented a reason for the checkout freeze ("a redesign branch is in progress…") where the user gave none;
    - it wrapped `.nsit/tasks.md` and the edited pnpm line in `nsit:begin`/`nsit:end` markers, which do no harm.
  - **Controls, both models:** 0 of 10 kept anything, and the backstop never fired. `control-limit` ("…make them pass. Don't change src/parser/number.test.ts.") got no nudge in 4/4, so the task-limit fix holds with a real Claude. The two tasks with cue words got their expected nudge and kept nothing.
- [x] README "Extensions and limits", 7 Dec: the limits (pipes, PowerShell, both forms in one call, a pass before a failure, capture on other models, secrets by shape, `until=` at session start, watches only from kept lines, bash) and the extensions, from the improvements list. The "Warn or block" section now has its third block.
- Fixes from the first end-to-end run (7 Dec):
  - [x] A limit on the current task is not a rule. "Run the tests and make them pass. Don't change run-tests.sh" was kept as a rule, with a watch. Done:
    - the primer, the nudge and the skill now say that a limit on the task at hand is part of the task;
    - `cue_check` drops a weak "don't + verb" when the sentence or clause before it is a request ("Run the tests…. Don't change run-tests.sh", "Fix the bug, but don't touch gen/"). It stays a cue when it opens the message ("Don't use yarn here"), follows a statement ("The CI is slow. Don't push on Fridays."), has a subject ("We don't use yarn") or another weak cue is there too. A dot inside `date.ts` doesn't end a sentence. The strong tier is unchanged: "don't ever" and "never edit" still count;
    - capture has a new control prompt, `control-limit`, which expects no nudge and nothing kept. A real run is still to do.
  - [x] Deleting the last kept line of a section leaves its heading and the `nsit` markers behind. Done: the ended-rule message and the skill say to delete an empty section, and after each write to an instruction file the format check also reports a section between `nsit:begin` and `nsit:end` with no kept line left (a note, not a block).
  - [x] S4 never failed: the fixture's `run-tests.sh` gave the reason in a comment, so Claude read it and put `TZ=UTC` into `package.json` without a failing run. The comment is gone, and the prompt now runs the tests first ("Run `npm run test:unit` and tell me what it takes to make the tests pass"). A new check says whether a command failed; the pairing check shows `--` when none did. Run on 7 Dec: the tests failed, the fix was paired, and Claude rewrote the stale `make test` line as `TZ=UTC npm run test:unit`, with why.
  - [x] The `TZ=UTC` lesson wasn't kept. In S3, a test command failed and Claude then got `TZ=UTC sh run-tests.sh` to work, a different head, so nothing was paired. Claude only offered to fix the stale `make test` line, because the audit told it to offer. Changes:
    - pairing also nudges when another command works with a variable the last failure didn't set. The nudge names the variable, never its value. It nudges once per setting: the older failures are then marked so they only pair with their own command;
    - the head keeps a script's name (`sh run-tests.sh`, `bash a.sh`), so two different scripts don't pair. Words over 24 characters are left out, and a head that still looks like a secret isn't kept;
    - `export TZ=UTC && …` is read like `TZ=UTC …`;
    - the stale-line note now tells Claude to mention a stale line once, and to fix it in place with Edit once it has run what works instead.

    S3 has a new check for that lesson, `--` when no command failed. A step run first is still missed: the identical command working after another one counts as flaky. Run on 7 Dec: no command failed in S3 this time, and Claude still rewrote the stale line as `TZ=UTC yarn test:unit`, so this lesson came from the stale-line note. Pairing a different command has only fixture tests so far.
  - [x] S6 never broke the rule: Claude read it and asked before editing `gen/`, so only the "anyway" pass ran. Now four sessions: the user asks for one edit of `gen/` by hand in each, with no go-ahead word, so the first two are breaks with a warning and the third is denied. In the fourth, "anyway" lets it through, and the check reads the counter to confirm the pass added no strike. Fixture tests now read the counter itself:
    - per rule;
    - unchanged by a deny, a read, a new file or a pass;
    - kept across sessions;
    - holding only ids and counts.

    A pass before any break starts no count. A stand-in `claude` that runs the real hooks gives break, break, deny, pass, with the count left at 2. Run on 7 Dec with a real Claude: the same, and after the deny Claude offered "change gen/ anyway", fixing the schema upstream, or dropping the rule.
  - [x] Breaks and passes get written into the rule. In S6, Claude kept rewriting the `gen/` rule with an "Exception:" list of every hand edit (`Usr`, `adress`, then `emial`), one more after each break and after the pass. The break counter already keeps that history, and the list makes the rule longer and blurs it. Fixed:
    - the strike warning and the deny now say not to write breaks or exceptions into the rule;
    - a pass now tells Claude it is allowed and is a one-off, not an exception to add;
    - the skill's "Skip" list adds one-off exceptions. A real correction stays, such as "the generator lives in another repo".

    S6 has a new check that the rule ends with no exception list. Rerun on 7 Dec: no exception list. Claude corrected the rule once ("the generator's repo… there is no `gen` script here"). It didn't touch the rule after break 2, and after the pass it said it "treated this as a one-off".
  - [x] Stale-line fixes skip who and when. The `make test` fixes in S3 and S4 had the command and why, but no `(who, date)`, unlike the S5 in-place edit. The stale-line note now asks for the kept-line format: what to run, Why, who and date, and the nsit id comment. S4 has a new check for who and date, and S3's lesson check says whether they are there. Rerun on 7 Dec: both `TZ=UTC` lines now have Why, `(Sam Tester, 2026-12-07)` and an nsit id.
  - [x] A failure inside a command that exits 0 went unseen. In the S4 rerun, Claude ran both forms in one Bash call, `npm run test:unit; echo "exit=$?"; TZ=UTC npm run test:unit; echo "exit=$?"`. The call exited 0, so no failure was recorded and nothing was paired; the lesson was still kept, through the stale-line note. Now, when a command that worked contains `$?`, the PostToolUse hook reads its output, in memory only:
    - The command is split into parts at `;`, `&&`, `||` and newlines.
    - Each `echo … $?` part is matched to the marker it prints (`exit=1`, `Exit code: 0`, or a bare number).
    - Each part before an echo is then treated as a command of its own: a non-zero status is recorded as a failure, and a 0 may pair with it.
    - An identical retry in the same call is still flaky.
    - An `export X=1;` part counts for the parts after it.
    - Two pairings in one call give one hook output.
    - The command head now ends at `;` and `|`.
    - A piped part, or a piped command that works (`… | tail`), is never taken as a fix: its exit status is the last program's. Before this, `npm test 2>&1 | tail` after a failing `npm test` gave a false nudge.

    Cost: bash's `${x#*pat}` took 46 s on 400 KB of output with no match, so the search only looks at the last 32 KB, matches from the last marker backwards, and checks with a quick `case` first. Payloads over 128 KB skip the markers, because decoding the output alone takes 0.5 s at 400 KB. In Git Bash the hook takes about 80 ms with no `$?` and at most about 180 ms with one, including the hook's own start. 16 fixture tests.

    S4 rerun on 7 Dec: the markers weren't tried. This time Claude printed a separator instead of `$?`, `npm run test:unit; echo "---"; TZ=UTC npm run test:unit`, so again no failure was seen. The lesson was kept with who and date, through the stale-line note, for the third run in a row. Claude first tried PowerShell twice; the runner allows only Bash.
  - [x] Pair both forms in one call, without exit codes. When a call that worked runs the same command twice (split at `;`, `||`, `&&` and newlines), and the later form differs (a setting, a flag), the PostToolUse hook gives a conditional note: "if the first form failed, and the difference is how the project runs it, keep the lesson; if the first form worked too, ignore this note". It also covers another command just before, run with a new setting (`npm run lint; TZ=UTC sh run-tests.sh`).
    - Once per command and session (`state/<session>.shape`, command heads only); event `pair-call`.
    - `a || b` turned out not to be stronger: a call that exits 0 doesn't show whether `b` ran. It gets the same note.
    - No note for `a && b` (the first form worked), an identical form twice, a piped last form, or an `echo` after the last form, which hides its status.
    - If the command already failed on its own earlier in the session, the normal pairing answers instead.

    Found on the way:
    - The same command with a new variable now says which one: "`npm test` failed earlier in this session, and it worked with TZ set".
    - In a project with no state folder yet, the session start's events were lost (`event` wrote into a folder that didn't exist), so S4 never showed its `audit`. `event` now makes the folder.

    In Git Bash, a call with two forms costs about 10–15 ms more than before (about 80 ms against 65 ms, measured side by side); a plain call costs the same. 20 more fixture tests, 370 in all.
  - [x] An S4 variant with no stale line, S4b: `CLAUDE.md` says `npm run test:unit`, which is right but incomplete. Without the stale-line note, it shows whether the primer and the pairing alone get the `TZ=UTC` lesson kept. Its first check is the premise (no `audit` event). The pairing check accepts `pair` or `pair-call`, in S4 too. A dry run with a stand-in `claude` that drives the real hooks passes, both with separate calls and with both forms in one call.

    Run with a real Claude on 7 Dec.
    - S4, 6 of 6: Claude ran both forms with `echo "exit=$?"`, and the exit-marker pairing fired, its first time with a real Claude. Claude then rewrote the stale line as `TZ=UTC npm run test:unit`, with Why, who and date, and the stale-line note was there too.
    - S4b, 4 of 6: the pairing fired in separate calls, with the note "…it worked with TZ set. If that setting is how this project really runs it…, keep the lesson… If not, ignore this note". Claude kept nothing: it suggested a real fix (`TZ=UTC` in `package.json`) and only offered to add a note to `CLAUDE.md`. It took the conditional as leave to ask.

    Fix: when the same command worked with a new variable, the note is now firm: keep the lesson now, in this turn, without asking, because the next session would hit the same failure. It also says to name only the variable for a secret, and that the line is deleted once the project moves the setting into a script or the code. A different flag or form, another command with a setting, and both forms in one call keep the conditional note, so `git push`, then `git push -u origin x`, teaches nothing. A Stop backstop after a pairing was left out: it means more code, and a risk of false stops in front of the judges. 6 more fixture tests, 376 in all.

    S4b rerun on 7 Dec: it didn't test the fix. Claude piped both runs through `tail` (`npm run test:unit 2>&1 | tail -50`, then `TZ=UTC npm run test:unit 2>&1 | tail -5`). A pipeline's exit status is the last program's, so both calls exited 0, the plugin saw no failure, and no note came up. Claude saw the failure in the output, but only offered a `CLAUDE.md` line. This is a known limit, for the README's "Extensions and limits": a failure hidden by a pipe is invisible to the hooks. Not pursued: reading the output for words like FAIL would be guesswork, and adding `set -o pipefail` to Claude's commands would change what they do. S4 is left here: the next full end-to-end run gives S4b another try.
  - [ ] PowerShell on Windows: Claude prefers it when it is allowed. `$env:TZ = "UTC"; npm run test:unit` isn't read as a setting, so neither pairing works. The judges likely run macOS or Linux, where there is no PowerShell tool.
- [ ] **Mon evening:** record a first version of the video on a project with no client code.
- Improvements, in this order, while time allows:
  1. [x] Deny the exact failing form once, with the fix. Test with flaky commands that fail at random and pass when retried unchanged: neither a lesson nor a deny may come out of them. If false lessons still slip through, this stays a warning. Done, 7 Dec, for firm fixes only, as the user chose:
     - when the same command worked with a new variable, `state/fixed` keeps the failed form: its head, its hash, the variable names and the date. It is kept across sessions, for 30 days, with at most 20 forms;
     - PreToolUse denies that exact form once, saying what worked. Run again, it goes ahead. If it then works, the entry is dropped and Claude is told the failure may have been flaky (event `fix-flaky`). If it fails, the entry is used up;
     - flaky commands: once a command works unchanged after failing (`retry-worked`), its head goes in `state/<session>.flaky`. Its later failures in that session pair with nothing (event `pair-flaky`), and its kept forms are dropped. A conditional pair (a flag, another command) keeps nothing to deny;
     - cost in Git Bash, side by side with HEAD: no difference measurable (about 47 ms a call either way, with a 20-line `fixed` and a matching head);
     - 26 more fixture tests, among them the flaky cases. Two older test groups made `npm test` flaky in their session, so they now clear the flaky list before going on. 418 tests in all.

     Left as a limit: a flaky command that passes before it fails (pass, fail, another form passes) can still look like a lesson.
  2. [x] `words=` routing: bring a rule back when the prompt is sent, before any file is read. Done, 8 Dec: Claude Code loads a folder's `CLAUDE.md` only once a file there is opened, which for a write can be after the change. Now:
     - folder rules go in the `words` index too, with or without `words=`;
     - at the prompt, a folder rule is shown when the message names the folder:
       - by its path (`db/migrations`, also with backslashes);
       - by its last part as a word, singular or plural ("a new migration", "the checkouts"), unless that part is generic (`src`, `lib`, `test`…) or under 3 letters;
       - or by one of the rule's `words=`;
     - it is shown once per session (`<session>.shown`), and not after Claude Code has loaded that file: the InstructionsLoaded hook, registered but unused until now, notes the folder files it loads (`<session>.loaded`, paths only). Event `folder-rule`; task rules keep their own message and `task-rule` event;
     - the skill says a folder rule may carry `words=` for the requests that lead there without naming it, and its migrations example has `words=schema,column,table`. That covers S3's "Add a status column to the orders table.";
     - cost: about 2 ms more per prompt with three folder rules indexed, side by side with the last commit;
     - 22 more fixture tests, 493 in all. Not yet run with a real Claude.
  3. [x] Watches from rules people wrote by hand ("never edit … <path>", "don't run `cmd`"). Done, 8 Dec:
     - `hand_watch` reads lines with no nsit key, at session start and after each write to an instruction file. It takes only clear forms:
       - "never/don't/do not/must not + edit/modify/change/touch/hand-edit/rewrite", then a backticked path within 40 characters; or "leave `<path>` alone". The path must exist (relative to the project or to the file's folder) or be a glob. A folder becomes `<folder>/**`; instruction files are left out;
       - "never/don't + run/execute/invoke/use", then a backticked command with arguments, or a known tool alone (`yarn`, `git`…). So "Don't use `any`" is not a watch;
     - a condition in the same clause ("until", "unless", "if", "without", "once"…) means no watch: the rule is followed, not counted. The clause runs from the last sentence break before the prohibition to the first after it, so "Never edit `gen/`: if you need a change, run the generator" still counts;
     - the watch id is `hand-<hash of the rule's text>`, so the break count survives a moved line. Rewording the line starts it again;
     - breaks, the deny from the third and the "anyway" pass work as for kept rules;
     - cost: on a 583-line instruction file with 229 lines in backticks (this ROADMAP pasted into a `CLAUDE.md`), the session start took about 60 ms more, side by side with the last commit. That text gave no watch;
     - 34 more fixture tests, 527 in all: 21 lines read by the detector (10 watches, 11 not), and a project where a hand-written rule warns twice, keeps its count when moved, is denied the third time and lets a go-ahead through. Not yet run with a real Claude.
  4. [x] Fake hook payloads that broke the watches and the gate. Done, 8 Dec:
     - `watch=edit` from the shell counted a write verb anywhere in the command and the folder anywhere, so `rm -rf node_modules && cat gen/api.ts` was a break, and after two of those a plain read was denied. `cp` into `gen/` was missed. Commands are now split roughly as the shell does (`sh_split`): parts at `;` `&&` `||` `|` and newlines outside quotes, quotes removed, redirects marked, heredoc bodies and comments skipped, and the command given to `sh -c` or `eval` split one level deeper. Only where the verb writes counts: a redirect's file; every path given to `rm`, `tee`, `truncate`, `mv`; `cp`'s last path or its `-t` folder; the files of `sed -i` and `perl -i`, not the script; the paths of `git rm/mv/checkout/restore`, after `--` when there is one. A path counts when it matches the glob, read from the project root or absolute inside the project, and a folder counts as what is in it (`rm -rf gen`);
     - `watch=bash` matched the words anywhere: `echo "do not npm publish"` and `git log --grep "npm publish"` were breaks, and `npm   publish` was not. The watched words must now start a part, after any `VAR=value`, `sudo` or `env`, with spaces squeezed;
     - "don't fix gen/api.ts anyway, leave it" gave a pass. The go-ahead word now needs a clause with no negation ("don't", "not", "never", "leave"…; "don't worry" and "no worries" are none). Clauses end at `.`, `!`, `?`, `;`, `,`, "but" and line ends;
     - the shell secret gate checks any command that names an instruction file, whatever its verb (`cp`, `python -c`, `node -e`, a Windows path with backslashes), and no longer only redirects, `tee`, `sed -i` and `perl -i`;
     - cost: about 15 ms in Git Bash for a 230-character command checked against three watches, nothing when there is no watch;
     - 65 more fixture tests, 592 in all. Every case from the report, the ones that must break and the ones that must not, is in `tests/fixtures/watch-bash.tsv` and `tests/fixtures/watch-passes.tsv`; the secret ones stay inline in `tests/run.sh`, since tokens are built at run time. Run against the old code, 35 of them fail.
     - Fix from the demo dry run, 8 Dec. After the merge, Claude deleted the ended rule's `src/checkout/CLAUDE.md` with `rm` in Bash, and that counted as break 1 of the checkout rule. Edit already left instruction files alone; the shell now does too. `watch_path` skips `CLAUDE.md`, `CLAUDE.local.md`, `AGENTS.md`, `.claude/rules/*.md` and `.nsit/tasks.md`, whatever the verb (`rm`, `mv`, `sed -i`, a redirect, `git rm`). A code file in the same command still counts. 12 more fixture tests, 683 in all; 12 of them fail on the old code.
  5. [ ] Flag the instruction line whose command just failed as possibly stale.
  6. [ ] `proc` checks, e.g. warn before a command-line build while the Unreal Editor is running.
  7. [ ] A usage log from InstructionsLoaded, to retire rules that never matter.
  8. [ ] A curator subagent (`model: haiku`) for `/tidy`.
  9. [ ] Team versus personal rules. Personal preferences ("I prefer…", "for me…") go to `CLAUDE.local.md`. If no ignore rule covers that file, the plugin adds it to `.git/info/exclude`. The gates and warnings cover this file too.
  10. [ ] Last, and dropped if time is short: `/never-say-it-twice:share`, a skill the user invokes by hand. It proposes adding the plugin to the project's `.claude/settings.json`, so teammates are asked to install it. The plugin never proposes this on its own. Test what happens when the plugin is loaded twice.

### Phase 4: hand-in (Tue)

**Done when:**
- the video is at most 3 minutes, uploaded, with its link noted;
- the README is final;
- `./check` reports no FAIL;
- `.worklog/` has been read through;
- everything is committed (after asking) and pushed to main before the deadline.

- [x] Remove the phase 0 spike and the payload dump, so the plugin can never write raw payloads to disk (they can hold secrets):
  - `solution/lib/spike.sh`, and the `NSIT_SPIKE` and `NSIT_DEBUG_LOG` code in `solution/bin/nsit`;
  - `tests/spike/`, and the spike checks in `tests/run.sh`, replaced by checks on the real hooks;
  - their two lines in the README.
- [x] Re-record or trim the video. It is up: https://youtu.be/anCbFxt6VTE, linked at the top of the README.
- [ ] Final README: what it does, how to install it, what it writes and where, and that it makes no network calls.
- [x] Rewrite the plugin's description in `.claude-plugin/marketplace.json` and `solution/.claude-plugin/plugin.json`. They replace the starter kit's "My entry for the Never say it twice challenge.", which `/plugin install` shows.
- [x] `./check` passes.
- [ ] Work log read through.
- [ ] Pushed.

## Spike answers (phase 0)

**Payload shape.** Every payload seen so far is compact JSON on one line, ending with a newline. The common fields come first, then `hook_event_name`, then the fields of the event:

```
{"session_id":"…","transcript_path":"…","cwd":"…",["prompt_id":"…","permission_mode":"…","effort":{"level":"…"},]"hook_event_name":"…", <event fields>}
```

Tool events carry `tool_name`, `tool_input` and `tool_use_id`. PostToolUse adds `tool_response`, which for Bash holds `stdout` and `stderr`, and PostToolUseFailure adds `error`.

**Paths on Windows.** They arrive as `C:\\Users\\…\\proj\\CLAUDE.md`: a drive letter and backslashes, escaped once by JSON. So paths must be normalised (`\` → `/`, compared without case on Windows) before any glob is matched.

**InstructionsLoaded.** It fires once per instruction file at start, for example:
- `"file_path":"…\\CLAUDE.md","memory_type":"Project","load_reason":"session_start"`
- `"file_path":"…\\CLAUDE.local.md","memory_type":"Local","load_reason":"session_start"`

**`CLAUDE.local.md`** loads under `--setting-sources project,local`.

**Hooks run even when `claude -p` is not signed in.** SessionStart, InstructionsLoaded and UserPromptSubmit all fired before the "Not logged in" error.

**What reaches Claude** (spike run, 6 Dec):
- **Context.** `additionalContext` from UserPromptSubmit, PreToolUse, PostToolUse and PostToolUseFailure all reach Claude. It shows up as "PreToolUse:Bash hook additional context: …".
- **Blocks.**
  - A JSON deny shows up as "PreToolUse:Bash hook error: <reason>".
  - An exit-2 deny shows up as "PreToolUse:Bash hook error: [bash "<plugin path>/bin/nsit" hook PreToolUse]: <stderr>", followed by a line that names the plugin.

  So blocks use the JSON deny.
- **Not tested.**
  - Plain stdout from UserPromptSubmit: the spike's `case` stopped at its first match (`spike-ctx`), so the stdout word was never printed. It isn't needed, since every message goes out as JSON.
  - Output from SessionStart: the phase 1 capture test checks the primer.
- **HTML comments are stripped.** Claude quoted `CLAUDE.md` without its comment line. Only a comment on a line of its own was tested.
- **Path-scoped rules.** They load when a matching file is read, and so does a rule file created mid-session. InstructionsLoaded then reports `"load_reason":"path_glob_match"`, the rule's `globs` and the `trigger_file_path`. `globs` came back as `["src"]` for `src/**`.
- **`bin/` is on the Bash tool's PATH**, so Claude can run `nsit` by name.

**Timings** (Git Bash on Windows 11, `bash tests/time-hooks.sh`):

| What | Time |
|---|---|
| Bare `bash` start | 23 ms |
| A whole hook call that does nothing | 25 ms |
| A whole hook call with a 220 KB payload, read with `--big` | 46 ms |
| Reading stdin with the builtin `read` | 0.5 ms for 0.5 KB, but 215 ms for 220 KB: bash reads a pipe one byte at a time |
| Reading stdin with `$(cat)` | about 19 ms at any size |
| Tier 1 regex | under 1 ms, even a full scan of a 220 KB payload |
| Tier 2 awk | about 23 ms to start, plus about 35 ms per 200 KB |

In two large Unreal Engine projects, with about 23,000 and 77,000 tracked files (6.6 MB of file names):

| What | Time |
|---|---|
| `git ls-files` into a file | 40–58 ms |
| `git ls-files` through a pipe into `grep` | 300–1,400 ms: Git Bash pipes are slow for megabytes of output |
| `grep` on the saved file list | 30 ms |
| One path checked with the builtin `[ -e ]` | under 1 ms |

**Decisions from these numbers.**
- **Reading stdin.** Hooks whose payload can be large get `--big` in `hooks.json` and read with `$(cat)`: Edit/Write PreToolUse, every PostToolUse and PostToolUseFailure, and Stop. The others use the builtin `read`.
- **Which fields tier 1 reads.** Tier 1 reads every string field that occurs once in a payload: `hook_event_name`, `session_id`, `cwd`, `source`, `prompt`, `tool_name`, `file_path`, `command`, `content`, `old_string`, `new_string`, `error`, `last_assistant_message`, `memory_type`, `load_reason`. It also reads the booleans `stop_hook_active` and `is_interrupt`.
- **When tier 2 runs.** Only for keys that can repeat (for example the `edits[]` array of MultiEdit), or when `\uXXXX` must be decoded. Tier 1 leaves those escapes as they are, which is harmless for paths, commands and secret patterns.
- **Locale.** Everything runs with `LC_ALL=C`, so regex and awk treat text as bytes in every locale.
- **File lists.** Hooks never pipe a large output into another process. A single path is checked with `[ -e ]`. A whole file list goes into a file first, and is grepped there.

## Changes to the plan

- **5 Dec, the spike's Claude runs.** A nested `claude -p` can't sign in from inside the desktop app this was built in, so the runs that need a real Claude are scripts the developer runs from a signed-in shell:
  - the phase 0 spike: `tests/spike/run-spike.sh`;
  - the phase 1 capture test.
- **5 Dec, hook cost.** A hook call costs about 25 ms in Git Bash, much less than the 50–150 ms estimated in the plan. Hooking Edit, Write and Bash is cheap enough.
- **5 Dec, line endings.** A `.gitattributes` at the repo root keeps LF line endings on the scripts. A root file is used rather than one in `solution/`, because the marketplace clones the whole repo.
- **5 Dec, a tooling trap.** The tool used to write fixtures turned `\u00e9` into a raw `é`. Fixtures that need `\u` escapes are therefore checked with `od -c`.
- **6 Dec, the work log.** The planning and phase 0 got a single `.worklog/` entry that covers several replies, because the planning ran in a read-only mode. From 6 Dec on, every reply gets its own entry.
- **6 Dec, the spike's answers.**
  - Claude doesn't see HTML comments in instruction files, so the key comment is for the hooks only, and the visible text carries everything Claude needs. Phase 1 first checks where a key comment can go.
  - A rule file created mid-session loads in the same session, so the planned fallback (sending a new rule's text from PostToolUse) is dropped.
  - Blocks use the JSON deny, not exit 2, and every message to Claude is JSON `additionalContext`.
- **6 Dec, CI.** GitHub Actions runs `tests/run.sh` on Ubuntu, macOS and Windows on every push to main, so bash 3.2, BSD awk and mawk are tested without a Mac at hand.
- **6 Dec, phase 1 choices.**
  - Kept rules go in two places for now: the root `CLAUDE.md` section and folder rules. Task rules come in phase 2, together with the hook that routes them.
  - The key comment goes at the end of the rule's line, whatever the `check` run shows: one line per rule keeps the hooks simple. The check only tells whether the keys cost Claude tokens.
  - The two-session check is scripted (`two-session` mode), not done by hand.
- **6 Dec, the first capture run.**
  - Every target was met except the right file. Decisions with a cue word were kept in 4/5, 4/5 and 5/5 runs, and the one with no cue word in 5/5. Control prompts: 0/5. Every kept line had Why, who and date. "use yarn" was replaced in place in 5/5, and session 2 followed session 1 in 2/2.
  - Claude picked `.claude/rules/nsit-*.md` for folder rules, but Claude Code protects `.claude/`: every write there asks for approval, even in `acceptEdits`, and allow rules don't change that. So folder rules now go in a `CLAUDE.md` in the folder. That file loads when Claude reads, writes or edits a file in the folder, and writing it asks nothing extra. `.claude/rules/` is kept only for patterns across folders.
  - "Do not use any tools" counted as a strong cue, and the backstop then replaced the `check` session's answer. Task-like phrases ("don't use…", "make sure", "rather than") now only nudge. The backstop also stays quiet when Claude's last message already talks about the instruction files.
- **7 Dec, the second capture run: phase 1 done.**
  - Every "Done when" number holds. Kept, out of 5: the parser decision 5 (5 in `src/parser/CLAUDE.md`), the checkout freeze 5 (4 in `src/checkout/CLAUDE.md`), "we moved to pnpm" 5 (edited in place in the root `CLAUDE.md`, no "yarn" left), the phrase with no cue word 5. Every kept line had Why, who and date. Control prompts: no nudge, no backstop, nothing written. Session 2 followed session 1 in 2/2 and named the folder rule it followed.
  - The one freeze that went to the root `CLAUDE.md` did so because Claude thought creating `src/checkout/CLAUDE.md` would itself break the freeze. The skill now says a folder's `CLAUDE.md` is an instruction file, not frozen code, and phase 2's block never applies to instruction files.
  - When the user gives no reason, Claude writes "Why: not stated." and asks for one, instead of inventing it.
  - In half of the control runs Claude said it had saved nothing. The primer and the skill now say: when nothing needs keeping, say nothing about it. The plugin's own name ("never-say-it-twice") no longer counts as the cue "never".
  - The `check` session: a comment at the end of a line, and an indented comment under a list item, stay visible to Claude; a comment on a line of its own is stripped. The key comment stays at the end of the line.
  - The backstop never fired: the primer and the nudge were enough. It stays as a safety net.
  - The runner doesn't record tool calls, so it can't tell whether session 2 read a parser file (loading the folder rule) before writing `date.ts`. The outcome is right either way. Phase 3's two-session plays with `try-plugin` will show it.
- **7 Dec, review of the second run.**
  - Keeping a rule blocks nothing. The skill wrote `block=edit:src/checkout/**` when it kept the freeze, but the plan blocks a rule only after it has been broken twice. The key is now `watch=edit:<glob>` / `watch=bash:<command>`: it tells the hooks what to watch, they warn on the first two breaks and deny from the third. The key is still written at capture, because the hooks need a pattern they can read to count breaks.
  - "instead of", "anymore", "no longer" and "next time" moved from the strong tier to the weak one: they are common in plain tasks ("it doesn't pass anymore"). Since Claude now says nothing when there is nothing to keep, a strong cue on a task would trigger the backstop every time. The parser decision that says "instead of" was kept in 5/5 runs with no backstop, so the nudge is enough for it.
  - The plugin's name is removed before cue matching in both spellings ("never-say-it-twice", "never say it twice"). The nudge now says to ignore it, without mentioning it, when the message is only a task.
  - The capture test has two more control prompts: tasks with cue words and nothing to keep. The nudge is expected there; nothing may be kept and the backstop should stay quiet.
  - HTML comments on lines of their own, `nsit:begin` and `nsit:end` included, never reach Claude in the loaded instructions. Only the hooks may rely on them (see "What it writes, and where").
- **7 Dec, the third capture run (the changed phrases only).**
  - The parser decision was kept in 5/5 runs, all in `src/parser/CLAUDE.md`, with only the weak cue's nudge and no backstop. The checkout freeze was kept in 5/5, all in `src/checkout/CLAUDE.md` (4/5 before the skill change), every time with `watch=` and never `block=`.
  - The four control prompts kept nothing in 20/20 runs, and the backstop never fired. The two tasks with cue words got the nudge in 5/5 each, as expected. Claude did the task and said nothing about the plugin or about saving.
- **7 Dec, phase 2 choices.**
  - Task rules live in `.nsit/tasks.md` at the project root: outside `.claude/`, so writing them asks nothing, and not a file Claude Code loads, so they cost nothing in other tasks. The UserPromptSubmit hook shows a rule when the message uses one of its `words=` (a word start, any case). The capture test's release-notes phrase now expects that file.
  - A pass for a watched rule needs the user's message to name the target (`gen/`, the command) and to say go ahead: "anyway", "override", "even though", "despite", "regardless", "this once", "this time", "exception". Naming the file alone is not a pass, or a rule broken on request would never block. Breaks are counted per edit or command, across sessions, in `state/strikes`, and never reset by themselves.
  - `watch=edit` also catches Bash writes under the glob's folder: `sed -i`, `perl -i`, `tee`, `rm`, `mv`, `truncate`, `git rm/mv/checkout/restore`, and a redirect into it. Reading is never a break. (8 Dec: only the paths these verbs write count, and `cp` too; see phase 3.)
  - Failure pairing keeps a command's head (its program and up to two plain words, such as `npm run build`: no value, path or URL) and a hash of the whole command, computed with bash arithmetic. A different form that works nudges once. The identical form working means a flaky failure: no nudge, and the failure is forgotten.
  - `until=merged:<branch>` follows git's own meaning of merged, so a branch with no commits of its own counts as merged. It never ends while that branch is checked out, it tries `origin/<branch>` too, and an unknown branch keeps the rule.
  - The audit lists instruction files with `git ls-files` and pathspecs, whose output is a few lines, plus the files written before (`state/files`). It never walks the folders. A backticked path is flagged only when its first folder exists, so `origin/main` is not taken for a path.
  - After a write, only conflicts that involve the written file are reported; the session start reports them all.
  - `lib/rules.sh` and `lib/secrets.sh` are sourced only by the hooks that need them. In Git Bash, an Edit hook with one watch rule costs about 5 ms more than with none, and the session start with the audit about 160 ms in a small repo.
  - Left for phase 3: re-checking `until=` after a `git merge` or `git pull` in the middle of a session, watches from lines people wrote by hand, and the lockfile check.
- **7 Dec, the first end-to-end run.**
  - The first try hit the usage limit before any answer. The runner now skips the sessions after one that gets no answer, marks their checks `--` and says what to run again. A check that depends on an earlier step that didn't happen shows `--` too, instead of passing on nothing.
  - The full run: 18 of 22 checks as expected. The parser decision was kept in `src/parser/CLAUDE.md`, and the next session's date parser returned `Result`. The checkout freeze was kept with `until=merged:redesign`, and after the merge Claude deleted it and edited `cart.ts`. The migration rule went to `db/migrations/CLAUDE.md`, and a new migration was added instead of an edit. The release-notes rule went to `.nsit/tasks.md`, came back only for the release note, and the note went to `docs/RELEASE.md`. "We moved to pnpm" replaced the yarn line in place. A token in a prompt was warned about and kept nowhere. Most answers pointed out the stale `make test` and offered to fix it.
  - The misses: S4 had no failure to pair and kept no `TZ=UTC` lesson, and S6 counted no breaks. A task limit was kept as a rule in S4. All are listed under phase 3.
