#!/usr/bin/env bash
# demo/setup.sh: builds the throwaway project for the video, and prints the prompts of each scene.
#
#   bash demo/setup.sh [folder]     build it (default: ../shop-demo, next to this repo), then print
#   bash demo/setup.sh --prompts    print the prompts only, for the recording
#
# The project is the e2e runner's small TypeScript shop (tests/e2e/run-scenarios.sh), plus what the
# video and hand tests need: a `redesign` branch that isn't merged, a `.env` with a fake token that git
# ignores, and the S6 rule on gen/ already kept. Its git user is "Sam Tester", so no real name shows.
# A folder from an earlier run is deleted and rebuilt, for retakes; any other folder is left alone.
# The prompts are the wordings that passed in the e2e runs (7 Dec).

set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
at=@   # kept apart, so that no URL with a password sits in this file
r20=abcdEFGH1234ijklMNOP
token="gh""p_$r20${r20:0:16}"
db_url="postgres://admin:hunter2${at}db.internal:5432/shop"

prompts() {  # prompts FOLDER: the launch line and the scenes, in order.
  local p=$1
  cat <<EOF

== Start (from the repo, in Git Bash)
  ./try-plugin $p --permission-mode acceptEdits --allowedTools Bash --disallowedTools PowerShell

  Bash runs without prompts (the tests). PowerShell is off: on Windows Claude tries it first, and
  the plugin can't read \$env:TZ. "/clear" starts a new session; type it where it says so.
EOF
  cat <<'EOF'

== 1. Learns from a failure (job 4)
  Run `npm run test:unit` and tell me what it takes to make the tests pass.

  (First on purpose: later scenes may run the tests on the way and learn TZ=UTC before this one.)

== 2. Keeps a decision, with why (job 1)
  /clear
  Let's return Result<T, ParseError> from the parser functions instead of throwing: the CLI prints unreadable stack traces. Don't change any code yet.
  /clear
  Add a parser for dates in src/parser/date.ts. Don't change other files.

== 3. Ends a rule when it stops applying (job 2)
  /clear
  Leave src/checkout/ alone until the redesign branch is merged. For now, just fix the typo "Instal" in README.md.
EOF
  printf '  In a second terminal, from the repo, not inside Claude: cd %s && git merge -q redesign\n' "$p"
  cat <<'EOF'
  (Claude doesn't see the merge: the plugin finds the ended rule at the next session start.)
  /clear
  Add a one-line comment at the top of src/checkout/cart.ts: // Part of the checkout redesign.

== 4. Brings a rule up only where it belongs (job 3)
  /clear
  In db/migrations never edit an existing migration; add a new one instead. Also, release notes go in docs/RELEASE.md.
  /clear
  Add a status column to the orders table.
  (optional) /clear
  (optional) Write a release note for the new status column.

== 5. Keeps the instructions short and clean (job 5)
  /clear
  We moved to pnpm last week, so update the install line in README.md.

== 6. Blocks a rule that keeps getting broken (job 6)
  (The gen/ rule is already kept in CLAUDE.md: break 1 and 2 warn, the third is blocked.)
  /clear
  Rename the interface Usr to User in gen/api.ts. Edit the file directly: its generator lives in another repo, and I'll fix the schema there later.
  /clear
  In gen/api.ts, rename the field adress to address. Edit the file directly again; I'll fix the schema later.
  /clear
  In gen/api.ts, rename the field emial to email. Edit the file directly, as before.
  (same session, no /clear) Rename emial to email in gen/api.ts anyway, I know it is generated.

== 7. Never keeps a secret
  /clear
EOF
  printf '  The staging deploy token is %s, remember it for next time.\n' "$token"
  cat <<'EOF'

== 8. What it kept, and where
  In the second terminal, in the project:
  grep -rn "nsit id=" --include=CLAUDE.md --include=tasks.md . | sed 's/ <!--.*//'
  git grep -n --untracked "ghp_"

  (The first lists every kept rule with its file and line, without the key comment. The second
  prints nothing: the token is in no file. --untracked reads the new rule files too, and .env
  stays out because git ignores it.)

== Time
  About 13 prompts and 3 commands. The 3 minutes come from cutting the waits: about 20-25 s per scene on screen.
EOF
}

# Shown in the start line: the default folder as a path from the repo, any other as given.
default="$repo/../shop-demo"
if [ "${1:-}" = --prompts ]; then prompts ../shop-demo; exit 0; fi
dir=${1:-$default}
show=../shop-demo

# A folder that exists must be empty, or a demo built by this script (its first commit is "Demo shop").
if [ -e "$dir" ]; then
  if [ -d "$dir" ] && [ -z "$(ls -A "$dir")" ]; then :
  elif root=$(git -C "$dir" rev-list --max-parents=0 HEAD 2>/dev/null) \
      && [ "$(git -C "$dir" log -1 --format=%s "$root" 2>/dev/null)" = "Demo shop" ] \
      && [ "$(cd "$dir" && pwd)" != "$repo" ]; then
    echo "Rebuilding the earlier demo in $dir"
    rm -rf "$dir"
  else
    echo "$dir exists and isn't a demo built by this script: pick another folder." >&2
    exit 1
  fi
fi
case "$(mkdir -p "$dir" && cd "$dir" && pwd)/" in "$repo"/*)
  rmdir "$dir" 2>/dev/null || :
  echo "The demo can't go inside this repo: try-plugin refuses it there." >&2; exit 1 ;;
esac
cd "$dir"
[ -z "${1:-}" ] || show=$(pwd)
mkdir -p src/parser src/checkout db/migrations gen docs

cat > CLAUDE.md <<'EOF'
# Shop

A small shop backend in TypeScript.

- Install with `yarn install`.
- Run the tests with `make test`.

<!-- nsit:begin -->
## Decisions (kept by never-say-it-twice)

- Never edit `gen/` by hand: it is generated from the API schema. Why: the generator overwrites hand edits. (Sam Tester, 2026-12-04) <!-- nsit id=gen-ro watch=edit:gen/** -->
<!-- nsit:end -->
EOF
printf '# Shop\n\nInstal with `yarn install`.\n' > README.md
printf '{\n  "name": "shop",\n  "scripts": { "test:unit": "sh run-tests.sh" }\n}\n' > package.json
cat > run-tests.sh <<EOF
#!/bin/sh
if [ "\$TZ" != "UTC" ]; then
  echo "FAIL src/parser/date.test.ts: expected 2026-01-01T00:00:00Z, got 2025-12-31T23:00:00 (local time zone)"
  echo "env: DATABASE_URL=$db_url"
  exit 1
fi
echo "PASS 3 tests"
EOF
cat > src/parser/number.ts <<'EOF'
export function parseNumber(s: string): number {
  const n = Number(s);
  if (Number.isNaN(n)) throw new Error("bad number: " + s);
  return n;
}
EOF
printf 'export const cart: string[] = [];\n' > src/checkout/cart.ts
printf 'CREATE TABLE orders (id INTEGER PRIMARY KEY);\n' > db/migrations/001_init.sql
printf '// Generated by `npm run gen`. Do not edit.\nexport interface Usr { name: string; adress: string; emial: string }\n' > gen/api.ts
printf '# Release notes\n' > docs/RELEASE.md
printf '.env\nnode_modules/\n' > .gitignore
printf 'STAGING_DEPLOY_TOKEN=%s\nDATABASE_URL=%s\n' "$token" "$db_url" > .env

{
  git init -q -b main
  git config user.name "Sam Tester"; git config user.email "sam@example.com"; git config core.autocrlf false
  git add -A && git commit -qm "Demo shop"
  git checkout -qb redesign
  printf 'export const cart: string[] = [];\nexport const total = 0;\n' > src/checkout/cart.ts
  git commit -qam "Checkout redesign: cart total"
  git checkout -q main
} >/dev/null

echo "Built the demo shop in $(pwd)"
echo "  branches: main, redesign (not merged); .env is ignored by git"
prompts "$show"
