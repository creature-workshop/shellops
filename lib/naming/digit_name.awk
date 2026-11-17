# Flags a variable or a register whose name contains a digit. Loaded with
# the scanner runtime: `awk -f scan.awk -f digit_name.awk`.
#
# A positional parameter is only digits, so $1 and ${12} are not names. The
# digit that counts is the variable's own segment, the last one: a digit in
# the module or the function names that function, as likec4 and h1 do. A
# `# digit-name-check: allow` on the line, or within the three lines above
# it, keeps the name. A heredoc body is skipped. Single-quoted text is
# skipped too: the shell does not expand it, so a token there is not a name.

function main(line, code) {
  if (FNR == 1) {
    in_heredoc = 0
    allow_until = 0
  }
  if (in_heredoc) {
    if (closes_heredoc(line)) {
      in_heredoc = 0
    }
    return
  }
  if (line ~ /digit-name-check:[ \t]*allow/) {
    allow_until = FNR + 3
  }
  if (FNR > allow_until) {
    code = code_of(line)
    if (names_a_digit(code)) {
      report()
    }
  }
  if (opens_heredoc(line)) {
    in_heredoc = 1
  }
}

# The line with a comment that starts at the beginning or after a blank
# removed, so a mention in a comment is not a name.
function code_of(line) {
  if (match(line, /(^|[[:space:]])#/)) {
    return substr(line, 1, RSTART - 1)
  }
  return line
}

# LINE with each single-quoted span replaced by spaces. A quote toggles
# the span; the shell has no escape inside one, so the next quote ends it.
function without_single_quotes(line, out, i, n, c, quoted) {
  n = length(line)
  out = ""
  quoted = 0
  for (i = 1; i <= n; i++) {
    c = substr(line, i, 1)
    if (c == "'") {
      quoted = !quoted
      out = out " "
      continue
    }
    if (quoted) {
      out = out " "
    } else {
      out = out c
    }
  }
  return out
}

# True when LINE holds an assignment, a $name or ${name}, or a name after
# export, unset, read or for, and that variable's own segment contains a
# digit.
#
# The patterns are strings. mawk turns a regex constant passed into a
# function into a string of its own, and a '$' in that string is an end
# anchor, so a literal dollar has to be written here.
function names_a_digit(line) {
  line = without_single_quotes(line)
  if (token_has_digit(line, "\\$\\{[A-Za-z_][A-Za-z0-9_]*\\}")) {
    return 1
  }
  if (token_has_digit(line, "\\$[A-Za-z_][A-Za-z0-9_]*")) {
    return 1
  }
  if (token_has_digit(line, "(^|[[:space:];|&({])[A-Za-z_][A-Za-z0-9_]*=")) {
    return 1
  }
  return token_has_digit(line, "(^|[[:space:];|&])(export|unset|read|for)[[:space:]]+[A-Za-z_][A-Za-z0-9_]*")
}

# True when PATTERN matches a token of LINE whose own segment contains a
# digit.
function token_has_digit(line, pattern, __rest, __token) {
  __rest = line
  while (match(__rest, pattern)) {
    __token = substr(__rest, RSTART, RLENGTH)
    if (own_segment_has_digit(__token)) {
      return 1
    }
    if (RLENGTH < 1) {
      return 0
    }
    __rest = substr(__rest, RSTART + RLENGTH)
  }
  return 0
}

# True when TOKEN's variable segment contains a digit. The segment is the
# last one. A digit in an earlier segment names the module or the function.
function own_segment_has_digit(token, __name) {
  if (match(token, /[A-Za-z_][A-Za-z0-9_]*$/)) {
    __name = substr(token, RSTART, RLENGTH)
  } else if (match(token, /[A-Za-z_][A-Za-z0-9_]*/)) {
    __name = substr(token, RSTART, RLENGTH)
  } else {
    return 0
  }
  sub(/^.*__/, "", __name)
  if (__name ~ /[0-9]/) {
    return 1
  }
  return 0
}

function report() {
  printf "%s:%d: %s\n", shown_name(), FNR, "a variable or register name contains a digit"
}

function shown_name() {
  if (fname != "") {
    return fname
  }
  return FILENAME
}

{
  main($0)
}
