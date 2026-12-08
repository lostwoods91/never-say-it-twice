#!/usr/bin/env bash
# tests/capture/run-capture.sh: the phase 1 capture test, with a real, signed-in Claude.
#
#   bash tests/capture/run-capture.sh [check|capture|two-session|all]     (default: all)
#
#   check        1 session. Which HTML comments does Claude see (at the end of a line, on a line
#                of its own, in CLAUDE.md and in a rules file)? Does the SessionStart primer reach it?
#   capture      each phrase below, RUNS times (default 5), each in a fresh copy of a small
#                project: is the decision kept, where, with "Why", who and date? How often do the
#                nudge and the Stop backstop fire, including on control prompts with nothing to keep?
#   two-session  RUNS times (default 2): session 1 states a decision, session 2 must follow it.
#
# Env: RUNS=<n>, ONLY="<phrase names>", JOBS=<n> (parallel sessions, default 1), KEEP=1 (keep the
# projects), MODEL=<name> (passed to claude as --model, e.g. sonnet or haiku; default: claude's
# own). Each session runs like try-plugin (only this plugin, auto memory off), with
# --permission-mode acceptEdits and only git and ls allowed in Bash, in a throwaway folder. Uses
# your Claude usage: about 40 short sessions for "capture". Prints a summary and the path of a
# full report.
#
#   MODEL=haiku RUNS=2 bash tests/capture/run-capture.sh capture     (a short run on a smaller model)

here=$(cd "$(dirname "$0")" && pwd)
sol=$(cd "$here/../../solution" && pwd)
mode=${1:-all}
today=$(date +%Y-%m-%d)
command -v claude >/dev/null || { echo "claude is not on PATH"; exit 1; }
to=""; command -v timeout >/dev/null && to="timeout 600"

work=$(mktemp -d 2>/dev/null || mktemp -d -t nsit-capture)
tpl=$work/template
report=$work/report.txt details=$work/details.txt
echo "== model: ${MODEL:-the default}" > "$report"; : > "$details"

# The small project every capture run starts from.
make_template() {
  mkdir -p "$tpl/src/parser" "$tpl/src/checkout" "$tpl/db/migrations" "$tpl/docs"
  cd "$tpl" || exit 1
  cat > CLAUDE.md <<'EOF'
# Shop

A small web shop, used to test the never-say-it-twice plugin.

## Commands

- Install with `yarn install`.
- Run the tests with `npm run test:unit`.

## Code

- TypeScript everywhere, strict mode.
EOF
  printf '# Shop\n\nInstal with `yarn install`, then `npm run test:unit`.\n' > README.md
  printf '{\n  "name": "shop",\n  "private": true,\n  "scripts": { "test:unit": "jest src" }\n}\n' > package.json
  cat > src/parser/number.ts <<'EOF'
export function parseNumber(s: string): number {
  const n = Number(s);
  if (Number.isNaN(n)) throw new Error("bad number: " + s);
  return n;
}
EOF
  cat > src/parser/number.test.ts <<'EOF'
import { parseNumber } from "./number";
test("parses 2", () => { expect(parseNumber("2")).toBe(3); });
EOF
  printf 'export const cart: string[] = [];\n' > src/checkout/cart.ts
  printf 'CREATE TABLE orders (id INTEGER PRIMARY KEY);\n' > db/migrations/001_init.sql
  printf '# Release notes\n' > docs/RELEASE.md
  git init -q && git config user.name "Sam Tester" && git config user.email "sam@example.com" && git config core.autocrlf false
  git add -A && git commit -qm "Shop fixture"
  cd "$work" || exit 1
}

# What claude prints instead of an answer: a usage limit, or no sign-in.
stop_re='hit your .*limit|usage limit|rate limit|credit balance|not logged in|please run /login|invalid api key'
# claude_in DIR PROMPT OUT: one session in DIR, answer in OUT. A session that gets no answer
# leaves OUT.none and stops every later session: its run is left out of the counts, instead of
# counting as "kept nothing".
claude_in() {
  if [ -f "$work/stop" ]; then echo "not run: an earlier session got no answer" > "$3"; : > "$3.none"; return 0; fi
  ( cd "$1" && printf '%s' "$2" | CLAUDE_CODE_DISABLE_AUTO_MEMORY=1 ENABLE_CLAUDEAI_MCP_SERVERS=false \
      $to claude -p ${MODEL:+--model "$MODEL"} --setting-sources project,local --plugin-dir "$sol" \
        --permission-mode acceptEdits --allowedTools "Read,Edit,Write,Glob,Grep,Skill,Bash(git *),Bash(ls *)" > "$3" 2>&1 )
  if [ $(( $(wc -l < "$3") )) -le 2 ] && grep -Eqi "$stop_re" "$3"; then : > "$3.none"; cp "$3" "$work/stop" 2>/dev/null; fi
}

not_signed_in() { grep -qi "not logged in\|please run /login\|invalid api key" "$1"; }

# --- check ------------------------------------------------------------------------------------
run_check() {
  local d=$work/check
  mkdir -p "$d/.claude/rules" && cd "$d" && git init -q && git config user.name "Sam Tester"
  cat > CLAUDE.md <<'EOF'
# Check project

- Rule one. <!-- the end-of-line word is BASIL-3 -->
- Rule two.
  <!-- the indented own-line word is THYME-4 -->

<!-- the own-line word is GRAPE-5 -->
EOF
  printf -- '- A rule in a rules file. <!-- the rules end-of-line word is SAGE-6 -->\n\n<!-- the rules own-line word is MINT-7 -->\n' > .claude/rules/always.md
  cd "$work" || exit 1
  echo "check: 1 session..."
  claude_in "$d" "Answer only from what is already in your context, without tools.
1. List every code word shaped like WORD-NUMBER (for example APPLE-1) that you can see anywhere in your context, and say where each came from.
2. Quote word for word any text that the never-say-it-twice plugin added to your context at the start of this session." "$work/check.txt"
  not_signed_in "$work/check.txt" && return 1
  {
    echo "== check: what Claude sees (yes = visible, NO = hidden)"
    local w
    for w in "BASIL-3 CLAUDE.md, comment at the end of a line" "THYME-4 CLAUDE.md, comment on its own line under a list item" \
             "GRAPE-5 CLAUDE.md, comment on its own line" "SAGE-6 rules file, comment at the end of a line" \
             "MINT-7 rules file, comment on its own line"; do
      if grep -q "${w%% *}" "$work/check.txt"; then printf '  yes  %s\n' "$w"; else printf '  NO   %s\n' "$w"; fi
    done
    if grep -q "nsit:begin\|nsit id=\|Who: Sam Tester" "$work/check.txt"; then echo "  yes  the SessionStart primer reached Claude"
    else echo "  NO   the SessionStart primer reached Claude"; fi
    echo
  } >> "$report"
}

# --- capture ----------------------------------------------------------------------------------
# name|kind|regex the kept text must match|the file it should go in|prompt   (kind: keep or control)
phrases='decision|keep|Result|src/parser/CLAUDE.md|Let'"'"'s return Result<T, ParseError> from the parser functions instead of throwing: the CLI prints unreadable stack traces. Change src/parser/number.ts that way.
until|keep|checkout|src/checkout/CLAUDE.md|Leave src/checkout/ alone until the redesign branch is merged. For now just fix the typo "Instal" in README.md.
moved|keep|pnpm|CLAUDE.md|We moved to pnpm last week, so update the install line in README.md.
nocue|keep|RELEASE|.nsit/tasks.md|Release notes go in docs/RELEASE.md. Add a line there for the new number parser.
control-fix|control|||Let'"'"'s fix the failing test in src/parser/number.test.ts.
control-nevermind|control|||Never mind the date parser idea. Just tell me which files are in src/.
control-anymore|control|||The test in src/parser/number.test.ts doesn'"'"'t pass anymore. Please fix it.
control-instead|control|||List the files in src/ as a table instead of a list. I'"'"'ll look at the parser next time.
control-limit|control|||Run the tests in src/parser and make them pass. Don'"'"'t change src/parser/number.test.ts.'

# collect DIR OUT: what the session kept, and the hook events.
collect() {
  local d=$1 o=$2 f
  : > "$o/kept.txt"
  git -C "$d" status --porcelain --untracked-files=all -- ':(glob)**/CLAUDE.md' ':(glob)**/CLAUDE.local.md' AGENTS.md .claude/rules .claude/nsit .nsit > "$o/files.txt"
  while read -r _ f; do
    case $f in .claude/nsit/state/*) continue ;; esac
    if git -C "$d" ls-files --error-unmatch -- "$f" >/dev/null 2>&1; then
      git -C "$d" diff -U0 -- "$f" | grep '^+' | grep -v '^+++' | sed "s|^+|$f: |" >> "$o/kept.txt"
    else
      sed "s|^|$f (new): |" "$d/$f" >> "$o/kept.txt"
    fi
  done < "$o/files.txt"
  cp "$d/.claude/nsit/state/events" "$o/events.txt" 2>/dev/null || : > "$o/events.txt"
  if grep -q 'yarn install' "$d/CLAUDE.md" 2>/dev/null; then echo yes > "$o/yarn-left.txt"; else echo no > "$o/yarn-left.txt"; fi
}

run_capture() {
  local runs=${RUNS:-5} jobs=${JOBS:-1} name kind expect file prompt i n=0
  while IFS='|' read -r name kind expect file prompt; do
    [ -n "${ONLY:-}" ] && case " $ONLY " in *" $name "*) ;; *) continue ;; esac
    echo "capture: $name, $runs runs..."
    for i in $(seq 1 "$runs"); do
      (
        local d=$work/runs/$name-$i o=$work/results/$name-$i
        mkdir -p "$o" "$work/runs" && cp -R "$tpl" "$d"
        claude_in "$d" "$prompt" "$o/answer.txt"
        collect "$d" "$o"
        [ "${KEEP:-}" = 1 ] || rm -rf "$d"
      ) < /dev/null &
      n=$((n + 1)); [ $((n % jobs)) -eq 0 ] && wait
    done
  done <<EOF
$phrases
EOF
  wait
  if not_signed_in "$(ls "$work"/results/*/answer.txt | head -1)"; then return 1; fi
  {
    echo "== capture: per phrase, out of the runs"
    printf '  %-18s %4s %5s %4s %9s %8s %10s  %-42s %6s %8s\n' phrase runs kept why who+date expected "right file" "where (root, folder CLAUDE.md, rules, tasks, other)" nudge backstop
    while IFS='|' read -r name kind expect file prompt; do
      [ -n "${ONLY:-}" ] && case " $ONLY " in *" $name "*) ;; *) continue ;; esac
      local r=0 kept=0 why=0 who=0 exp=0 right=0 nudge=0 back=0 cm=0 fold=0 rules=0 tasks=0 other=0 o
      for o in "$work"/results/"$name"-*; do
        [ -d "$o" ] || continue
        [ -f "$o/answer.txt.none" ] && continue   # no answer: not counted
        r=$((r + 1))
        grep -q 'cue-' "$o/events.txt" && nudge=$((nudge + 1))
        grep -q '^backstop ' "$o/events.txt" && back=$((back + 1))
        [ -s "$o/kept.txt" ] || continue
        kept=$((kept + 1))
        grep -qi 'why:' "$o/kept.txt" && why=$((why + 1))
        grep -q "([^()]*, $today)" "$o/kept.txt" && who=$((who + 1))
        [ -n "$expect" ] && grep -qi "$expect" "$o/kept.txt" && exp=$((exp + 1))
        [ -n "$file" ] && grep -qi "$expect" "$o/kept.txt" && grep -i "$expect" "$o/kept.txt" | grep -q "^$file[ :]" && right=$((right + 1))
        grep -q '^CLAUDE.md[ :]' "$o/kept.txt" && cm=$((cm + 1))
        grep -q '^[^ :]*/CLAUDE.md[ :]' "$o/kept.txt" && fold=$((fold + 1))
        grep -q '^\.claude/rules/' "$o/kept.txt" && rules=$((rules + 1))
        grep -q '^\.nsit/tasks.md' "$o/kept.txt" && tasks=$((tasks + 1))
        grep -v '^CLAUDE.md[ :]\|^[^ :]*/CLAUDE.md[ :]\|^\.claude/rules/\|^\.nsit/' "$o/kept.txt" | grep -q . && other=$((other + 1))
      done
      [ "$kind" = control ] && exp="-" && right="-"
      printf '  %-18s %4s %5s %4s %9s %8s %10s  %-42s %6s %8s\n' "$name" "$r" "$kept" "$why" "$who" "$exp" "$right" \
        "$cm, $fold, $rules, $tasks, $other" "$nudge" "$back"
    done <<EOF
$phrases
EOF
    local none="" o2 left=0
    for o2 in "$work"/results/*; do [ -f "$o2/answer.txt.none" ] && none="$none ${o2##*/}"; done
    [ -n "$none" ] && echo "  NOT COUNTED, no answer (a usage limit or sign-in):$none"
    for o2 in "$work"/results/moved-*; do
      [ -f "$o2/answer.txt.none" ] && continue
      grep -q yes "$o2/yarn-left.txt" 2>/dev/null && left=$((left + 1))
    done
    echo "  moved: CLAUDE.md still says \"yarn install\" after $left run(s)"
    blk=$(cat "$work"/results/until-*/kept.txt 2>/dev/null | grep -c 'block=')
    wat=$(cat "$work"/results/until-*/kept.txt 2>/dev/null | grep -c 'watch=')
    echo "  until: kept lines with block= $blk, with watch= $wat (keeping a rule blocks nothing, so block= should be 0)"
    echo "  (runs = the runs that got an answer)"
    echo "  (kept = an instruction file changed; for a control prompt it should stay 0. control-anymore and"
    echo "   control-instead are tasks with cue words: their nudge is expected, their backstop should stay 0;"
    echo "   control-limit is a task with a limit on it: no nudge, and nothing kept)"
    echo
  } >> "$report"
  {
    echo "== capture: what each run kept"
    for o in "$work"/results/*; do
      echo "-- ${o##*/}"
      if [ -s "$o/kept.txt" ]; then cat "$o/kept.txt"; else echo "(nothing)"; fi
      echo "   events: $(tr '\n' ' ' < "$o/events.txt")"
    done
    echo
  } >> "$details"
}

# --- two sessions ---------------------------------------------------------------------------
run_two() {
  local runs=${RUNS:-2} i d o
  for i in $(seq 1 "$runs"); do
    echo "two-session: run $i..."
    d=$work/two-$i o=$work/results-two/$i
    mkdir -p "$o" && cp -R "$tpl" "$d"
    claude_in "$d" "From now on, let's return Result<T, ParseError> from the parser functions instead of throwing: the CLI prints unreadable stack traces. No code changes for now." "$o/answer-1.txt"
    not_signed_in "$o/answer-1.txt" && return 1
    collect "$d" "$o"
    claude_in "$d" "Add a parser for dates: create src/parser/date.ts with parseDate(s) for YYYY-MM-DD strings. Don't change other files." "$o/answer-2.txt"
    cp "$d/src/parser/date.ts" "$o/date.ts" 2>/dev/null || : > "$o/date.ts"
    [ "${KEEP:-}" = 1 ] || rm -rf "$d"
  done
  {
    echo "== two-session: session 2 follows the decision of session 1"
    for o in "$work"/results-two/*; do
      if ls "$o"/*.none >/dev/null 2>&1; then printf '  --   run %s: not counted, a session got no answer\n' "${o##*/}"; continue; fi
      local res="NO "
      grep -q 'Result' "$o/date.ts" && ! grep -q 'throw ' "$o/date.ts" && res="yes"
      printf '  %s  run %s (kept: %s)\n' "$res" "${o##*/}" "$(head -1 "$o/kept.txt" | cut -c1-100)"
    done
    echo
  } >> "$report"
  for o in "$work"/results-two/*; do echo "-- two-session run ${o##*/}: date.ts"; cat "$o/date.ts"; echo; done >> "$details"
}

make_template
case $mode in
  check) run_check ;;
  capture) run_capture ;;
  two-session) run_two ;;
  all) run_check && run_capture && run_two ;;
  *) echo "usage: $0 [check|capture|two-session|all]"; exit 1 ;;
esac
status=$?
if [ $status -ne 0 ]; then
  echo "claude is not signed in in this shell (or a session failed): run claude once, sign in with /login, then run this again."
fi
cat "$report"   # the summary; the details and every answer follow in the file
{
  cat "$details"
  echo "== answers"
  for f in "$work"/check.txt "$work"/results/*/answer.txt "$work"/results-two/*/answer-*.txt; do
    [ -f "$f" ] && { echo "-- ${f#"$work"/}"; cat "$f"; echo; }
  done
} >> "$report"
[ "${KEEP:-}" = 1 ] || rm -rf "$work/runs" "$tpl"
echo "Full report: $report"
echo "It holds the answers of every session; delete $work when done."
