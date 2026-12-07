# secrets.sh: does a text hold a secret? Sourced on demand by lib/hooks.sh. Bash builtins only.
# Works on bash 3.2 (macOS) and later.
#
# A kept secret scores 0, so the plugin never lets one into a file it keeps. Every check names
# the kind of secret it found, never the value: messages to Claude must not repeat it.

# Known token shapes: high confidence, no placeholder looks like them. Kept in variables, so
# that bash 3.2 and 5 read the regexes the same way.
NSIT_SK=(
  "a GitHub token|(^|[^A-Za-z0-9_])(gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,})"
  "an AWS access key|(^|[^A-Za-z0-9])(AKIA|ASIA)[A-Z0-9]{16}([^A-Za-z0-9]|$)"
  "a Slack token|(^|[^A-Za-z0-9_])xox[abprs]-[A-Za-z0-9-]{10,}"
  "an API key (sk-...)|(^|[^A-Za-z0-9_-])sk-[A-Za-z0-9_-]{20,}"
  "a Stripe key|(^|[^A-Za-z0-9_])[rs]k_(live|test)_[A-Za-z0-9]{16,}"
  "a Google API key|AIza[0-9A-Za-z_-]{35}"
  "a GitLab token|glpat-[A-Za-z0-9_-]{20,}"
  "a private key|-----BEGIN [A-Z ]*PRIVATE KEY-----"
  "a JSON web token|(^|[^A-Za-z0-9_])eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}"
)
NSIT_SURL='[A-Za-z][A-Za-z0-9+.-]*://[^/:@[:space:]]+:([^/@[:space:]]+)@'
NSIT_SNAME='[Ss][Ee][Cc][Rr][Ee][Tt]|[Tt][Oo][Kk][Ee][Nn]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Pp][Aa][Ss][Ss][Ww][Dd]|[Pp][Ww][Dd]|[Aa][Pp][Ii]_?[Kk][Ee][Yy]|[Pp][Rr][Ii][Vv][Aa][Tt][Ee]_?[Kk][Ee][Yy]|[Aa][Cc][Cc][Ee][Ss][Ss]_?[Kk][Ee][Yy]|[Cc][Rr][Ee][Dd][Ee][Nn][Tt][Ii][Aa][Ll][Ss]?'
NSIT_SKV="([A-Za-z0-9_]*($NSIT_SNAME))[[:space:]]*[:=][[:space:]]*([^[:space:],;\`)]+)"

# secret_placeholder VALUE: succeed if VALUE is a placeholder, not a real secret.
secret_placeholder() {
  local v=$1 r=1
  v=${v#[\"\']} v=${v%[\"\']}
  shopt -s nocasematch
  case $v in
    ''|'$'*|'<'*|'{'*|'%'*|*'...'*|*'***'*|*xxx*|your*|*_here|*example*|changeme|change_me|redacted|password|passwd|pass|secret|token|value|none|null|dummy|fake|placeholder) r=0 ;;
  esac
  shopt -u nocasematch
  # A run of one character ("********", "00000000").
  [ $r -ne 0 ] && [ -z "${v//"${v:0:1}"/}" ] && r=0
  return $r
}

# secret_random VALUE: succeed if VALUE looks like a password or key rather than a word: it has a
# digit or a symbol, or upper-case letters after the first one.
secret_random() {
  local v=$1
  [[ $v =~ [0-9] ]] && return 0
  [[ $v =~ [^A-Za-z] ]] && return 0
  [[ ${v:1} =~ [A-Z] ]] && [[ $v =~ [a-z] ]]
}

# secret_find TEXT: succeed if TEXT holds what looks like a secret; REPLY names its kind.
secret_find() {
  local t=$1 s v re e
  REPLY=""
  for e in "${NSIT_SK[@]}"; do
    re=${e#*|}
    if [[ $t =~ $re ]]; then REPLY=${e%%|*}; return 0; fi
  done
  # A URL with a password: a scheme, then user:password, then an at sign and the host.
  s=$t
  while [[ $s =~ $NSIT_SURL ]]; do
    v=${BASH_REMATCH[1]}
    secret_placeholder "$v" || { REPLY="a URL with a password"; return 0; }
    s=${s/"${BASH_REMATCH[0]}"/ }
  done
  # NAME=value or NAME: value, where NAME ends like a secret's name and the value looks random.
  s=$t
  while [[ $s =~ $NSIT_SKV ]]; do
    e=${BASH_REMATCH[1]} v=${BASH_REMATCH[3]}
    s=${s/"${BASH_REMATCH[0]}"/ }
    v=${v#[\"\']} v=${v%[\"\']}
    [ ${#v} -ge 8 ] || continue
    secret_placeholder "$v" && continue
    secret_random "$v" || continue
    REPLY="a secret value ($e)"
    return 0
  done
  return 1
}

# secret_env_find TEXT DIR: succeed if TEXT holds a secret value from DIR/.env*; REPLY names the
# variable. A value counts when its name looks secret, or when it looks like a long random key.
# Values are compared in memory and never printed.
secret_env_find() {
  local t=$1 d=$2 f line k v re_name="($NSIT_SNAME)" re_key='^[A-Za-z0-9_+/=.-]{20,}$'
  REPLY=""
  for f in "$d/.env" "$d/.env.local" "$d/.env.development" "$d/.env.production" "$d/.env.test" "$d/.env.staging"; do
    [ -f "$f" ] || continue
    while IFS= read -r line || [ -n "$line" ]; do
      line=${line%$'\r'}
      line=${line#export }
      case $line in '#'*|'') continue ;; *=*) ;; *) continue ;; esac
      k=${line%%=*} v=${line#*=}
      v=${v#[\"\']} v=${v%[\"\']}
      [ ${#v} -ge 8 ] || continue
      secret_placeholder "$v" && continue
      if [[ $k =~ $re_name ]] || { [[ $v =~ $re_key ]] && [[ $v =~ [0-9] ]] && [[ $v =~ [A-Za-z] ]]; }; then
        case $t in *"$v"*) REPLY="the value of $k from ${f##*/}"; return 0 ;; esac
      fi
    done < "$f"
  done
  return 1
}
