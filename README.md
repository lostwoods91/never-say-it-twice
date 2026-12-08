# never-say-it-twice

A Claude Code plugin that gives Claude a project memory. It keeps what was agreed and why, ends rules when they stop applying, brings a rule up only where it belongs, learns from failures, keeps the instructions short and clean, and blocks a rule that keeps getting broken.

> **Status: work in progress.** This README grows phase by phase; [ROADMAP.md](ROADMAP.md) has the design and the plan.

## Install

From Claude Code:

```
/plugin marketplace add lostwoods91/never-say-it-twice
/plugin install never-say-it-twice@never-say-it-twice
```

To try it from a clone, without installing:

```bash
claude --plugin-dir /full/path/to/never-say-it-twice/solution
```

Use a full path: with a relative one, Claude Code loads no hooks once it starts in another folder.

## Requirements

- Claude Code.
- `bash` and the standard tools `awk`, `sed`, `grep` and `git`:
  - macOS: the bash 3.2 and awk that come with the system are enough;
  - Linux;
  - Windows: Git Bash, which Claude Code uses for hooks.
- Nothing else: no `jq`, `node` or `python`.

The plugin makes **no network calls and no model calls of its own**. Its hooks are small bash scripts that run locally.

## How it remembers

When you say something that should still hold next time, even in passing ("let's return `Result` from the parsers instead of throwing, the CLI prints unreadable stack traces"), Claude writes it down in the same turn. It writes into the files Claude Code already loads:

- a rule about one folder goes in a `CLAUDE.md` in that folder (`src/parser/CLAUDE.md`), which Claude Code loads only when Claude works on files there. So that the rule comes before the first edit, the plugin also shows it as soon as your message names the folder (`db/migrations`, "a new migration") or one of the rule's `words=` ("add a column"), once per session;
- a rule for one kind of task (release notes, deploys) goes in `.nsit/tasks.md`, with the words that name the task. Claude Code doesn't load that file: the plugin shows the rule when your message uses one of its words;
- a rule for a file pattern across folders (`*.sql`) goes in `.claude/rules/nsit-<topic>.md`. Claude Code asks you to approve every write under `.claude/`, so this one comes with a prompt;
- anything else goes in a short section of the root `CLAUDE.md`, between `<!-- nsit:begin -->` and `<!-- nsit:end -->`;
- a change to an existing instruction ("we moved to pnpm") edits that line in place, so there are never two lines that disagree.

Each kept line says what, why, who and when:

```
- Parsers return `Result<T, ParseError>` and never throw. Why: the CLI printed unreadable stack traces. (Sam, 2026-12-03) <!-- nsit id=parser-result -->
```

The comment at the end holds keys for the plugin's hooks, such as `until=merged:redesign` or `watch=edit:gen/**` (warn the first two times the rule is broken, block from the third).

Four small pieces get Claude to do it:

1. **At session start**, a short note tells Claude who it is working with (the git user), today's date, where things go, and the format.
2. **When your message sounds like a decision** ("from now on", "we moved to", "never edit…", "instead of"), a one-line nudge reminds Claude to keep it. A limit on what you just asked ("make the tests pass, but don't change run-tests.sh") is part of that task, not a rule, so it gets no nudge. A question ("should we stop using moment.js?") decides nothing yet, so it gets the nudge at most, never the backstop below.
3. **The `remember` skill** has the details: what to keep and what not to, how to find and change an existing line, examples. It never keeps a secret: given a token, Claude keeps only the name of the variable that holds it.
4. **A backstop.** If your message clearly sounded like a decision and Claude was about to finish without writing anything, the plugin asks it once to record it, or to finish without comment.

After each write to an instruction file, the plugin checks the format of the kept lines and tells Claude what is missing. When the last kept line of a section is deleted, it asks Claude to delete the empty heading and markers too.

## What it writes, and where

Everything stays inside your project, in files you can read and review in `git diff`. Claude writes the kept rules with Edit, so you see each change like any other edit.

| What | Where | Who reads it | In git |
|---|---|---|---|
| Project-wide decisions, commands, lessons from failures | Root `CLAUDE.md`, between `<!-- nsit:begin -->` and `<!-- nsit:end -->`, or an existing line changed in place | Claude Code, at every session start | Yes |
| Rules about one folder | `<folder>/CLAUDE.md`, e.g. `src/parser/CLAUDE.md` | Claude Code, when Claude reads, writes or edits a file in that folder; the plugin, when your message names the folder or one of the rule's words, before that | Yes |
| Rules for one kind of task | `.nsit/tasks.md`, each with `words=` | The plugin, when your message uses one of the words | Yes |
| Rules for a file pattern across folders | `.claude/rules/nsit-<topic>.md`, with `paths:` | Claude Code, when a matching file is touched | Yes |
| The plugin's own notes | `.claude/nsit/state/` | The plugin's hooks | No: the folder ignores itself |

The plugin's notes are small: session flags, rule ids and paths, strike counts, the commit an `until=merged` branch pointed to when its rule was kept, and the first words of a failed command (`npm test`) with the names of the variables it set (`TZ`, never `UTC`) and a number computed from its exact form, to tell two forms apart. They never hold your prompts, command output, file contents or rule text.

Some rules carry keys in their comment, which the hooks act on:

- `until=merged:<branch>`, `until=gone:<path>`, `until=date:<YYYY-MM-DD>`: the rule ends. At session start the plugin checks the condition. Once it is met, the rule's guard stops, and Claude is told to delete the line. A branch made just now, with no commits of its own, is already part of main, so it doesn't count as merged: the plugin notes where the branch stood when the rule was kept (and reads the branch's reflog) and waits until the branch has work of its own in main. A branch deleted after its merge counts when a merge commit since the rule's date names it ("Merge branch 'redesign'", "Merge pull request #12 from me/redesign").
- `watch=edit:<glob>` or `watch="bash:<command>"`: the plugin counts the times the rule is broken (see below). Lines people wrote by hand are watched too when they clearly forbid a path or a command, with no condition: "Never edit `gen/` by hand", "Leave `src/checkout/` alone", "Don't run `make deploy` locally". A line with "until", "unless", "if" or "without" in the same clause is followed by Claude but not counted, and so is a command forbidden in one place only ("Don't run `npm install` in `packages/legacy`").
- `words=<word>,<word>`: in a task rule, the words that bring it back; in a folder rule, words of requests that lead into the folder without naming it.

At each session start, the plugin also reads every instruction file and tells Claude about:
- **ended rules**;
- **stale lines**, such as `make test` with no Makefile, `npm run lint` with no such script, or a backticked path that no longer exists. Claude mentions one once, and fixes it in place after it has run what works instead. When the plugin can't be sure, it says nothing: a pattern rule (`build-%:`), an included Makefile, `make -f`, a workspace named by package name rather than path;
- **a secret already kept**;
- **two lines that disagree**, such as `yarn install` and `pnpm install`, or **say the same thing twice** (compared without case, backticks or punctuation).

After a write to an instruction file, it checks the new lines in the same way.

When a command fails and a different form of it then works (`npm test`, then `TZ=UTC npm test`), the plugin suggests keeping the lesson. So does another command that works with a setting the failed one didn't have (`npm run test:unit` failed, then `TZ=UTC sh run-tests.sh` worked), once per setting. Running the identical command again doesn't count, so a flaky failure teaches nothing: once a command has worked unchanged after failing, none of its later failures in that session teach a lesson either. A single call that tries both forms and prints each exit status (`npm test; echo "exit=$?"; TZ=UTC npm test; echo "exit=$?"`) counts too: the plugin reads the `exit=` lines of its output, only in memory. When the same command worked with a new variable, the note names it ("it worked with TZ set") and asks Claude to keep the lesson at once, without asking: that is almost always how the project runs. Other differences, such as a flag, get a conditional note, because `git push` failing and then `git push -u origin x` working is no project rule. A command piped into a viewer (`npm test 2>&1 | tail -60`, `| Select-Object -Last 60`) exits with the viewer's status, so its output decides: a clear sign of failure in it (`FAIL`, `npm error`, `2 failed`, `make: ***`) counts as a failure, and a `tail` or `head` showing none counts as the command working. A filter (`| grep`) can show a failure but never a fix, and any other pipe (`| sort`) counts as nothing.

A call that tries both forms without printing their status (`npm test; echo "---"; TZ=UTC npm test`) exits 0, so it doesn't show whether the first form failed. The plugin then gives a conditional note, once per command and session: keep the lesson only if the first form failed and the difference is how the project runs it, otherwise ignore the note. `npm test || TZ=UTC npm test` gets the same note, because a call that worked doesn't show whether the second form ran. With `&&` the first form worked, so there is no note.

## Warn or block

Wrong blocks are worse than missed ones, so only three things block:

| Blocked | Why |
|---|---|
| A secret written into an instruction file, with Edit or Write or with any shell command that names one (`echo … >> CLAUDE.md`, `tee`, `sed -i`, a heredoc, `cp`, `python -c`): a known token format, a private key, a URL with a password, an `Authorization: Bearer …` value, a secret's name given a real-looking value (`DB_PASS=…`, `secret_key_base: …`, "the admin password is …"), a long key-like value next to a secret's name, or a value from your `.env` | A kept secret is shared with everyone who clones the project. Placeholders such as `$TOKEN` or `<your key>` pass, and so do commit SHAs and hashes on lines about commits or checksums. |
| A watched rule broken for the third time: a kept `watch=` rule, or a hand-written "never edit `<path>`" or "don't run `<command>`" | The first two breaks only warn Claude, with the rule's text. From the third, the plugin denies the edit or the command. A shell command breaks an edit rule only where it writes (a redirect's file, `rm`, `mv`, `cp`'s destination, `tee`, `sed -i`, `git checkout -- <path>`…), never where it reads, and a command rule only when it runs: `echo "don't npm publish"` is no break. |
| The exact form of a command that failed, after the same command worked with a new variable (`npm test` failed, `TZ=UTC npm test` worked) | It is a precise match, and a warning would let the same failure happen again, in a later session too. It is denied only once, with what worked: run again, it goes ahead. If it then works, the plugin forgets it and tells Claude the earlier failure may have been flaky. Forms are kept for 30 days, at most 20. |

A blocked rule is still yours to override: say so in your own message, naming the target ("fix gen/api.ts anyway"), and the plugin lets it through for that turn. A pass is not a break, so it adds nothing to the count. Asking for the change without a go-ahead word does count: a rule that is broken on request again and again is the rule this guard is for. Creating a new file is never a break: "never edit an existing migration" still lets Claude add a new one. Instruction files are never blocked either.

Everything else is a note to Claude, and the action goes ahead:
- a secret in your message: Claude is told not to keep it, only the name of the variable that holds it;
- a stale line, an ended rule, a conflict or a duplicate;
- a kept line without its why, who or date.

## Extensions and limits

What it doesn't do, or does only in part:

- **A failure behind a pipe is read from its output, by clear signs only.** `npm test 2>&1 | tail` exits with `tail`'s status, so the hooks read what it printed. A runner that fails without printing a sign the plugin knows (FAIL, npm error, `N failed`, an exit code, a traceback), or a `tail -1` that cuts those lines off, looks like it worked. Output over about 128 KB isn't read at all.
- **PowerShell.** On Windows, when the PowerShell tool is allowed, Claude often uses it. `$env:TZ = "UTC"; npm test` isn't read as a setting, so neither pairing works there. The watches and the secret gate still apply.
- **Both forms in one call, without exit codes,** get only a conditional note, since the call doesn't show whether the first form failed.
- **A flaky command that passes before it fails** (pass, fail, then another form passes) can still look like a lesson: the plugin learns that a command is flaky only when it fails and then works unchanged.
- **Capture depends on Claude.** The hooks remind and check, but the main Claude decides what to keep and writes it. It was measured on the model this was built with; smaller models may keep less.
- **Secrets are found by shape:** known token formats, URLs with a password, Authorization headers, values given to a secret's name, long key-like values on a line that names a secret, and the values in your `.env` files. A secret with none of these shapes gets through: a plain lower-case word as a password, or a key on a line that doesn't say what it is. In a message over 32 KB (a pasted log), the plugin reads only the first and last 16 KB line by line, to stay fast; the write gate reads every line of what is written.
- **A shell command that writes a kept file** is checked as a whole: if it holds a secret, it is blocked, even when it removes one (`sed -i '/…/d'`). Claude is told to use Edit, which checks only what it adds. A file copied in with `cp` or `mv` is not read.
- **`until=` is checked at session start,** not after a `git merge` in the middle of a session.
- **`until=merged:` misses a squash merge,** and a fast-forward merge whose branch was then deleted: neither leaves a trace of the branch in main. Delete the line by hand, or use `until=gone:` or `until=date:`. In a clone that first sees the rule after the branch was merged on the same day the rule was kept, the merge can't be told from a new branch, so the rule stays.
- **Contradictions are found by shape only:** two package managers, the same id twice, the same words twice. Two lines that disagree in meaning ("return `Result`" and "throw on a bad input") are not seen.
- **Shell commands are split roughly as the shell does** (parts at `;`, `&&`, `|`, quotes, redirects, heredocs, `sh -c`), not run. A path the shell builds (`$DIR/x`, `../gen` after a `cd`), a file list from `xargs`, or `find -delete` is not seen as a write. PowerShell's own cmdlets (`Remove-Item`, `Set-Content`) don't count as breaks of an edit rule.
- **Watches from hand-written lines are read only in clear forms**: a backticked path that exists (or a glob) after "never edit", "don't touch", "leave … alone" and the like, or a backticked command with arguments (or a known tool) after "never run" or "don't use". Anything else is followed by Claude but not counted. A hand-written rule's break count goes with its text, so rewording the line starts it again.
- **Hooks need bash.** On Windows that is Git Bash, which Claude Code needs anyway.

Possible extensions, roughly in order of value:

1. Flag the instruction line whose command just failed as possibly stale.
2. Checks on running programs, such as a warning before a command-line build while the Unreal Editor is open.
3. A usage log from Claude Code's InstructionsLoaded event, to retire rules that never matter.
4. A curator subagent on a small model, for a `/tidy` command that merges and shortens rules.
5. Team versus personal rules: personal preferences ("I prefer…") in `CLAUDE.local.md`, kept out of git.
6. A command that proposes adding the plugin to the project's `.claude/settings.json`, so teammates are asked to install it.

## Development

- `bash tests/run.sh` runs the tests that need no Claude: the JSON readers on every awk found, the hook dispatcher, and every hook on fixture payloads in throwaway git projects. GitHub Actions runs them on Linux, macOS (with its own bash 3.2 and awk) and Windows (Git Bash) on every push to main.
- `bash tests/time-hooks.sh [project]` times the hooks on this machine. Given a project folder, it also times `git ls-files` there.
- `bash tests/capture/run-capture.sh` measures capture with a real, signed-in Claude in throwaway projects: how often a decision is kept, where, and in the right format; how often the nudge and the backstop fire when there is nothing to keep; and whether a second session follows the first one's decision. It runs about 40 short sessions on your usage (`RUNS`, `ONLY` and `JOBS` make it smaller or faster). `MODEL` picks the model, for example `MODEL=haiku RUNS=2 bash tests/capture/run-capture.sh capture` for a short run on a smaller model; the report names the model it used.
- `bash tests/e2e/run-scenarios.sh` plays the six scenarios, S4b (S4 with no stale line, so only the pairing can bring the lesson) and a secret, across sessions, with a real, signed-in Claude in throwaway projects. Each check ends with yes, NO, or `--` when an earlier step didn't happen and there is nothing to check. If Claude stops answering (a usage limit, no sign-in), the later sessions are skipped and the summary says which scenarios to run again. It runs about 16 short sessions on your usage.
- `bash tests/spike/run-spike.sh` checks the hook plumbing with a real, signed-in Claude in a throwaway project. It runs two short sessions on your usage.
- `NSIT_DEBUG_LOG=<folder>` makes the hooks save every raw payload into that folder. Payloads can hold anything Claude saw, so use it only in throwaway projects and delete the folder afterwards.
