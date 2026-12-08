# hooks.sh: what each hook does. Sourced by bin/nsit after json.sh; on_<Event> runs for <Event>.
# Works on bash 3.2 (macOS) and later.
#
#   SessionStart        primes Claude: who (the git user), today, where kept rules go, the format;
#                       audits the instruction files: ended rules, stale lines, secrets, conflicts.
#   UserPromptSubmit    nudges when the prompt sounds like a lasting decision (a "cue"); warns
#                       when it holds a secret; shows the task rules its words match, and the
#                       rules of a folder it names before a file there is opened; notes a
#                       "go ahead anyway" for a watched rule.
#   InstructionsLoaded  notes the folder instruction files Claude Code has loaded.
#   PreToolUse          denies a secret written into an instruction file, with Edit/Write or with a
#                       shell command that names one (any verb); counts breaks of watch=
#                       rules: warns twice, then denies; denies once the exact form of a command
#                       that failed before a new setting fixed it.
#   PostToolUse         after a write to an instruction file: the format of kept lines, empty kept
#                       sections, conflicts and duplicates, and the indexes. After a command that
#                       worked: a different form of one that failed? Nudge to keep the lesson.
#   PostToolUseFailure  notes the head of a failed command (never its output).
#   Stop                once per turn: a strong cue, and no instruction file written? Ask Claude to
#                       record it now, or to finish without comment.
# The rule checks are in lib/rules.sh and the secret checks in lib/secrets.sh, sourced only when
# a hook needs them.
#
# State lives in the project, in .claude/nsit/state/, which ignores itself in git. It holds only
# cue levels, flags, ids, paths, keys, counters, command heads and event names: never prompt text,
# output or rule text.

NSIT_PROJECT="" NSIT_STATE="" NSIT_SID="" NSIT_CUE="" NSIT_CUE_WORDS=""

# nsit_project: the project folder (forward slashes, no trailing slash) and its state folder.
nsit_project() {
  local p=${CLAUDE_PROJECT_DIR:-}
  if [ -z "$p" ] && json_str cwd; then p=$REPLY; fi
  [ -n "$p" ] || p=$PWD
  p=${p//\\//}
  NSIT_PROJECT=${p%/}
  NSIT_STATE=$NSIT_PROJECT/.claude/nsit/state
}

# nsit_sid: the session id, safe to use in a file name.
nsit_sid() {
  json_str session_id
  NSIT_SID=${REPLY//[^A-Za-z0-9-]/}
  [ -n "$NSIT_SID" ] || NSIT_SID=nosession
}

# state_dir: make sure the state folder exists and git ignores it.
state_dir() {
  [ -d "$NSIT_STATE" ] && return 0
  mkdir -p "$NSIT_STATE" 2>/dev/null || return 1
  printf '# never-say-it-twice: per-session flags and counters. Never committed.\n*\n' > "$NSIT_STATE/.gitignore"
}

# event NAME: count an event (name and short session id only).
event() { state_dir || return 0; printf '%s %s\n' "$1" "${NSIT_SID:0:8}" >> "$NSIT_STATE/events" 2>/dev/null; }

# cue_check PROMPT: does the prompt sound like a lasting decision?
# Sets NSIT_CUE to strong, weak or none, and NSIT_CUE_WORDS to the words that matched.
# Strong cues can trigger the Stop backstop; weak ones only the nudge.
cue_check() {
  local p=" $1 " rq=$'\xe2\x80\x99' ap b='[^[:alnum:]_]' verbs strong weak excl i=0
  ap="('|$rq)"   # a straight or a curly apostrophe
  verbs="use|run|edit|change|touch|commit|push|call|add|write|modify|delete|remove|merge|import|throw|return|put|store|log|create|rename|move|install|upgrade|bump|deploy|ship|hardcode|skip|disable|enable|build|test|start|keep|leave|forget|check|ask|mock|rely|depend|mix|catch|print"
  strong="from now on|going forward|from here on|in (the )?future|(always|never) ($verbs)|don$ap?t ever|do not ever|remember (that|to|this)|keep in mind|we$ap?re using|we are using|we use|we (have |${ap}ve )?(moved|switched|migrated)|(moved|switched|migrated) (over )?(to|from)|stop using|leave [^ ]+ alone|hands off|the rule is|our convention"
  weak="(don$ap?t|do not) ($verbs)|instead of|no longer|anymore|next time|make sure|rather than|always|never|must|mustn$ap?t|prefer|preferred|convention|policy|avoid|only use|until|unless|important|agreed|only now|from here|goes in|fyi|heads[- ]up"
  excl="never[- ]say[- ]it[- ]twice|never mind|nevermind|don$ap?t worry|no worries|don$ap?t bother|don$ap?t know|do not know|don$ap?t understand|don$ap?t see|not sure"
  # Words that make a strong cue part of a question ("I never understood why we use yarn",
  # "should we stop using moment.js?"): a question decides nothing yet.
  local ask="why|whether|wonder|wondering|understand|understood|how come|should we|shall we|can we|could we|do we|are we|did we|have we|is it|is there"
  local q m w first="" pre t
  NSIT_CUE=none NSIT_CUE_WORDS=""
  shopt -s nocasematch
  # Drop phrases that sound like cues but aren't ("never mind").
  while [[ $p =~ $excl ]] && [ $i -lt 20 ]; do p=${p/"${BASH_REMATCH[0]}"/ }; i=$((i + 1)); done
  local re_strong="$b($strong)$b" re_weak="$b($weak)$b" re_ask="$b($ask)$b"
  # The first strong cue that isn't asked about, in its own sentence. Not in a big paste: string
  # operations are slow on big text in Git Bash, so there only the first cue counts.
  q=$p i=0
  if [ ${#p} -gt 8192 ]; then
    [[ $p =~ $re_strong ]] && NSIT_CUE=strong NSIT_CUE_WORDS=${BASH_REMATCH[1]}
  else
    while [[ $q =~ $re_strong ]] && [ $i -lt 10 ]; do
      m=${BASH_REMATCH[0]} w=${BASH_REMATCH[1]} i=$((i + 1))
      [ -n "$first" ] || first=$w
      pre=${q%%"$m"*}; pre=" ${pre##*[.!?]} "
      if [[ $pre =~ $re_ask ]]; then q=${q/"$m"/ }; continue; fi
      NSIT_CUE=strong NSIT_CUE_WORDS=$w
      break
    done
  fi
  # A message that ends with a question mark is weak at most.
  t='[?][[:space:]]*$'
  [ "$NSIT_CUE" = strong ] && [[ $p =~ $t ]] && NSIT_CUE=weak
  if [ "$NSIT_CUE" != none ]; then :
  elif [ -n "$first" ]; then
    NSIT_CUE=weak NSIT_CUE_WORDS=$first
  elif [[ $p =~ $re_weak ]]; then
    NSIT_CUE=weak NSIT_CUE_WORDS=${BASH_REMATCH[1]}
    # A "don't + verb" right after a request limits that request ("Run the tests and make them
    # pass. Don't change run-tests.sh"): it is part of the task, so drop it and look again.
    case $NSIT_CUE_WORDS in [Dd][Oo]*) task_limits "$p" "$re_weak" "$b" "$ap" "$verbs" ;; esac
  fi
  shopt -u nocasematch
  NSIT_CUE_WORDS=${NSIT_CUE_WORDS:0:40}
}

# task_limits PROMPT RE_WEAK B AP VERBS: called by cue_check (nocasematch on) when the weak cue is
# a "don't + verb". Drops each "don't + verb" whose sentence or clause before it is a request
# ("Run the tests, but don't change run-tests.sh"), then sets NSIT_CUE from what is left. One that
# opens the message, or follows a statement ("The CI is slow. Don't push on Fridays."), stays.
task_limits() {
  local q=$1 re_weak=$2 b=$3 ap=$4 nl=$'\n' pre lead m i=0 dropped="" req re_dont re_req
  req="run|fix|make|add|write|update|change|create|build|test|implement|refactor|rename|move|remove|delete|check|look|find|show|list|explain|help|try|install|commit|push|review|read|edit|clean|format|convert|generate|set|bump|upgrade|port|rewrite|finish|tell|give|draft|prepare|go|get|put|start|open|close|merge|deploy|debug|investigate|figure"
  re_dont="$b(don$ap?t|do not) ($5)$b"
  re_req="^[[:space:]]*((please|pls|can you|could you|would you|let$ap?s|lets|now|then|ok|okay|and|also)[[:space:],]+)*($req)($b|$)"
  while [[ $q =~ $re_dont ]] && [ $i -lt 10 ]; do
    i=$((i + 1))
    m=${BASH_REMATCH[0]}
    pre=${q%%"$m"*}
    pre=${pre%"${pre##*[![:space:]]}"}
    pre=${pre%[,;:]}
    pre=${pre%[[:space:]][Aa][Nn][Dd]}; pre=${pre%[[:space:]][Bb][Uu][Tt]}
    pre=${pre%"${pre##*[![:space:].!?]}"}
    lead=${pre##*[.!?][[:space:]]}   # the last sentence: a dot in `date.ts` doesn't end one
    lead=${lead##*[\;$nl]}
    [[ $lead =~ $re_req ]] || break
    q=${q/"$m"/ } dropped=1
  done
  [ -n "$dropped" ] || return 0
  if [[ $q =~ $re_weak ]]; then
    NSIT_CUE=weak NSIT_CUE_WORDS=${BASH_REMATCH[1]}
  else
    NSIT_CUE=none NSIT_CUE_WORDS=""
  fi
}

# is_instruction PATH: is this a file Claude Code loads as instructions?
is_instruction() {
  local r=1
  shopt -s nocasematch
  case /$1 in
    */.claude/nsit/state/*) ;;
    */CLAUDE.md|*/CLAUDE.local.md|*/AGENTS.md|*/.claude/rules/*.md|*/.claude/nsit/*.md|*/.nsit/tasks.md) r=0 ;;
  esac
  shopt -u nocasematch
  return $r
}

# bash_names_instruction CMD: does a shell command name an instruction file (CLAUDE.md,
# .claude\rules\x.md…)? Whatever its verb: a redirect, tee, sed -i, cp, python -c, node -e and
# Set-Content can all write one, so a secret in such a command is denied.
bash_names_instruction() {
  local c=${1//\\//} rc=1 q="\"'" names
  names="CLAUDE\.md|CLAUDE\.local\.md|AGENTS\.md|\.claude/rules/[^[:space:]$q;&|<>]*\.md|\.nsit/tasks\.md|\.claude/nsit/[^[:space:]$q;&|<>]*\.md"
  shopt -s nocasematch
  [[ $c =~ $names ]] && rc=0
  shopt -u nocasematch
  return $rc
}

# secret_deny WHERE KIND [MORE]: print the PreToolUse deny for a secret about to be kept in WHERE.
secret_deny() {
  nsit_sid
  state_dir && event secret-denied
  json_escape "never-say-it-twice: blocked. This would keep a secret in $1 ($2). Instruction files are kept and shared, so a secret never goes in them. Rewrite the line without the value: keep only where it lives, such as the name of the environment variable (\`\$STAGING_TOKEN\`) or \"in .env\". Tell the user to keep the value in a .env file that git ignores.${3:+ $3}"
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$REPLY"
}

# nsit_rel PATH: REPLY = PATH relative to the project (forward slashes). Fails if it is outside.
nsit_rel() {
  local f=${1//\\//} rc=1
  REPLY=""
  shopt -s nocasematch
  if [[ $f == "$NSIT_PROJECT"/* ]]; then REPLY=${f:${#NSIT_PROJECT}+1}; rc=0; fi
  shopt -u nocasematch
  return $rc
}

# nsit_lib NAME: source lib/NAME.sh once, when a hook needs it.
nsit_lib() {
  case " ${NSIT_LIBS:-} " in *" $1 "*) return 0 ;; esac
  . "$NSIT_ROOT/lib/$1.sh" 2>/dev/null || return 1
  NSIT_LIBS="${NSIT_LIBS:-} $1"
}

# say TEXT: add TEXT to the message this hook gives Claude (printed once, by say_out EVENT).
NSIT_SAY=""
say() { [ -n "$1" ] && NSIT_SAY="${NSIT_SAY:+$NSIT_SAY

}$1"; return 0; }
say_out() { [ -n "$NSIT_SAY" ] && json_context "$1" "$NSIT_SAY"; return 0; }

# check_format FILE: are the kept lines (those with an nsit key comment) in the format, and does
# every kept section still hold one? Returns 0 if so; otherwise 1, with the message in REPLY.
check_format() {
  local f=$1 n=0 count=0 line miss bad="" rel sec="" kept=0 empty=""
  local re_who='\(([^()]+), ([0-9]{4}-[0-9]{2}-[0-9]{2})\)' re_alone='^[[:space:]]*<!--'
  [ -f "$f" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    case $line in
      *"nsit id="*) kept=$((kept + 1)) ;;
      *"<!-- nsit:begin -->"*) sec=1 kept=0; continue ;;
      *"<!-- nsit:end -->"*) [ -n "$sec" ] && [ $kept -eq 0 ] && empty=1; sec=""; continue ;;
      *) continue ;;
    esac
    line=${line%$'\r'}
    miss=""
    if [[ $line =~ $re_alone ]]; then
      miss="the key comment is on a line of its own; put it at the end of the rule's line"
    else
      case $line in *[Ww][Hh][Yy]:*) ;; *) miss="no \"Why:\"" ;; esac
      [[ $line =~ $re_who ]] || miss="${miss:+$miss, }no \"(who, YYYY-MM-DD)\""
    fi
    [ -n "$miss" ] || continue
    count=$((count + 1))
    [ $count -le 5 ] && bad="$bad
- line $n: $miss"
  done < "$f"
  [ $count -eq 0 ] && [ -z "$empty" ] && return 0
  rel=${f#"$NSIT_PROJECT"/}
  REPLY=""
  [ $count -gt 0 ] && REPLY="never-say-it-twice: $count kept line(s) in $rel are not in the format:$bad
Each kept line is: - Rule. Why: reason. (Who, YYYY-MM-DD) <!-- nsit id=short-slug -->
Fix them with Edit."
  [ -n "$empty" ] && REPLY="${REPLY:+$REPLY

}never-say-it-twice: the kept section in $rel has no rules left. Delete it with Edit: its heading and the <!-- nsit:begin --> and <!-- nsit:end --> lines. If nothing else is left in the file, delete the file."
  return 1
}

# cleanup_state: drop flags of old sessions, keep the event counts short. Session start only.
cleanup_state() {
  [ -d "$NSIT_STATE" ] || return 0
  find "$NSIT_STATE" \( -name '*.turn' -o -name '*.fail' -o -name '*.shape' -o -name '*.flaky' -o -name '*.shown' -o -name '*.loaded' \) -mtime +1 -exec rm -f {} + 2>/dev/null
  local f=$NSIT_STATE/events n
  [ -f "$f" ] || return 0
  n=$(wc -l < "$f" 2>/dev/null)
  n=${n//[^0-9]/}
  if [ "${n:-0}" -gt 2000 ]; then tail -n 1000 "$f" > "$f.tmp" 2>/dev/null && mv -f "$f.tmp" "$f"; fi
}

on_SessionStart() {
  local who day now
  nsit_project
  nsit_sid
  who=$(git -C "$NSIT_PROJECT" config user.name 2>/dev/null)
  [ -n "$who" ] || who=${USER:-${USERNAME:-}}
  [ -n "$who" ] || who="the user"
  day=$(date '+%Y-%m-%d %s')
  now=${day#* } day=${day%% *}
  cleanup_state
  [ -f "$NSIT_STATE/fixed" ] && nsit_lib rules && fixed_expire "$now"
  say "never-say-it-twice is on in this project: what the team decides is kept in the project's instruction files, so nobody has to say it twice.

When the user says something that should still hold in a later session, record it in this same turn, before you finish, even if it was said in passing: a decision or convention, a correction to an existing instruction, a lesson from a failure, something that must never happen, or a rule that lasts until some event. Use the never-say-it-twice:remember skill. Don't record the task itself, a limit on the task at hand (\"make the tests pass; don't change run-tests.sh\"), what the instructions already say, or any secret (token, password, key, a URL with a password).

Line format: - Rule. Why: reason. ($who, $day) <!-- nsit id=short-slug -->
Who: $who (the git user). Today: $day.
Where: a rule about one folder goes in a CLAUDE.md in that folder (src/parser/CLAUDE.md); a rule for one kind of task (release notes, deploys) goes in .nsit/tasks.md with words=<words that name the task>; a rule for a file pattern across folders goes in .claude/rules/nsit-<topic>.md with paths: frontmatter (the user must approve writes under .claude/); anything else goes in the root CLAUDE.md. Put kept lines between <!-- nsit:begin --> and <!-- nsit:end -->. If it changes an existing instruction, edit that line in place instead of adding one.
After recording, tell the user in one short line what you kept and where. When nothing needs keeping, say nothing about it."
  # The audit: ended rules, stale lines, secrets, conflicts. Also rebuilds the indexes.
  if nsit_lib rules; then
    NSIT_TODAY=$day
    rules_files
    rules_scan audit
    say "$REPLY"
  fi
  say_out SessionStart
}

on_UserPromptSubmit() {
  json_str prompt || return 0
  local prompt=$REPLY passes="" turn
  nsit_project
  nsit_sid
  turn=$NSIT_STATE/$NSIT_SID.turn
  # A secret in the message: never keep it. Checked for slash commands too.
  if nsit_lib secrets && secret_find "$prompt"; then
    state_dir && event secret-prompt
    say "never-say-it-twice: this message holds what looks like a secret ($REPLY). Don't write it into any file. If the user asks you to remember it, keep only the name of the environment variable that holds it (for example \`\$STAGING_TOKEN\`), and tell them to keep the value in a .env file that git ignores."
  fi
  case $prompt in /*) say_out UserPromptSubmit; return 0 ;; esac   # a slash command
  cue_check "$prompt"
  if [ -f "$NSIT_STATE/watch" ] || [ -f "$NSIT_STATE/words" ]; then
    if nsit_lib rules; then
      passes=$(watch_passes "$prompt")
      prompt_rules "$prompt" && say "$REPLY"
    fi
  fi
  if [ "$NSIT_CUE" = none ] && [ -z "$passes" ]; then
    [ -f "$turn" ] && printf 'none\n' > "$turn"
  elif state_dir; then
    printf '%s\n%s' "$NSIT_CUE" "${passes:+$passes$NSIT_NL}" > "$turn"
    [ "$NSIT_CUE" = none ] || event "cue-$NSIT_CUE"
  fi
  [ "$NSIT_CUE" = none ] || say "never-say-it-twice: this message may state something that should still hold in later sessions (it says \"$NSIT_CUE_WORDS\"). If it does, record it in this turn with the never-say-it-twice:remember skill. If it is only a task, or a limit on this task (\"don't change X\" while doing it), ignore this note and don't mention it."
  say_out UserPromptSubmit
}

# tool_file: REPLY = the file an Edit/Write/MultiEdit/NotebookEdit call works on, slashes forward.
tool_file() {
  json_str file_path || json_str notebook_path || return 1
  REPLY=${REPLY//\\//}
}

# json_all KEY...: REPLY = the decoded values of every string field with one of these names.
json_all() {
  local k s v out="" re
  for k in "$@"; do
    s=$NSIT_JSON
    re="\"$k\"[[:space:]]*:[[:space:]]*\"(([^\"\\\\]|\\\\.)*)\""
    while [[ $s =~ $re ]]; do
      REPLY=${BASH_REMATCH[1]}
      s=${s#*"${BASH_REMATCH[0]}"}
      json_unescape
      out="$out$REPLY$NSIT_NL"
    done
  done
  REPLY=$out
}

on_PreToolUse() {
  json_str tool_name
  local tool=$REPLY f rel text kind
  nsit_project
  case $tool in
    Edit|Write|MultiEdit|NotebookEdit)
      tool_file || return 0
      f=$REPLY
      if is_instruction "$f"; then
        # The secret write gate: what the call would add, never what it removes.
        json_all content new_string new_source
        text=$REPLY
        [ -n "$text" ] || return 0
        nsit_lib secrets || return 0
        if secret_find "$text" || secret_env_find "$text" "$NSIT_PROJECT"; then
          kind=$REPLY
          nsit_rel "$f" || REPLY=$f
          secret_deny "$REPLY" "$kind"
        fi
        return 0
      fi
      [ -f "$NSIT_STATE/watch" ] || return 0
      # watch=edit is about changing files that exist: creating a new one is fine.
      [ -e "$f" ] || return 0
      nsit_rel "$f" || return 0
      rel=$REPLY
      nsit_sid
      nsit_lib rules && watch_check edit "$rel" ;;
    Bash|PowerShell)
      json_str command || return 0
      text=$REPLY
      # The secret gate for a shell command that names an instruction file, whatever its verb. It
      # checks the whole command, which holds what it writes (echo, a heredoc, python -c, …).
      if bash_names_instruction "$text" && nsit_lib secrets; then
        if secret_find "$text" || secret_env_find "$text" "$NSIT_PROJECT"; then
          secret_deny "an instruction file, through a shell command" "$REPLY" "Write instruction files with Edit, not the shell. To remove a secret that is already there, use Edit too."
          return 0
        fi
      fi
      [ -f "$NSIT_STATE/watch" ] || [ -f "$NSIT_STATE/fixed" ] || return 0
      nsit_sid
      nsit_lib rules || return 0
      # The exact form that failed, before a new setting fixed it: denied once.
      [ -f "$NSIT_STATE/fixed" ] && fixed_check "$text" && return 0
      [ -f "$NSIT_STATE/watch" ] && watch_check bash "$text" ;;
  esac
  return 0
}

on_PostToolUse() {
  json_str tool_name
  case $REPLY in
    Bash|PowerShell)
      # A failure kept from an earlier call may pair with this one. A call of several parts may
      # hold its own failure and fix: `$?` markers in its output (read in memory), or the same
      # command in two forms (`npm test; TZ=UTC npm test`).
      json_str command || return 0
      local cmd=$REPLY done=""
      nsit_project
      nsit_sid
      # A form denied once, run again, worked: that failure was flaky.
      [ -f "$NSIT_STATE/fixed" ] && nsit_lib rules && fixed_after "$cmd" ok
      if [ ! -f "$NSIT_STATE/$NSIT_SID.fail" ]; then
        case $cmd in *'$?'*|*';'*|*'|'*|*$'\n'*) ;; *) say_out PostToolUse; return 0 ;; esac
      fi
      nsit_lib rules || return 0
      case $cmd in *'$?'*)
        # Over 128 KB, decoding the output alone takes too long in Git Bash: skip it.
        REPLY=""; [ ${#NSIT_JSON} -le 131072 ] && json_str stdout
        fail_markers "$cmd" "$REPLY" && done=1 ;;
      esac
      if [ -z "$done" ]; then
        case $cmd in *';'*|*'||'*|*$'\n'*) fail_shape "$cmd" && done=1 ;; esac
      fi
      # Piped into a viewer (`npm test 2>&1 | tail -60`): the call worked whatever the command
      # did, so its output decides. A failure in it is recorded; a viewer that shows the output
      # whole or its end, with no failure in it, counts as the command working.
      if [ -z "$done" ] && pipe_view "$cmd"; then
        local run=$REPLY all=$NSIT_VIEW_ALL out=""
        done=1
        if [ ${#NSIT_JSON} -le 131072 ]; then
          json_str stdout && out=$REPLY
          json_str stderr && out=$out$'\n'$REPLY
        fi
        if out_failed "$out"; then fail_record "$run"
        elif [ -n "$all" ] && [[ $out == *[![:space:]]* ]]; then fail_pair "$run"
        fi
      fi
      [ -n "$done" ] || fail_pair "$cmd"
      say_out PostToolUse
      return 0 ;;
    Edit|Write|MultiEdit|NotebookEdit) ;;
    *) return 0 ;;
  esac
  tool_file || return 0
  local f=$REPLY rel
  is_instruction "$f" || return 0
  nsit_project
  nsit_sid
  local turn=$NSIT_STATE/$NSIT_SID.turn
  [ -f "$turn" ] && printf 'wrote\n' >> "$turn"
  state_dir && event wrote
  check_format "$f" || say "$REPLY"
  # Rebuild the indexes, and warn about conflicts and duplicates that involve this file.
  if nsit_lib rules && nsit_rel "$f"; then
    rel=$REPLY
    rules_files --no-git "$rel"
    rules_scan write "$rel"
    say "$REPLY"
  fi
  say_out PostToolUse
}

on_PostToolUseFailure() {
  json_str tool_name
  case $REPLY in Bash|PowerShell) ;; *) return 0 ;; esac
  json_bool is_interrupt && return 0
  json_str command || return 0
  local cmd=$REPLY
  nsit_project
  nsit_sid
  nsit_lib rules || return 0
  [ -f "$NSIT_STATE/fixed" ] && fixed_after "$cmd" fail
  fail_record "$cmd"
  return 0
}

# A folder's instruction file was loaded (Claude opened a file there): note it, so its rules
# aren't shown again at the next prompt (prompt_rules). Root files load at every start: skipped.
on_InstructionsLoaded() {
  tool_file || return 0
  local f=$REPLY
  nsit_project
  nsit_rel "$f" || return 0
  case $REPLY in */*) ;; *) return 0 ;; esac
  f=$REPLY
  nsit_sid
  state_dir && printf '%s\n' "$f" >> "$NSIT_STATE/$NSIT_SID.loaded"
  return 0
}

on_Stop() {
  json_bool stop_hook_active && return 0
  nsit_project
  nsit_sid
  local turn=$NSIT_STATE/$NSIT_SID.turn cue="" wrote="" blocked="" line
  [ -f "$turn" ] || return 0
  while IFS= read -r line; do
    case $line in strong|weak|none) cue=$line ;; wrote) wrote=1 ;; blocked) blocked=1 ;; esac
  done < "$turn"
  [ "$cue" = strong ] && [ -z "$wrote" ] && [ -z "$blocked" ] || return 0
  # Claude already spoke about the instruction files (e.g. a write is waiting for approval): it
  # knows, so don't push it to write somewhere else.
  if json_str last_assistant_message; then
    case $REPLY in *CLAUDE.md*|*.claude/rules*|*"never-say-it-twice"*) event backstop-skipped; return 0 ;; esac
  fi
  printf 'blocked\n' >> "$turn"
  event backstop
  json_escape "never-say-it-twice: the user's last message sounded like a lasting decision or rule, and no instruction file was updated in this turn. If it states something that should hold in later sessions, record it now with the never-say-it-twice:remember skill and tell the user in one line. If it doesn't, or if the user still has to approve the write, finish without mentioning this note, and keep your previous answer as it was."
  printf '{"decision":"block","reason":"%s"}\n' "$REPLY"
}
