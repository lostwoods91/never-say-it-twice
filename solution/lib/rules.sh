# rules.sh: kept rules, their keys, and the checks built on them. Sourced on demand by
# lib/hooks.sh, after json.sh. Works on bash 3.2 (macOS) and later. Bash builtins, plus git at
# session start only.
#
#   rules_files     the instruction files of the project (git ls-files, never a folder walk)
#   rules_scan      reads them once: keys of kept lines, ended rules (until=), stale paths and
#                   commands, secrets, contradictions and duplicates; writes the small indexes
#   watch_*         S6: count breaks of watch= rules, warn twice, then deny
#   fail_* / pair   S4: a failed command, then a different form of it that works
#   prompt_rules    S3: rules in .nsit/tasks.md whose words= match the prompt, and folder rules
#                   for a folder the prompt names
#
# State files (in .claude/nsit/state/, ignored by git) hold only ids, paths, keys, counters and
# command heads: never rule text, prompt text or output.
#   files   instruction files seen      watch   id<TAB>file<TAB>line<TAB>watch key
#   words   id<TAB>file<TAB>line<TAB>words      ended   ids of rules whose until= has passed
#   strikes id<TAB>count                <sid>.fail  command head<TAB>hash of the failed form
#   merged  id<TAB>where the branch stood when the rule was kept (merged_rec)
#   <sid>.shown  ids of folder rules shown  <sid>.loaded  folder instruction files loaded

NSIT_FILES=""
K_ID="" K_WATCH="" K_UNTIL="" K_WORDS=""
NSIT_NL=$'\n' NSIT_TAB=$'\t'

# rule_keys LINE: read the key comment of a kept line into K_ID, K_WATCH, K_UNTIL, K_WORDS.
# Succeeds if the line has one with an id. Values may be quoted: watch="bash:git push --force".
rule_keys() {
  local l=$1 kv k v re='<!--[[:space:]]*nsit[[:space:]]+([^>]*)-->'
  local re_kv='^[[:space:]]*([A-Za-z]+)=("([^"]*)"|([^[:space:]"]*))(.*)$'
  K_ID="" K_WATCH="" K_UNTIL="" K_WORDS=""
  [[ $l =~ $re ]] || return 1
  kv=${BASH_REMATCH[1]}
  while [[ $kv =~ $re_kv ]]; do
    k=${BASH_REMATCH[1]} v=${BASH_REMATCH[3]}${BASH_REMATCH[4]} kv=${BASH_REMATCH[5]}
    case $k in id) K_ID=$v ;; watch) K_WATCH=$v ;; until) K_UNTIL=$v ;; words) K_WORDS=$v ;; esac
  done
  [ -n "$K_ID" ]
}

# rule_text LINE: REPLY = the visible rule, without the list dash and the key comment.
rule_text() {
  local l=${1%%<!--*}
  l=${l#"${l%%[![:space:]]*}"}
  l=${l#[-*] }
  l=${l%"${l##*[![:space:]]}"}
  REPLY=$l
}

# line_at FILE N: REPLY = line N of FILE.
line_at() {
  local n=0 line
  REPLY=""
  [ -f "$1" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    [ $n -eq "$2" ] && { REPLY=${line%$'\r'}; return 0; }
  done < "$1"
  return 1
}

# rule_at FILE N: REPLY = the visible rule on line N of FILE (relative to the project).
rule_at() { line_at "$NSIT_PROJECT/$1" "$2" && rule_text "$REPLY"; }

_rf_add() {
  local f=${1#./}
  case $f in '"'*|'') return 0 ;; esac   # git quotes unusual names: skip them
  case $NSIT_FILES in *"$NSIT_NL$f$NSIT_NL"*) return 0 ;; esac
  [ -f "$NSIT_PROJECT/$f" ] || return 0
  NSIT_FILES="$NSIT_FILES$f$NSIT_NL"
}

# rules_files [EXTRA]: NSIT_FILES = the instruction files, relative, one per line (starts with a
# newline). Folder CLAUDE.md files come from git ls-files and from the files seen before.
rules_files() {
  local P=$NSIT_PROJECT f out line
  NSIT_FILES=$NSIT_NL
  for f in CLAUDE.md CLAUDE.local.md AGENTS.md .nsit/tasks.md; do _rf_add "$f"; done
  for f in "$P"/.claude/rules/*.md "$P"/.claude/rules/*/*.md; do [ -f "$f" ] && _rf_add "${f#"$P"/}"; done
  if [ -e "$P/.git" ] && [ "${1:-}" != --no-git ]; then
    out=$(git -C "$P" ls-files -- ':(glob)**/CLAUDE.md' ':(glob)**/CLAUDE.local.md' 2>/dev/null)
    while [ -n "$out" ]; do
      line=${out%%"$NSIT_NL"*}
      _rf_add "$line"
      case $out in *"$NSIT_NL"*) out=${out#*"$NSIT_NL"} ;; *) out="" ;; esac
    done
  fi
  if [ -f "$NSIT_STATE/files" ]; then
    while IFS= read -r line; do _rf_add "$line"; done < "$NSIT_STATE/files"
  fi
  [ -n "${2:-}" ] && _rf_add "$2"
  return 0
}

# merged_rec ID [VALUE]: read (into REPLY; fails if none) or set what state/merged knows about the
# until=merged rule ID:
#   <sha>     the branch tip was already in HEAD when the rule was kept (a new branch with no
#             commits of its own): the rule ends only once the branch has moved and is merged
#   -         the branch tip was not in HEAD: the rule ends once it is
#   @<epoch>  when Claude kept the rule; the branch didn't exist yet
merged_rec() {
  local f=$NSIT_STATE/merged l out=""
  REPLY=""
  if [ $# -eq 1 ]; then
    [ -f "$f" ] || return 1
    while IFS= read -r l; do
      case $l in "$1$NSIT_TAB"*) REPLY=${l#*"$NSIT_TAB"}; return 0 ;; esac
    done < "$f"
    return 1
  fi
  state_dir || return 0
  if [ -f "$f" ]; then
    while IFS= read -r l; do
      [ -n "$l" ] || continue
      case $l in "$1$NSIT_TAB"*) continue ;; esac
      out="$out$l$NSIT_NL"
    done < "$f"
  fi
  printf '%s%s\t%s\n' "$out" "$1" "$2" > "$f"
}

# merged_tip BRANCH: REPLY = the commit at the tip of the branch, local or origin's. Fails if gone.
merged_tip() {
  REPLY=$(git -C "$NSIT_PROJECT" rev-parse -q --verify "refs/heads/$1^{commit}" 2>/dev/null) ||
    REPLY=$(git -C "$NSIT_PROJECT" rev-parse -q --verify "refs/remotes/origin/$1^{commit}" 2>/dev/null) ||
    REPLY=""
  [ -n "$REPLY" ]
}

# merged_kept ID BRANCH (after Claude wrote the rule): note where the branch stands now.
merged_kept() {
  local tip
  merged_rec "$1" && return 0
  if merged_tip "$2"; then
    tip=$REPLY
    if git -C "$NSIT_PROJECT" merge-base --is-ancestor "$tip" HEAD 2>/dev/null; then
      merged_rec "$1" "$tip"
    else
      merged_rec "$1" -
    fi
  else
    merged_rec "$1" "@$(date +%s)"
  fi
}

# merged_fresh BRANCH TIP KEPT DAY: the tip is in HEAD, and nothing says whether it got there
# before the rule was kept or after. Succeed if it was before: a branch made from HEAD that has
# no commits of its own yet (its reflog holds only its creation), or a tip older than the rule
# (KEPT, an epoch, else DAY, the date on the line).
merged_fresh() {
  local b=$1 log ct d
  log=$(git -C "$NSIT_PROJECT" reflog show -n 2 --format=%gs "refs/heads/$b" -- 2>/dev/null)
  case $log in
    *"$NSIT_NL"*) return 1 ;;   # commits, a pull, a reset: the branch had work of its own
    "branch: Created from "*)
      case ${log#branch: Created from } in */"$b"|"$b") ;; *) return 0 ;; esac ;;
  esac
  read -r ct d <<< "$(git -C "$NSIT_PROJECT" log -1 --format='%ct %cd' --date=short "$2" 2>/dev/null)"
  if [ -n "$3" ]; then [ "${ct:-0}" -le "$3" ]
  elif [ -n "$4" ]; then ! [[ ${d:-0} > $4 ]]
  fi
}

# merged_found BRANCH DAY: the branch is gone. Is there a merge commit in HEAD, since DAY, that
# names it? ("Merge branch 'x'", "Merge pull request #12 from me/x", "Merged in x".)
merged_found() {
  local b=$1 s out
  out=$(git -C "$NSIT_PROJECT" log --merges -n 500 --format=%s ${2:+"--since=$2 00:00:00"} HEAD 2>/dev/null)
  while IFS= read -r s; do
    case $s in
      "Merge branch '$b'"*|"Merge remote-tracking branch '"*"/$b'"*|*" from "*"/$b"|*" from "*"/$b "*|"Merged in $b "*|"Merged in $b") return 0 ;;
    esac
  done <<< "$out"
  return 1
}

# until_ended UNTIL [ID] [DAY]: succeed if the rule has ended; REPLY says why. DAY is the date on
# the kept line.
until_ended() {
  local kind=${1%%:*} arg=${1#*:} id=${2:-} day=${3:-} cur tip rec="" kept=""
  REPLY=""
  case $kind in
    merged)
      arg=${arg//[^A-Za-z0-9._\/-]/}
      [ -n "$arg" ] && [ -e "$NSIT_PROJECT/.git" ] || return 1
      cur=$(git -C "$NSIT_PROJECT" symbolic-ref --short -q HEAD 2>/dev/null)
      [ "$cur" = "$arg" ] && return 1
      [ -n "$id" ] && merged_rec "$id" && rec=$REPLY
      if ! merged_tip "$arg"; then
        merged_found "$arg" "$day" || return 1   # deleted after its merge, or never made
      else
        tip=$REPLY
        if ! git -C "$NSIT_PROJECT" merge-base --is-ancestor "$tip" HEAD 2>/dev/null; then
          case $rec in ''|@*) [ -n "$id" ] && merged_rec "$id" - ;; esac
          return 1
        fi
        case $rec in
          -) ;;
          @*|'')
            kept=${rec#@}
            if merged_fresh "$arg" "$tip" "$kept" "$day"; then
              [ -n "$id" ] && merged_rec "$id" "$tip"
              return 1
            fi ;;
          *) [ "$rec" = "$tip" ] && return 1 ;;   # still where it was when the rule was kept
        esac
      fi
      REPLY="the $arg branch is merged" ;;
    gone)
      [ -n "$arg" ] && [ ! -e "$NSIT_PROJECT/$arg" ] || return 1
      REPLY="$arg is gone" ;;
    date)
      [[ $arg =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && [[ ${NSIT_TODAY:-0000-00-00} > $arg ]] || return 1
      REPLY="$arg has passed" ;;
    *) return 1 ;;
  esac
  return 0
}

# _scan_add LIST TEXT: append "- TEXT" to the list variable named LIST, at most 8 lines.
_scan_add() {
  local cur=${!1}
  case $cur in *"$NSIT_NL"*"$NSIT_NL"*"$NSIT_NL"*"$NSIT_NL"*"$NSIT_NL"*"$NSIT_NL"*"$NSIT_NL"*"$NSIT_NL"*) return 0 ;; esac
  printf -v "$1" '%s- %s\n' "$cur" "$2"
}

# _scan_find FILE...: the first of these files that exists, in REPLY.
_scan_find() {
  local f
  for f in "$@"; do [ -f "$f" ] && { REPLY=$f; return 0; }; done
  REPLY=""
  return 1
}

# make_has MAKEFILE TARGET: does the Makefile have this target? Also succeeds when unsure: a pattern
# rule that matches it (build-%), targets built from a variable, an included Makefile.
make_has() {
  local line ts w g
  local -a ws
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%$'\r'}
    case $line in
      $'\t'*|'#'*|'') continue ;;
      include[[:space:]]*|-include[[:space:]]*|sinclude[[:space:]]*) return 0 ;;
      *:*) ;;
      *) continue ;;
    esac
    ts=${line%%:*}
    case ${line#*:} in =*) continue ;; esac   # VAR := x
    case $ts in *=*) continue ;; *'$'*) return 0 ;; esac
    [ "$ts" = .PHONY ] && ts=${line#*:}
    set -f; read -r -a ws <<< "$ts"; set +f
    for w in "${ws[@]}"; do
      [ "$w" = "$2" ] && return 0
      case $w in *%*)
        g=${w//\%/*}
        # shellcheck disable=SC2053
        [[ $2 == $g ]] && return 0 ;;
      esac
    done
  done < "$1"
  return 1
}

# _scan_span SPAN: check one `backticked` span of line $n of file $f (in the folder $dir) for a
# command or a path that the project no longer has. Uses rules_scan's variables.
_scan_span() {
  local s=$1 c t mk pj body re seg w sub="" i=0
  local -a ws
  case $s in make|make[[:space:]]*)
    # make [options] [VAR=x] [targets]. When unsure (-f, a directory with no Makefile), say nothing.
    set -f; read -r -a ws <<< "$s"; set +f
    t=""
    while [ $((i += 1)) -lt ${#ws[@]} ]; do
      w=${ws[i]}
      case $w in
        '&&'|'||'|';'|'|'|'>'*|'2>'*) break ;;
        -C) i=$((i + 1)); sub=${ws[i]:-} ;;
        -C?*) sub=${w#-C} ;;
        --directory=*) sub=${w#*=} ;;
        -f*|--file*|--makefile*) return 0 ;;
        -I|-o|-W|--include-dir|--old-file|--what-if) i=$((i + 1)) ;;
        -*|*=*|*[!A-Za-z0-9_.%/-]*) ;;
        *[!0-9]*) [ -n "$t" ] || t=$w ;;   # the first target (not -j's number)
      esac
    done
    sub=${sub%/}
    if [ -n "$sub" ]; then
      _scan_find "$P/$dir/$sub/Makefile" "$P/$dir/$sub/makefile" "$P/$dir/$sub/GNUmakefile" "$P/$sub/Makefile" "$P/$sub/makefile" "$P/$sub/GNUmakefile" || return 0
    elif ! _scan_find "$P/$dir/Makefile" "$P/$dir/makefile" "$P/$dir/GNUmakefile" "$P/Makefile" "$P/makefile" "$P/GNUmakefile"; then
      _scan_add stale "$f:$n: \`$s\`, but there is no Makefile"
      return 0
    fi
    [ -n "$t" ] || return 0
    make_has "$REPLY" "$t" || _scan_add stale "$f:$n: \`$s\`, but the Makefile has no $t target"
    return 0 ;;
  esac
  re='^(npm|pnpm|yarn|bun)[[:space:]]+(run[[:space:]]+([A-Za-z0-9:_.-]+)|(test|start)([[:space:]]|$))'
  if [[ $s =~ $re ]]; then
    t=${BASH_REMATCH[3]}${BASH_REMATCH[4]}
    # Run in another package (-w, --workspace, --prefix, --filter, --cwd, -C): its package.json,
    # if the span names one by path; else say nothing.
    re='[[:space:]](-w|--workspace|--prefix|--filter|-F|--cwd|-C|--dir)([[:space:]]+|=)([^[:space:]]+)'
    if [[ $s =~ $re ]]; then
      sub=${BASH_REMATCH[3]}; sub=${sub%/}
      _scan_find "$P/$dir/$sub/package.json" "$P/$sub/package.json" || return 0
    else
      case $s in *[[:space:]]-ws*|*--workspaces*|*--recursive*|*[[:space:]]-r[[:space:]]*|*[[:space:]]-r) return 0 ;; esac
      _scan_find "$P/$dir/package.json" "$P/package.json" || { _scan_add stale "$f:$n: \`$s\`, but there is no package.json"; return 0; }
    fi
    pj=$REPLY
    body=""
    IFS= read -r -d '' body < "$pj"
    t=${t//./\\.}
    re="\"$t\"[[:space:]]*:"
    pj=${pj#"$P/"}; pj=${pj#/}
    [[ $body =~ $re ]] || _scan_add stale "$f:$n: \`$s\`, but $pj has no \"${t//\\/}\" script"
    return 0
  fi
  # A path: has a slash, no spaces, no glob or shell characters, not a URL or an absolute path.
  case $s in
    *[[:space:]]*|*[\*\?\<\>\$\{\}\(\)\|\;\&\=\@\"\'\`]*|*://*|/*|~*|-*) return 0 ;;
    */*) ;;
    *) return 0 ;;
  esac
  c=${s#./}
  c=${c%%:[0-9]*}
  c=${c%[.,]}
  [ -e "$P/$c" ] && return 0
  [ -n "$dir" ] && [ -e "$P/$dir/$c" ] && return 0
  seg=${c%%/*}
  [ -n "$seg" ] || return 0
  if [ -e "$P/$seg" ] || { [ -n "$dir" ] && [ -e "$P/$dir/$seg" ]; }; then
    _scan_add stale "$f:$n: \`$c\` doesn't exist"
  fi
  return 0
}

# _scan_pm SPAN BEFORE: note the package manager of an install command that the line tells to use
# (not one it tells to avoid: "don't use `yarn install`").
_scan_pm() {
  local s=$1 b=${2##*[.;]} re='^(npm|yarn|pnpm|bun)([[:space:]]+(install|i|ci|add)([[:space:]]|$)|$)'
  local neg='(^|[^[:alnum:]])(don.?t|do not|never|not|no longer|instead of|rather than|avoid|stop using|without)([^[:alnum:]]|$)'
  [[ $s =~ $re ]] || return 0
  local m=${BASH_REMATCH[1]}
  shopt -s nocasematch
  if [[ $b =~ $neg ]]; then shopt -u nocasematch; return 0; fi
  shopt -u nocasematch
  case $pms in *"$m$NSIT_TAB"*) ;; *) pms="$pms$m$NSIT_TAB$f:$n$NSIT_NL" ;; esac
}

# rules_scan MODE [WRITTEN]: read every instruction file in NSIT_FILES once.
#   MODE audit (session start): ended rules, stale lines, secrets, contradictions, duplicates.
#   MODE write (after Claude wrote WRITTEN): only contradictions and duplicates that involve it.
# Writes the indexes (watch, words, ended, files). REPLY = the message for Claude, or "".
rules_scan() {
  local mode=$1 wf=${2:-} P=$NSIT_PROJECT f n line rest fence dir t loc e tl
  local ids=$NSIT_NL texts="" watch="" words="" ended=$NSIT_NL
  local stale="" secrets="" endl="" conflicts="" pms="" span before re_bt='`([^`]+)`'
  if [ "$mode" = write ] && [ -f "$NSIT_STATE/ended" ]; then
    while IFS= read -r line; do [ -n "$line" ] && ended="$ended$line$NSIT_NL"; done < "$NSIT_STATE/ended"
  fi
  [ "$mode" = audit ] && . "$NSIT_ROOT/lib/secrets.sh" 2>/dev/null
  rest=$NSIT_FILES
  while [ -n "$rest" ]; do
    f=${rest%%"$NSIT_NL"*}
    case $rest in *"$NSIT_NL"*) rest=${rest#*"$NSIT_NL"} ;; *) rest="" ;; esac
    [ -n "$f" ] && [ -f "$P/$f" ] || continue
    dir=${f%/*}; [ "$dir" = "$f" ] && dir=""
    n=0 fence=""
    while IFS= read -r line || [ -n "$line" ]; do
      n=$((n + 1))
      line=${line%$'\r'}
      case $line in '```'*|'~~~'*) if [ -n "$fence" ]; then fence=""; else fence=1; fi; continue ;; esac
      [ -n "$fence" ] && continue
      case $line in
        *"nsit id="*)
          if rule_keys "$line"; then
            rule_text "$line"
            # The rule before its Why, compared without backticks, punctuation or extra spaces.
            t=${REPLY%%[Ww]hy:*}
            t=${t//[[:punct:]]/ }; t=${t//$NSIT_TAB/ }
            while [[ $t == *"  "* ]]; do t=${t//  / }; done
            t=${t# }; t=${t% }
            # The same id, or the same rule, twice.
            case $ids in *"$NSIT_NL$K_ID$NSIT_NL"*) _scan_add conflicts "the id $K_ID is used twice ($f:$n)" ;; esac
            ids="$ids$K_ID$NSIT_NL"
            if [ -n "$t" ]; then
              tl=$texts
              shopt -s nocasematch
              while [ -n "$tl" ]; do
                e=${tl%%"$NSIT_NL"*}; tl=${tl#*"$NSIT_NL"}
                if [[ ${e%%"$NSIT_TAB"*} == "$t" ]]; then
                  loc=${e#*"$NSIT_TAB"}
                  if [ "$mode" = audit ] || [ "$f" = "$wf" ] || [ "${loc%:*}" = "$wf" ]; then
                    _scan_add conflicts "the same rule twice: $loc and $f:$n"
                  fi
                  break
                fi
              done
              shopt -u nocasematch
              texts="$texts$t$NSIT_TAB$f:$n$NSIT_NL"
            fi
            if [ "$mode" = write ] && [ "$f" = "$wf" ]; then
              case $K_UNTIL in merged:?*) merged_kept "$K_ID" "${K_UNTIL#merged:}" ;; esac
            fi
            e="" span=${line%%<!--*}   # the date on the line: the last one before the keys
            [[ $span =~ ([0-9]{4}-[0-9]{2}-[0-9]{2})[^0-9]*$ ]] && e=${BASH_REMATCH[1]}
            if [ "$mode" = audit ] && [ -n "$K_UNTIL" ] && until_ended "$K_UNTIL" "$K_ID" "$e"; then
              ended="$ended$K_ID$NSIT_NL"
              e=$REPLY
              rule_text "$line"
              _scan_add endl "$f:$n: $REPLY ($e)"
            fi
            case $ended in *"$NSIT_NL$K_ID$NSIT_NL"*) ;; *)
              [ -n "$K_WATCH" ] && watch="$watch$K_ID$NSIT_TAB$f$NSIT_TAB$n$NSIT_TAB$K_WATCH$NSIT_NL"
              # Task rules by their words; folder rules by their folder too (prompt_rules).
              if [ -n "$K_WORDS" ] || folder_file "$f"; then
                words="$words$K_ID$NSIT_TAB$f$NSIT_TAB$n$NSIT_TAB$K_WORDS$NSIT_NL"
              fi ;;
            esac
          fi ;;
        *'`'*'`'*)
          # A rule people wrote by hand: watched too, when it clearly forbids a path or a
          # command. Its id comes from its text, so its break count survives moved lines.
          if hand_watch "$line" "$dir"; then
            e=$REPLY
            rule_text "$line"; cmd_hash "$REPLY"
            watch="${watch}hand-$REPLY$NSIT_TAB$f$NSIT_TAB$n$NSIT_TAB$e$NSIT_NL"
          fi ;;
      esac
      if [ "$mode" = audit ] && secret_find "$line"; then
        _scan_add secrets "$f:$n: holds $REPLY"
      fi
      case $line in *'`'*'`'*) ;; *) continue ;; esac
      e=$line
      while [[ $e =~ $re_bt ]]; do
        span=${BASH_REMATCH[1]}
        before=${e%%"${BASH_REMATCH[0]}"*}
        e=${e#*"${BASH_REMATCH[0]}"}
        _scan_pm "$span" "$before"
        [ "$mode" = audit ] && _scan_span "$span"
      done
    done < "$P/$f"
  done
  # Different package managers told to use.
  case $pms in *"$NSIT_NL"?*)
    if [ "$mode" = audit ] || [[ $pms == *"$NSIT_TAB$wf:"* ]]; then
      e=$pms tl=""
      while [ -n "$e" ]; do
        line=${e%%"$NSIT_NL"*}; e=${e#*"$NSIT_NL"}
        tl="$tl${tl:+, }${line%%"$NSIT_TAB"*} (${line#*"$NSIT_TAB"})"
      done
      _scan_add conflicts "different package managers: $tl"
    fi ;;
  esac
  # The indexes. Nothing is written for a project with no kept keys and no state yet.
  if [ -d "$NSIT_STATE" ] || [ -n "$watch$words" ] || [ "$ended" != "$NSIT_NL" ]; then
    if state_dir; then
      printf '%s' "$watch" > "$NSIT_STATE/watch"
      printf '%s' "$words" > "$NSIT_STATE/words"
      printf '%s' "${ended#"$NSIT_NL"}" > "$NSIT_STATE/ended"
      printf '%s' "${NSIT_FILES#"$NSIT_NL"}" > "$NSIT_STATE/files"
      [ -n "$watch" ] || rm -f "$NSIT_STATE/watch"
      [ -n "$words" ] || rm -f "$NSIT_STATE/words"
    fi
  fi
  REPLY=""
  [ -n "$endl" ] && REPLY="${REPLY}These kept rules have ended, and the plugin no longer guards them. Delete each line with Edit. If that leaves its section empty, delete the section too (its heading and the nsit:begin and nsit:end lines), and the file if nothing else is left in it. Then tell the user in one line:
$endl"
  [ -n "$stale" ] && REPLY="${REPLY}These instruction lines may be stale. Don't follow them blindly: when a task touches one, use what the project really has. Once you have run what works instead, fix the line in place with Edit, in the kept-line format: what to run, Why (for example the setting it needs), who and date, and the nsit id comment. Then tell the user in one line; until then, mention it at most once:
$stale"
  [ -n "$secrets" ] && REPLY="${REPLY}These instruction lines seem to hold a secret. Remove the value now with Edit, keep only where it lives (an environment variable's name), and tell the user to rotate it:
$secrets"
  [ -n "$conflicts" ] && REPLY="${REPLY}These kept lines disagree or repeat each other. Keep one, and edit or delete the other in place:
$conflicts"
  if [ -n "$REPLY" ]; then
    [ -n "$endl$stale$secrets" ] && event audit
    [ -n "$conflicts" ] && event conflict
    REPLY="never-say-it-twice: ${REPLY%"$NSIT_NL"}"
  fi
  return 0
}

# --- S6: watch= rules ---------------------------------------------------------------------------

# watch_glob REL GLOB: does the project-relative path match the glob? `**/x` also matches `x`.
watch_glob() {
  local r=$1 g=$2 rc=1
  case $g in */) g="$g*" ;; esac
  shopt -s nocasematch
  # shellcheck disable=SC2053
  if [[ $r == $g ]]; then rc=0
  elif [[ $g == '**/'* ]] && [[ $r == ${g#\*\*/} ]]; then rc=0
  fi
  shopt -u nocasematch
  return $rc
}

# hand_watch LINE DIR: a line people wrote by hand (no nsit key) in an instruction file in DIR,
# that forbids changing a path or running a command, with no condition:
#   "Never edit `gen/` by hand."           -> edit:gen/**
#   "Leave `src/checkout/` alone."         -> edit:src/checkout/**
#   "Don't run `make deploy` locally."     -> bash:make deploy
# REPLY = the watch key. Only clear cases: a path that exists (or a glob), a command with
# arguments or a known tool, and never a line with "until", "unless", "if", "without"…: a rule
# with a condition is followed, not counted.
NSIT_TOOLS="npm|npx|pnpm|yarn|bun|git|docker|kubectl|helm|terraform|make|cmake|pip|pip3|poetry|cargo|go|gradle|gradlew|mvn|dotnet|rm|curl|wget|ssh|scp|rsync|sudo|psql|mysql|composer|bundle|rake|rails|php|node|python|python3|deno|ng|expo|flutter|pod|fastlane"
hand_watch() {
  local l=$1 dir=$2 neg q span c re m pre post rc=1 nl=$'\n'
  REPLY=""
  case $l in *'`'*'`'*) ;; *) return 1 ;; esac
  q="'"
  neg="(never|don${q}?t|do not|must not|mustn${q}?t|should not|shouldn${q}?t|no one should)"
  shopt -s nocasematch
  case $l in *never*|*"n't"*|*"n${q}t"*|*not*|*alone*) ;; *) shopt -u nocasematch; return 1 ;; esac
  re="(^|[^a-z])$neg[[:space:]]+(ever[[:space:]]+)?(edit|modify|change|touch|hand-edit|rewrite|write to|write into)[^\`]{0,40}\`([^\`]+)\`"
  if [[ $l =~ $re ]]; then span=${BASH_REMATCH[5]} c=edit m=${BASH_REMATCH[0]}
  else
    re="(^|[^a-z])leave[[:space:]]+(the[[:space:]]+|everything[[:space:]]+in[[:space:]]+|anything[[:space:]]+in[[:space:]]+)?\`([^\`]+)\`[[:space:]]+(folder[[:space:]]+|directory[[:space:]]+|files?[[:space:]]+)?alone"
    if [[ $l =~ $re ]]; then span=${BASH_REMATCH[3]} c=edit m=${BASH_REMATCH[0]}
    else
      re="(^|[^a-z])$neg[[:space:]]+(ever[[:space:]]+)?(run|execute|invoke|use)[[:space:]]+\`([^\`]+)\`"
      [[ $l =~ $re ]] && span=${BASH_REMATCH[5]} c=bash m=${BASH_REMATCH[0]}
    fi
  fi
  if [ -z "$span" ]; then shopt -u nocasematch; return 1; fi
  # A condition in the same clause makes it a rule to follow, not to count: "until the redesign
  # is merged", "unless the generator is broken". The clause: from the last sentence break before
  # the match to the first after it, so "Never edit `gen/`: if you need a change, …" counts.
  pre=${l%%"$m"*} post=${l#*"$m"}
  pre=${pre##*[.!?;][[:space:]]}
  post=${post%%[.!?][[:space:]]*}; post=${post%%[;:(]*}; post=${post%%" - "*}; post=${post%%" — "*}
  re='(^|[^a-z])(until|unless|except|while|before|after|when|whenever|if|without|once|for now|this week|today)([^a-z]|$)'
  if [[ "$pre$m$post" =~ $re ]]; then shopt -u nocasematch; return 1; fi
  shopt -u nocasematch
  if [ "$c" = bash ]; then
    span=${span#"${span%%[![:space:]]*}"}; span=${span%"${span##*[![:space:]]}"}
    case $span in *[\$\`\<\>\|\;\&]*|'') return 1 ;; esac
    # A command forbidden in one place only ("Don't run `npm install` in `packages/legacy`"):
    # watching it everywhere would be wrong, so it is followed, not counted. The place: another
    # backticked span in the clause, a path, or "in"/"under"… a folder the project has.
    case "$pre $post" in *'`'*|*[A-Za-z0-9_.]/*) return 1 ;; esac
    re='(^|[^A-Za-z])([Ii]n|[Ii]nside|[Uu]nder|[Ww]ithin|[Ff]rom)[[:space:]]+(the[[:space:]]+)?([A-Za-z0-9_.-]+)'
    if [[ $post =~ $re ]] || [[ $pre =~ $re ]]; then
      c=${BASH_REMATCH[4]}
      [ -e "$NSIT_PROJECT/$c" ] || { [ -n "$dir" ] && [ -e "$NSIT_PROJECT/$dir/$c" ]; } && return 1
    fi
    re="^($NSIT_TOOLS)([[:space:]]|$)"
    case $span in *[[:space:]]*) ;; *) [[ $span =~ $re ]] || return 1 ;; esac
    REPLY="bash:$span"
    return 0
  fi
  # A path: no spaces or shell characters; relative to the project, or to DIR.
  case $span in *[[:space:]\$\<\>\|\;\&\"\'\(\)\{\}]*|*://*|'') return 1 ;; esac
  span=${span#./}
  case $span in
    *'*'*) REPLY="edit:$span"; return 0 ;;   # a glob, as written
  esac
  span=${span%/}
  [ -n "$span" ] || return 1
  if [ -e "$NSIT_PROJECT/$span" ]; then c=$span
  elif [ -n "$dir" ] && [ -e "$NSIT_PROJECT/$dir/$span" ]; then c=$dir/$span
  else return 1
  fi
  is_instruction "$c" && return 1   # instruction files are never guarded
  if [ -d "$NSIT_PROJECT/$c" ]; then REPLY="edit:$c/**"; else REPLY="edit:$c"; fi
  rc=0
  return $rc
}

# watch_target WATCH: REPLY = the words a message must name to point at this rule: the literal
# start of the glob (gen/** -> gen/), its extension (**/*.sql -> .sql), or the command.
watch_target() {
  local w=$1 t
  case $w in
    bash:*) REPLY=${w#bash:} ;;
    edit:*)
      t=${w#edit:}
      t=${t%%[\*\?\[]*}
      if [ -z "$t" ]; then t=${w##*/}; t=${t//\*/}; fi
      REPLY=$t ;;
    *) REPLY="" ;;
  esac
}

# --- Shell commands, split roughly as the shell splits them --------------------------------------
# sh_split CMD: SH_PARTS[0..SH_N-1] = the simple commands of CMD, each as its words joined by
# \037, quotes removed. Parts end at ; & && | || newline ( ) ` and $( outside quotes; nothing
# splits inside quotes, so `echo "rm gen/a.ts"` is one word given to echo. A redirect (>, >>,
# 2>, &>, >|) is the word $_SH_RD, and the next word is its file; >&2 and 2>&1 are dropped; an
# input redirect (<, <<, <<<) is $_SH_RI. A heredoc's body and a # comment are skipped. The
# command given to `sh -c`, `bash -c` or `eval` is split too, one level deep. At most 8 KB of
# CMD is read. The last command split is cached, so the watch rules share one split.
_SH_US=$'\037' _SH_RD=$'\036>' _SH_RI=$'\036<'
SH_SRC="" SH_DONE="" SH_N=0
SH_PARTS=()
sh_split() {
  [ -n "$SH_DONE" ] && [ "$SH_SRC" = "$1" ] && return 0
  SH_SRC=$1 SH_DONE=1 SH_N=0 SH_PARTS=()
  _sh_split "${1:0:8192}"
  # One level deeper: sh -c '…', bash -c "…", eval …
  local i n=$SH_N j w
  for ((i = 0; i < n; i++)); do
    sh_words "${SH_PARTS[i]}"
    case ${SH_W[0]##*/} in
      sh|bash|zsh|dash|ksh)
        for ((j = 1; j < ${#SH_W[@]} - 1; j++)); do
          case ${SH_W[j]} in -*c*) [[ ${SH_W[j]} =~ ^-[a-z]*c[a-z]*$ ]] && { _sh_split "${SH_W[j + 1]}"; break; } ;; esac
        done ;;
      eval)
        w=""
        for ((j = 1; j < ${#SH_W[@]}; j++)); do w="$w ${SH_W[j]}"; done
        _sh_split "$w" ;;
    esac
  done
  return 0
}

# _sh_split TEXT: the lexer of sh_split. It appends to SH_PARTS. It reads the text a chunk at a
# time (a run of plain characters, a quoted string, an operator), never a character at a time.
_sh_split() {
  local s=$1 m w="" inw="" part="" i=0 hd="" hdash="" hdnext="" l
  local re_run=$'^[^ \t\n\'"\\\\;&|<>()`$#]+' re_sp=$'^[ \t]+' re_sq="^'([^']*)'?"
  local re_dq='^"(([^"\\]|\\.)*)"?' re_bs='^\\(.?)' re_cm=$'^#[^\n]*'
  local re_dup='^[0-9]*>&[0-9-]*' re_out='^([0-9]*>>?\|?|&>>?)' re_in='^[0-9]*(<<<|<<-|<<|<)'
  local re_sep=$'^(&&|\\|\\||;;|[;&|()\n`]|\\$\\()'
  while [ -n "$s" ] && [ $i -lt 4000 ]; do
    i=$((i + 1))
    m=""
    # Redirects first: at a word's start, 2>/dev/null is a redirect, not the word 2.
    case ${s:0:1} in
      [0-9\<\>\&])
        if [[ $s =~ $re_dup ]]; then
          m=${BASH_REMATCH[0]}; _sh_word
        elif [[ $s =~ $re_out ]]; then
          m=${BASH_REMATCH[0]}; _sh_word; part="$part$_SH_RD$_SH_US"
        elif [[ $s =~ $re_in ]]; then
          m=${BASH_REMATCH[0]}; _sh_word; part="$part$_SH_RI$_SH_US"
          case ${BASH_REMATCH[1]} in '<<') hdnext=1 hdash="" ;; '<<-') hdnext=1 hdash=1 ;; esac
        fi ;;
    esac
    if [ -n "$m" ]; then :
    elif [[ $s =~ $re_run ]]; then
      m=${BASH_REMATCH[0]} w=$w$m inw=1
    elif [[ $s =~ $re_sp ]]; then
      m=${BASH_REMATCH[0]}; _sh_word
    elif [[ $s =~ $re_sq ]]; then
      m=${BASH_REMATCH[0]} w=$w${BASH_REMATCH[1]} inw=1
    elif [[ $s =~ $re_dq ]]; then
      m=${BASH_REMATCH[0]} l=${BASH_REMATCH[1]}
      l=${l//\\\\/$'\001'}; l=${l//\\\"/\"}; l=${l//$'\001'/\\}
      w=$w$l inw=1
    elif [[ $s =~ $re_sep ]]; then
      m=${BASH_REMATCH[0]}; _sh_part
    elif [[ $s =~ $re_bs ]]; then
      m=${BASH_REMATCH[0]}
      [ "${BASH_REMATCH[1]}" = $'\n' ] || { w=$w${BASH_REMATCH[1]} inw=1; }
    elif [ -z "$inw" ] && [[ $s =~ $re_cm ]]; then
      m=${BASH_REMATCH[0]}
    else
      m=${s:0:1} w=$w$m inw=1
    fi
    s=${s:${#m}}
    # After the line that opened a heredoc, its body: skipped, up to the delimiter line.
    if [ "$m" = $'\n' ] && [ -n "$hd" ]; then
      while [ -n "$s" ]; do
        case $s in *$'\n'*) l=${s%%$'\n'*} s=${s#*$'\n'} ;; *) l=$s s="" ;; esac
        l=${l%$'\r'}
        [ -n "$hdash" ] && l=${l#"${l%%[!	]*}"}
        [ "$l" = "$hd" ] && break
      done
      hd=""
    fi
  done
  _sh_part
}
# The word read so far ends (_sh_word), and the part (_sh_part). They use _sh_split's locals.
_sh_word() {
  [ -n "$inw" ] || return 0
  if [ -n "$hdnext" ]; then hd=$w hdnext=""; fi
  part="$part$w$_SH_US" w="" inw=""
}
_sh_part() {
  _sh_word
  [ -n "$part" ] || return 0
  SH_PARTS[SH_N]=${part%"$_SH_US"} SH_N=$((SH_N + 1)) part=""
}

# sh_words PART: SH_W = the words of a part of sh_split, from the command's name on: without
# leading VAR=value settings, nor sudo, env, command, nohup, time, exec, nice, builtin, { or !
# and their options. Redirects before the name are dropped with their file.
SH_W=()
sh_words() {
  local p=$1$_SH_US w n=0 started="" pre="" skip=""
  SH_W=()
  while [ -n "$p" ]; do
    w=${p%%"$_SH_US"*} p=${p#*"$_SH_US"}
    if [ -z "$started" ]; then
      if [ -n "$skip" ]; then skip=""; continue; fi
      case $w in
        "$_SH_RD"|"$_SH_RI") skip=1; continue ;;
        sudo|env|command|nohup|time|exec|nice|builtin|'{'|'!') pre=1; continue ;;
        -*) [ -n "$pre" ] && continue ;;
        '') continue ;;
      esac
      [[ $w =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] && continue
      started=1
    fi
    SH_W[n]=$w n=$((n + 1))
  done
}

# watch_path WORD GLOB: is WORD, a path in a command, under the glob? A relative path is read
# from the project's root; an absolute one counts only inside the project (C:/…, /c/… too). A
# folder of the project counts as what is in it: `rm -rf gen` is under gen/**. An instruction
# file never counts, as with Edit: deleting an ended rule's src/checkout/CLAUDE.md with `rm` is
# not a change to the frozen code.
watch_path() {
  local w=${1//\\//} g=$2
  while [[ $w == ./* ]]; do w=${w#./}; done
  [ -n "$w" ] || return 1
  case $w in
    /dev/*|'~'*|'$'*) return 1 ;;
    /[A-Za-z]/*)
      case $NSIT_PROJECT in [A-Za-z]:/*) w=${w:1:1}:${w:2} ;; esac
      nsit_rel "$w" || return 1; w=$REPLY ;;
    /*|[A-Za-z]:/*) nsit_rel "$w" || return 1; w=$REPLY ;;
  esac
  is_instruction "$w" && return 1
  watch_glob "$w" "$g" && return 0
  w=${w%/}
  [ -n "$w" ] && [ -n "$NSIT_PROJECT" ] && [ -d "$NSIT_PROJECT/$w" ] && watch_glob "$w/_" "$g"
}

# _watch_edit GLOB: does a part of the last sh_split write a path under GLOB? What counts is
# where the command writes, never a path it only reads:
#   a redirect's file, whatever the command;
#   rm, tee, truncate, mv: every path it is given;  cp: its last path, or -t's folder;
#   sed -i, perl -i: the files, not the script;
#   git rm, mv, checkout, restore: the paths (after -- when there is one).
_watch_edit() {
  local g=$1 i j n k p w prev verb inpl scr tdir dd skip
  local -a a
  for ((i = 0; i < SH_N; i++)); do
    p=${SH_PARTS[i]}$_SH_US prev=""
    while [ -n "$p" ]; do
      w=${p%%"$_SH_US"*} p=${p#*"$_SH_US"}
      [ "$prev" = "$_SH_RD" ] && watch_path "$w" "$g" && return 0
      prev=$w
    done
    sh_words "${SH_PARTS[i]}"
    n=${#SH_W[@]}
    [ $n -ge 2 ] || continue
    verb=${SH_W[0]##*/}
    case $verb in rm|unlink|tee|truncate|shred|mv|cp|sed|perl|git) ;; *) continue ;; esac
    # The paths it is given: options and redirects left out, and the values of the options
    # that take one (sed -e, perl -e, cp -t, git checkout -b).
    a=() k=0 inpl="" scr="" tdir="" dd="" skip=""
    for ((j = 1; j < n; j++)); do
      w=${SH_W[j]}
      if [ -n "$skip" ]; then
        [ "$skip" = t ] && tdir=$w
        skip=""; continue
      fi
      case $w in "$_SH_RD"|"$_SH_RI") skip=1; continue ;; esac
      if [ -z "$dd" ]; then
        case $w in
          --) dd=$k; continue ;;
          --in-place*) inpl=1; continue ;;
          --expression=*|--file=*) scr=1; continue ;;
          --expression|--file) scr=1 skip=1; continue ;;
          --target-directory=*) tdir=${w#*=}; continue ;;
          --source|--orphan) skip=1; continue ;;
          --*) continue ;;
          -?*)
            case $verb in
              sed|perl)
                if [[ $w =~ ^-[A-Za-z]*i ]]; then inpl=1
                elif [[ $w =~ ^-[A-Za-z]*[eEf]$ ]]; then scr=1 skip=1
                fi ;;
              cp) [[ $w =~ ^-[A-Za-z]*t$ ]] && skip=t ;;
              git) case $w in -b|-B|-s) skip=1 ;; esac ;;
            esac
            continue ;;
        esac
      fi
      a[k]=$w k=$((k + 1))
    done
    j=0
    case $verb in
      cp)
        if [ -n "$tdir" ]; then watch_path "$tdir" "$g" && return 0; continue; fi
        [ $k -ge 2 ] && watch_path "${a[k - 1]}" "$g" && return 0
        continue ;;
      sed|perl)
        [ -n "$inpl" ] || continue
        [ -n "$scr" ] || j=1 ;;
      git)
        case ${a[0]} in rm|mv|checkout|restore) ;; *) continue ;; esac
        if [ -n "$dd" ]; then j=$dd; else j=1; fi ;;
    esac
    for ((; j < k; j++)); do watch_path "${a[j]}" "$g" && return 0; done
  done
  return 1
}

# _watch_run WORDS...: does a part of the last sh_split start with these words (the command's
# name compared by itself too: /usr/bin/npm is npm)? Without case.
_watch_run() {
  local i j n=$# rc=1 w
  local -a want=("$@")
  shopt -s nocasematch
  for ((i = 0; i < SH_N && rc; i++)); do
    sh_words "${SH_PARTS[i]}"
    [ ${#SH_W[@]} -ge $n ] || continue
    [[ ${SH_W[0]} == "${want[0]}" ]] || [[ ${SH_W[0]##*/} == "${want[0]}" ]] || continue
    rc=0
    for ((j = 1; j < n; j++)); do
      [[ ${SH_W[j]} == "${want[j]}" ]] || { rc=1; break; }
    done
  done
  shopt -u nocasematch
  return $rc
}

# watch_bash_hit CMD WATCH: does the shell command break this watch?
#   bash:<command>  a part of it runs the command: its words, at the part's start (after any
#                   VAR=value, sudo or env). Spaces don't matter; quoted text never counts.
#   edit:<glob>     a part of it writes under the glob (see _watch_edit)
watch_bash_hit() {
  local w=$2 p
  local -a ws
  sh_split "$1"
  case $w in
    bash:*)
      p=${w#bash:}
      set -f; ws=($p); set +f
      [ ${#ws[@]} -gt 0 ] || return 1
      _watch_run "${ws[@]}" ;;
    edit:*)
      p=${w#edit:}
      [ -n "$p" ] || return 1
      _watch_edit "$p" ;;
    *) return 1 ;;
  esac
}

# watch_check KIND SUBJECT: KIND edit (SUBJECT = project-relative path of an existing file) or
# bash (SUBJECT = the command). For the first watch= rule it breaks: no pass in this turn ->
# strike 1 and 2 warn, from the third it is denied. Prints the hook output, or nothing.
watch_check() {
  local kind=$1 subj=$2 id file ln w hit="" turn=$NSIT_STATE/$NSIT_SID.turn
  [ -f "$NSIT_STATE/watch" ] || return 0
  while IFS="$NSIT_TAB" read -r id file ln w; do
    [ -n "$id" ] || continue
    case $kind in
      edit) case $w in edit:*) watch_glob "$subj" "${w#edit:}" && { hit=1; break; } ;; esac ;;
      bash) watch_bash_hit "$subj" "$w" && { hit=1; break; } ;;
    esac
  done < "$NSIT_STATE/watch"
  [ -n "$hit" ] || return 0
  # The user's own message in this turn said to go ahead.
  if [ -f "$turn" ]; then
    local l
    while IFS= read -r l; do
      if [ "$l" = "pass $id" ]; then
        event watch-pass
        json_context PreToolUse "never-say-it-twice: the user's message gives a kept rule ($file, line $ln) a go-ahead for this turn, so this is allowed. It is a one-off: don't add it to the rule as an exception."
        return 0
      fi
    done < "$turn"
  fi
  local count=0 sid sc out="" rule where
  if [ -f "$NSIT_STATE/strikes" ]; then
    while IFS="$NSIT_TAB" read -r sid sc; do
      if [ "$sid" = "$id" ]; then count=${sc//[^0-9]/}; else [ -n "$sid" ] && out="$out$sid$NSIT_TAB$sc$NSIT_NL"; fi
    done < "$NSIT_STATE/strikes"
  fi
  count=${count:-0}
  rule_at "$file" "$ln"; rule=$REPLY
  where="$file, line $ln"
  watch_target "$w"
  if [ "$count" -ge 2 ]; then
    event watch-denied
    json_escape "never-say-it-twice: blocked. This breaks a kept rule ($where): \"$rule\" It has been broken twice already, so the plugin now blocks it. Don't work around the block with another tool. Tell the user: if they want this anyway, they can say so in their message (for example \"change $REPLY anyway\"); if the rule no longer holds, they can ask you to remove it. Don't write breaks or exceptions into the rule."
    printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$REPLY"
    return 0
  fi
  count=$((count + 1))
  printf '%s%s\t%s\n' "$out" "$id" "$count" > "$NSIT_STATE/strikes"
  event strike
  json_context PreToolUse "never-say-it-twice: this breaks a kept rule ($where): \"$rule\" This is break $count of 2: from the third, the plugin blocks it. If the user didn't ask for this, undo it and follow the rule. If they did, tell them in one line that it breaks the rule, and ask whether the rule still holds. Don't write the break into the rule (no exception lists): the plugin counts it."
}

# watch_passes PROMPT: the user's message points at a watched target and says to go ahead anyway
# ("change gen/api.ts anyway"): give that rule a pass for this turn. Prints "pass <id>" lines.
# The go-ahead word must sit in a clause with no negation: "don't fix gen/api.ts anyway, leave
# it" and "not even this once" give no pass. Clauses end at . ! ? (before a space) ; , "but"
# and line ends; "don't worry" and "no worries" are no negation.
watch_passes() {
  local p=$1 id file ln w c q ok="" i=0 sep=$'\037' rq=$'\xe2\x80\x99' ap neg excl
  local re='(^|[^[:alnum:]])(anyway|anyways|override|even though|despite|regardless|this once|this time|exception)([^[:alnum:]]|$)'
  [ -f "$NSIT_STATE/watch" ] || return 0
  ap="('|$rq)"
  neg="(^|[^[:alnum:]])(don$ap?t|do not|never|not|no|nor|shouldn$ap?t|mustn$ap?t|can$ap?t|cannot|won$ap?t|stop|avoid|leave)([^[:alnum:]]|$)"
  excl="don$ap?t worry|no worries|never mind|nevermind|no problem"
  shopt -s nocasematch
  q=$p
  while [[ $q =~ $excl ]] && [ $i -lt 20 ]; do q=${q/"${BASH_REMATCH[0]}"/ }; i=$((i + 1)); done
  q=${q//$'\n'/$sep}; q=${q//;/$sep}; q=${q//,/$sep}
  q=${q//. /$sep}; q=${q//! /$sep}; q=${q//\? /$sep}; q=${q// but /$sep}; q=${q// But /$sep}
  q=$q$sep
  while [ -n "$q" ]; do
    c=${q%%"$sep"*} q=${q#*"$sep"}
    if [[ $c =~ $re ]] && ! [[ $c =~ $neg ]]; then ok=1; break; fi
  done
  if [ -n "$ok" ]; then
    while IFS="$NSIT_TAB" read -r id file ln w; do
      [ -n "$id" ] || continue
      watch_target "$w"
      [ -n "$REPLY" ] && [[ $p == *"$REPLY"* ]] && printf 'pass %s\n' "$id"
    done < "$NSIT_STATE/watch"
  fi
  shopt -u nocasematch
}

# --- S4: a failure, then a different form that works ---------------------------------------------

# cmd_head CMD: REPLY = the command's head: its program and up to two plain words after it
# (`npm run build`, `sh run-tests.sh`), without `cd ... &&`, `export X=1 &&`, leading VAR=value
# settings or `env`. NSIT_CMD_ENV = the names of the variables it sets (`TZ,NODE_ENV`), never
# their values. Only short plain words, so no value, path or URL ends up in state, and a head
# that still looks like a secret is dropped.
cmd_head() {
  local c=${1%%$'\n'*} w1 re_cd re_ex re_set re
  NSIT_CMD_ENV=""
  re_cd='^[[:space:]]*cd[[:space:]]+[^;&|]*(&&|;)[[:space:]]*(.*)$'
  re_ex='^[[:space:]]*export[[:space:]]+([A-Za-z_][A-Za-z0-9_]*)=("[^"]*"|'"'"'[^'"'"']*'"'"'|[^[:space:];&|]*)[[:space:]]*(&&|;)[[:space:]]*(.*)$'
  re_set='^[[:space:]]*(env[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=("[^"]*"|'"'"'[^'"'"']*'"'"'|[^[:space:]]*)[[:space:]]+(.*)$'
  while :; do
    if [[ $c =~ $re_cd ]]; then c=${BASH_REMATCH[2]}
    elif [[ $c =~ $re_ex ]]; then NSIT_CMD_ENV="$NSIT_CMD_ENV,${BASH_REMATCH[1]}"; c=${BASH_REMATCH[4]}
    elif [[ $c =~ $re_set ]]; then NSIT_CMD_ENV="$NSIT_CMD_ENV,${BASH_REMATCH[2]}"; c=${BASH_REMATCH[4]}
    else break
    fi
  done
  NSIT_CMD_ENV=${NSIT_CMD_ENV#,}
  re='^[[:space:]]*([^[:space:];&|<>()]+)(([[:space:]]+(\./)?[A-Za-z][A-Za-z0-9._:-]{0,23}){0,2})([[:space:];&|<>()]|$)'
  [[ $c =~ $re ]] || { REPLY=""; return 1; }
  w1=${BASH_REMATCH[1]##*/}
  w1=${w1//[^A-Za-z0-9._+-]/}
  REPLY=${BASH_REMATCH[2]//.\//}
  REPLY="$w1${REPLY//[[:space:]]/ }"
  REPLY=${REPLY:0:40}
  [ -n "$w1" ] || return 1
  w1=$REPLY
  if nsit_lib secrets && secret_find "$w1"; then REPLY=""; return 1; fi
  REPLY=$w1
}

# cmd_hash TEXT: REPLY = a number for TEXT, to tell two forms of a command apart without keeping
# the command. Bash arithmetic only. A viewer piped at the end (`| tail -20`) and `2>&1` don't
# make another form: `npm test 2>&1 | tail -60` failing, then `npm test` working, is a retry.
cmd_hash() {
  local s=${1:0:2000} h=5381 i c
  pipe_view "$s" && s=$REPLY
  s=${s//[[:blank:]]2>&1/}; s=${s//[[:blank:]]\*>&1/}
  for ((i = 0; i < ${#s}; i++)); do
    printf -v c '%d' "'${s:i:1}"
    h=$(( (h * 33 + c) & 2147483647 ))
  done
  REPLY=$h
}

# pipe_view CMD: is CMD's last part a command piped only into programs that show or cut its
# output (`npm test 2>&1 | tail -20`, `| Select-Object -Last 60`, `| grep FAIL`)? The call's exit
# status is then the viewer's, so only the output can tell whether the command worked. Parts
# before it may be joined by && only (they worked, or the call would have failed). Quotes are
# respected (`grep -E "a|b"`). REPLY = that command without the pipe and `2>&1`, after the `cd`
# and `export` parts before it. NSIT_VIEW_ALL=1 when every viewer shows the output or its start
# or end (tail, head, cat, tee, Select-Object, Out-String): no sign of a failure in it then means
# the command worked. Empty when one filters it (grep, Select-String, findstr): it can only show
# a failure.
pipe_view() {
  local c=${1:0:2000} i n ch q="" buf="" pre="" w k
  local -a st
  NSIT_VIEW_ALL=""
  case $c in *'|'*) ;; *) return 1 ;; esac
  case $c in *';'*|*'||'*|*$'\n'*|*'$('*) return 1 ;; esac
  n=${#c}
  for ((i = 0; i < n; i++)); do
    ch=${c:i:1}
    if [ -n "$q" ]; then
      buf=$buf$ch
      if [ "$ch" = '\' ] && [ "$q" = '"' ]; then i=$((i + 1)); buf=$buf${c:i:1}
      elif [ "$ch" = "$q" ]; then q=""
      fi
      continue
    fi
    case $ch in
      \"|\') q=$ch; buf=$buf$ch ;;
      '|') st[${#st[@]}]=$buf; buf="" ;;
      '&')
        if [ "${c:i+1:1}" = '&' ]; then
          [ ${#st[@]} -eq 0 ] || return 1   # a pipe before &&: not in the last part
          buf=${buf#"${buf%%[![:space:]]*}"}; buf=${buf%"${buf##*[![:space:]]}"}
          case $buf in cd|cd[[:space:]]*|export[[:space:]]*=*|'$env:'*=*) pre="$pre$buf && " ;; esac
          buf=""; i=$((i + 1))
        else buf=$buf$ch
        fi ;;
      *) buf=$buf$ch ;;
    esac
  done
  [ -z "$q" ] || return 1
  st[${#st[@]}]=$buf
  [ ${#st[@]} -ge 2 ] || return 1
  NSIT_VIEW_ALL=1
  shopt -s nocasematch
  for ((k = 1; k < ${#st[@]}; k++)); do
    w=${st[k]#"${st[k]%%[![:space:]]*}"}; w=${w%%[[:space:]]*}; w=${w##*/}
    case $w in
      tail|head|cat|tee|less|more|select-object|select|out-string|out-host|out-default|tee-object) ;;
      grep|egrep|fgrep|rg|select-string|sls|findstr) NSIT_VIEW_ALL="" ;;
      *) shopt -u nocasematch; NSIT_VIEW_ALL=""; return 1 ;;
    esac
  done
  shopt -u nocasematch
  c=${st[0]//[[:blank:]]2>&1/}; c=${c//[[:blank:]]\*>&1/}
  c=${c#"${c%%[![:space:]]*}"}; c=${c%"${c##*[![:space:]]}"}
  [ -n "$c" ] || return 1
  REPLY=$pre$c
}

# out_failed TEXT: does a command's output show that it failed? Only clear signs: at the start of
# a line `FAIL`, `FAILED`, `--- FAIL`, `npm ERR!`, `npm error`, `make: ***`, a Python traceback;
# anywhere `ELIFECYCLE`, `2 failed`, `1 failing`, `exit code 1`, `command not found`. Only the
# last 32 KB is read, in memory. When unsure: no.
out_failed() {
  local s=$1 nl=$'\n' re1 re2
  [ ${#s} -gt 32768 ] && s=${s:${#s}-32768}
  s=$nl$s
  re1="$nl[[:blank:]]*((FAIL|FAILED|FAILURE)([[:blank:]:!.]|$nl|\$)|--- FAIL|npm ERR!|npm error |error Command failed|Traceback \\(most recent call last\\)|make(\\[[0-9]+\\])?: \\*\\*\\*)"
  re2='ELIFECYCLE|ERR_PNPM_|test result: FAILED|(^|[^0-9.])[1-9][0-9]* (failed|failing)([^[:alpha:]]|$)|[Ee]xit(ed with)? (code|status):? [1-9]|non-zero exit|command not found|is not recognized as'
  [[ $s =~ $re1 ]] || [[ $s =~ $re2 ]]
}

# fail_record CMD: a Bash command failed; keep its head, the hash of its form and the names of
# the variables it set (last 5): `head<TAB>hash<TAB>TZ,NODE_ENV`.
fail_record() {
  local head hash env f=$NSIT_STATE/$NSIT_SID.fail l keep="" k=0
  cmd_head "$1" || return 0
  head=$REPLY env=$NSIT_CMD_ENV
  cmd_hash "$1"; hash=$REPLY
  state_dir || return 0
  if [ -f "$f" ]; then
    while IFS= read -r l; do
      [ "${l%%"$NSIT_TAB"*}" = "$head" ] && continue
      keep="$keep$l$NSIT_NL"; k=$((k + 1))
    done < "$f"
  fi
  while [ $k -ge 5 ]; do keep=${keep#*"$NSIT_NL"}; k=$((k - 1)); done
  printf '%s%s\t%s\t%s\n' "$keep" "$head" "$hash" "$env" > "$f"
  event fail
}

# fail_pair CMD: a Bash command worked. Nudge once to keep the lesson when it is
#   - a different form of a command that failed in this session (`npm test`, then
#     `TZ=UTC npm test`); the identical form working is a flaky failure, never a lesson;
#   - or another command that sets a variable the last failure didn't (`npm run test:unit`
#     failed, then `TZ=UTC sh run-tests.sh` worked).
# A piped command (`npm test | tail`) is skipped: its exit status is the last program's, so
# it doesn't show that the command worked (on_PostToolUse reads a viewer's output instead, and
# passes the command without the pipe). The nudge is added with say; the caller prints it.
fail_pair() {
  local f=$NSIT_STATE/$NSIT_SID.fail head hash env l keep="" found="" last="" rest lenv new="" n
  [ -f "$f" ] || return 0
  l=${1//||/}
  case $l in *'|'*) return 0 ;; esac
  cmd_head "$1" || return 0
  head=$REPLY env=$NSIT_CMD_ENV
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    if [ "${l%%"$NSIT_TAB"*}" = "$head" ]; then
      rest=${l#*"$NSIT_TAB"}; found=${rest%%"$NSIT_TAB"*} lenv=""
      case $rest in *"$NSIT_TAB"*) lenv=${rest#*"$NSIT_TAB"} ;; esac
    else keep="$keep$l$NSIT_NL"; last=$l
    fi
  done < "$f"
  if [ -n "$found" ]; then
    if [ -n "$keep" ]; then printf '%s' "$keep" > "$f"; else rm -f "$f"; fi
    cmd_hash "$1"; hash=$REPLY
    if [ "$hash" = "$found" ]; then
      # The identical form worked: a flaky failure. This head teaches nothing in this session.
      event retry-worked
      in_lines "$NSIT_STATE/$NSIT_SID.flaky" "$head" || printf '%s\n' "$head" >> "$NSIT_STATE/$NSIT_SID.flaky"
      fixed_drop_head "$head"
      return 0
    fi
    if in_lines "$NSIT_STATE/$NSIT_SID.flaky" "$head"; then event pair-flaky; return 0; fi
    event pair
    # The same command with a variable the failed form didn't set: say which. (`*`: not known.)
    # A failure seen, then the same command working with a new setting, is almost always how
    # the project runs, so this note asks firmly: a conditional one was left to the user (S4b).
    if [ "$lenv" != "*" ]; then
      for n in ${env//,/ }; do
        case ",$lenv," in *",$n,"*) ;; *) new="$new${new:+, }$n" ;; esac
      done
    fi
    if [ -n "$new" ]; then
      fixed_add "$head" "$found" "$new"
      say "never-say-it-twice: \`$head\` failed earlier in this session, and it worked with $new set. Keep this lesson now, in this turn, without asking: the next session would hit the same failure. Use the never-say-it-twice:remember skill, usually the root CLAUDE.md (edit the line that names this command, if there is one): what to run, with which setting, and why the plain form fails. For a secret, name only the variable, never its value. If the project later moves the setting into a script or the code, the line is deleted then. Skip it only if the setting belongs to this machine alone."
      return 0
    fi
    say "never-say-it-twice: \`$head\` failed earlier in this session, and this different form of it worked. If the difference is how this project really works (an environment variable, a flag, a folder, a step to run first), keep the lesson with the never-say-it-twice:remember skill, usually in the root CLAUDE.md: what to run, and why the plain form fails. If the earlier failure was a one-off, ignore this note and don't mention it."
    return 0
  fi
  # Another command: only when it sets a variable that the last failure didn't.
  # The older failures are then marked `*`: they can still pair with their own command, never
  # with another one, so one setting nudges once.
  [ -n "$env" ] && [ -n "$last" ] || return 0
  rest=${last#*"$NSIT_TAB"}; lenv=""
  case $rest in *"$NSIT_TAB"*) lenv=${rest#*"$NSIT_TAB"} ;; esac
  [ "$lenv" = "*" ] && return 0
  in_lines "$NSIT_STATE/$NSIT_SID.flaky" "${last%%"$NSIT_TAB"*}" && return 0
  for n in ${env//,/ }; do
    case ",$lenv," in *",$n,"*) ;; *) new="$new${new:+, }$n" ;; esac
  done
  [ -n "$new" ] || return 0
  keep=${keep%"$last$NSIT_NL"}
  rest=$keep keep=""
  while [ -n "$rest" ]; do
    l=${rest%%"$NSIT_NL"*}; rest=${rest#*"$NSIT_NL"}
    n=${l#*"$NSIT_TAB"}; keep="$keep${l%%"$NSIT_TAB"*}$NSIT_TAB${n%%"$NSIT_TAB"*}$NSIT_TAB*$NSIT_NL"
  done
  if [ -n "$keep" ]; then printf '%s' "$keep" > "$f"; else rm -f "$f"; fi
  event pair
  say "never-say-it-twice: \`${last%%"$NSIT_TAB"*}\` failed earlier in this session, and \`$head\` worked with $new set. If that setting is how this project really runs it (not a one-off), keep the lesson with the never-say-it-twice:remember skill, usually in the root CLAUDE.md: what to run, with which setting, and why the plain form fails. If not, ignore this note and don't mention it."
}

# --- S4: the exact form that failed, denied once -------------------------------------------------
# state/fixed keeps, across sessions, the failed forms that a new setting fixed (the firm pairs):
#   head<TAB>hash of the failed form<TAB>VARS<TAB>YYYY-MM-DD<TAB>epoch<TAB>flag (0, or 1 once denied)
# Heads, hashes, variable names and dates only: never the command or a value. At most 20 lines.
# state/<sid>.flaky lists the heads whose identical form worked after a failure in this session:
# their failures teach nothing, so they neither pair nor get denied.

# in_lines FILE LINE: does FILE hold LINE? (No grep: no process.)
in_lines() {
  local l
  [ -f "$1" ] || return 1
  while IFS= read -r l; do [ "$l" = "$2" ] && return 0; done < "$1"
  return 1
}

# fixed_put KEEP...: rewrite state/fixed with these lines (no newline at their ends).
fixed_put() {
  local f=$NSIT_STATE/fixed out="" l
  for l in "$@"; do [ -n "$l" ] && out="$out$l$NSIT_NL"; done
  if [ -n "$out" ]; then printf '%s' "$out" > "$f"; else rm -f "$f"; fi
}

# fixed_add HEAD HASH VARS: the failed form HASH of HEAD worked with VARS set.
fixed_add() {
  local f=$NSIT_STATE/fixed l d n=0 i
  local -a keep
  state_dir || return 0
  if [ -f "$f" ]; then
    while IFS= read -r l; do
      [ -n "$l" ] || continue
      case $l in "$1$NSIT_TAB$2$NSIT_TAB"*) continue ;; esac
      keep[n]=$l; n=$((n + 1))
    done < "$f"
  fi
  i=0; [ $n -ge 20 ] && i=$((n - 19))
  d=$(date '+%Y-%m-%d%t%s')
  fixed_put "${keep[@]:i}" "$1$NSIT_TAB$2$NSIT_TAB$3$NSIT_TAB$d${NSIT_TAB}0"
  event fixed
}

# fixed_drop_head HEAD: forget the failed forms of HEAD (it turned out flaky).
fixed_drop_head() {
  local f=$NSIT_STATE/fixed l n=0 hit=""
  local -a keep
  [ -f "$f" ] || return 0
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    if [ "${l%%"$NSIT_TAB"*}" = "$1" ]; then hit=1; continue; fi
    keep[n]=$l; n=$((n + 1))
  done < "$f"
  [ -n "$hit" ] && fixed_put "${keep[@]}"
  return 0
}

# fixed_expire NOW: drop entries older than 30 days. Session start only.
fixed_expire() {
  local f=$NSIT_STATE/fixed l r e n=0 hit=""
  local -a keep
  [ -f "$f" ] || return 0
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    r=${l#*"$NSIT_TAB"*"$NSIT_TAB"*"$NSIT_TAB"*"$NSIT_TAB"}; e=${r%%"$NSIT_TAB"*}
    case $e in ''|*[!0-9]*) hit=1; continue ;; esac
    if [ $(($1 - e)) -gt 2592000 ]; then hit=1; continue; fi
    keep[n]=$l; n=$((n + 1))
  done < "$f"
  [ -n "$hit" ] && fixed_put "${keep[@]}"
  return 0
}

# fixed_find CMD: is CMD, exactly, a kept failed form? Sets FX_LINE (the entry), FX_N (its index
# among FX_ALL, the entries). The hash is computed only when the head matches one.
FX_LINE="" FX_N=0
fixed_find() {
  local f=$NSIT_STATE/fixed head l hash="" n=0
  FX_LINE="" FX_ALL=()
  [ -f "$f" ] || return 1
  cmd_head "$1" || return 1
  head=$REPLY
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    FX_ALL[n]=$l
    if [ -z "$FX_LINE" ] && [ "${l%%"$NSIT_TAB"*}" = "$head" ]; then
      [ -n "$hash" ] || { cmd_hash "$1"; hash=$REPLY; }
      case $l in "$head$NSIT_TAB$hash$NSIT_TAB"*) FX_LINE=$l FX_N=$n ;; esac
    fi
    n=$((n + 1))
  done < "$f"
  [ -n "$FX_LINE" ]
}

# fixed_check CMD (PreToolUse): deny a kept failed form, once. Prints the deny; 0 if it denied.
fixed_check() {
  local head vars day rest
  fixed_find "$1" || return 1
  case $FX_LINE in *"${NSIT_TAB}0") ;; *) return 1 ;; esac   # denied once already
  FX_ALL[FX_N]=${FX_LINE%0}1
  fixed_put "${FX_ALL[@]}"
  head=${FX_LINE%%"$NSIT_TAB"*}
  rest=${FX_LINE#*"$NSIT_TAB"*"$NSIT_TAB"}; vars=${rest%%"$NSIT_TAB"*}
  rest=${rest#*"$NSIT_TAB"}; day=${rest%%"$NSIT_TAB"*}
  event fail-denied
  json_escape "never-say-it-twice: blocked once. \`$head\` failed in this exact form on $day, and worked with $vars set. Run it with $vars set, as the instruction files should say (if they don't, keep that lesson with the never-say-it-twice:remember skill). If you really need this exact form, run it again: it is blocked only once."
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$REPLY"
  return 0
}

# fixed_after CMD ok|fail (PostToolUse, PostToolUseFailure): the form denied once has run again.
# Either way its entry is used up. If it worked, the failure was flaky: say so.
fixed_after() {
  local head
  fixed_find "$1" || return 0
  case $FX_LINE in *"${NSIT_TAB}1") ;; *) return 0 ;; esac
  unset 'FX_ALL[FX_N]'
  fixed_put "${FX_ALL[@]}"
  [ "$2" = ok ] || return 0
  head=${FX_LINE%%"$NSIT_TAB"*}
  state_dir && printf '%s\n' "$head" >> "$NSIT_STATE/$NSIT_SID.flaky"
  event fix-flaky
  say "never-say-it-twice: \`$head\` worked this time in the form that failed before, so that failure may have been flaky rather than a missing setting. If a lesson was kept for it, check it with the user before relying on it."
}

# fail_markers CMD OUTPUT: a Bash command worked as a whole, but printed the exit status of its
# parts (`npm test; echo "exit=$?"; TZ=UTC npm test; echo "exit=$?"`). Read the markers in the
# output, in memory only, and treat each part like a command of its own: a part with a non-zero
# status is recorded as a failure, a part with 0 may pair with it. Succeeds if it found a marker.
# Parts are split at ; && || and newlines (a ; inside quotes splits too: the markers then don't
# line up, and nothing is found). Only `echo ... $?` is read, and a piped part is skipped.
# Cost: only the last 32 KB of the output is read, matched from the last marker backwards, and
# every search is guarded by a quick `case`: bash's `${x#*pat}` is quadratic on a long string.
fail_markers() {
  local s=$1 out=$2 sep=$'\037' seg prev="" pre="" t rest prefix code re i k=0 from
  local -a parts prefixes codes
  s=${s//&&/$sep}; s=${s//||/$sep}; s=${s//;/$sep}; s=${s//$'\n'/$sep}
  s="$s$sep"
  while [ -n "$s" ]; do
    seg=${s%%"$sep"*}; s=${s#*"$sep"}
    seg=${seg#"${seg%%[![:space:]]*}"}; seg=${seg%"${seg##*[![:space:]]}"}
    [ -n "$seg" ] || continue
    case $seg in
      echo[[:space:]]*'$?'*)
        [ -n "$prev" ] || continue
        t=${seg#echo}; t=${t#"${t%%[![:space:]]*}"}
        prefix=${t%%'$?'*}; prefix=${prefix//\"/}; prefix=${prefix//\'/}
        case $prev in *'|'*) prev="" ;; esac   # piped: its status says nothing about it
        parts[k]=$prev prefixes[k]=$prefix; k=$((k + 1))
        prev="" ;;
      export[[:space:]]*=*) pre="$pre$seg; " ;;
      *) prev="$pre$seg" ;;
    esac
  done
  [ $k -gt 0 ] || return 1
  [ ${#out} -gt 32768 ] && out=${out:${#out}-32768}
  out=$'\n'$out
  re=$'(.*)\n([0-9]+)(\n|$)'
  from=$k i=$((k - 1))
  while [ $i -ge 0 ]; do
    prefix=${prefixes[i]} code=""
    if [ -n "$prefix" ]; then
      while :; do
        case $out in *"$prefix"[0-9]*) ;; *) break ;; esac
        t=${out%"$prefix"*}; rest=${out:${#t}+${#prefix}}; out=$t
        code=${rest%%[!0-9]*}
        [ -n "$code" ] && break
      done
    elif [[ $out =~ $re ]]; then
      code=${BASH_REMATCH[2]}; out=${BASH_REMATCH[1]}
    fi
    [ -n "$code" ] || break
    codes[i]=$code from=$i i=$((i - 1))
  done
  [ $from -lt $k ] || return 1
  for ((i = from; i < k; i++)); do
    [ -n "${parts[i]}" ] || continue
    if [ "${codes[i]}" != 0 ]; then fail_record "${parts[i]}"; else fail_pair "${parts[i]}"; fi
  done
  return 0
}

# fail_shape CMD: a call that worked ran a command in two forms, the new form last:
# `npm test; echo ---; TZ=UTC npm test`, or with `||` or a newline between them. Without exit
# codes, the first form's result is unknown, so the nudge says "if". It is skipped when only &&
# joins the two (the first then worked) or when the last part is piped. The last part also pairs
# with a failure kept from an earlier call. Once per command and session ($sid.shape).
# Succeeds if it handled the call.
fail_shape() {
  local s=$1 sep=$'\037' amp=$'\036' seg pre="" k=0 i q qh qe qx ph pe p="" what="" n new f l
  local brk="" trail=""
  local -a parts joined
  # joined[i]: part i ran only because the one before it worked (&&). An echo, cd or export
  # part in between keeps that only if it was joined by && too.
  s=${s//&&/$sep$amp}; s=${s//||/$sep}; s=${s//;/$sep}; s=${s//$'\n'/$sep}
  s="$s$sep"
  while [ -n "$s" ]; do
    seg=${s%%"$sep"*}; s=${s#*"$sep"}
    n=""; case $seg in "$amp"*) n=1; seg=${seg#"$amp"} ;; esac
    seg=${seg#"${seg%%[![:space:]]*}"}; seg=${seg%"${seg##*[![:space:]]}"}
    case $seg in
      '') continue ;;
      echo|echo[[:space:]]*|printf[[:space:]]*|cd|cd[[:space:]]*|export[[:space:]]*=*)
        case $seg in export*) pre="$pre$seg; " ;; esac
        if [ -z "$n" ]; then brk=1; [ $k -gt 0 ] && trail=1; fi
        continue ;;
    esac
    [ -n "$brk" ] && n=""
    parts[k]="$pre$seg" joined[k]=$n; k=$((k + 1)) brk="" trail=""
  done
  # After the last form, a part joined by ; (`TZ=UTC npm test; echo done`): the call's status
  # is that part's, so it doesn't show that the last form worked.
  [ $k -ge 2 ] && [ -z "$trail" ] || return 1
  q=$((k - 1))
  case ${parts[q]} in *'|'*) return 1 ;; esac
  cmd_head "${parts[q]}" || return 1
  qh=$REPLY qe=$NSIT_CMD_ENV
  # A failure of this command kept from an earlier call: a sure pair.
  f=$NSIT_STATE/$NSIT_SID.fail
  if [ -f "$f" ]; then
    while IFS= read -r l; do
      [ "${l%%"$NSIT_TAB"*}" = "$qh" ] && { fail_pair "${parts[q]}"; return 0; }
    done < "$f"
  fi
  cmd_hash "${parts[q]}"; qx=$REPLY
  for ((i = q - 1; i >= 0; i--)); do
    cmd_head "${parts[i]}" || continue
    [ "$REPLY" = "$qh" ] || continue
    cmd_hash "${parts[i]}"; [ "$REPLY" = "$qx" ] && return 1   # the same form twice
    p=$i; break
  done
  if [ -z "$p" ]; then
    # Another command just before it, which the last one runs with a new setting.
    [ -n "$qe" ] || return 1
    p=$((q - 1))
    cmd_head "${parts[p]}" || return 1
    pe=$NSIT_CMD_ENV new=""
    for n in ${qe//,/ }; do case ",$pe," in *",$n,"*) ;; *) new="$new${new:+, }$n" ;; esac; done
    [ -n "$new" ] || return 1
    ph=$REPLY what="with $new set"
  else
    ph=$qh
    cmd_head "${parts[p]}"; pe=$NSIT_CMD_ENV new=""
    for n in ${qe//,/ }; do case ",$pe," in *",$n,"*) ;; *) new="$new${new:+, }$n" ;; esac; done
    what="in a different form"; [ -n "$new" ] && what="with $new set"
  fi
  # Only && from the first form to the last: the first one worked, so there is no lesson.
  n=""; for ((i = p + 1; i <= q; i++)); do [ -n "${joined[i]}" ] || n=1; done
  [ -n "$n" ] || return 1
  f=$NSIT_STATE/$NSIT_SID.shape
  [ -f "$f" ] && grep -qxF "$qh" "$f" 2>/dev/null && return 0
  state_dir && printf '%s\n' "$qh" >> "$f"
  event pair-call
  say "never-say-it-twice: this call ran \`$ph\`, then \`$qh\` $what, and the call worked. If the first form failed and the difference is how this project really runs it (an environment variable, a flag, a step), keep the lesson with the never-say-it-twice:remember skill, usually in the root CLAUDE.md: what to run, and why the plain form fails. If the first form worked too, or it was a one-off, ignore this note and don't mention it."
  return 0
}

# --- S3: rules brought back by the prompt -------------------------------------------------------

# folder_file FILE: is FILE (project-relative) a folder's instruction file, src/parser/CLAUDE.md?
# Claude Code loads it only once a file in that folder is opened.
folder_file() {
  local d=${1%/*}
  [ "$d" != "$1" ] || return 1
  case $d in .claude|.claude/*|.nsit|.nsit/*) return 1 ;; esac
  case ${1##*/} in CLAUDE.md|CLAUDE.local.md|AGENTS.md) return 0 ;; esac
  return 1
}

# folder_named PROMPT DIR: does the message name the folder? Its path (db/migrations), or its
# last part as a word, singular or plural (migration, checkout), unless that part is generic
# (src, lib, test…) or shorter than 3 letters. nocasematch is on in the caller.
folder_named() {
  local p=$1 d=$2 seg re
  # The path, with a boundary on both sides (`gen` is not in "generate").
  case $d in *[!A-Za-z0-9_./-]*) ;; *)
    re="(^|[^[:alnum:]_.-])${d//./\\.}(/|[^[:alnum:]_-]|$)"
    [[ $p =~ $re ]] && return 0 ;;
  esac
  seg=${d##*/}
  [ ${#seg} -ge 3 ] || return 1
  case $seg in *[!A-Za-z0-9_-]*) return 1 ;; esac
  case $seg in
    src|source|sources|lib|libs|app|apps|test|tests|spec|specs|doc|docs|pkg|packages|internal|public|private|assets|static|scripts|bin|build|dist|out|vendor|include|config|configs|util|utils|common|core|shared|main|modules|components) return 1 ;;
  esac
  [ ${#seg} -gt 4 ] && seg=${seg%s}
  re="(^|[^[:alnum:]])${seg}s?([^[:alnum:]]|$)"
  [[ $p =~ $re ]]
}

# prompt_rules PROMPT: REPLY = the kept rules this message calls for, or "":
#   - task rules (.nsit/tasks.md) whose words= it uses, every time;
#   - folder rules (src/parser/CLAUDE.md) when it names the folder or uses the rule's words=,
#     before any file there is opened: once per session, and not once Claude Code has loaded
#     that file ($sid.loaded, from InstructionsLoaded). $sid.shown keeps the ids shown.
prompt_rules() {
  local p=${1//\\//} id file ln ws w hit re rest l shown="" loaded="" tasks="" folders="" out
  local sf=$NSIT_STATE/$NSIT_SID.shown lf=$NSIT_STATE/$NSIT_SID.loaded
  REPLY=""
  [ -f "$NSIT_STATE/words" ] || return 1
  [ -f "$sf" ] && while IFS= read -r l; do shown="$shown$l$NSIT_NL"; done < "$sf"
  [ -f "$lf" ] && while IFS= read -r l; do loaded="$loaded$l$NSIT_NL"; done < "$lf"
  shopt -s nocasematch
  while IFS="$NSIT_TAB" read -r id file ln ws; do
    [ -n "$id" ] || continue
    hit=""
    if folder_file "$file"; then
      case $NSIT_NL$shown in *"$NSIT_NL$id$NSIT_NL"*) continue ;; esac
      case $NSIT_NL$loaded in *"$NSIT_NL$file$NSIT_NL"*) continue ;; esac
      folder_named "$p" "${file%/*}" && hit=1
    fi
    rest=$ws,
    while [ -z "$hit" ] && [ -n "$rest" ]; do
      w=${rest%%,*}; rest=${rest#*,}
      w=${w//[^A-Za-z0-9 _-]/}
      w=${w#"${w%%[![:space:]]*}"}; w=${w%"${w##*[![:space:]]}"}
      [ ${#w} -ge 3 ] || continue
      re="(^|[^[:alnum:]])$w"
      [[ $p =~ $re ]] && hit=1
    done
    [ -n "$hit" ] || continue
    if folder_file "$file"; then folders="$folders$id$NSIT_TAB$file$NSIT_TAB$ln$NSIT_NL"
    else tasks="$tasks$id$NSIT_TAB$file$NSIT_TAB$ln$NSIT_NL"
    fi
  done < "$NSIT_STATE/words"
  shopt -u nocasematch
  _pr_list "$tasks" ""
  if [ -n "$REPLY" ]; then
    event task-rule
    out="never-say-it-twice: task rules that match this message (kept in .nsit/tasks.md):
$REPLY"
  fi
  _pr_list "$folders" 1
  if [ -n "$REPLY" ]; then
    event folder-rule
    out="${out:+$out$NSIT_NL$NSIT_NL}never-say-it-twice: this message is about a folder with kept rules. Claude Code loads a folder's CLAUDE.md only once a file there is opened, so here they are now. Follow them:
$REPLY"
    state_dir && printf '%s' "$_PR_IDS" >> "$sf"
  fi
  REPLY=$out
  [ -n "$REPLY" ]
}

# _pr_list HITS WHERE: REPLY = "- rule" lines for HITS (id<TAB>file<TAB>line), at most 5; WHERE
# adds the file to each line. _PR_IDS = the ids listed, one per line.
_PR_IDS=""
_pr_list() {
  local hits=$1 l id file ln out="" k=0
  _PR_IDS=""
  while [ -n "$hits" ] && [ $k -lt 5 ]; do
    l=${hits%%"$NSIT_NL"*}; hits=${hits#*"$NSIT_NL"}
    id=${l%%"$NSIT_TAB"*}; l=${l#*"$NSIT_TAB"}; file=${l%%"$NSIT_TAB"*}; ln=${l#*"$NSIT_TAB"}
    rule_at "$file" "$ln" && [ -n "$REPLY" ] || continue
    out="$out- $REPLY${2:+ ($file)}$NSIT_NL"
    _PR_IDS="$_PR_IDS$id$NSIT_NL"
    k=$((k + 1))
  done
  REPLY=${out%"$NSIT_NL"}
}
