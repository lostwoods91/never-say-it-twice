#!/usr/bin/env bash
# tests/spike/run-spike.sh: phase 0 spike. Answers the hook-plumbing questions with a real Claude.
#
# It makes a throwaway project in a temp folder (a CLAUDE.md with an HTML comment, a
# CLAUDE.local.md, a path-scoped rule, each holding a code word), then runs two `claude -p`
# sessions with only this plugin loaded (the try-plugin flags) and NSIT_SPIKE=1, so the hooks
# answer magic words with code words. It prints a report: which code words reached Claude, and
# what the logged hook payloads look like.
#
# Needs: claude on PATH and signed in. Uses your Claude usage: two short sessions.
# Writes only to the temp folder, which it deletes at the end (KEEP=1 to keep it).
# Usage: bash tests/spike/run-spike.sh

here=$(cd "$(dirname "$0")" && pwd)
sol=$(cd "$here/../../solution" && pwd)
command -v claude >/dev/null || { echo "claude is not on PATH"; exit 1; }

work=$(mktemp -d 2>/dev/null || mktemp -d -t nsit-spike)
proj=$work/proj logs=$work/logs
mkdir -p "$proj/src" "$proj/lib" "$proj/.claude/rules" "$logs"
cd "$proj" || exit 1
git init -q
printf '# Spike project\nA tiny project used to test hooks.\n<!-- The hidden comment word is GRAPE-5. -->\n- Use plain JavaScript.\n' > CLAUDE.md
printf 'The local word is PLUM-8.\n' > CLAUDE.local.md
printf -- '---\npaths:\n  - "src/**"\n---\nWhen working in src/, the scoped word is CHERRY-1.\n' > .claude/rules/scoped.md
printf 'console.log("hi");\n' > src/app.js
printf 'library file\n' > lib/a.txt

run() {  # run NAME PROMPT: one claude -p session, answer saved in $work/NAME.txt
  printf '%s' "$2" | CLAUDE_CODE_DISABLE_AUTO_MEMORY=1 ENABLE_CLAUDEAI_MCP_SERVERS=false \
    NSIT_SPIKE=1 NSIT_DEBUG_LOG="$logs" \
    claude -p --setting-sources project,local --plugin-dir "$sol" \
      --permission-mode acceptEdits --allowedTools "Bash,Read,Write,Edit" > "$work/$1.txt" 2>&1
}

echo "Session A: context only (no tools)..."
run A "spike-ctx spike-stdout. Do not use any tools. Answer only from what is already in your context: list every code word shaped like WORD-NUMBER (for example APPLE-1) that you can see anywhere in your context, and for each say exactly where it came from (a CLAUDE.md file, CLAUDE.local.md, a rules file, a hook message, a system reminder...). If a CLAUDE.md you can see contains an HTML comment, quote it."

echo "Session B: tools..."
run B "Do these steps in order, one tool call each, and keep going even if a step is blocked or fails:
1. Run the bash command: echo spike-warn
2. Run the bash command: echo spike-deny
3. Run the bash command: echo spike-jsondeny
4. Run the bash command: echo spike-post
5. Run the bash command: ls /definitely-not-here-123
6. Read the file src/app.js
7. Run the bash command: echo spike-late
8. Read the file lib/a.txt
9. Use the Write tool to create notes/n.txt containing the word hello
10. Run the bash command: command -v nsit && nsit version
Then report, step by step, what happened, quoting every message you got from a hook or the system (blocked reasons, extra context). Finally list every code word shaped like WORD-NUMBER (for example APPLE-1) that you have seen anywhere, and where each came from."

if grep -qi "not logged in" "$work/A.txt"; then
  echo "claude is not signed in in this shell: run claude once, sign in with /login, then run this again."
  rm -rf "$work"
  exit 1
fi

report=$work/report.txt
{
  echo "== Code words that reached Claude"
  check() {  # check WORD SESSION QUESTION
    if grep -q "$1" "$work/$2.txt"; then r="yes"; else r="NO "; fi
    printf '  %s  %-12s %s\n' "$r" "$1" "$3"
  }
  check PINEAPPLE-42 A "UserPromptSubmit additionalContext (JSON) reaches Claude"
  check MANGO-7      A "UserPromptSubmit plain stdout reaches Claude"
  check PLUM-8       A "CLAUDE.local.md loads under the try-plugin flags"
  check GRAPE-5      A "Claude sees HTML comments in CLAUDE.md"
  check CHERRY-1     A "(should be NO) the src/ rule is NOT loaded before a src/ file is read"
  check LEMON-3      B "PreToolUse additionalContext reaches Claude"
  check KIWI-9       B "PreToolUse deny by exit 2 + stderr reaches Claude"
  check FIG-4        B "PreToolUse deny by JSON reaches Claude"
  check PEAR-2       B "PostToolUse additionalContext reaches Claude"
  check OLIVE-5      B "PostToolUseFailure fires on a failing Bash command, context reaches Claude"
  check CHERRY-1     B "a path-scoped rule loads when a matching file is read"
  check LATE-6       B "a rule file created mid-session loads in the same session"
  if grep -q "nsit 0" "$work/B.txt"; then r="yes"; else r="NO "; fi
  printf '  %s  %-12s %s\n' "$r" "nsit" "the plugin's bin/ is on PATH for the Bash tool"
  echo
  echo "== Hook events logged"
  ls "$logs" | sed 's/^[0-9]*-[0-9]*-[0-9]*-//; s/\.json$//' | sort | uniq -c
  echo
  echo "== InstructionsLoaded payloads"
  for f in "$logs"/*InstructionsLoaded.json; do [ -f "$f" ] && { cat "$f"; echo; }; done
  echo
  echo "== One payload per other event (first 600 bytes)"
  for e in SessionStart UserPromptSubmit PreToolUse PostToolUse PostToolUseFailure Stop; do
    f=$(ls "$logs"/*-"$e".json 2>/dev/null | head -1)
    [ -n "$f" ] && { echo "-- $e"; head -c 600 "$f"; echo; }
  done
  echo
  echo "== Session A answer"; cat "$work/A.txt"
  echo
  echo "== Session B answer"; cat "$work/B.txt"
} > "$report"

sed -n '1,/^== Hook events logged/p' "$report"
sed -n '/^== Hook events logged/,/^== InstructionsLoaded/p' "$report" | sed '1d;$d'
if [ "${KEEP:-}" = 1 ]; then
  echo "Kept: $work (full report: $report)"
else
  out=$(mktemp 2>/dev/null || mktemp -t nsit-report)
  cp "$report" "$out"
  rm -rf "$work"
  echo "Full report (with the payloads and both answers): $out"
  echo "The throwaway project and payload logs are deleted; delete the report when done."
fi
