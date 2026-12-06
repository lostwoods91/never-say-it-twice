#!/usr/bin/env bash
# tests/time-hooks.sh [project-dir]: how long the hook machinery takes on this machine.
# Prints milliseconds per call. With a project folder, also times `git ls-files` there
# (what the SessionStart audit will use), e.g. on a large Unreal Engine project.
# Works on bash 3.2+; writes only to a temp folder that it deletes.

here=$(cd "$(dirname "$0")" && pwd)
sol=${here%/*}/solution
fx=$here/fixtures/hooks
# shellcheck source=../solution/lib/json.sh
. "$sol/lib/json.sh"
tmp=$(mktemp -d 2>/dev/null || mktemp -d -t nsit)
trap 'rm -rf "$tmp"' EXIT

# A large Write payload (about 200 KB of content with quotes, backslashes and tabs).
content=""
i=0
while [ $i -lt 3000 ]; do
  content="$content"$'line '"$i"$': "quoted" text, a back\\slash, C:\\temp\\file'"$i"$'\tand a tab\n'
  i=$((i + 1))
done
json_escape "$content"
printf '{"session_id":"x","cwd":"/home/dev/proj","hook_event_name":"PreToolUse","tool_name":"Write","tool_input":{"file_path":"/home/dev/proj/big.txt","content":"%s"},"tool_use_id":"t"}\n' "$REPLY" > "$tmp/large.json"
small=$fx/pre-bash.json
large=$tmp/large.json

TIMEFORMAT=%3R
# ms N FUNCTION: milliseconds per call of FUNCTION, averaged over N calls.
ms() {
  local n=$1 f=$2 t i
  t=$( { time for ((i = 0; i < n; i++)); do $f >/dev/null 2>&1; done; } 2>&1 )
  awk -v t="$t" -v n="$n" 'BEGIN { printf "%8.1f ms", t * 1000 / n }'
}
row() { printf '%-58s %s\n' "$1" "$(ms "$2" "$3")"; }

bare_bash()      { bash -c :; }
hook_small()     { bash "$sol/bin/nsit" hook PreToolUse < "$small"; }
hook_large()     { bash "$sol/bin/nsit" hook PreToolUse < "$large"; }
read_small()     { json_read < "$small"; }
read_large()     { json_read < "$large"; }
cat_small()      { NSIT_JSON=$(cat "$small"); }
cat_large()      { NSIT_JSON=$(cat "$large"); }
t1_found_large() { json_str file_path; }
t1_absent_large(){ json_str command; }
awk_want_large() { LC_ALL=C awk -v want=tool_input.content -f "$sol/lib/json.awk" < "$large"; }
awk_flat_large() { LC_ALL=C awk -v maxlen=200 -f "$sol/lib/json.awk" < "$large"; }
awk_flat_small() { LC_ALL=C awk -f "$sol/lib/json.awk" < "$small"; }

printf 'Payloads: small %s bytes, large %s bytes\n\n' "$(wc -c < "$small" | tr -d ' ')" "$(wc -c < "$large" | tr -d ' ')"
echo "Process starts (what Claude Code pays per hook call)"
row "bash -c : (bare bash start)" 20 bare_bash
row "nsit hook PreToolUse, small payload (whole hook)" 20 hook_small
row "nsit hook PreToolUse, large payload (whole hook)" 10 hook_large
echo
echo "Inside one bash process"
row "read stdin with builtin read, small" 50 read_small
row "read stdin with builtin read, large" 5 read_large
row "read stdin with \$(cat), small" 20 cat_small
row "read stdin with \$(cat), large" 5 cat_large
NSIT_JSON=$(cat "$large")
row "tier 1 json_str file_path on large (found near start)" 50 t1_found_large
row "tier 1 json_str command on large (absent: full scan)" 5 t1_absent_large
echo
echo "Tier 2 (one awk process each)"
row "awk flat, small payload" 10 awk_flat_small
row "awk want tool_input.content, large payload" 5 awk_want_large
row "awk flat maxlen=200, large payload" 5 awk_flat_large

if [ -n "${1:-}" ] && [ -d "$1" ]; then
  echo
  echo "Project: git ls-files"
  git_count() { git -C "$1" ls-files | wc -l; }
  t=$( { time git -C "$1" ls-files > "$tmp/files.txt"; } 2>&1 )
  printf '%-58s %8.0f ms  (%s files)\n' "git ls-files, once" "$(awk -v t="$t" 'BEGIN{print t*1000}')" "$(wc -l < "$tmp/files.txt" | tr -d ' ')"
fi
