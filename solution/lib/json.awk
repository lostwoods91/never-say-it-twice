# json.awk: tier 2 JSON reader in portable awk (POSIX awk, gawk, mawk, BSD awk).
#
#   LC_ALL=C awk -f json.awk < payload.json
#       prints one line per scalar: path<TAB>value, where the value has \ newline tab CR
#       escaped as \\ \n \t \r so every record stays on one line.
#       Paths join object keys with "." and array items with [i], e.g. tool_input.edits[0].old_string
#   LC_ALL=C awk -v want=tool_input.content -f json.awk < payload.json
#       prints only that value, fully decoded (newlines and all), with no newline added.
#       Exit status 1 if the path is not there.
#   -v maxlen=N   in the flat mode, cut values longer than N bytes.
#
# Run it with LC_ALL=C so strings are bytes in every awk; \uXXXX escapes are written as UTF-8.

BEGIN { RS = "\001" }   # valid JSON never holds a raw control character: read all input as one record
{ s = s $0 }
END {
  n = length(s); pos = 1; found = 0; idx = 0
  parse_value("")
  if (want != "" && !found) exit 1
}

function skip_ws(   c) {
  while (pos <= n) {
    c = substr(s, pos, 1)
    if (c == " " || c == "\t" || c == "\n" || c == "\r") pos++
    else break
  }
}

function parse_value(path,   c) {
  skip_ws()
  if (pos > n) return
  c = substr(s, pos, 1)
  if (c == "{") parse_object(path)
  else if (c == "[") parse_array(path)
  else if (c == "\"") emit(path, parse_string())
  else emit(path, parse_literal())
}

function parse_object(path,   key, p2, c) {
  pos++
  skip_ws()
  if (substr(s, pos, 1) == "}") { pos++; return }
  while (pos <= n) {
    skip_ws()
    if (substr(s, pos, 1) != "\"") { pos = n + 1; return }   # not JSON: stop
    key = parse_string()
    skip_ws(); pos++                                          # the ":"
    p2 = (path == "" ? key : path "." key)
    parse_value(p2)
    skip_ws(); c = substr(s, pos, 1); pos++
    if (c != ",") return                                      # "}" or the end
  }
}

function parse_array(path,   i, c) {
  pos++
  skip_ws()
  if (substr(s, pos, 1) == "]") { pos++; return }
  i = 0
  while (pos <= n) {
    parse_value(path "[" i "]")
    i++
    skip_ws(); c = substr(s, pos, 1); pos++
    if (c != ",") return                                      # "]" or the end
  }
}

function parse_string(   out, c, e, start, cp, cp2) {
  pos++                                                       # the opening quote
  out = ""; start = pos
  while (pos <= n) {
    c = substr(s, pos, 1)
    if (c == "\"") { out = out substr(s, start, pos - start); pos++; return out }
    if (c == "\\") {
      out = out substr(s, start, pos - start)
      e = substr(s, pos + 1, 1)
      if (e == "n") out = out "\n"
      else if (e == "t") out = out "\t"
      else if (e == "r") out = out "\r"
      else if (e == "b") out = out "\b"
      else if (e == "f") out = out "\f"
      else if (e == "u") {
        cp = hex4(substr(s, pos + 2, 4)); pos += 4
        if (cp >= 55296 && cp <= 56319 && substr(s, pos + 2, 2) == "\\u") {   # surrogate pair
          cp2 = hex4(substr(s, pos + 4, 4))
          if (cp2 >= 56320 && cp2 <= 57343) { cp = 65536 + (cp - 55296) * 1024 + (cp2 - 56320); pos += 6 }
        }
        out = out utf8(cp)
      }
      else out = out e                                        # \" \\ \/ and anything else
      pos += 2; start = pos
      continue
    }
    pos++
  }
  return out substr(s, start)
}

function parse_literal(   start, c) {
  start = pos
  while (pos <= n) {
    c = substr(s, pos, 1)
    if (c == "," || c == "}" || c == "]" || c == " " || c == "\t" || c == "\n" || c == "\r") break
    pos++
  }
  return substr(s, start, pos - start)
}

function hex4(h,   i, d, v) {
  v = 0
  for (i = 1; i <= 4; i++) {
    d = index("0123456789abcdef", tolower(substr(h, i, 1))) - 1
    if (d < 0) return 63                                      # "?" for a broken escape
    v = v * 16 + d
  }
  return v
}

function utf8(cp) {
  if (cp == 0) return ""
  if (cp < 128) return sprintf("%c", cp)
  if (cp < 2048) return sprintf("%c%c", 192 + int(cp / 64), 128 + cp % 64)
  if (cp < 65536) return sprintf("%c%c%c", 224 + int(cp / 4096), 128 + int(cp / 64) % 64, 128 + cp % 64)
  return sprintf("%c%c%c%c", 240 + int(cp / 262144), 128 + int(cp / 4096) % 64, 128 + int(cp / 64) % 64, 128 + cp % 64)
}

function replace_all(str, from, to,   out, i, L) {
  out = ""; L = length(from)
  while ((i = index(str, from)) > 0) { out = out substr(str, 1, i - 1) to; str = substr(str, i + L) }
  return out str
}

function emit(path, v) {
  if (want != "") {
    if (!found && path == want) { printf "%s", v; found = 1 }
    return
  }
  if (maxlen > 0 && length(v) > maxlen) v = substr(v, 1, maxlen) "...[cut]"
  if (index(v, "\\")) v = replace_all(v, "\\", "\\\\")
  if (index(v, "\n")) v = replace_all(v, "\n", "\\n")
  if (index(v, "\t")) v = replace_all(v, "\t", "\\t")
  if (index(v, "\r")) v = replace_all(v, "\r", "\\r")
  print path "\t" v
}
