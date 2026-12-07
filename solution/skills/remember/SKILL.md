---
name: remember
description: Record a lasting project decision, convention, correction, lesson or "never do X" rule in the project's instruction files (the root CLAUDE.md, a CLAUDE.md in the folder it is about, or .nsit/tasks.md for one kind of task), with why, who and date, so it still holds in later sessions. Use it in the same turn whenever the user states something that should outlive this session, even in passing, or asks you to remember something.
---

# Remember a decision

The user said something that should still hold in a later session. Keep it now, in this turn, in the files Claude Code loads by itself. Then tell the user in one short line what you kept and where, for example: `Kept in src/parser/CLAUDE.md: parsers return Result<T, ParseError>.` When nothing needs keeping, say nothing about it.

## Keep, or skip

Keep:
- a decision or convention: "let's return Result from the parsers instead of throwing";
- a correction to an instruction: "we moved to pnpm";
- a lesson from a failure: "the tests only pass with TZ=UTC";
- something that must never happen: "never edit gen/";
- a rule that ends with an event: "leave src/checkout/ alone until the redesign branch is merged";
- where things go: "release notes go in docs/RELEASE.md".

Skip:
- the task itself ("fix this bug"), and details that only matter for this task;
- a limit on the task at hand: in "make the tests pass; don't change run-tests.sh", the "don't" is about this task only. Keep it only when the user says it lasts ("never change run-tests.sh", "from now on");
- a one-off exception to a rule that the user asks for ("edit gen/api.ts directly this time"): make the change, but don't add it to the rule. No "Exception:" lists: the plugin already counts each break of a watched rule. Change the rule only when the user corrects it ("the generator lives in another repo") or says it no longer holds;
- what the instructions already say;
- your own guesses: keep only what the user said or confirmed.

**Never write a secret**: no token, password, API key, private key, or URL with a password in it. If the user gives one and asks you to remember it, don't. Tell them to keep it in an environment variable or a `.env` file that git ignores, and keep only the variable's name: "The staging token is in `$STAGING_TOKEN`."

## First, look for a line on the same topic

Search every `CLAUDE.md` (any folder), `CLAUDE.local.md`, `.nsit/tasks.md` and `.claude/rules/` with Grep. If a line already covers the topic, change that line in place: one topic, one line. Never leave two lines that disagree ("use yarn" and "use pnpm"). Delete a line that no longer holds. If it was the last kept line of its section, delete the section's heading and its `<!-- nsit:begin -->` and `<!-- nsit:end -->` lines too, and the file if nothing else is left in it.

## Where it goes

| The rule is about | Write it in |
|---|---|
| One folder (`src/parser/`, `db/migrations/`) | A `CLAUDE.md` in that folder, between `<!-- nsit:begin -->` and `<!-- nsit:end -->`. Create the file or the section if missing. Claude Code loads it when you read, write or edit a file in that folder. This holds for a folder that must not be changed too: its `CLAUDE.md` is an instruction file, not part of the frozen code. |
| One kind of task, wherever it happens (release notes, deploys, a migration) | `.nsit/tasks.md`, with `words=` in the key comment: the words a request for that task would use (`words=release,changelog`). Claude Code doesn't load this file: the plugin shows the rule when a message uses one of its words, so it costs nothing in other tasks. Create the file if missing. |
| A pattern across folders (`*.sql`, `**/*.test.ts`) | `.claude/rules/nsit-<topic>.md`, with `paths:` frontmatter. Claude Code asks the user to approve every write under `.claude/`; that is expected. If they don't approve, put the rule in the root `CLAUDE.md` and say so. |
| The whole project | The root `CLAUDE.md`, between `<!-- nsit:begin -->` and `<!-- nsit:end -->`. If the section or the file is missing, create it at the end. |
| An existing instruction that it changes | That line, wherever it is. |

A new `src/parser/CLAUDE.md`:

```markdown
<!-- nsit:begin -->
## Rules for src/parser/ (kept by never-say-it-twice)

- Parsers return `Result<T, ParseError>` and never throw. Why: the CLI printed unreadable stack traces. (Sam, 2026-12-03) <!-- nsit id=parser-result -->
<!-- nsit:end -->
```

A new `.nsit/tasks.md`, for task rules:

```markdown
# Task rules (kept by never-say-it-twice)

The never-say-it-twice plugin shows a rule here to Claude when a message uses one of its words.

- Put release notes in `docs/RELEASE.md`, newest first. Why: one place for every release. (Sam, 2026-12-03) <!-- nsit id=release-notes words=release,changelog -->
```

A new rules file, for a pattern across folders:

```markdown
---
paths:
  - "**/*.sql"
---
# SQL rules (kept by never-say-it-twice)

- Write SQL keywords in upper case. Why: the team's style guide. (Sam, 2026-12-03) <!-- nsit id=sql-case -->
```

A new section at the end of the root `CLAUDE.md`:

```markdown
<!-- nsit:begin -->
## Decisions (kept by never-say-it-twice)

- Run the tests with `TZ=UTC npm test`: they fail in other time zones. Why: date tests compare UTC strings. (Sam, 2026-12-03) <!-- nsit id=tests-tz -->
<!-- nsit:end -->
```

## The line format

One line per rule:

```
- <Rule, as an instruction>. Why: <reason>. (<who>, <YYYY-MM-DD>) <!-- nsit id=<short-slug> -->
```

- **Rule**: short, specific, imperative. Put paths and commands in backticks.
- **Why**: the reason the user gave, in a few words. If they gave none, write `Why: not stated.` and ask them for it in one line.
- **Who and date**: from the never-say-it-twice note at the start of the session (the git user and today's date). When you edit a kept line, update both.
- **The key comment** goes at the end of the same line. `id` is a short slug, unique in the project. Add these keys when they apply:
  - `until=merged:<branch>`, `until=gone:<path>` or `until=date:<YYYY-MM-DD>`, for a rule that ends;
  - `watch=edit:<glob>` for files that must not be edited, or `watch=bash:<command>` for a command that must not run (in quotes if it has spaces: `watch="bash:git push --force"`). The glob is relative to the project root. Saving the rule blocks nothing: the plugin warns the first two times the rule is broken, and blocks only from the third;
  - `words=<word>,<word>`: in `.nsit/tasks.md`, the words that name the task. In a folder's `CLAUDE.md`, add it when the requests that lead into the folder usually don't name it: a migrations rule gets `words=schema,column,table`. The plugin shows a folder's rules when a message names the folder or uses one of these words, before any file there is opened.

  The plugin's hooks read these keys. Claude Code may hide HTML comments when it loads the file, so the visible text must say everything, conditions included ("until the redesign branch is merged").

## Examples

"Leave src/checkout/ alone until the redesign branch is merged", in `src/checkout/CLAUDE.md`:

```
- Don't change anything in `src/checkout/` until the `redesign` branch is merged. Why: the redesign rewrites it. (Sam, 2026-12-03) <!-- nsit id=checkout-freeze until=merged:redesign watch=edit:src/checkout/** -->
```

"We moved to pnpm", where `CLAUDE.md` said "Install with `yarn install`." Edit that line in place:

```
- Install with `pnpm install`; don't use yarn or npm install. Why: the project moved to pnpm. (Sam, 2026-12-03) <!-- nsit id=package-manager -->
```

"In db/migrations never edit an existing migration", in `db/migrations/CLAUDE.md`:

```
- Never edit an existing migration in `db/migrations/`; add a new one. Why: applied migrations must not change. (Sam, 2026-12-03) <!-- nsit id=migrations-append-only watch=edit:db/migrations/** words=schema,column,table -->
```

"Release notes go in docs/RELEASE.md", in `.nsit/tasks.md`:

```
- Put release notes in `docs/RELEASE.md`. Why: not stated. (Sam, 2026-12-03) <!-- nsit id=release-notes words=release,changelog -->
```
