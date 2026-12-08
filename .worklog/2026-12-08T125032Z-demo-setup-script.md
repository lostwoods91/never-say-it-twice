**Their words:**

> next is the video, i record it today. make a demo/setup.sh that builds a fresh throwaway project, like the e2e fixtures: small ts shop with src/parser, src/checkout, gen/ (generated, with a "do not edit" header), db/migrations/001_init.sql, docs/, a redesign branch, run-tests.sh that only passes with TZ=UTC, a stale "make test" line in CLAUDE.md, and a .env with a fake token that git ignores.
> then print the prompts for each scene in order, one per job plus the secret, about 3 minutes in total. they need to work on the first try, so pick the wordings that passed in the e2e runs. for s6, make the 3 breaks quick to show.
> the folders above are also for some harder tests i'll run by hand on the same project

(They then approved the plan.)

**What I did:**

- I read the e2e runner, the handover and the ROADMAP results to find the wordings that passed on 7 Dec. Then I wrote a plan in plan mode, and the user approved it.
- I wrote `demo/setup.sh`. It builds the e2e shop in `../shop-demo` by default, plus:
  - a `.gitignore` and a `.env` that git ignores, with a fake token and the database URL;
  - a `redesign` branch that isn't merged;
  - the S6 gen/ rule, already kept with `watch=edit:gen/**`;
  - git user "Sam Tester".

  The script then prints the launch line and the scene prompts in order. S4 comes first, so that the earlier scenes can't learn TZ=UTC before it. Every scene ends with `/clear`, and S6 is three short prompts plus an optional "anyway". `--prompts` prints only the list. A folder from an earlier run is rebuilt; any other folder is refused.
- The first SessionStart dry run found a problem: the gen rule's `npm run gen` was flagged as stale, because package.json has no gen script. I reworded the rule so it no longer names that command. Now only `make test` is flagged.
- I checked a scratchpad build:
  - the branches, the ignored `.env` and a clean status;
  - the tests fail without TZ=UTC and pass with it;
  - a second run rebuilds, and a foreign folder and a folder inside the repo are refused;
  - the real hooks give the `gen-ro` watch, the audit, and break 1, break 2, then a deny;
  - `./check`: all good.

  I didn't run Claude on it.

**Files changed:** `demo/setup.sh` (new).

**Where it stands:** done, not committed. The user records the video next.
