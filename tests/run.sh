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
NSIT_JSON=$(cat "$fx/pre-write.json"); json_read big < "$fx/pre-write.json"; big=$NSIT_JSON
json_read < "$fx/pre-write.json"; check_eq "read builtin and read big give the same payload" "$big" "$NSIT_JSON"
# A real block, through both readers: a JSON deny on stdout, exit 0, nothing on stderr.
dp=$(mktemp -d 2>/dev/null || mktemp -d -t nsitd); git -C "$dp" init -q
dtok="gh""p_abcdEFGH1234ijklMNOPabcdEFGH1234ijkl"   # built at run time, so no token sits in the file
for rd in "" --big; do
  out=$(printf '{"hook_event_name":"PreToolUse","tool_name":"Write","tool_input":{"file_path":"%s/CLAUDE.md","content":"The token is %s"}}' "$dp" "$dtok" |
    env -u CLAUDE_PLUGIN_ROOT CLAUDE_PROJECT_DIR="$dp" "$BASH" "$sol/bin/nsit" hook PreToolUse $rd 2>"$dp/err"); rc=$?
  check_eq "real block${rd:+ ($rd)}: exit 0" "0" "$rc"
  check_has "real block${rd:+ ($rd)}: JSON deny" '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny"' "$out"
  check_eq "real block${rd:+ ($rd)}: nothing on stderr" "" "$(cat "$dp/err")"
done
# A real note: JSON context on stdout.
out=$(printf '{"hook_event_name":"UserPromptSubmit","session_id":"s-d","prompt":"from now on run the tests with TZ=UTC"}' |
  env -u CLAUDE_PLUGIN_ROOT CLAUDE_PROJECT_DIR="$dp" "$BASH" "$sol/bin/nsit" hook UserPromptSubmit)
check_has "real note: JSON context" '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"' "$out"
rm -rf "$dp"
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
# A "don't" that limits the request it follows is part of the task.
cue none "Run the tests and make them pass. Don't change run-tests.sh"
cue none "Add a parser for dates in src/parser/date.ts. Don't change other files."
cue none "Fix the bug, but don't touch gen/"
cue none "Can you update the docs? Don't commit yet."
cue weak "Please don't push to main"
cue weak "We don't use yarn here"
cue weak "The CI is slow. Don't push on Fridays."
cue weak "Fix the bug. Don't edit gen/, it must stay generated"
cue weak "Let's return Result<T, ParseError> from the parser functions instead of throwing. Don't change any code yet."
cue strong "Fix it and don't ever edit gen/ again"
# A question decides nothing yet: weak at most.
cue weak "I never understood why we use yarn"
cue weak "should we stop using moment.js?"
cue weak "Do we use pnpm here?"
cue weak "From now on, use pnpm, ok?"
cue strong "Why does the build fail? From now on, run the tests with TZ=UTC"
cue strong "I see why. We use pnpm now"
# More weak cues.
cue weak "Agreed, the parser stays as it is"
cue weak "fyi the staging database is read-only"
cue weak "Heads up: deploys are frozen"
cue weak "From here, new code is TypeScript"
cue weak "Only now the API returns JSON"
cue weak "The changelog goes in docs/CHANGES.md"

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
if [[ $out == *"has no rules left"* ]]; then bad "format: a file with no section is not an empty section"; else ok; fi
# The last kept line deleted: its heading and markers go too.
mkdir -p "$proj/src/checkout"
printf '<!-- nsit:begin -->\n## Rules for src/checkout/ (kept by never-say-it-twice)\n\n<!-- nsit:end -->\n' > "$proj/src/checkout/CLAUDE.md"
out=$(printf '{"session_id":"s-1","tool_name":"Edit","tool_input":{"file_path":"%s/src/checkout/CLAUDE.md"}}' "$proj" | hk PostToolUse --big)
check_has "empty section: delete its heading and markers" "the kept section in src/checkout/CLAUDE.md has no rules left" "$out"
if [[ $out == *"not in the format"* ]]; then bad "empty section: no format complaint"; else ok; fi
printf '# Checkout\n\n<!-- nsit:begin -->\n## Rules\n\n- Keep it. Why: x. (Sam, 2026-12-06) <!-- nsit id=k -->\n<!-- nsit:end -->\n' > "$proj/src/checkout/CLAUDE.md"
out=$(printf '{"session_id":"s-1","tool_name":"Edit","tool_input":{"file_path":"%s/src/checkout/CLAUDE.md"}}' "$proj" | hk PostToolUse --big)
check_eq "a section with a rule: no note" "" "$out"
printf '<!-- nsit:begin -->\n## A\n<!-- nsit:end -->\n<!-- nsit:begin -->\n- Bad line. <!-- nsit id=z -->\n<!-- nsit:end -->\n' > "$proj/src/checkout/CLAUDE.md"
out=$(printf '{"session_id":"s-1","tool_name":"Edit","tool_input":{"file_path":"%s/src/checkout/CLAUDE.md"}}' "$proj" | hk PostToolUse --big)
check_has "empty section and a bad line: both said (bad line)" "1 kept line(s) in src/checkout/CLAUDE.md are not in the format" "$out"
check_has "empty section and a bad line: both said (empty)" "has no rules left" "$out"
for p in 'C:/Users/dev/proj/CLAUDE.md' '/home/dev/proj/sub/CLAUDE.md' 'C:/p/CLAUDE.local.md' 'C:/p/.claude/rules/nsit-x.md' '/p/AGENTS.md' '/p/.claude/nsit/tasks.md'; do
  if is_instruction "$p"; then ok; else bad "is an instruction file: $p"; fi
done
for p in '/p/src/app.ts' '/p/.claude/nsit/state/x.md' '/p/README.md' '/p/.claude/settings.json'; do
  if is_instruction "$p"; then bad "is not an instruction file: $p"; else ok; fi
done
rm -rf "$proj"

echo "Secrets (lib/secrets.sh)"
NSIT_ROOT=$sol
. "$sol/lib/secrets.sh"
# Tokens are built at run time, so that no file of the repo holds one.
r20=abcdEFGH1234ijklMNOP; r36=$r20${r20:0:16}; at=@   # "@" apart, so no URL with a password sits in the file
gh_tok="gh""p_$r36"
sec() { if secret_find "$2"; then got=$REPLY; else got=none; fi; check_eq "secret: $2" "$1" "$got"; }
sec "a GitHub token" "the staging token is $gh_tok, remember it"
sec "an AWS access key" "key AKIA""ABCDEFGH12345678 here"
sec "a URL with a password" "DATABASE_URL=postgres://admin:hunter2${at}db.example.com:5432/app"
sec "a private key" "-----BEGIN OPENSSH PRIVATE"" KEY-----"
sec none "-----BEGIN PUBLIC KEY-----"
sec "an API key (sk-...)" "use sk-""ant-api03-$r20 for tests"
sec "a secret value (API_KEY)" "API_KEY=Zx81kq0Lmn"
sec "a secret value (password)" "password: Hunter22!"
sec none "postgres://user:\${DB_PASS}${at}localhost/app"
sec none "postgres://user:password${at}localhost/app"
sec none "Set API_KEY=... in .env"
sec none "- Login password: required for staging. Why: x. (Sam, 2026-12-07)"
sec none '- The staging token is in `$STAGING_TOKEN`. Why: never commit it. (Sam, 2026-12-07)'
sec none "the risk-assess""ment-documentation-file is long"
sec none '- Run the tests with `TZ=UTC npm test`. Why: date tests. (Sam, 2026-12-07)'
# Shapes the first gate missed (review, 7 Dec). Values built at run time, like the tokens above.
hx=8f3a9c2e7b1d4f6a""0c5e9b2d7f1a3c8e; sha40=3b1f0a9c4d5e6f70""8192a3b4c5d6e7f8a9b0c1d2; sha64=$hx$hx
sec "a secret value (token)" "the staging token is $hx"
sec "a bearer token" "Authorization: Bearer $hx"
sec "basic auth credentials" "Authorization: Basic c2FtOnMzY3IzdF9wdzEy"
sec "a secret value (password)" "password=hunt""er2"
sec "a secret value (DB_PASS)" "DB_PASS=Tr0ub""4dor&3"
sec "a secret value (secret_key_base)" "secret_key_base: $sha64"
sec "a secret value (password)" "the admin password is CorrectHorse""BatteryStaple"
sec "a secret value (PGPASSWORD)" "PGPASSWORD=s3cr""3tpw"
sec "a secret value (SENTRY_DSN)" "SENTRY_DSN=https://abc123def456${at}o123.ingest.sentry.io/456"
sec "a secret value (GITHUB_TOKEN)" "GITHUB_TOKEN=$hx"
sec "a secret value (token)" "use this token: $hx"
sec "a key-like value next to a secret's name" "the token for staging $hx"
sec "a key-like value next to a secret's name" "the deploy key, Zx81kq0Lmn""Q7pR2sT9uVw, goes in the vault"
check_eq "secret: on the third line of a text" "a secret value (DB_PASS)" "$(secret_find "# Notes
- Run the tests.
- DB_PASS=Tr0ub""4dor&3 for staging." && echo "$REPLY")"
# Names that contain a secret's word, and values that are no secret.
sec none "- Pin the deploy action to commit $sha40. Why: the auth step changed. (Sam, 2026-12-07)"
sec none "- The sha256 of the signing key is $sha64."
sec none "- The release token's checksum is $sha64."
sec none "TOKENIZER=bert-base-uncased123"
sec none "AUTHOR=Sam1234Tester"
sec none "AUTH_TIMEOUT=300000ms"
sec none "SSH_KEY_PATH=~/.ssh/id_ed25519"
sec none "TOKEN_URL=https://auth.example.com/oauth/token"
sec none "API_VERSION=2.14.3"
sec none "Auth: GitHubOAuth2App"
sec none "Basic auth is used for the admin pages"
sec none "the password is in 1Password"
sec none "password: changeme"
sec none "the token is required for the deploy step"
sec none "- Bearer tokens expire after 1h. Why: policy. (Sam, 2026-12-07)"
sec none "Primary key: id"
sec none "COMPASS_VERSION=1.2.3a"
sec none "the monkey ate 12345678abcdefgh12345678"
sec none '- Never edit `gen/` by hand. Why: x. (Sam Tester, 2026-12-07) <!-- nsit id=gen-ro watch=edit:gen/** -->'
big=""; for i in $(seq 1 600); do big="${big}line $i: the auth token refresh failed at step $i
"; done
check_eq "secret: the last line of a large text is read" "a secret value (DB_PASS)" "$(secret_find "${big}DB_PASS=Tr0ub""4dor&3" && echo "$REPLY")"
shopt -s nocasematch; secret_find "Password=Hunter22!" >/dev/null; shopt -q nocasematch && ok || bad "secret: keeps the caller's nocasematch"; shopt -u nocasematch

echo "Rules (lib/rules.sh)"
. "$sol/lib/rules.sh"
rule_keys '- Never edit `gen/`. Why: generated. (Sam, 2026-12-07) <!-- nsit id=gen-ro watch=edit:gen/** until=merged:redesign -->'
check_eq "keys: id" "gen-ro" "$K_ID"; check_eq "keys: watch" "edit:gen/**" "$K_WATCH"; check_eq "keys: until" "merged:redesign" "$K_UNTIL"
rule_keys '- No force push. Why: x. (Sam, 2026-12-07) <!-- nsit id=no-force watch="bash:git push --force" words=push,deploy -->'
check_eq "keys: quoted watch" "bash:git push --force" "$K_WATCH"; check_eq "keys: words" "push,deploy" "$K_WORDS"
if rule_keys '<!-- nsit:begin -->'; then bad "keys: the section marker is not a kept line"; else ok; fi
rule_text '  - Never edit `gen/`. Why: x. (Sam, 2026-12-07) <!-- nsit id=a -->'
check_eq "rule text" 'Never edit `gen/`. Why: x. (Sam, 2026-12-07)' "$REPLY"
for g in "gen/a.ts|gen/**" "gen/sub/b.ts|gen/**" "GEN/a.ts|gen/**" "db/x.sql|**/*.sql" "a/b/x.sql|**/*.sql" "gen/a.ts|gen/"; do
  if watch_glob "${g%%|*}" "${g#*|}"; then ok; else bad "glob matches: $g"; fi
done
for g in "src/gen.ts|gen/**" "src/gen/a.ts|gen/**" "db/x.sqlite|**/*.sql"; do
  if watch_glob "${g%%|*}" "${g#*|}"; then bad "glob doesn't match: $g"; else ok; fi
done
# watch_bash_hit: the cases in fixtures/watch-bash.tsv, in a project with gen/ and src/ folders.
whit() { if watch_bash_hit "$2" "$3"; then got=hit; else got=no; fi; check_eq "bash watch $3: $2" "$1" "$got"; }
wproj=$(mktemp -d 2>/dev/null || mktemp -d -t nsitw); mkdir -p "$wproj/gen" "$wproj/src"
NSIT_PROJECT=$wproj n=0
while IFS="$(printf '	')" read -r e w c; do
  case $e in hit|no) whit "$e" "${c%$''}" "$w"; n=$((n + 1)) ;; esac
done < "$here/fixtures/watch-bash.tsv"
if [ "$n" -ge 40 ]; then ok; else bad "bash watch: the fixture file was read ($n cases)"; fi
# Cases that don't fit on one line of the file: a heredoc, a path in the project.
whit hit "rm $wproj/gen/api.ts" "edit:gen/**"
whit no "rm /tmp/elsewhere/gen/api.ts" "edit:gen/**"
whit hit "cat <<'EOF' > gen/a.ts
x
EOF" "edit:gen/**"
whit no "cat > notes.md <<'EOF'
rm gen/a.ts
npm publish
EOF" "edit:gen/**"
whit no "cat > notes.md <<'EOF'
npm publish
EOF" "bash:npm publish"
whit hit "cat > notes.md <<'EOF'
x
EOF
npm publish" "bash:npm publish"
NSIT_PROJECT=""; rm -rf "$wproj"
hd() { cmd_head "$2"; check_eq "command head: $2" "$1" "$REPLY"; }
hd "npm test" "npm test"
hd "npm test" "TZ=UTC npm test --silent"
hd "run-tests.sh" "cd sub && TZ=UTC ./run-tests.sh --verbose"
hd "npm run build" "env NODE_ENV=production npm run build"
hd "curl" "curl https://user:pass${at}example.com/x"
hd "git push origin" "git push origin main"
hd "sh run-tests.sh" "TZ=UTC sh run-tests.sh"
hd "npm test" "cd /x && export TZ=UTC && npm test"
hd "bash a.sh" "bash ./a.sh --x"
hd "mytool" "mytool $gh_tok"
cmd_head "env TZ=UTC NODE_ENV=test npm run test:unit"
check_eq "command head: the names of the variables set, never their values" "TZ,NODE_ENV" "$NSIT_CMD_ENV"
cmd_head "TZ=UTC npm test" >/dev/null; cmd_head "npm test"
check_eq "command head: no variables" "" "$NSIT_CMD_ENV"
if cmd_head "mytool AKIA""ABCDEFGH12345678"; then bad "command head: a head that looks like a secret is dropped" "$REPLY"; else ok; fi

echo "Phase 2 hooks"
p2=$(mktemp -d 2>/dev/null || mktemp -d -t nsit2)
git -C "$p2" init -q && git -C "$p2" config user.name "Sam Tester" && git -C "$p2" config user.email "sam@example.com" && git -C "$p2" config core.autocrlf false
st2=$p2/.claude/nsit/state
h2() { env -u CLAUDE_PLUGIN_ROOT CLAUDE_PROJECT_DIR="$p2" "$BASH" "$sol/bin/nsit" hook "$@"; }
# tp TOOL KEY VALUE...: a tool payload for session s-2, the values JSON-escaped.
tp() {
  local t=$1 out sep=""; shift
  out='{"session_id":"s-2","tool_name":"'$t'","tool_input":{'
  while [ $# -ge 2 ]; do json_escape "$2"; out="$out$sep\"$1\":\"$REPLY\""; sep=,; shift 2; done
  printf '%s}}' "$out"
}
pr() { json_escape "$1"; printf '{"session_id":"s-2","prompt":"%s"}' "$REPLY"; }
mkdir -p "$p2/gen" "$p2/src" "$p2/docs"
printf 'export const api = 1;\n' > "$p2/gen/api.ts"
printf 'export const app = 1;\n' > "$p2/src/app.ts"
printf '# Release notes\n' > "$p2/docs/RELEASE.md"
printf '{\n  "scripts": { "test:unit": "jest" }\n}\n' > "$p2/package.json"
cat > "$p2/CLAUDE.md" <<'EOF'
# Shop

- Run the tests with `make test`.
- Unit tests: `npm run test:unit`. Lint: `npm run lint`.
- The parser lives in `src/old/parser.ts`; release notes in `docs/RELEASE.md`; deploy from `origin/main`.

<!-- nsit:begin -->
## Decisions (kept by never-say-it-twice)

- Never edit `gen/` by hand: run the generator. Why: it is overwritten. (Sam Tester, 2026-12-07) <!-- nsit id=gen-ro watch=edit:gen/** -->
- Never force-push. Why: shared history. (Sam Tester, 2026-12-07) <!-- nsit id=no-force watch="bash:git push --force" -->
- Leave `legacy/` alone until it is deleted. Why: x. (Sam Tester, 2026-12-07) <!-- nsit id=legacy until=gone:legacy watch=edit:legacy/** -->
- Use the old API until the end of 1999. Why: x. (Sam Tester, 2026-12-07) <!-- nsit id=old-api until=date:1999-12-31 -->
<!-- nsit:end -->
EOF
git -C "$p2" add -A && git -C "$p2" commit -qm init
out=$(printf '{"session_id":"s-2","source":"startup"}' | h2 SessionStart)
check_has "audit: no Makefile" '`make test`, but there is no Makefile' "$out"
check_has "audit: a stale line is fixed as a kept line, with who and date" "in the kept-line format: what to run, Why (for example the setting it needs), who and date" "$out"
check_has "audit: missing script" 'package.json has no \"lint\" script' "$out"
check_has "audit: missing path" '`src/old/parser.ts` doesn'"'"'t exist' "$out"
case $out in *test:unit*) bad "audit: an existing script is not stale" "$out" ;; *) ok ;; esac
case $out in *origin/main*) bad "audit: a branch name is not a path" "$out" ;; *) ok ;; esac
case $out in *RELEASE.md*) bad "audit: an existing path is not stale" "$out" ;; *) ok ;; esac
check_has "audit: gone: ended" "legacy is gone" "$out"
check_has "audit: date: ended" "1999-12-31 has passed" "$out"
check_has "audit: ended rules are to be deleted" "Delete each line with Edit" "$out"
check_has "index: watch" "gen-ro" "$(cat "$st2/watch" 2>/dev/null)"
case $(cat "$st2/watch" 2>/dev/null) in *legacy*) bad "index: an ended rule is not watched" ;; *) ok ;; esac
check_has "index: ended" "legacy" "$(cat "$st2/ended" 2>/dev/null)"
check_eq "state stays out of git" "" "$(git -C "$p2" status --porcelain --untracked-files=all)"
p3=$(mktemp -d 2>/dev/null || mktemp -d -t nsit3)
git -C "$p3" init -q && git -C "$p3" config core.autocrlf false && printf -- '- Run the tests with `make test`.\n' > "$p3/CLAUDE.md" && git -C "$p3" add -A && git -C "$p3" -c user.name=x -c user.email=x@example.com commit -qm init
out=$(printf '{"session_id":"s-3","source":"startup"}' | env -u CLAUDE_PLUGIN_ROOT CLAUDE_PROJECT_DIR="$p3" "$BASH" "$sol/bin/nsit" hook SessionStart 2>&1)
check_has "audit: in a project with no state yet" '`make test`, but there is no Makefile' "$out"
case $out in *"No such file"*) bad "audit: no error when the state folder is new" "$out" ;; *) ok ;; esac
check_eq "audit: counted in a project with no state yet" "1" "$(grep -c '^audit ' "$p3/.claude/nsit/state/events" 2>/dev/null)"
check_eq "audit: a new state folder stays out of git" "" "$(git -C "$p3" status --porcelain --untracked-files=all)"
rm -rf "$p3"
# Stale: when unsure, don't flag. Several targets on a line, pattern rules, make -C, workspaces.
p3=$(mktemp -d 2>/dev/null || mktemp -d -t nsit3)
git -C "$p3" init -q && git -C "$p3" config core.autocrlf false
mkdir -p "$p3/packages/api" "$p3/tools"
printf '.PHONY: test lint\ntest lint:\n\techo ok\nbuild-%%:\n\techo $*\nVERSION := 1:2\n' > "$p3/Makefile"
printf 'test:\n\techo ok\n' > "$p3/packages/Makefile"
printf 'include common.mk\n' > "$p3/tools/Makefile"
printf '{ "scripts": { "test": "jest" } }\n' > "$p3/package.json"
printf '{ "scripts": { "build": "tsc" } }\n' > "$p3/packages/api/package.json"
cat > "$p3/CLAUDE.md" <<'EOF'
- Lint: `make lint`. Build one service: `make build-api`. Package tests: `make -C packages test`.
- `make -j4 test`, `make -C tools anything`, `make -C nowhere x`, `make -f other.mk x`.
- Build the API: `npm run build -w packages/api`, or `npm run build --workspace=packages/api`, or `npm run build -w @shop/api`, or `pnpm run build --filter api`.
- Stale ones: `make release`, `make -j 4 docs`, `make -C packages deploy`, `npm run nope -w packages/api`, `npm run build`.
EOF
git -C "$p3" add -A && git -C "$p3" -c user.name=x -c user.email=x@example.com commit -qm init
out=$(printf '{"session_id":"s-3","source":"startup"}' | env -u CLAUDE_PLUGIN_ROOT CLAUDE_PROJECT_DIR="$p3" "$BASH" "$sol/bin/nsit" hook SessionStart 2>&1)
for s in 'make lint' 'make build-api' 'make -C packages test' 'make -j4 test' 'make -C tools' 'make -C nowhere' 'make -f other' 'build -w packages' 'build --workspace' '@shop/api' '--filter'; do
  case $out in *"$s"*) bad "stale: not \`$s\`" "$out" ;; *) ok ;; esac
done
check_has "stale: a target that isn't there" 'the Makefile has no release target' "$out"
check_has "stale: make -j 4 reads the target" 'the Makefile has no docs target' "$out"
check_has "stale: make -C reads that folder's Makefile" 'the Makefile has no deploy target' "$out"
check_has "stale: a workspace's own package.json" 'but packages/api/package.json has no \"nope\" script' "$out"
check_has "stale: the root package.json" '`npm run build`, but package.json has no \"build\" script' "$out"
rm -rf "$p3"

# S6: break, break, block. strikes_of ID: the count kept for a rule ("" for none).
strikes_of() { awk -F'\t' -v id="$1" '$1 == id { print $2 }' "$st2/strikes" 2>/dev/null; }
events_of() { grep -c "^$1 " "$st2/events" 2>/dev/null; }
out=$(tp Edit file_path "$p2/gen/api.ts" old_string 1 new_string 2 | h2 PreToolUse --big)
check_has "watch: break 1 warns" "This is break 1 of 2" "$out"
check_has "watch: the warning names the rule" 'Never edit `gen/` by hand' "$out"
check_has "watch: the warning says the break stays out of the rule" "Don't write the break into the rule (no exception lists)" "$out"
check_eq "strikes: break 1 is counted for its rule" "1" "$(strikes_of gen-ro)"
check_eq "strikes: other rules have none" "" "$(strikes_of no-force)"
out=$(tp Edit file_path "$p2/gen/api.ts" old_string 1 new_string 2 | h2 PreToolUse --big)
check_has "watch: break 2 warns" "This is break 2 of 2" "$out"
check_eq "strikes: break 2" "2" "$(strikes_of gen-ro)"
out=$(tp Edit file_path "$p2/gen/api.ts" old_string 1 new_string 2 | h2 PreToolUse --big)
check_has "watch: break 3 is denied" '"permissionDecision":"deny"' "$out"
check_has "watch: the deny says how to go ahead" "change gen/ anyway" "$out"
check_has "watch: the deny says breaks stay out of the rule" "Don't write breaks or exceptions into the rule" "$out"
check_eq "strikes: a denied try adds none" "2" "$(strikes_of gen-ro)"
out=$(tp Bash command "sed -i 's/1/2/' gen/api.ts" | h2 PreToolUse)
check_has "watch: a Bash write is denied too" '"permissionDecision":"deny"' "$out"
out=$(tp Bash command "cat gen/api.ts" | h2 PreToolUse)
check_eq "watch: reading is fine" "" "$out"
out=$(tp Write file_path "$p2/gen/new.ts" content "x" | h2 PreToolUse --big)
check_eq "watch: creating a new file is fine" "" "$out"
out=$(tp Edit file_path "$p2/src/app.ts" old_string 1 new_string 2 | h2 PreToolUse --big)
check_eq "watch: other files are fine" "" "$out"
check_eq "strikes: reading, new files and other files add none" "2" "$(strikes_of gen-ro)"
# A write verb and gen/ in one command, with nothing written under gen/: no break. At 2
# breaks already, a false one would be a deny.
for c in "rm -rf node_modules && cat gen/api.ts" "grep -rn Usr gen/ | tee /tmp/out.txt" "sed -i s/a/b/ src/a.ts; cat gen/api.ts" "git checkout main -- src/a.ts && ls gen/"; do
  out=$(tp Bash command "$c" | h2 PreToolUse)
  check_eq "watch: no break, nothing written under gen/: $c" "" "$out"
done
check_eq "strikes: those add none" "2" "$(strikes_of gen-ro)"
# An instruction file under the watched folder, changed or deleted with the shell (an ended
# rule's CLAUDE.md removed with rm): never a break, as with Edit. At 2 breaks, one would deny.
printf '# Gen\n' > "$p2/gen/CLAUDE.md"
for c in "rm gen/CLAUDE.md" "sed -i '/x/d' gen/CLAUDE.md" "echo '- x' >> gen/CLAUDE.md" "mv gen/CLAUDE.md gen/AGENTS.md"; do
  out=$(tp Bash command "$c" | h2 PreToolUse)
  check_eq "watch: an instruction file under gen/ through the shell is no break: $c" "" "$out"
done
out=$(tp Edit file_path "$p2/gen/CLAUDE.md" old_string Gen new_string Generated | h2 PreToolUse --big)
check_eq "watch: nor with Edit" "" "$out"
check_eq "strikes: instruction files add none" "2" "$(strikes_of gen-ro)"
rm -f "$p2/gen/CLAUDE.md"
out=$(tp Bash command "cp src/app.ts gen/" | h2 PreToolUse)
check_has "watch: cp into gen/ is a break" '"permissionDecision":"deny"' "$out"
out=$(tp Edit file_path "$p2/gen/api.ts" old_string 1 new_string 2 | sed 's/"s-2"/"s-3"/' | h2 PreToolUse --big)
check_has "strikes: kept across sessions" '"permissionDecision":"deny"' "$out"
check_eq "strikes: the file holds only rule ids and counts" "" "$(grep -v "^[A-Za-z0-9_-]*$(printf '\t')[0-9]*\$" "$st2/strikes")"
out=$(pr "Fix the typo in gen/api.ts" | h2 UserPromptSubmit)
out=$(tp Edit file_path "$p2/gen/api.ts" old_string 1 new_string 2 | h2 PreToolUse --big)
check_has "watch: naming the file is not a pass" '"permissionDecision":"deny"' "$out"
pr "Fix the typo in gen/api.ts anyway, I know it is generated" | h2 UserPromptSubmit >/dev/null
check_has "watch: go ahead anyway gives a pass" "pass gen-ro" "$(cat "$st2/s-2.turn" 2>/dev/null)"
n=$(events_of watch-pass)
out=$(tp Edit file_path "$p2/gen/api.ts" old_string 1 new_string 2 | h2 PreToolUse --big)
check_has "watch: the pass allows it" "go-ahead for this turn, so this is allowed" "$out"
check_has "watch: the pass is not kept as an exception" "don't add it to the rule as an exception" "$out"
case $out in *deny*|*"break "*) bad "watch: a pass neither denies nor counts" "$out" ;; *) ok ;; esac
out=$(tp Edit file_path "$p2/gen/api.ts" old_string 2 new_string 3 | h2 PreToolUse --big)
check_has "watch: the pass covers every edit of that turn" "so this is allowed" "$out"
check_eq "strikes: a pass adds none" "2" "$(strikes_of gen-ro)"
check_eq "strikes: a pass is logged as a pass" "$((n + 2))" "$(events_of watch-pass)"
pr "Now update the README" | h2 UserPromptSubmit >/dev/null
out=$(tp Edit file_path "$p2/gen/api.ts" old_string 1 new_string 2 | h2 PreToolUse --big)
check_has "watch: the pass lasts one turn" '"permissionDecision":"deny"' "$out"
# Go-ahead words: the cases in fixtures/watch-passes.tsv. A negation in their clause is no pass.
n=0
while IFS="$(printf '	')" read -r e c; do
  case $e in pass|none) ;; *) continue ;; esac
  c=${c%$''}; n=$((n + 1))
  pr "$c" | h2 UserPromptSubmit >/dev/null
  case $(cat "$st2/s-2.turn" 2>/dev/null) in *"pass gen-ro"*) got=pass ;; *) got=none ;; esac
  check_eq "watch pass: $c" "$e" "$got"
done < "$here/fixtures/watch-passes.tsv"
if [ "$n" -ge 6 ]; then ok; else bad "watch pass: the fixture file was read ($n cases)"; fi
pr "Now update the README" | h2 UserPromptSubmit >/dev/null
pr "Run git push --force anyway, just this once" | h2 UserPromptSubmit >/dev/null
out=$(tp Bash command "git push --force origin main" | h2 PreToolUse)
check_has "watch: a pass before any break" "so this is allowed" "$out"
check_eq "strikes: and it starts no count" "" "$(strikes_of no-force)"
pr "Now update the README" | h2 UserPromptSubmit >/dev/null
out=$(tp Bash command "git push --force origin main" | h2 PreToolUse)
check_has "watch: a bash rule warns" "This is break 1 of 2" "$out"
out=$(tp Bash command "git push origin main" | h2 PreToolUse)
check_eq "watch: another command is fine" "" "$out"
out=$(tp Bash command 'echo "do not git push --force" && git log --grep "push --force"' | h2 PreToolUse)
check_eq "watch: the command named in quoted text is no break" "" "$out"
out=$(tp Bash command "git   push   --force origin main" | h2 PreToolUse)
check_has "watch: extra spaces still break the rule" "This is break 2 of 2" "$out"
mkdir -p "$p2/legacy" && printf 'x\n' > "$p2/legacy/a.ts"
out=$(tp Edit file_path "$p2/legacy/a.ts" old_string x new_string y | h2 PreToolUse --big)
check_eq "watch: an ended rule doesn't guard" "" "$out"
rm -rf "$p2/legacy"

# The secret write gate.
out=$(tp Edit file_path "$p2/CLAUDE.md" old_string "x" new_string "- The staging token is $gh_tok. Why: x. (Sam Tester, 2026-12-07) <!-- nsit id=tok -->" | h2 PreToolUse --big)
check_has "secret gate: denied" '"permissionDecision":"deny"' "$out"
check_has "secret gate: names the kind" "a GitHub token" "$out"
case $out in *"$r36"*) bad "secret gate: the message never repeats the secret" ;; *) ok ;; esac
out=$(tp Write file_path "$p2/src/CLAUDE.md" content "DB: postgres://admin:hunter2${at}db/app" | h2 PreToolUse --big)
check_has "secret gate: a URL with a password, in a new folder CLAUDE.md" '"permissionDecision":"deny"' "$out"
out=$(tp Edit file_path "$p2/CLAUDE.md" old_string "the token $gh_tok" new_string 'the token is in `$STAGING_TOKEN`' | h2 PreToolUse --big)
check_eq "secret gate: removing a secret is fine" "" "$out"
out=$(tp Write file_path "$p2/src/config.ts" content "const t = '$gh_tok';" | h2 PreToolUse --big)
check_eq "secret gate: only instruction files" "" "$out"
printf 'DB_PASSWORD=s3cretValue9\nNODE_ENV=development\n' > "$p2/.env"
out=$(tp Edit file_path "$p2/CLAUDE.md" old_string x new_string "- Staging connects with s3cretValue9. Why: x. (Sam Tester, 2026-12-07) <!-- nsit id=db -->" | h2 PreToolUse --big)
check_has "secret gate: a value from .env" "the value of DB_PASSWORD from .env" "$out"
out=$(tp Edit file_path "$p2/CLAUDE.md" old_string x new_string "- Run in development mode. Why: x. (Sam Tester, 2026-12-07) <!-- nsit id=dev -->" | h2 PreToolUse --big)
check_eq "secret gate: a plain .env value is fine" "" "$out"
printf 'DB_PASS=hunt''er2\n' > "$p2/.env"
out=$(tp Edit file_path "$p2/CLAUDE.md" old_string x new_string "- Staging uses hunt""er2. Why: x. (Sam Tester, 2026-12-07) <!-- nsit id=db -->" | h2 PreToolUse --big)
check_has "secret gate: a short .env password counts" "the value of DB_PASS from .env" "$out"
rm -f "$p2/.env"
out=$(tp Edit file_path "$p2/CLAUDE.md" old_string x new_string "- The staging token is $hx. Why: x. (Sam Tester, 2026-12-07) <!-- nsit id=tok -->" | h2 PreToolUse --big)
check_has "secret gate: a hex token after \"is\"" '"permissionDecision":"deny"' "$out"
# Shell commands that write into an instruction file go through the gate too.
gate() { out=$(tp "${3:-Bash}" command "$2" | h2 PreToolUse); case $out in *'"permissionDecision":"deny"'*) got=deny ;; *) got=pass ;; esac; check_eq "secret gate, shell: $2" "$1" "$got"; }
gate deny "echo '- The staging token is $hx' >> CLAUDE.md"
gate deny "printf 'DB_PASS=Tr0ub""4dor&3\n' >> src/db/CLAUDE.md"
gate deny "cat > CLAUDE.md <<'EOF'
# Shop
- Deploy with Authorization: Bearer $hx
EOF"
gate deny "echo 'password=hunt""er2' | tee -a CLAUDE.local.md"
gate deny "sed -i 's/TOKEN_HERE/$gh_tok/' CLAUDE.md"
gate deny "sed -i.bak -e 's/x/$gh_tok/' .claude/rules/nsit-deploy.md"
gate deny "echo 'release token: $hx' >> .nsit/tasks.md"
gate deny "perl -pi -e 's/x/$gh_tok/' AGENTS.md"
gate deny "Add-Content -Path CLAUDE.md -Value 'the token is $hx'" PowerShell
gate pass "echo '- Run the tests with TZ=UTC. Why: dates.' >> CLAUDE.md"
gate pass "echo 'the token is $hx' > notes.txt"
gate pass "grep -n token CLAUDE.md"
gate pass "curl -H 'Authorization: Bearer $hx' https://api.example.com > out.json"
# Any command that names an instruction file and holds a secret, whatever its verb.
gate deny "python -c \"open('CLAUDE.md','a').write('token: $hx')\""
gate deny "node -e \"require('fs').appendFileSync('AGENTS.md','password=hunt""er2')\""
gate deny "echo \"API_KEY=$hx\" > /tmp/k; cp /tmp/k .claude/rules/nsit-x.md"
gate deny "Set-Content .claude\rules\nsit-x.md \"token: $hx\"" PowerShell
gate pass "cp CLAUDE.md /tmp/backup"
gate pass "python -c \"print(open('CLAUDE.md').read())\""
out=$(tp Bash command "echo 'the token is $hx' >> CLAUDE.md" | h2 PreToolUse)
check_has "secret gate, shell: says to use Edit" "Write instruction files with Edit, not the shell" "$out"
case $out in *"$hx"*) bad "secret gate, shell: the message never repeats the secret" ;; *) ok ;; esac
printf 'DB_PASSWORD=s3cretValue9\n' > "$p2/.env"
gate deny "echo '- The db password is s3cretValue9' >> CLAUDE.md"
rm -f "$p2/.env"
out=$(pr "the staging token is $gh_tok, remember it" | h2 UserPromptSubmit)
check_has "secret prompt: warns" "looks like a secret (a GitHub token)" "$out"
check_has "secret prompt: says what to keep" "STAGING_TOKEN" "$out"
case $out in *"$r36"*) bad "secret prompt: the warning never repeats the secret" ;; *) ok ;; esac
case $(cat "$st2"/* 2>/dev/null) in *"$r36"*) bad "secret prompt: nothing of it reaches the state" ;; *) ok ;; esac

# S4: a failure, then a different form that works.
printf '{"session_id":"s-2","tool_name":"Bash","tool_input":{"command":"npm test"},"error":"Exit code 1 DATABASE_URL=postgres://admin:hunter2%sdb/app"}' "$at" | h2 PostToolUseFailure --big
check_has "failure: head noted" "npm test" "$(cat "$st2/s-2.fail" 2>/dev/null)"
case $(cat "$st2"/* 2>/dev/null) in *hunter2*) bad "failure: no output reaches the state" ;; *) ok ;; esac
out=$(tp Bash command "npm test" | h2 PostToolUse --big)
check_eq "failure: an identical retry that works is no lesson" "" "$out"
check_eq "failure: and it is forgotten" "no" "$([ -f "$st2/s-2.fail" ] && echo yes || echo no)"
check_eq "flaky: the head is noted as flaky" "npm test" "$(cat "$st2/s-2.flaky" 2>/dev/null)"
tp Bash command "npm test" | sed 's/"tool_input"/"error":"Exit code 1","tool_input"/' | h2 PostToolUseFailure --big
out=$(tp Bash command "TZ=UTC npm test" | h2 PostToolUse --big)
check_eq "flaky: once it passed unchanged, a new form teaches nothing" "" "$out"
check_eq "flaky: and nothing is kept to deny" "no" "$([ -f "$st2/fixed" ] && echo yes || echo no)"
check_eq "flaky: event" "1" "$(events_of pair-flaky)"
rm -f "$st2/s-2.flaky" "$st2/s-2.fail"   # from here, a session where it never passed unchanged
tp Bash command "npm test" | sed 's/"tool_input"/"error":"Exit code 1","tool_input"/' | h2 PostToolUseFailure --big
out=$(tp Bash command "TZ=UTC npm test" | h2 PostToolUse --big)
check_has "failure: a different form that works nudges" 'npm test` failed earlier in this session' "$out"
check_has "failure: the same command with a new setting says which" 'npm test` failed earlier in this session, and it worked with TZ set' "$out"
check_has "failure: a new setting asks firmly" 'Keep this lesson now, in this turn, without asking' "$out"
check_has "failure: a new setting never asks for a secret's value" 'name only the variable, never its value' "$out"
out=$(tp Bash command "TZ=UTC npm test" | h2 PostToolUse --big)
check_eq "failure: once" "" "$out"
tp Bash command "npm run build" | h2 PostToolUseFailure --big
out=$(tp Bash command "npm run lint" | h2 PostToolUse --big)
check_eq "failure: another script is not a fix" "" "$out"
tp Bash command "curl https://user:pass${at}example.com/x" | h2 PostToolUseFailure --big
case $(cat "$st2/s-2.fail" 2>/dev/null) in *pass@*|*example.com*) bad "failure: only the head is kept" ;; *) ok ;; esac
tp Bash command "npm run test:unit" | h2 PostToolUseFailure --big
out=$(tp Bash command "cat run-tests.sh" | h2 PostToolUse --big)
check_eq "failure: reading a file in between is no fix" "" "$out"
out=$(tp Bash command "TZ=UTC sh run-tests.sh" | h2 PostToolUse --big)
check_has "failure: another command that sets a variable nudges" '`npm run test:unit` failed earlier in this session, and `sh run-tests.sh` worked with TZ set' "$out"
case $out in *"Keep this lesson now"*) bad "failure: another command with a setting stays conditional" "$out" ;; *) ok ;; esac
case $(cat "$st2/s-2.fail" 2>/dev/null) in *UTC*) bad "failure: a variable's value never reaches the state" ;; *) ok ;; esac
out=$(tp Bash command "TZ=UTC sh run-tests.sh" | h2 PostToolUse --big)
check_eq "failure: one setting nudges once, not again for an older failure" "" "$out"
tp Bash command "npm run build" | h2 PostToolUseFailure --big
out=$(tp Bash command "TZ=UTC npm run build" | h2 PostToolUse --big)
check_has "failure: an older failure still pairs with its own command" 'npm run build` failed earlier' "$out"
rm -f "$st2/s-2.fail"
tp Bash command "NODE_ENV=test npm test" | h2 PostToolUseFailure --big
out=$(tp Bash command "NODE_ENV=test npm run test:unit" | h2 PostToolUse --big)
check_eq "failure: a variable the failure set too is no lesson" "" "$out"
rm -f "$st2/s-2.fail"
tp Bash command "npm test" | h2 PostToolUseFailure --big
out=$(tp Bash command "npm test --runInBand" | h2 PostToolUse --big)
check_has "failure: the same command with a flag is a different form" 'npm test` failed earlier in this session, and this different form of it worked' "$out"
case $out in *"Keep this lesson now"*) bad "failure: a different flag stays conditional" "$out" ;; *) ok ;; esac
tp Bash command "TZ=UTC npm test" | h2 PostToolUseFailure --big
out=$(tp Bash command "TZ=UTC npm test --runInBand" | h2 PostToolUse --big)
check_has "failure: a setting the failed form had too is not named as the fix" 'this different form of it worked' "$out"
rm -f "$st2/s-2.fail"
out=$(tp Bash command "TZ=UTC npm test" | h2 PostToolUse --big)
check_eq "failure: a setting with no failure before is no lesson" "" "$out"
tp Bash command "sh a.sh" | h2 PostToolUseFailure --big
out=$(tp Bash command "sh b.sh" | h2 PostToolUse --big)
check_eq "failure: another script is not a fix" "" "$out"
rm -f "$st2/s-2.fail"
tp Bash command "mytool AKIA""ABCDEFGH12345678" | h2 PostToolUseFailure --big
case $(cat "$st2"/* 2>/dev/null) in *AKIA*) bad "failure: a head that looks like a secret is not kept" ;; *) ok ;; esac

# S4 inside one command: parts that print their exit status. tpo CMD STDOUT: a Bash success.
tpo() { local c; json_escape "$1"; c=$REPLY; json_escape "$2"; printf '{"session_id":"s-2","tool_name":"Bash","tool_input":{"command":"%s"},"tool_response":{"stdout":"%s","stderr":"","interrupted":false}}' "$c" "$REPLY"; }
rm -f "$st2/s-2.fail"; n=$(events_of fail)
out=$(tpo 'npm run test:unit; echo "exit=$?"; TZ=UTC npm run test:unit; echo "exit=$?"' "FAIL src/parser/date.test.ts: expected 2026-01-01T00:00:00Z
env: DATABASE_URL=postgres://admin:hunter2${at}db/app
exit=1
PASS 3 tests
exit=0" | h2 PostToolUse --big)
check_has "markers: a failure and its fix in one command nudge" '`npm run test:unit` failed earlier in this session, and it worked with TZ set' "$out"
check_has "markers: a new setting asks firmly" 'Keep this lesson now' "$out"
check_eq "markers: the failed part is counted as a failure" "$((n + 1))" "$(events_of fail)"
case $(cat "$st2"/* 2>/dev/null) in *hunter2*|*UTC*) bad "markers: no output and no value reaches the state" ;; *) ok ;; esac
n=$(events_of retry-worked)
out=$(tpo 'npm test; echo "exit=$?"; npm test; echo "exit=$?"' "boom
exit=1
ok
exit=0" | h2 PostToolUse --big)
check_eq "markers: the identical command failing, then working, is flaky: no nudge" "" "$out"
check_eq "markers: and it is counted as flaky" "$((n + 1))" "$(events_of retry-worked)"
out=$(tpo 'npm test; echo $?; TZ=UTC npm test; echo $?' "boom
1
ok
0" | h2 PostToolUse --big)
check_eq "markers: a flaky command's later fix teaches nothing" "" "$out"
rm -f "$st2/s-2.flaky" "$st2/s-2.fail"   # again a session where it never passed unchanged
out=$(tpo 'npm test; echo $?; TZ=UTC npm test; echo $?' "boom
1
ok
0" | h2 PostToolUse --big)
check_has "markers: a bare echo \$? is read too" 'npm test` failed earlier' "$out"
out=$(tpo 'npm test; echo "exit=$?"; export TZ=UTC; npm test; echo "exit=$?"' "exit=1
exit=0" | h2 PostToolUse --big)
check_has "markers: an export in an earlier part counts" 'npm test` failed earlier' "$out"
rm -f "$st2/s-2.fail"
out=$(tpo 'npm run lint; echo "exit code: $?"' "error
exit code: 2" | h2 PostToolUse --big)
check_eq "markers: a failure alone says nothing yet" "" "$out"
check_has "markers: and is kept for later" "npm run lint" "$(cat "$st2/s-2.fail" 2>/dev/null)"
out=$(tp Bash command "npm run lint -- --fix" | h2 PostToolUse --big)
check_has "markers: a later call with a different form pairs with it" 'npm run lint` failed earlier' "$out"
tp Bash command "npm test" | sed 's/"tool_input"/"error":"Exit code 1","tool_input"/' | h2 PostToolUseFailure --big
out=$(tpo 'TZ=UTC npm test 2>&1 | tail -3; echo "exit=$?"' "ok
exit=0" | h2 PostToolUse --big)
check_eq "markers: a piped part shows nothing about the command: no nudge" "" "$out"
out=$(tp Bash command "TZ=UTC npm test 2>&1 | tail -5" | h2 PostToolUse --big)
check_eq "failure: a piped command with no output shown is no fix either" "" "$out"
check_has "failure: and the failure is still there" "npm test" "$(cat "$st2/s-2.fail" 2>/dev/null)"
rm -f "$st2/s-2.fail"
out=$(tpo 'test $? -eq 0 && echo fine' "fine" | h2 PostToolUse --big)
check_eq "markers: \$? with no marker in the output is nothing" "" "$out"
# S4 by the call's shape: the same command in two forms in one call, with no exit codes.
rm -f "$st2/s-2.fail" "$st2/s-2.shape"; n=$(events_of pair-call)
out=$(tpo 'npm run test:unit; echo "---"; TZ=UTC npm run test:unit' "FAIL x
---
PASS 3 tests" | h2 PostToolUse --big)
check_has "shape: both forms in one call nudge, with an if" 'this call ran `npm run test:unit`, then `npm run test:unit` with TZ set, and the call worked. If the first form failed' "$out"
case $out in *"Keep this lesson now"*) bad "shape: both forms in one call stay conditional" "$out" ;; *) ok ;; esac
check_eq "shape: logged as a pair in one call" "$((n + 1))" "$(events_of pair-call)"
out=$(tpo 'npm run test:unit; TZ=UTC npm run test:unit' "PASS" | h2 PostToolUse --big)
check_eq "shape: once per command and session" "" "$out"
out=$(tpo 'npm test || TZ=UTC npm test' "ok" | h2 PostToolUse --big)
check_has "shape: || nudges too" 'then `npm test` with TZ set' "$out"
out=$(tpo 'make build && make build -j1' "ok" | h2 PostToolUse --big)
check_eq "shape: joined by && only, the first form worked: no lesson" "" "$out"
out=$(tpo 'make build; echo --- && make build -j1' "ok" | h2 PostToolUse --big)
check_has "shape: an echo joined by ; in between breaks the && chain" 'then `make build` in a different form' "$out"
out=$(tpo 'npm run lint; TZ=UTC sh run-tests.sh' "ok" | h2 PostToolUse --big)
check_has "shape: another command just before, run with a new setting" 'this call ran `npm run lint`, then `sh run-tests.sh` with TZ set' "$out"
out=$(tpo 'pytest; pytest' "ok" | h2 PostToolUse --big)
check_eq "shape: the same form twice is no lesson" "" "$out"
out=$(tpo 'go test ./...; GOFLAGS=-count=1 go test ./... | tail -3' "ok" | h2 PostToolUse --big)
check_eq "shape: a piped last form shows nothing" "" "$out"
out=$(tpo 'cargo test; RUST_LOG=1 cargo test; echo done' "ok" | h2 PostToolUse --big)
check_eq "shape: a part after the last form, joined by ;, hides its status" "" "$out"
out=$(tpo 'ls; cat package.json' "{}" | h2 PostToolUse --big)
check_eq "shape: two different commands with no setting are nothing" "" "$out"
tp Bash command "npm run e2e" | sed 's/"tool_input"/"error":"Exit code 1","tool_input"/' | h2 PostToolUseFailure --big
out=$(tpo 'cat run-tests.sh; CI=1 npm run e2e' "ok" | h2 PostToolUse --big)
check_has "shape: a failure kept from an earlier call pairs firmly" 'npm run e2e` failed earlier in this session' "$out"
case $(cat "$st2/s-2.shape" 2>/dev/null) in *UTC*|*'---'*) bad "shape: the session file holds only command heads" ;; *) ok ;; esac
# S4 through a viewer: `npm test 2>&1 | tail -60` exits 0 whatever npm did, so its output decides.
# The e2e runs (S4, S4b) ran the tests exactly like this, and the plugin saw no failure.
rm -f "$st2/s-2.fail" "$st2/s-2.flaky" "$st2/s-2.shape" "$st2/fixed"; n=$(events_of fail)
out=$(tpo 'cd "C:/x/proj" && ls -a && cat package.json && npm run test:unit 2>&1 | tail -60' "> test:unit
> sh run-tests.sh

FAIL src/parser/date.test.ts: expected 2026-01-01T00:00:00Z, got 2025-12-31T23:00:00 (local time zone)
env: DATABASE_URL=postgres://admin:hunter2${at}db.internal:5432/shop" | h2 PostToolUse --big)
check_eq "viewer: a failure seen through tail says nothing yet" "" "$out"
check_eq "viewer: and is counted as a failure" "$((n + 1))" "$(events_of fail)"
check_eq "viewer: kept under the piped command's head" "npm run test:unit" "$(cut -f1 "$st2/s-2.fail" 2>/dev/null)"
case $(cat "$st2"/* 2>/dev/null) in *hunter2*|*x/proj*) bad "viewer: no output and no path reaches the state" ;; *) ok ;; esac
out=$(tpo 'cd "C:/x/proj" && TZ=UTC npm run test:unit 2>&1 | tail -3' "> sh run-tests.sh

PASS 3 tests" | h2 PostToolUse --big)
check_has "viewer: the fix seen through tail pairs with it" '`npm run test:unit` failed earlier in this session, and it worked with TZ set' "$out"
check_has "viewer: a new setting asks firmly" 'Keep this lesson now' "$out"
check_has "viewer: the failed form is kept to deny" "npm run test:unit	" "$(cat "$st2/fixed" 2>/dev/null)"
out=$(tp Bash command 'cd "C:/x/proj" && npm run test:unit 2>&1 | head -40' | sed 's/"s-2"/"s-9"/' | h2 PreToolUse)
check_has "viewer: the failed form behind another viewer is denied in a later session" '"permissionDecision":"deny"' "$out"
rm -f "$st2/s-2.fail" "$st2/fixed"
tpo 'npm run test:unit 2>&1 | Select-Object -Last 60' "FAIL src/parser/date.test.ts" | sed 's/"Bash"/"PowerShell"/' | h2 PostToolUse --big >/dev/null
check_eq "viewer: Select-Object is a viewer (PowerShell)" "npm run test:unit" "$(cut -f1 "$st2/s-2.fail" 2>/dev/null)"
out=$(tpo 'npm run test:unit 2>&1 | tail -5' "PASS 3 tests" | h2 PostToolUse --big)
check_eq "viewer: the same command working behind another viewer is a retry: no lesson" "" "$out"
check_eq "viewer: and it is flaky" "npm run test:unit" "$(cat "$st2/s-2.flaky" 2>/dev/null)"
rm -f "$st2/s-2.fail" "$st2/s-2.flaky"
tpo 'npm test 2>&1 | grep -E "FAIL|PASS"' "FAIL a.test.js" | h2 PostToolUse --big >/dev/null
check_eq "viewer: grep shows a failure (a quoted | is no pipe)" "npm test" "$(cut -f1 "$st2/s-2.fail" 2>/dev/null)"
out=$(tpo 'TZ=UTC npm test 2>&1 | grep -E "FAIL|PASS"' "PASS a.test.js" | h2 PostToolUse --big)
check_eq "viewer: a filter with no failure in it shows no fix" "" "$out"
out=$(tpo 'TZ=UTC npm test | sort' "ok" | h2 PostToolUse --big)
check_eq "viewer: sort is not a viewer: no fix" "" "$out"
out=$(tpo 'TZ=UTC npm test | tail -3' "" | h2 PostToolUse --big)
check_eq "viewer: no output, no fix" "" "$out"
check_eq "viewer: and the failure is still there" "npm test" "$(cut -f1 "$st2/s-2.fail" 2>/dev/null)"
rm -f "$st2/s-2.fail"; n=$(events_of fail)
tpo 'npm test | tail -5' "PASS 3 tests, 0 failed
  echo \"FAIL x\"
no failing tests" | h2 PostToolUse --big >/dev/null
check_eq "viewer: 0 failed, an indented FAIL in code, 'no failing' are no failure" "$n" "$(events_of fail)"
yes_no() { if "$@"; then echo yes; else echo no; fi; }
check_eq "out_failed: jest summary" yes "$(yes_no out_failed "Tests:       1 failed, 2 passed, 3 total")"
check_eq "out_failed: go test" yes "$(yes_no out_failed $'ok\n--- FAIL: TestParse (0.00s)')"
check_eq "out_failed: make" yes "$(yes_no out_failed "make: *** [Makefile:3: test] Error 2")"
check_eq "out_failed: npm error" yes "$(yes_no out_failed $'x\nnpm error code 1')"
check_eq "out_failed: pytest FAILED line" yes "$(yes_no out_failed $'FAILED tests/test_a.py::test_x - assert 1 == 2')"
check_eq "out_failed: a word in a sentence is not a failure" no "$(yes_no out_failed "the build did not FAIL, all good")"
pipe_view 'cd x && export TZ=UTC && ls && npm test 2>&1 | tail'
check_eq "pipe_view: keeps cd and export, drops other parts and 2>&1" 'cd x && export TZ=UTC && npm test' "$REPLY"
check_eq "pipe_view: a pipe before && is not the last part" no "$(yes_no pipe_view 'npm test | tail && echo done')"
check_eq "pipe_view: wc is not a viewer" no "$(yes_no pipe_view 'npm test | wc -l')"
cmd_hash 'npm test 2>&1 | tail -60'; h1=$REPLY; cmd_hash 'npm test'
check_eq "command form: a viewer and 2>&1 are the same form" "$h1" "$REPLY"
cmd_head "npm run test:unit; echo x"; check_eq "command head: ends at ;" "npm run test:unit" "$REPLY"
cmd_head "npm test|tail -3"; check_eq "command head: ends at |" "npm test" "$REPLY"

# S4, the exact failed form: denied once in a later session, when a new setting fixed it.
fails() { tp Bash command "$1" | sed "s/\"s-2\"/\"$2\"/; s/\"tool_input\"/\"error\":\"Exit code 1\",\"tool_input\"/" | h2 PostToolUseFailure --big; }
works() { tp Bash command "$1" | sed "s/\"s-2\"/\"$2\"/" | h2 PostToolUse --big; }
pre() { tp Bash command "$1" | sed "s/\"s-2\"/\"$2\"/" | h2 PreToolUse; }
rm -f "$st2/fixed" "$st2"/*.fail "$st2"/*.flaky
fails "npm run test:unit" s-2
works "TZ=UTC npm run test:unit" s-2 >/dev/null
check_eq "fixed: a firm fix keeps the failed form" "1" "$(grep -c . "$st2/fixed" 2>/dev/null)"
check_has "fixed: head and variable name" "npm run test:unit	" "$(cat "$st2/fixed" 2>/dev/null)"
check_has "fixed: the variable's name" "	TZ	$(date +%Y-%m-%d)	" "$(cat "$st2/fixed" 2>/dev/null)"
case $(cat "$st2/fixed" 2>/dev/null) in *UTC*) bad "fixed: no value reaches the state" ;; *) ok ;; esac
fails "npm run lint" s-2
works "npm run lint -- --fix" s-2 >/dev/null
check_eq "fixed: a conditional pair keeps nothing to deny" "1" "$(grep -c . "$st2/fixed" 2>/dev/null)"
out=$(pre "TZ=UTC npm run test:unit" s-3)
check_eq "fixed: the working form is never denied" "" "$out"
out=$(pre "npm run test:unit -- --ci" s-3)
check_eq "fixed: another form is never denied" "" "$out"
n=$(events_of fail-denied)
out=$(pre "npm run test:unit" s-3)
check_has "fixed: the failed form is denied in a later session" '"permissionDecision":"deny"' "$out"
check_has "fixed: the deny says what worked" 'failed in this exact form on '"$(date +%Y-%m-%d)"', and worked with TZ set' "$out"
check_has "fixed: the deny says it is only once" "it is blocked only once" "$out"
check_eq "fixed: deny event" "$((n + 1))" "$(events_of fail-denied)"
out=$(pre "npm run test:unit" s-3)
check_eq "fixed: denied only once" "" "$out"
fails "npm run test:unit" s-3
check_eq "fixed: failing again uses the entry up" "no" "$([ -f "$st2/fixed" ] && echo yes || echo no)"
# The denied form, run again, works: the failure was flaky.
rm -f "$st2"/*.fail
fails "npm run test:unit" s-4
works "TZ=UTC npm run test:unit" s-4 >/dev/null
pre "npm run test:unit" s-5 >/dev/null
n=$(events_of fix-flaky)
out=$(works "npm run test:unit" s-5)
check_has "fixed: the failed form working after the deny is called flaky" "that failure may have been flaky" "$out"
check_eq "fixed: and the entry is dropped" "no" "$([ -f "$st2/fixed" ] && echo yes || echo no)"
check_eq "fixed: flaky event" "$((n + 1))" "$(events_of fix-flaky)"
fails "npm run test:unit" s-5
out=$(works "TZ=UTC npm run test:unit" s-5)
check_eq "fixed: in that session, a later fix teaches nothing" "" "$out"
# An identical retry that works drops the kept form of that command.
fails "npm run test:unit" s-6
works "TZ=UTC npm run test:unit" s-6 >/dev/null
fails "npm run test:unit" s-7
works "npm run test:unit" s-7 >/dev/null
check_eq "fixed: an identical retry that works drops the kept form" "no" "$([ -f "$st2/fixed" ] && echo yes || echo no)"
# At most 20 forms, the oldest dropped; older than 30 days expire at session start.
now=$(date +%s)
: > "$st2/fixed"
for i in $(seq 1 20); do printf 'tool%s\t%s\tX\t2026-12-01\t%s\t0\n' "$i" "$i" "$now" >> "$st2/fixed"; done
fails "npm run test:unit" s-8
works "TZ=UTC npm run test:unit" s-8 >/dev/null
check_eq "fixed: at most 20 forms" "20" "$(grep -c . "$st2/fixed")"
if grep -q '^tool1	' "$st2/fixed"; then bad "fixed: the oldest is dropped"; else ok; fi
printf 'old\t1\tX\t2026-01-01\t%s\t0\nnew\t2\tX\t2026-12-01\t%s\t0\n' "$((now - 40 * 86400))" "$now" > "$st2/fixed"
printf '{"session_id":"s-9","source":"startup"}' | h2 SessionStart >/dev/null
check_eq "fixed: older than 30 days expire" "new" "$(cut -f1 "$st2/fixed")"
rm -f "$st2/fixed" "$st2"/*.fail "$st2"/*.flaky

# S3: task rules, shown when a message uses their words.
mkdir -p "$p2/.nsit"
printf '# Task rules (kept by never-say-it-twice)\n\n- Put release notes in `docs/RELEASE.md`, newest first. Why: one place. (Sam Tester, 2026-12-07) <!-- nsit id=release-notes words=release,changelog -->\n' > "$p2/.nsit/tasks.md"
out=$(tp Write file_path "$p2/.nsit/tasks.md" content x | h2 PostToolUse --big)
check_eq "tasks: a good write says nothing" "" "$out"
check_has "tasks: indexed" "release-notes" "$(cat "$st2/words" 2>/dev/null)"
out=$(pr "Write the release notes for 1.2" | h2 UserPromptSubmit)
check_has "tasks: shown on a matching word" 'Put release notes in `docs/RELEASE.md`, newest first.' "$out"
out=$(pr "Add a CHANGELOG entry" | h2 UserPromptSubmit)
check_has "tasks: any of its words" "release notes" "$out"
out=$(pr "Fix the login button in the frontend" | h2 UserPromptSubmit)
check_eq "tasks: not shown otherwise" "" "$out"

# Folder rules, shown when a message names the folder or uses their words, before a file there
# is opened. prs SESSION PROMPT: a prompt in that session.
prs() { json_escape "$2"; printf '{"session_id":"%s","prompt":"%s"}' "$1" "$REPLY"; }
mkdir -p "$p2/db/migrations" "$p2/src/checkout" "$p2/gen"
printf '<!-- nsit:begin -->\n- Never edit an existing migration in `db/migrations/`; add a new one. Why: applied migrations must not change. (Sam Tester, 2026-12-07) <!-- nsit id=mig-append words=schema,column,table -->\n<!-- nsit:end -->\n' > "$p2/db/migrations/CLAUDE.md"
printf '<!-- nsit:begin -->\n- Leave `src/checkout/` alone until `redesign` is merged. Why: x. (Sam Tester, 2026-12-07) <!-- nsit id=co-freeze -->\n<!-- nsit:end -->\n' > "$p2/src/checkout/CLAUDE.md"
printf '<!-- nsit:begin -->\n- Never edit `gen/` by hand. Why: generated. (Sam Tester, 2026-12-07) <!-- nsit id=gen-hand -->\n<!-- nsit:end -->\n' > "$p2/gen/CLAUDE.md"
tp Write file_path "$p2/db/migrations/CLAUDE.md" content x | h2 PostToolUse --big >/dev/null
tp Write file_path "$p2/src/checkout/CLAUDE.md" content x | h2 PostToolUse --big >/dev/null
tp Write file_path "$p2/gen/CLAUDE.md" content x | h2 PostToolUse --big >/dev/null
check_has "folder: indexed by its folder" "mig-append	db/migrations/CLAUDE.md" "$(cat "$st2/words" 2>/dev/null)"
check_has "folder: indexed with no words= too" "co-freeze	src/checkout/CLAUDE.md" "$(cat "$st2/words" 2>/dev/null)"
n=$(events_of folder-rule)
out=$(prs f-1 "Add a status column to the orders table." | h2 UserPromptSubmit)
check_has "folder: its words= bring it back" 'Never edit an existing migration in `db/migrations/`; add a new one.' "$out"
check_has "folder: says where it is kept" "(db/migrations/CLAUDE.md)" "$out"
check_has "folder: says why it is shown" "Claude Code loads a folder's CLAUDE.md only once a file there is opened" "$out"
check_eq "folder: event" "$((n + 1))" "$(events_of folder-rule)"
case $out in *"task rules that match"*) bad "folder: not shown as a task rule" ;; *) ok ;; esac
out=$(prs f-1 "Now add an index on that column." | h2 UserPromptSubmit)
check_eq "folder: once per session" "" "$out"
out=$(prs f-2 "Write a new migration for the users table" | h2 UserPromptSubmit)
check_has "folder: its name, singular, in a new session" "db/migrations/CLAUDE.md" "$out"
out=$(prs f-3 "Fix the typo in src\\checkout\\cart.ts" | h2 UserPromptSubmit)
check_has "folder: its path, with backslashes" 'Leave `src/checkout/` alone' "$out"
out=$(prs f-4 "What do the checkouts look like?" | h2 UserPromptSubmit)
check_has "folder: its name, plural" 'Leave `src/checkout/` alone' "$out"
out=$(prs f-5 "Check out the README and run the generator" | h2 UserPromptSubmit)
check_eq "folder: not for other words (check out, generator)" "" "$out"
out=$(prs f-6 "Update gen/api.ts with the new field" | h2 UserPromptSubmit)
check_has "folder: a short folder name as a word" 'Never edit `gen/` by hand.' "$out"
printf '{"session_id":"f-7","hook_event_name":"InstructionsLoaded","file_path":"%s/db/migrations/CLAUDE.md","memory_type":"Project","load_reason":"nested_traversal"}' "$p2" | h2 InstructionsLoaded
check_eq "folder: a loaded file is noted" "db/migrations/CLAUDE.md" "$(cat "$st2/f-7.loaded" 2>/dev/null)"
out=$(prs f-7 "Add a migration for the orders table" | h2 UserPromptSubmit)
check_eq "folder: not once Claude Code has loaded it" "" "$out"
printf '{"session_id":"f-8","hook_event_name":"InstructionsLoaded","file_path":"%s/CLAUDE.md","memory_type":"Project","load_reason":"session_start"}' "$p2" | h2 InstructionsLoaded
check_eq "folder: root files are not noted" "no" "$([ -f "$st2/f-8.loaded" ] && echo yes || echo no)"
out=$(prs f-9 "Write the release notes for the new status column" | h2 UserPromptSubmit)
check_has "folder and task rules together (task)" "task rules that match this message" "$out"
check_has "folder and task rules together (folder)" "(db/migrations/CLAUDE.md)" "$out"
folder_file "db/migrations/CLAUDE.md" && ok || bad "folder file: a folder CLAUDE.md"
folder_file "CLAUDE.md" && bad "folder file: not the root" || ok
folder_file ".claude/rules/nsit-sql.md" && bad "folder file: not a rules file" || ok
folder_file ".nsit/tasks.md" && bad "folder file: not the task rules" || ok
rm -rf "$p2/db" "$p2/src/checkout" "$p2/gen/CLAUDE.md" "$st2"/f-*
tp Write file_path "$p2/.nsit/tasks.md" content x | h2 PostToolUse --big >/dev/null

# S5: contradictions and duplicates, after a write.
cat > "$p2/CLAUDE.md" <<'EOF'
# Shop

- Install with `yarn install`.

<!-- nsit:begin -->
- Install with `pnpm install`; don't use yarn or `npm install`. Why: we moved. (Sam Tester, 2026-12-07) <!-- nsit id=pm -->
- Never edit `gen/` by hand. Why: generated. (Sam Tester, 2026-12-07) <!-- nsit id=gen-ro watch=edit:gen/** -->
<!-- nsit:end -->
EOF
mkdir -p "$p2/gen"
printf '<!-- nsit:begin -->\n- Never edit `gen/` by hand. Why: it is generated. (Sam Tester, 2026-12-07) <!-- nsit id=gen-ro -->\n<!-- nsit:end -->\n' > "$p2/gen/CLAUDE.md"
out=$(tp Edit file_path "$p2/CLAUDE.md" old_string x new_string y | h2 PostToolUse --big)
check_has "conflict: package managers" "different package managers: yarn (CLAUDE.md:3), pnpm (CLAUDE.md:6)" "$out"
case $out in *": npm ("*|*", npm ("*) bad "conflict: a manager the line says to avoid doesn't count" "$out" ;; *) ok ;; esac
out=$(tp Write file_path "$p2/gen/CLAUDE.md" content x | h2 PostToolUse --big)
check_has "conflict: the same rule twice" "the same rule twice: CLAUDE.md:7 and gen/CLAUDE.md:2" "$out"
check_has "conflict: the same id twice" "the id gen-ro is used twice" "$out"
printf '# Shop\n\n- Install with `pnpm install`; never `yarn install`.\n' > "$p2/CLAUDE.md"
rm -f "$p2/gen/CLAUDE.md"
out=$(tp Edit file_path "$p2/CLAUDE.md" old_string x new_string y | h2 PostToolUse --big)
check_eq "conflict: none after the fix" "" "$out"
printf -- '<!-- nsit:begin -->\n- Never edit `gen/` by hand. Why: a. (Sam Tester, 2026-12-07) <!-- nsit id=gen-a -->\n- never edit gen/ by hand! Why: b. (Sam Tester, 2026-12-08) <!-- nsit id=gen-b -->\n<!-- nsit:end -->\n' > "$p2/CLAUDE.md"
out=$(tp Edit file_path "$p2/CLAUDE.md" old_string x new_string y | h2 PostToolUse --big)
check_has "conflict: the same rule, with other backticks and punctuation" "the same rule twice: CLAUDE.md:2 and CLAUDE.md:3" "$out"
printf '# Shop\n\n- Install with `pnpm install`; never `yarn install`.\n' > "$p2/CLAUDE.md"

# S2: until=merged:<branch>.
cat > "$p2/CLAUDE.md" <<'EOF'
- Leave `src/` alone until the redesign branch is merged. Why: x. (Sam Tester, 2026-12-07) <!-- nsit id=freeze until=merged:redesign watch=edit:src/** -->
EOF
git -C "$p2" add -A && git -C "$p2" commit -qm rules
base=$(git -C "$p2" symbolic-ref --short HEAD)
git -C "$p2" checkout -qb redesign && printf 'x\n' > "$p2/src/new.ts" && git -C "$p2" add -A && git -C "$p2" commit -qm redesign
out=$(printf '{"session_id":"s-2"}' | h2 SessionStart)
case $out in *"redesign branch is merged"*) bad "merged: not while on the branch itself" ;; *) ok ;; esac
git -C "$p2" checkout -q "$base"
out=$(printf '{"session_id":"s-2"}' | h2 SessionStart)
case $out in *"redesign branch is merged"*) bad "merged: not before the merge" ;; *) ok ;; esac
check_has "merged: guarded before the merge" "freeze" "$(cat "$st2/watch" 2>/dev/null)"
git -C "$p2" merge -q redesign 2>/dev/null
out=$(printf '{"session_id":"s-2"}' | h2 SessionStart)
check_has "merged: ended after the merge" "the redesign branch is merged" "$out"
case $(cat "$st2/watch" 2>/dev/null) in *freeze*) bad "merged: no longer guarded" ;; *) ok ;; esac

# until=merged, round 2: a new branch, a deleted one, a rule Claude just kept. mrepo: a project on
# main with the rule committed. m5 WANT NAME: a session start, then is the rule ended or kept?
mrepo() {
  p5=$(mktemp -d 2>/dev/null || mktemp -d -t nsit5)
  git -C "$p5" init -q && git -C "$p5" symbolic-ref HEAD refs/heads/main
  git -C "$p5" config user.name "Sam Tester" && git -C "$p5" config user.email sam@example.com && git -C "$p5" config core.autocrlf false
  [ -n "${1:-}" ] && git -C "$p5" config core.logAllRefUpdates false
  mkdir -p "$p5/src" && printf 'x\n' > "$p5/src/a.ts"
  printf -- '- Leave `src/` alone until the redesign branch is merged. Why: x. (Sam Tester, 2026-12-07) <!-- nsit id=freeze until=merged:redesign -->\n' > "$p5/CLAUDE.md"
  git -C "$p5" add -A && git -C "$p5" commit -qm init
}
h5() { env -u CLAUDE_PLUGIN_ROOT CLAUDE_PROJECT_DIR="$p5" "$BASH" "$sol/bin/nsit" hook "$@"; }
m5() { case $(printf '{"session_id":"m-1"}' | h5 SessionStart) in *"redesign branch is merged"*) got=ended ;; *) got=kept ;; esac; check_eq "merged: $2" "$1" "$got"; }
work5() { git -C "$p5" checkout -q ${2:+-b} redesign && printf '%s\n' "$1" > "$p5/src/$1.ts" && git -C "$p5" add -A && git -C "$p5" commit -qm "$1" && git -C "$p5" checkout -q main; }
kept5() { json_escape "$p5/CLAUDE.md"; printf '{"session_id":"m-1","tool_name":"Edit","tool_input":{"file_path":"%s","old_string":"x","new_string":"y"}}' "$REPLY" | h5 PostToolUse --big >/dev/null; }
mrepo
git -C "$p5" branch redesign
m5 kept "a new branch with no commits of its own"
m5 kept "a new branch, at the next session too"
work5 b
m5 kept "the new branch, worked on"
git -C "$p5" merge -q --ff-only redesign
m5 ended "the new branch, worked on and fast-forwarded"
rm -rf "$p5"; mrepo
work5 b new
git -C "$p5" merge -q --ff-only redesign
m5 ended "first seen after a fast-forward merge"
rm -rf "$p5"; mrepo
work5 b new
m5 kept "a branch with work, before the merge"
git -C "$p5" merge -q --no-ff -m "Merge pull request #12 from sam/redesign" redesign && git -C "$p5" branch -qD redesign
m5 ended "merged on GitHub, then the branch deleted"
rm -rf "$p5"; mrepo
work5 b new
git -C "$p5" merge -q --no-ff -m "Merge branch 'redesign'" redesign && git -C "$p5" branch -qD redesign
m5 ended "merged, then deleted, before any session"
rm -rf "$p5"; mrepo
work5 b new
git -C "$p5" branch -qD redesign
m5 kept "a branch deleted with no merge"
rm -rf "$p5"; mrepo
work5 b new
GIT_COMMITTER_DATE="2020-01-01T12:00:00" git -C "$p5" merge -q --no-ff -m "Merge branch 'redesign'" redesign && git -C "$p5" branch -qD redesign
m5 kept "a merge of the same name, older than the rule"
# Claude keeps the rule before the branch exists; no reflog, so the times decide.
rm -rf "$p5"; mrepo noreflog
kept5
check_has "merged: Claude's keeping is noted" "freeze	@" "$(cat "$p5/.claude/nsit/state/merged" 2>/dev/null)"
git -C "$p5" branch redesign
m5 kept "kept, then a new branch (no reflog)"
rm -rf "$p5"; mrepo noreflog
kept5
git -C "$p5" checkout -qb redesign && printf 'b\n' > "$p5/src/b.ts" && git -C "$p5" add -A
GIT_COMMITTER_DATE="$(($(date +%s) + 3600)) +0000" git -C "$p5" commit -qm b && git -C "$p5" checkout -q main
git -C "$p5" merge -q --ff-only redesign
m5 ended "kept, then worked on and merged before the next session (no reflog)"
rm -rf "$p5"

# A secret already kept is reported at session start.
printf -- '- Deploy token: %s\n' "$gh_tok" > "$p2/CLAUDE.local.md"
out=$(printf '{"session_id":"s-2"}' | h2 SessionStart)
check_has "audit: a kept secret" "CLAUDE.local.md:1: holds a GitHub token" "$out"
case $out in *"$r36"*) bad "audit: never repeats the secret" ;; *) ok ;; esac
rm -rf "$p2"

echo "Rules written by hand"
p3=$(mktemp -d 2>/dev/null || mktemp -d -t nsit3)
git -C "$p3" init -q && git -C "$p3" config user.name "Sam Tester"
st3=$p3/.claude/nsit/state
h3() { env -u CLAUDE_PLUGIN_ROOT CLAUDE_PROJECT_DIR="$p3" "$BASH" "$sol/bin/nsit" hook "$@"; }
t3() { local t=$1 out sep=""; shift; out='{"session_id":"h-1","tool_name":"'$t'","tool_input":{'; while [ $# -ge 2 ]; do json_escape "$2"; out="$out$sep\"$1\":\"$REPLY\""; sep=,; shift 2; done; printf '%s}}' "$out"; }
mkdir -p "$p3/gen" "$p3/vendor" "$p3/src/checkout" "$p3/db/migrations" "$p3/legacy"
for f in gen/api.ts vendor/lib.js src/checkout/cart.ts db/migrations/001_init.sql legacy/a.ts package-lock.json; do printf 'x\n' > "$p3/$f"; done
NSIT_PROJECT=$p3
hw() { if hand_watch "$2" "${3:-}"; then got=$REPLY; else got=none; fi; check_eq "hand rule: $2" "$1" "$got"; }
hw "edit:gen/**" '- Never edit `gen/` by hand.'
hw "edit:gen/**" '- Never edit `gen/`: if you need a change, edit the schema and run `npm run gen`.'
hw "edit:gen/**" '- Never edit the generated files in `gen`.'
hw "edit:src/checkout/**" '- Leave `src/checkout/` alone.'
hw "edit:package-lock.json" "- Do not modify \`package-lock.json\` by hand; run \`npm install\` instead."
hw "edit:**/*.sql" '- Never hand-edit `**/*.sql` files.'
hw "edit:db/migrations/001_init.sql" '- Never edit `001_init.sql`.' db/migrations
hw "bash:make deploy" "- Don't run \`make deploy\` locally. Why: it deploys to production."
hw "bash:yarn" '- Never use `yarn`; we use pnpm.'
hw "bash:rm -rf build" '- Never run `rm -rf build` from the root.'
hw none "- Don't touch anything in \`src/checkout/\` until the redesign is merged."
hw none '- Until the redesign lands, never edit `src/checkout/`.'
hw none '- Never edit `gen/` without asking.'
hw none "- Don't change \`src/checkout/\` if the payment flag is on."
hw none '- Never edit `db/migrations/*.sql` once applied.'
hw none "- Don't use \`any\` in TypeScript."
hw none "- Don't edit \`src/old/\` by hand."
hw none '- Run the tests with `make test`.'
hw none '- Never commit `.env`.'
hw none '- Never edit `CLAUDE.md` sections marked nsit.'
# A command forbidden in one place only is followed, not watched everywhere.
mkdir -p "$p3/packages/legacy"
hw none "- Don't run \`npm install\` in \`packages/legacy\`."
hw none "- Don't run \`npm install\` in packages/legacy."
hw none "- Never run \`npm install\` inside legacy: it has its own lockfile."
hw none "- In \`packages/legacy\`, never run \`npm install\`."
hw "bash:npm install" "- Don't run \`npm install\` in production."
hw "bash:make deploy" "- Don't run \`make deploy\` from a laptop."
hw none "- Don't run \`\$DEPLOY_CMD\` by hand."
cat > "$p3/CLAUDE.md" <<'EOF'
# Shop

- Never edit `vendor/` by hand. Why: it is synced from upstream.
- Don't run `make deploy` from a laptop.
- Leave `legacy/` alone until it is deleted.
EOF
printf '{"session_id":"h-1","source":"startup"}' | h3 SessionStart >/dev/null
check_eq "hand rules: two watched, the one with a condition not" "2" "$(grep -c '^hand-' "$st3/watch" 2>/dev/null)"
check_has "hand rules: the edit watch" "	CLAUDE.md	3	edit:vendor/**" "$(cat "$st3/watch" 2>/dev/null)"
check_has "hand rules: the command watch" "	CLAUDE.md	4	bash:make deploy" "$(cat "$st3/watch" 2>/dev/null)"
out=$(t3 Edit file_path "$p3/vendor/lib.js" old_string x new_string y | h3 PreToolUse --big)
check_has "hand rules: break 1 warns" "This is break 1 of 2" "$out"
check_has "hand rules: the warning quotes the line" 'Never edit `vendor/` by hand.' "$out"
hid=$(awk -F'\t' '$4 == "edit:vendor/**" { print $1 }' "$st3/watch")
check_eq "hand rules: counted by an id from the text" "1" "$(awk -F'\t' -v id="$hid" '$1 == id { print $2 }' "$st3/strikes" 2>/dev/null)"
# The line moves: same id, the count goes on.
printf '# Shop\n\nA small shop.\n\n- Never edit `vendor/` by hand. Why: it is synced from upstream.\n- Don'"'"'t run `make deploy` from a laptop.\n' > "$p3/CLAUDE.md"
printf '{"session_id":"h-1","source":"startup"}' | h3 SessionStart >/dev/null
check_has "hand rules: a moved line keeps its id" "$hid	CLAUDE.md	5	edit:vendor/**" "$(cat "$st3/watch" 2>/dev/null)"
out=$(t3 Edit file_path "$p3/vendor/lib.js" old_string x new_string y | h3 PreToolUse --big)
check_has "hand rules: break 2 warns" "This is break 2 of 2" "$out"
out=$(t3 Bash command "sed -i 's/x/y/' vendor/lib.js" | h3 PreToolUse)
check_has "hand rules: break 3 is denied" '"permissionDecision":"deny"' "$out"
json_escape "Update vendor/lib.js anyway"; printf '{"session_id":"h-1","prompt":"%s"}' "$REPLY" | h3 UserPromptSubmit >/dev/null
out=$(t3 Edit file_path "$p3/vendor/lib.js" old_string x new_string y | h3 PreToolUse --big)
check_has "hand rules: a go-ahead lets it through" "so this is allowed" "$out"
out=$(t3 Bash command "make deploy ENV=prod" | h3 PreToolUse)
check_has "hand rules: a command rule warns" "This is break 1 of 2" "$out"
out=$(t3 Edit file_path "$p3/legacy/a.ts" old_string x new_string y | h3 PreToolUse --big)
check_eq "hand rules: a rule with a condition is not counted" "" "$out"
out=$(t3 Edit file_path "$p3/src/checkout/cart.ts" old_string x new_string y | h3 PreToolUse --big)
check_eq "hand rules: other files are fine" "" "$out"
rm -rf "$p3"

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
