# hooks.sh: what each hook does. Sourced by bin/nsit after json.sh; on_<Event> runs for <Event>.
# Works on bash 3.2 (macOS) and later.
#
# Phase 1, capture:
#   SessionStart      primes Claude: who (the git user), today, where kept rules go, the format.
#   UserPromptSubmit  nudges when the prompt sounds like a lasting decision (a "cue").
#   PostToolUse       notes writes to instruction files, and checks the format of kept lines.
#   Stop              once per turn: a strong cue, and no instruction file written? Ask Claude to
#                     record it now, or to finish without comment.
#
# State lives in the project, in .claude/nsit/state/, which ignores itself in git. It holds only
# cue levels, flags and event names with session ids: never prompt text, output or file content.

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
event() { printf '%s %s\n' "$1" "${NSIT_SID:0:8}" >> "$NSIT_STATE/events" 2>/dev/null; }

# cue_check PROMPT: does the prompt sound like a lasting decision?
# Sets NSIT_CUE to strong, weak or none, and NSIT_CUE_WORDS to the words that matched.
# Strong cues can trigger the Stop backstop; weak ones only the nudge.
cue_check() {
  local p=" $1 " rq=$'\xe2\x80\x99' ap b='[^[:alnum:]_]' verbs strong weak excl i=0
  ap="('|$rq)"   # a straight or a curly apostrophe
  verbs="use|run|edit|change|touch|commit|push|call|add|write|modify|delete|remove|merge|import|throw|return|put|store|log|create|rename|move|install|upgrade|bump|deploy|ship|hardcode|skip|disable|enable|build|test|start|keep|leave|forget|check|ask|mock|rely|depend|mix|catch|print"
  strong="from now on|going forward|from here on|in (the )?future|(always|never) ($verbs)|don$ap?t ever|do not ever|remember (that|to|this)|keep in mind|we$ap?re using|we are using|we use|we (have |${ap}ve )?(moved|switched|migrated)|(moved|switched|migrated) (over )?(to|from)|stop using|leave [^ ]+ alone|hands off|the rule is|our convention"
  weak="(don$ap?t|do not) ($verbs)|instead of|no longer|anymore|next time|make sure|rather than|always|never|must|mustn$ap?t|prefer|preferred|convention|policy|avoid|only use|until|unless|important"
  excl="never[- ]say[- ]it[- ]twice|never mind|nevermind|don$ap?t worry|no worries|don$ap?t bother|don$ap?t know|do not know|don$ap?t understand|don$ap?t see|not sure"
  NSIT_CUE=none NSIT_CUE_WORDS=""
  shopt -s nocasematch
  # Drop phrases that sound like cues but aren't ("never mind").
  while [[ $p =~ $excl ]] && [ $i -lt 20 ]; do p=${p/"${BASH_REMATCH[0]}"/ }; i=$((i + 1)); done
  local re_strong="$b($strong)$b" re_weak="$b($weak)$b"
  if [[ $p =~ $re_strong ]]; then
    NSIT_CUE=strong NSIT_CUE_WORDS=${BASH_REMATCH[1]}
  elif [[ $p =~ $re_weak ]]; then
    NSIT_CUE=weak NSIT_CUE_WORDS=${BASH_REMATCH[1]}
  fi
  shopt -u nocasematch
  NSIT_CUE_WORDS=${NSIT_CUE_WORDS:0:40}
}

# is_instruction PATH: is this a file Claude Code loads as instructions?
is_instruction() {
  local r=1
  shopt -s nocasematch
  case /$1 in
    */.claude/nsit/state/*) ;;
    */CLAUDE.md|*/CLAUDE.local.md|*/AGENTS.md|*/.claude/rules/*.md|*/.claude/nsit/*.md) r=0 ;;
  esac
  shopt -u nocasematch
  return $r
}

# check_format FILE: are the kept lines (those with an nsit key comment) in the format?
# Returns 0 if they are; otherwise 1, with the message for Claude in REPLY.
check_format() {
  local f=$1 n=0 count=0 line miss bad="" rel
  local re_who='\(([^()]+), ([0-9]{4}-[0-9]{2}-[0-9]{2})\)' re_alone='^[[:space:]]*<!--'
  [ -f "$f" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    case $line in *"nsit id="*) ;; *) continue ;; esac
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
  [ $count -eq 0 ] && return 0
  rel=${f#"$NSIT_PROJECT"/}
  REPLY="never-say-it-twice: $count kept line(s) in $rel are not in the format:$bad
Each kept line is: - Rule. Why: reason. (Who, YYYY-MM-DD) <!-- nsit id=short-slug -->
Fix them with Edit."
  return 1
}

# cleanup_state: drop flags of old sessions, keep the event counts short. Session start only.
cleanup_state() {
  [ -d "$NSIT_STATE" ] || return 0
  find "$NSIT_STATE" -name '*.turn' -mtime +1 -exec rm -f {} + 2>/dev/null
  local f=$NSIT_STATE/events n
  [ -f "$f" ] || return 0
  n=$(wc -l < "$f" 2>/dev/null)
  n=${n//[^0-9]/}
  if [ "${n:-0}" -gt 2000 ]; then tail -n 1000 "$f" > "$f.tmp" 2>/dev/null && mv -f "$f.tmp" "$f"; fi
}

on_SessionStart() {
  local who day
  nsit_project
  who=$(git -C "$NSIT_PROJECT" config user.name 2>/dev/null)
  [ -n "$who" ] || who=${USER:-${USERNAME:-}}
  [ -n "$who" ] || who="the user"
  day=$(date +%Y-%m-%d)
  cleanup_state
  json_context SessionStart "never-say-it-twice is on in this project: what the team decides is kept in the project's instruction files, so nobody has to say it twice.

When the user says something that should still hold in a later session, record it in this same turn, before you finish, even if it was said in passing: a decision or convention, a correction to an existing instruction, a lesson from a failure, something that must never happen, or a rule that lasts until some event. Use the never-say-it-twice:remember skill. Don't record the task itself, what the instructions already say, or any secret (token, password, key, a URL with a password).

Line format: - Rule. Why: reason. ($who, $day) <!-- nsit id=short-slug -->
Who: $who (the git user). Today: $day.
Where: a rule about one folder goes in a CLAUDE.md in that folder (src/parser/CLAUDE.md); a rule for a file pattern across folders goes in .claude/rules/nsit-<topic>.md with paths: frontmatter (the user must approve writes under .claude/); anything else goes in the root CLAUDE.md. Put kept lines between <!-- nsit:begin --> and <!-- nsit:end -->. If it changes an existing instruction, edit that line in place instead of adding one.
After recording, tell the user in one short line what you kept and where. When nothing needs keeping, say nothing about it."
}

on_UserPromptSubmit() {
  json_str prompt || return 0
  case $REPLY in /*) return 0 ;; esac   # a slash command
  cue_check "$REPLY"
  nsit_project
  nsit_sid
  local turn=$NSIT_STATE/$NSIT_SID.turn
  if [ "$NSIT_CUE" = none ]; then
    [ -f "$turn" ] && printf 'none\n' > "$turn"
    return 0
  fi
  state_dir || return 0
  printf '%s\n' "$NSIT_CUE" > "$turn"
  event "cue-$NSIT_CUE"
  json_context UserPromptSubmit "never-say-it-twice: this message may state something that should still hold in later sessions (it says \"$NSIT_CUE_WORDS\"). If it does, record it in this turn with the never-say-it-twice:remember skill. If it is only a task, ignore this note and don't mention it."
}

on_PostToolUse() {
  json_str tool_name
  case $REPLY in Edit|Write|MultiEdit|NotebookEdit) ;; *) return 0 ;; esac
  json_str file_path || return 0
  local f=${REPLY//\\//}
  is_instruction "$f" || return 0
  nsit_project
  nsit_sid
  local turn=$NSIT_STATE/$NSIT_SID.turn
  [ -f "$turn" ] && printf 'wrote\n' >> "$turn"
  state_dir && event wrote
  check_format "$f" && return 0
  json_context PostToolUse "$REPLY"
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
