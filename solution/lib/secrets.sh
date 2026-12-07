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
# Names of secrets, matched anywhere in a name or a line, without case (_ci). NSIT_SPW is the
# password kind, where a short value counts too. "key", "auth" and "dsn" must stand as a word or
# a part of a name (API_KEY, OAUTH_TOKEN), so "monkey" and "author" don't count.
NSIT_SPW='pass(word|wd|phrase)?([^a-z]|$)|(^|[^a-z])pwd([^a-z]|$)'
NSIT_SWORD="$NSIT_SPW|secret|token|credential|bearer|authorization|api[_ -]?key|(^|[^a-z])keys?([^a-z]|$)|(^|[^a-z])o?auth([^a-z]|$)|(^|[^a-z])dsn([^a-z]|$)"
NSIT_SNOT='tokeniz|bypass|compass|passthrough|passage'
# Words of a line about commits and hashes: a long hex value there is a SHA, not a secret.
NSIT_SHASH='commit|(^|[^a-z])sha([^a-z]|$)|hash|checksum|digest|integrity|revision|fingerprint|(^|[^a-z])rev([^a-z]|$)'
# NAME=value, NAME: value, or "the NAME is value" (groups: 1 name, 2 separator, 4 value).
NSIT_SKV='([A-Za-z_][A-Za-z0-9_.-]*)([[:space:]]*[:=][[:space:]]*|[[:space:]]+([Ii][Ss]|[Ww][Aa][Ss]|[Aa][Rr][Ee])[[:space:]]+)([^[:space:],;`)]+)'
NSIT_SBEARER='(^|[^A-Za-z])([Bb][Ee][Aa][Rr][Ee][Rr]|[Bb][Aa][Ss][Ii][Cc])[[:space:]]+([A-Za-z0-9._~+/=-]{12,})'
NSIT_SLONG='(^|[^A-Za-z0-9])([A-Za-z0-9]{20,})([^A-Za-z0-9]|$)'

# _ci TEXT REGEX: [[ =~ ]] without case. BASH_REMATCH is set as usual.
_ci() {
  local rc=1
  shopt -s nocasematch
  [[ $1 =~ $2 ]] && rc=0
  shopt -u nocasematch
  return $rc
}

# secret_name NAME: succeed if NAME names a secret; REPLY = pw (a password) or key (anything else).
secret_name() {
  REPLY=""
  _ci "$1" "$NSIT_SNOT" && return 1
  if _ci "$1" "$NSIT_SPW"; then REPLY=pw
  elif _ci "$1" "$NSIT_SWORD"; then REPLY=key
  else return 1
  fi
}

# secret_mixed VALUE: at least two digits and two letters, as in a key, never in a plain word.
secret_mixed() {
  local d=${1//[^0-9]/} l=${1//[^A-Za-z]/}
  [ ${#d} -ge 2 ] && [ ${#l} -ge 2 ]
}

# secret_value KIND STYLE NAME VALUE: does VALUE, given to a name of KIND (pw or key), look like
# a real secret? STYLE env (an assignment: API_KEY=…, secret_key_base: …) is read more strictly
# than prose ("the token is …"), where only a long key-like value counts.
secret_value() {
  local k=$1 st=$2 n=$3 v=$4
  v=${v#[\"\']} v=${v%[.:!?]} v=${v%[\"\']}
  secret_placeholder "$v" && return 1
  case $v in
    *://*)   # A URL: its password is the URL check's; only a DSN's key before the @ counts here.
      _ci "$n" '(^|[^a-z])dsn([^a-z]|$)' && [[ $v =~ ://[^/@[:space:]]+@ ]] && return 0
      return 1 ;;
    /*|./*|../*|'~/'*) return 1 ;;   # a path to where it lives
  esac
  _ci "$v" '^(1password|lastpass|bitwarden|keychain|keepass|vault|dotenv|env)$' && return 1
  if [ "$k" = pw ]; then
    [ ${#v} -ge 6 ] && secret_random "$v"
    return
  fi
  [[ $v =~ ^v?[0-9]+(\.[0-9]+)+ ]] && return 1   # a version
  [[ $v =~ ^[0-9]+[A-Za-z]{0,3}$ ]] && return 1  # a number, a duration (300ms)
  if [ "$st" = env ]; then
    [ ${#v} -ge 8 ] && secret_random "$v"
  else
    [ ${#v} -ge 16 ] && secret_mixed "$v"
  fi
}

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
  local nc="" rc
  shopt -q nocasematch && { nc=1; shopt -u nocasematch; }
  _secret_find "$1"; rc=$?
  [ -n "$nc" ] && shopt -s nocasematch
  return $rc
}

_secret_find() {
  local t=$1 s v re e line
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
  # An Authorization header's value: "Bearer <token>", "Basic <base64>".
  s=$t
  while [[ $s =~ $NSIT_SBEARER ]]; do
    v=${BASH_REMATCH[3]} e=${BASH_REMATCH[2]}
    s=${s/"${BASH_REMATCH[0]}"/ }
    secret_placeholder "$v" && continue
    secret_random "$v" || continue
    if _ci "$e" bearer; then REPLY="a bearer token"; else REPLY="basic auth credentials"; fi
    return 0
  done
  # The rest only on lines that name a secret. Over 32 KB (a pasted log), only the first and the
  # last 16 KB: line by line, Git Bash takes about 0.5 ms a line. Writes to kept files are small.
  _ci "$t" "$NSIT_SWORD" || return 1
  [ ${#t} -gt 32768 ] && t="${t:0:16384}"$'\n'"${t:${#t}-16384}"
  case $t in
    *$'\n'*)
      while IFS= read -r line || [ -n "$line" ]; do
        secret_line "${line%$'\r'}" && return 0
      done <<< "$t"
      return 1 ;;
  esac
  secret_line "$t"
}

# secret_line LINE: on one line, a secret's name given a value that looks real (API_KEY=…,
# "the admin password is …", "secret_key_base: …"), or a long key-like word next to a secret's
# name ("the staging token is 8f3a…"). REPLY names the kind, never the value.
secret_line() {
  local l=$1 s n v k st w hl=""
  _ci "$l" "$NSIT_SWORD" || return 1
  _ci "$l" "$NSIT_SHASH" && hl=1   # a line about commits or hashes: a hex value there is a SHA
  s=$l
  while [[ $s =~ $NSIT_SKV ]]; do
    n=${BASH_REMATCH[1]} st=${BASH_REMATCH[2]} v=${BASH_REMATCH[4]}
    s=${s/"${BASH_REMATCH[0]}"/ }
    secret_name "$n" || continue
    k=$REPLY
    [ -n "$hl" ] && [ "$k" = key ] && [[ $v =~ ^[0-9A-Fa-f]{7,}[.]?$ ]] && continue
    # An assignment: a name with _ or in capitals, or an = sign.
    case $st in *=*) st=env ;; *) if [[ $n == *_* ]] || [[ $n =~ ^[A-Z0-9]+$ ]]; then st=env; else st=prose; fi ;; esac
    if secret_value "$k" "$st" "$n" "$v"; then REPLY="a secret value ($n)"; return 0; fi
  done
  # A long key-like word (20+ letters and digits, or 32+ hex) on a line that names a secret.
  # Not on a line about commits or hashes: a SHA there is not a secret.
  [ -n "$hl" ] && return 1
  s=$l
  while [[ $s =~ $NSIT_SLONG ]]; do
    w=${BASH_REMATCH[2]}
    s=${s/"$w"/ }
    secret_mixed "$w" || continue
    secret_placeholder "$w" && continue
    REPLY="a key-like value next to a secret's name"
    return 0
  done
  REPLY=""
  return 1
}

# secret_env_find TEXT DIR: succeed if TEXT holds a secret value from DIR/.env*; REPLY names the
# variable. A value counts when its name looks secret, or when it looks like a long random key.
# Values are compared in memory and never printed.
secret_env_find() {
  local t=$1 d=$2 f line k v min re_key='^[A-Za-z0-9_+/=.-]{20,}$'
  REPLY=""
  for f in "$d/.env" "$d/.env.local" "$d/.env.development" "$d/.env.production" "$d/.env.test" "$d/.env.staging"; do
    [ -f "$f" ] || continue
    while IFS= read -r line || [ -n "$line" ]; do
      line=${line%$'\r'}
      line=${line#export }
      case $line in '#'*|'') continue ;; *=*) ;; *) continue ;; esac
      k=${line%%=*} v=${line#*=}
      v=${v#[\"\']} v=${v%[\"\']}
      min=8; secret_name "$k" && [ "$REPLY" = pw ] && min=6
      [ ${#v} -ge $min ] || continue
      secret_placeholder "$v" && continue
      if secret_name "$k" || { [[ $v =~ $re_key ]] && [[ $v =~ [0-9] ]] && [[ $v =~ [A-Za-z] ]]; }; then
        case $t in *"$v"*) REPLY="the value of $k from ${f##*/}"; return 0 ;; esac
      fi
    done < "$f"
  done
  return 1
}
