# Watches split the shell command, passes see negation, shell secret gate widened

**Their words:**

> i tried to break the hooks with fake payloads. two real problems:
>
> 1. watch=edit from bash gives false strikes. a write verb anywhere + the folder anywhere counts as a break:
>    rm -rf node_modules && cat gen/api.ts
>    grep -rn Usr gen/ | tee /tmp/out.txt
>    sed -i s/a/b/ src/a.ts; cat gen/api.ts
>    git checkout main -- src/a.ts && ls gen/
>    all strike, and the third false one denies a read. split the command on ; && || | and only count it when the target of the verb (sed -i / rm / mv / tee / cp file, or the file after >) is under the glob. also cp into gen/ is missed
>
> 2. watch=bash matches plain text: echo "do not npm publish" and git log --grep "npm publish" strike, but "npm   publish" with extra spaces is missed. squeeze spaces and match only at the start of each part, not inside quotes
>
> smaller:
> - "don't fix gen/api.ts anyway, leave it" gives a pass. skip the pass when there's a negation
> - secret gate for shell: if the command names an instruction file and has a secret, deny whatever the verb is (cp, python -c...)
>
> add every case above as a fixture test, both the ones that must strike and the ones that must not

> Tool loaded.

**What I did:**

- In plan mode I read the hooks, the rule checks and the tests, wrote a plan, and they approved it.
- Two commits had landed in the meantime (folder rules at the prompt, hand-written watches). I read their diff. Neither touched the functions I was changing.
- In `solution/lib/rules.sh` I added `sh_split`, a lexer that splits a command into parts the way the shell does, roughly. It handles quotes, redirects, heredoc bodies, comments, and `sh -c` / `eval` one level deep. I also added `sh_words` and `watch_path`.
- I rewrote `watch_bash_hit` on top of the split:
  - `watch=edit` counts only the paths the verb writes, and `cp` is caught now.
  - `watch=bash` matches the words at the start of a part, with spaces squeezed.
- `watch_passes` now gives no pass when the clause with the go-ahead word holds a negation.
- In `solution/lib/hooks.sh`, `bash_writes_instruction` became `bash_names_instruction`. Any command that names an instruction file goes through the secret check, whatever its verb.
- I added `tests/fixtures/watch-bash.tsv` (47 cases) and `tests/fixtures/watch-passes.tsv` (8 cases), read by loops in `tests/run.sh`. I added end-to-end checks: the four reported commands don't strike or deny at 2 strikes, `cp` into `gen/` is denied, quoted text gives no break and extra spaces do. The new secret-gate cases (`python -c`, `node -e`, `cp`, a PowerShell path with backslashes) are inline, because tokens are built at run time.
- I ran `bash tests/run.sh`: 592 passed, 0 failed. Before the change it was 527, and with the old hook code, 35 of the new tests fail.
- I timed the split at about 15 ms in Git Bash, for a 230-character command checked against three watches.
- I updated the README (the gate and the watch rows, plus a limits line) and the ROADMAP (a new item 4, dated 8 Dec). I added `*.tsv` to `.gitattributes`.
- I ran `./check`: no FAIL. Its one WARN is an uncommitted work log entry that another session wrote (`2026-12-07T232600Z-ci-green-hand-watches.md`). I left it alone.

**Files changed:** `solution/lib/rules.sh`, `solution/lib/hooks.sh`, `tests/run.sh`, `tests/fixtures/watch-bash.tsv` (new), `tests/fixtures/watch-passes.tsv` (new), `README.md`, `ROADMAP.md`, `.gitattributes`.

**Where it stands:** Done and tested on Git Bash (bash 5.3). Not run on macOS bash 3.2 yet: CI covers that after a push. Nothing is committed: waiting for them to say yes to a commit.
