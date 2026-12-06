# json.sh: read hook JSON with bash builtins only (tier 1), and build JSON output.
# Sourced by bin/nsit. Works on bash 3.2 (macOS) and later. Starts no process.
#
# Tier 1 finds the FIRST "key":"value" string field anywhere in the payload. That is safe for
# a key name: inside a JSON string every quote is escaped (\"), so `"key":"` can only match real
# JSON structure, never text inside a value. It does not tell nested keys apart (e.g. a
# `command` key inside `tool_input` and one at the top level), so only read keys that occur once
# in a payload; tier 2 (json.awk) parses the whole structure when that isn't enough.
# Tier 1 decodes \" \\ \/ \n \t \r \b \f but leaves \uXXXX as it is.

NSIT_JSON=""

# json_read [big]: read all of stdin into NSIT_JSON.
# The builtin read starts no process but reads a pipe one byte at a time: about 0.5 ms for a
# small payload, about 215 ms for 220 KB in Git Bash. $(cat) costs one process (about 19 ms on
# Windows, about 1 ms elsewhere) whatever the size. So hooks whose payload can be large
# (Edit/Write content, tool output, the last assistant message) pass "big".
json_read() {
  if [ "${1:-}" = big ]; then
    NSIT_JSON=$(cat)
  else
    IFS= read -r -d '' NSIT_JSON || true
    NSIT_JSON=${NSIT_JSON%$'\n'}   # like $(cat): no trailing newline
  fi
}

# json_str KEY: set REPLY to the decoded value of the first string field named KEY.
# Returns 1 (and REPLY="") when there is none.
json_str() {
  local re="\"$1\"[[:space:]]*:[[:space:]]*\"(([^\"\\\\]|\\\\.)*)\""
  REPLY=""
  [[ $NSIT_JSON =~ $re ]] || return 1
  REPLY=${BASH_REMATCH[1]}
  json_unescape
  return 0
}

# json_bool KEY: succeed if the field KEY is true.
json_bool() {
  local re="\"$1\"[[:space:]]*:[[:space:]]*true"
  [[ $NSIT_JSON =~ $re ]]
}

# json_unescape: decode the JSON escapes in REPLY (except \uXXXX), in place.
json_unescape() {
  local s=$REPLY bs='\' q='"' sl='/' nl=$'\n' tab=$'\t' cr=$'\r' mark=$'\001'
  case $s in *"$bs"*) ;; *) return 0 ;; esac
  s=${s//"$bs$bs"/$mark}
  s=${s//"$bs$q"/$q}
  s=${s//"$bs$sl"/$sl}
  s=${s//"${bs}n"/$nl}
  s=${s//"${bs}t"/$tab}
  s=${s//"${bs}r"/$cr}
  s=${s//"${bs}b"/$'\b'}
  s=${s//"${bs}f"/$'\f'}
  s=${s//$mark/$bs}
  REPLY=$s
}

# json_escape TEXT: set REPLY to TEXT escaped for use inside a JSON string (no quotes added).
json_escape() {
  local s=$1 bs='\' q='"'
  s=${s//"$bs"/"$bs$bs"}
  s=${s//"$q"/"$bs$q"}
  s=${s//$'\n'/"${bs}n"}
  s=${s//$'\r'/"${bs}r"}
  s=${s//$'\t'/"${bs}t"}
  s=${s//[$'\001'-$'\010'$'\013'$'\014'$'\016'-$'\037']/}
  REPLY=$s
}

# json_context EVENT TEXT: print the hook output that gives Claude TEXT as additional context.
json_context() {
  json_escape "$2"
  printf '{"hookSpecificOutput":{"hookEventName":"%s","additionalContext":"%s"}}\n' "$1" "$REPLY"
}
