#!/usr/bin/env bash
# tests/run.sh: the plugin's tests that need no Claude. Run from anywhere: bash tests/run.sh
# Works on bash 3.2 (macOS), Linux and Git Bash. Prints one line per failure and a summary.
# Tier 2 (lib/json.awk) is checked with every awk found: awk, gawk --posix/--traditional, mawk,
# nawk, original-awk, busybox awk.

export LC_ALL=C   # like bin/nsit: bytes, not characters
here=$(cd "$(dirname "$0")" && pwd)
repo=${here%/*}
sol=$repo/solution
fx=$here/fixtures/hooks
pass=0 fail=0

ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); printf '  FAIL  %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/        /'; }
check_eq() {  # name expected actual
  if [ "$2" = "$3" ]; then ok; else bad "$1" "expected: [$2]
got:      [$3]"; fi
}
check_has() {  # name needle haystack
  case $3 in *"$2"*) ok ;; *) bad "$1" "[$2] not found in [$3]" ;; esac
}

# shellcheck source=../solution/lib/json.sh
. "$sol/lib/json.sh"

# t1 FILE KEY: tier 1 value in REPLY.
t1() { NSIT_JSON=$(cat "$fx/$1"); json_str "$2"; }
# t2 FILE PATH: tier 2 value in T2 (trailing newlines kept), using awk command $AWKCMD.
t2() { T2=$(LC_ALL=C $AWKCMD -v want="$2" -f "$sol/lib/json.awk" < "$fx/$1"; printf x); T2=${T2%x}; }
# t2s TEXT PATH: same on a string.
t2s() { T2=$(printf '%s' "$1" | LC_ALL=C $AWKCMD -v want="$2" -f "$sol/lib/json.awk"; printf x); T2=${T2%x}; }

echo "bash $BASH_VERSION ($BASH)"
echo "Tier 1 (bash regex)"
t1 session-start.json hook_event_name; check_eq "t1 session-start event" "SessionStart" "$REPLY"
t1 session-start.json source;          check_eq "t1 session-start source" "startup" "$REPLY"
t1 session-start.json cwd;             check_eq "t1 windows cwd" 'C:\Users\dev\proj' "$REPLY"
t1 instructions-loaded.json file_path; check_eq "t1 instructions file_path" 'C:\Users\dev\proj\CLAUDE.local.md' "$REPLY"
t1 instructions-loaded.json memory_type; check_eq "t1 instructions memory_type" "Local" "$REPLY"
t1 instructions-loaded-glob.json hook_event_name; check_eq "t1 event after the effort object" "InstructionsLoaded" "$REPLY"
t1 instructions-loaded-glob.json file_path; check_eq "t1 glob file_path (not trigger_file_path)" 'C:\Users\dev\proj\.claude\rules\nsit-parser.md' "$REPLY"
t1 instructions-loaded-glob.json load_reason; check_eq "t1 glob load_reason" "path_glob_match" "$REPLY"
t1 instructions-loaded-glob.json trigger_file_path; check_eq "t1 trigger_file_path" 'C:\Users\dev\proj\src\parser\date.ts' "$REPLY"
t1 post-bash.json command;             check_eq "t1 post-bash command (not the one in stdout)" "cat package.json" "$REPLY"
t1 user-prompt.json prompt
check_eq "t1 prompt (keeps \\u escapes)" $'Let\'s return "Result<T, ParseError>" from the parser instead of throwing\nnaïve ✓ caf\\u00e9 \\ud83d\\ude00 back\\slash' "$REPLY"
t1 pre-bash.json command
bash_cmd=$'cd "C:\\Users\\dev\\proj" && grep -rn "a\\\\|b" src/ | head -5\necho \'done\' # "command":"not-this"\tend'
check_eq "t1 bash command (not fooled by escaped key text)" "$bash_cmd" "$REPLY"
t1 pre-bash.json tool_name;            check_eq "t1 tool_name" "Bash" "$REPLY"
t1 pre-write.json file_path;           check_eq "t1 write file_path" 'C:\Users\dev\proj\CLAUDE.md' "$REPLY"
t1 pre-edit-linux.json file_path;      check_eq "t1 linux file_path" "/home/dev/proj/src/parser/date.ts" "$REPLY"
t1 post-failure.json error
fail_err=$'Exit code 1\n> app@1.0.0 test\n> jest\n\nFAIL src/date.test.js\n  Expected: "2026-01-01"\n  Received: "2025-12-31"'
check_eq "t1 failure error" "$fail_err" "$REPLY"
t1 post-failure.json command;          check_eq "t1 failure command" "npm test" "$REPLY"
NSIT_JSON=$(cat "$fx/stop.json")
if json_bool stop_hook_active; then ok; else bad "t1 json_bool stop_hook_active (space after colon)"; fi
if json_bool is_interrupt; then bad "t1 json_bool missing key is false"; else ok; fi
t1 stop.json last_assistant_message;   check_eq "t1 last message" 'Done. I "fixed" the parser.' "$REPLY"
if t1 stop.json no_such_key; then bad "t1 missing key returns 1"; else check_eq "t1 missing key empty" "" "$REPLY"; fi

echo "Output escaping"
for s in 'plain' 'quote " and back \ slash' $'new\nline\ttab\rcr' 'unicode café 😀' 'json-ish {"a":"b"} \u0041' 'trailing backslash \'; do
  json_escape "$s"
  AWKCMD=awk t2s "{\"v\":\"$REPLY\"}" v
  check_eq "escape round trip: $s" "$s" "$T2"
done
out=$(json_context PreToolUse $'line "one"\nline two')
check_eq "json_context shape" '{"hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":"line \"one\"\nline two"}}' "$out"

# Which awks to test tier 2 with.
awks="awk"
if command -v gawk >/dev/null 2>&1; then awks="$awks|gawk --posix|gawk --traditional"; fi
for a in mawk nawk original-awk; do command -v $a >/dev/null 2>&1 && awks="$awks|$a"; done
command -v busybox >/dev/null 2>&1 && awks="$awks|busybox awk"

IFS='|' read -r -a awk_list <<EOF
$awks
EOF
for AWKCMD in "${awk_list[@]}"; do
  echo "Tier 2 (json.awk) with: $AWKCMD"
  t2 user-prompt.json prompt
  check_eq "[$AWKCMD] prompt decodes \\u and surrogates" $'Let\'s return "Result<T, ParseError>" from the parser instead of throwing\nnaïve ✓ café 😀 back\\slash' "$T2"
  t2 pre-bash.json tool_input.command;     check_eq "[$AWKCMD] bash command" "$bash_cmd" "$T2"
  t2 pre-bash.json tool_input.description; check_eq "[$AWKCMD] description" 'Has "command":"evil" inside' "$T2"
  t2 pre-write.json tool_input.content
  check_eq "[$AWKCMD] write content (CRLF, backslashes, unicode)" $'# Project\r\n\r\n- Use pnpm. Why: "faster installs" (Sam, 2026-12-01)\r\n<!-- nsit id=pm -->\r\nPath: C:\\\\temp\\\\x and "file_path":"evil"\r\nTab\there\r\nUnicode: café 😀 naïve ✓\r\n' "$T2"
  t2 pre-write.json tool_input.file_path;  check_eq "[$AWKCMD] write file_path" 'C:\Users\dev\proj\CLAUDE.md' "$T2"
  t2 pre-edit-linux.json tool_input.new_string; check_eq "[$AWKCMD] edit new_string" 'return err(new ParseError("bad date"));' "$T2"
  t2 pre-edit-linux.json tool_input.replace_all; check_eq "[$AWKCMD] literal false" "false" "$T2"
  t2 post-failure.json error;              check_eq "[$AWKCMD] failure error" "$fail_err" "$T2"
  t2 post-failure.json duration_ms;        check_eq "[$AWKCMD] number" "1234" "$T2"
  t2 stop.json stop_hook_active;           check_eq "[$AWKCMD] true after space" "true" "$T2"
  t2 instructions-loaded-glob.json 'globs[0]'; check_eq "[$AWKCMD] glob array" "src/parser" "$T2"
  t2 instructions-loaded-glob.json effort.level; check_eq "[$AWKCMD] effort object" "medium" "$T2"
  t2 post-bash.json tool_response.stdout
  check_eq "[$AWKCMD] tool_response stdout" $'{\n  "name": "app",\n  "scripts": {"command": "not-this", "test": "jest"}\n}' "$T2"
  if LC_ALL=C $AWKCMD -v want=nope -f "$sol/lib/json.awk" < "$fx/stop.json" >/dev/null; then
    bad "[$AWKCMD] missing path exits 1"; else ok; fi
  flat=$(LC_ALL=C $AWKCMD -f "$sol/lib/json.awk" < "$fx/multi.json")
  check_eq "[$AWKCMD] flat output of nested JSON" $'a[0]\t1\na[1]\t2.5\na[2]\t-3e2\na[3]\ttrue\na[4]\tfalse\na[5]\tnull\nb.c\t\nf\tx/y\ng\ttab\\there\nh[0].k\tv0\nh[1].k\tv1\nh[1].deep.x[0][0]\tn' "$flat"
  flat=$(LC_ALL=C $AWKCMD -f "$sol/lib/json.awk" < "$fx/pre-bash.json")
  check_has "[$AWKCMD] flat escapes newlines and backslashes" $'tool_input.command\tcd "C:\\\\Users\\\\dev\\\\proj"' "$flat"
  n=$(printf '%s\n' "$flat" | grep -c "$(printf '\t')")
  check_eq "[$AWKCMD] flat: one line per scalar" "9" "$n"
  flat=$(LC_ALL=C $AWKCMD -v maxlen=10 -f "$sol/lib/json.awk" < "$fx/post-failure.json")
  check_has "[$AWKCMD] maxlen cuts long values" $'error\tExit code ...[cut]' "$flat"
  for f in "$fx"/*.json; do
    t1 "${f##*/}" hook_event_name; e1=$REPLY; t2 "${f##*/}" hook_event_name
    check_eq "[$AWKCMD] tiers agree on hook_event_name in ${f##*/}" "$e1" "$T2"
  done
done

echo "Dispatcher (bin/nsit)"
nsit() { env -u CLAUDE_PLUGIN_ROOT "$BASH" "$sol/bin/nsit" "$@"; }
check_has "version" "nsit " "$(nsit version)"
out=$(printf '%s' '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"ls"}}' | nsit hook PreToolUse 2>&1); rc=$?
check_eq "plain hook: exit 0" "0" "$rc"; check_eq "plain hook: no output" "" "$out"
out=$(printf '' | nsit hook Stop 2>&1); rc=$?
check_eq "empty stdin: exit 0" "0" "$rc"
err=$(printf '%s' '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"echo spike-deny"}}' | NSIT_SPIKE=1 nsit hook PreToolUse 2>&1 >/dev/null); rc=$?
check_eq "spike deny: exit 2" "2" "$rc"; check_has "spike deny: reason on stderr" "KIWI-9" "$err"
err=$(printf '%s' '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"echo spike-deny"}}' | NSIT_SPIKE=1 nsit hook PreToolUse --big 2>&1 >/dev/null); rc=$?
check_eq "spike deny with --big read: exit 2" "2" "$rc"
NSIT_JSON=$(cat "$fx/pre-write.json"); json_read big < "$fx/pre-write.json"; big=$NSIT_JSON
json_read < "$fx/pre-write.json"; check_eq "read builtin and read big give the same payload" "$big" "$NSIT_JSON"
out=$(printf '%s' '{"hook_event_name":"UserPromptSubmit","prompt":"say \"spike-ctx\" please"}' | NSIT_SPIKE=1 nsit hook UserPromptSubmit)
check_eq "spike context JSON" '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"Spike context word: PINEAPPLE-42."}}' "$out"
tmp=$(mktemp -d 2>/dev/null || mktemp -d -t nsit)
mkdir -p "$tmp/bin" && cp "$sol/bin/nsit" "$tmp/bin/nsit"
out=$(printf '{}' | env -u CLAUDE_PLUGIN_ROOT "$BASH" "$tmp/bin/nsit" hook PreToolUse 2>&1); rc=$?
check_eq "fails open without lib/: exit 0" "0" "$rc"; check_eq "fails open without lib/: silent" "" "$out"
rm -rf "$tmp"

echo "Cue words (lib/hooks.sh)"
# shellcheck source=../solution/lib/hooks.sh
. "$sol/lib/hooks.sh"
cue() { cue_check "$2"; check_eq "cue $1: $2" "$1" "$NSIT_CUE"; }
cue weak "Let's return Result<T, ParseError> from the parser instead of throwing, the CLI prints unreadable stack traces"
cue weak "The test doesn't pass anymore. Please fix it."
cue weak "List the files in src/ as a table instead of a list. I'll look at the parser next time."
cue strong "leave src/checkout/ alone until the redesign branch is merged"
cue strong "in db/migrations never edit an existing migration"
cue strong "we moved to pnpm"
cue strong "From now on, run the tests with TZ=UTC"
cue strong "NEVER EDIT gen/ by hand"
cue strong $'we\xe2\x80\x99ve moved to pnpm'
cue strong "Remember that the staging database is read-only"
cue weak $'don\xe2\x80\x99t use yarn here'
cue weak "Do not use any tools. Answer only from your context."
cue weak "make sure the tests pass"
cue weak "we must keep the public API stable"
cue weak "I prefer tabs"
cue none "let's fix this bug"
cue none "never mind, use the old one"
cue none "Release notes go in docs/RELEASE.md"
cue none "I don't know why the test fails"
cue none "what does this function do?"
cue none "what did never-say-it-twice keep in this project?"
cue none "Is Never Say It Twice installed here?"
cue strong "never-say-it-twice: from now on run the tests with TZ=UTC"
cue weak "with never-say-it-twice on, we must keep the API stable"
cue_check "Please never edit gen/ again"; check_eq "cue words" "never edit" "$NSIT_CUE_WORDS"

echo "Hooks (lib/hooks.sh)"
proj=$(mktemp -d 2>/dev/null || mktemp -d -t nsit)
git -C "$proj" init -q && git -C "$proj" config user.name "Sam Tester"
st=$proj/.claude/nsit/state
hk() { env -u CLAUDE_PLUGIN_ROOT CLAUDE_PROJECT_DIR="$proj" "$BASH" "$sol/bin/nsit" hook "$@"; }
# pay KEY VALUE ...: a payload with session s-1 and the given string fields (values JSON-escaped).
pay() {
  local out='{"session_id":"s-1"'
  while [ $# -ge 2 ]; do json_escape "$2"; out="$out,\"$1\":\"$REPLY\""; shift 2; done
  printf '%s}' "$out"
}
out=$(printf '{"session_id":"s-1","source":"startup"}' | hk SessionStart)
check_has "primer: SessionStart JSON" '"hookEventName":"SessionStart"' "$out"
check_has "primer: who is the git user" "Who: Sam Tester (the git user)" "$out"
check_has "primer: today" "Today: $(date +%Y-%m-%d)" "$out"
check_has "primer: folder rules" "a CLAUDE.md in that folder (src/parser/CLAUDE.md)" "$out"
check_has "primer: pattern rules" ".claude/rules/nsit-<topic>.md" "$out"
check_has "primer: quiet when nothing is kept" "When nothing needs keeping, say nothing about it." "$out"
out=$(pay prompt "what does this do?" | hk UserPromptSubmit)
check_eq "no cue: no output" "" "$out"
if [ -d "$st" ]; then bad "no cue: no state folder"; else ok; fi
out=$(pay prompt "/never-say-it-twice:remember never edit gen/" | hk UserPromptSubmit)
check_eq "slash command: no nudge" "" "$out"
out=$(pay prompt "From now on never edit gen/ ZEBRA42" | hk UserPromptSubmit)
check_has "strong cue: nudge" "never-say-it-twice: this message may state" "$out"
check_has "nudge: quiet when it is only a task" "ignore this note and don't mention it" "$out"
check_eq "strong cue: turn flag" "strong" "$(cat "$st/s-1.turn")"
check_eq "state ignores itself in git" "" "$(git -C "$proj" status --porcelain --untracked-files=all)"
if grep -rq ZEBRA42 "$st"; then bad "state holds no prompt text"; else ok; fi
out=$(pay hook_event_name Stop | hk Stop --big)
check_has "backstop: blocks once" '{"decision":"block","reason":"never-say-it-twice:' "$out"
out=$(pay hook_event_name Stop | hk Stop --big)
check_eq "backstop: only once per turn" "" "$out"
pay prompt "From now on never edit gen/" | hk UserPromptSubmit >/dev/null
out=$(pay last_assistant_message "Writing .claude/rules/nsit-gen.md needs your approval." | hk Stop --big)
check_eq "backstop: not when Claude spoke about the instruction files" "" "$out"
pay prompt "From now on never edit gen/" | hk UserPromptSubmit >/dev/null
out=$(printf '{"session_id":"s-1","stop_hook_active":true}' | hk Stop --big)
check_eq "backstop: not when stop_hook_active" "" "$out"
pay prompt "we moved to pnpm" | hk UserPromptSubmit >/dev/null
printf -- '- Install with `pnpm install`. Why: we moved to pnpm. (Sam Tester, 2026-12-06) <!-- nsit id=pm -->\n' > "$proj/CLAUDE.md"
out=$(printf '{"session_id":"s-1","tool_name":"Edit","tool_input":{"file_path":"%s/CLAUDE.md"}}' "$proj" | hk PostToolUse --big)
check_eq "write to CLAUDE.md in the format: no warning" "" "$out"
check_has "write to CLAUDE.md: noted" "wrote" "$(cat "$st/s-1.turn")"
out=$(pay hook_event_name Stop | hk Stop --big)
check_eq "backstop: not after an instruction write" "" "$out"
pay prompt "we moved to pnpm" | hk UserPromptSubmit >/dev/null
out=$(printf '{"session_id":"s-1","tool_name":"Write","tool_input":{"file_path":"%s/src/app.ts"}}' "$proj" | hk PostToolUse --big)
check_eq "write to a source file: ignored" "" "$out"
check_eq "write to a source file: not noted" "strong" "$(cat "$st/s-1.turn")"
mkdir -p "$proj/.claude/rules"
printf -- '---\npaths:\n  - "gen/**"\n---\n- Never edit gen/. (Sam, 2026-12-06) <!-- nsit id=a -->\r\n- Fine. Why: ok. (Sam, 2026-12-06) <!-- nsit id=b -->\n<!-- nsit id=c -->\n- Who missing. Why: x. <!-- nsit id=d -->' > "$proj/.claude/rules/nsit-gen.md"
out=$(printf '{"session_id":"s-1","tool_name":"Write","tool_input":{"file_path":"%s/.claude/rules/nsit-gen.md"}}' "$proj" | hk PostToolUse --big)
check_has "format: counts bad lines" "3 kept line(s) in .claude/rules/nsit-gen.md" "$out"
check_has "format: no Why" 'line 5: no \"Why:\"' "$out"
check_has "format: comment alone" "line 7: the key comment is on a line of its own" "$out"
check_has "format: no who/date (last line, no newline)" 'line 8: no \"(who, YYYY-MM-DD)\"' "$out"
for p in 'C:/Users/dev/proj/CLAUDE.md' '/home/dev/proj/sub/CLAUDE.md' 'C:/p/CLAUDE.local.md' 'C:/p/.claude/rules/nsit-x.md' '/p/AGENTS.md' '/p/.claude/nsit/tasks.md'; do
  if is_instruction "$p"; then ok; else bad "is an instruction file: $p"; fi
done
for p in '/p/src/app.ts' '/p/.claude/nsit/state/x.md' '/p/README.md' '/p/.claude/settings.json'; do
  if is_instruction "$p"; then bad "is not an instruction file: $p"; else ok; fi
done
rm -rf "$proj"

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
