# What a comment-stripped shell line spells about booleans, shared by the
# boolean_literal and boolean_branch detectors so both draw the same line
# between a literal answer and a branch that prints one. Loaded between the
# runtime and a detector:
#   `awk -f lib/lint/scan.awk -f booleans.awk -f <detector>.awk -f boundary_scan.awk`
#
# A detector that uses these calls reset_booleans on a file's first line and
# remember_line after judging each line. Between them the library keeps `prev`,
# the last non-blank line seen, and the `if` nesting: `depth`, with the head
# line of each open `if` in head_line[depth] / head_text[depth].

# True when LINE prints a bare true or false in command position -- at the
# start of a line, pipeline, subshell, case arm or branch: printf or echo,
# with or without -n, a '%s' or '%s\n' format, quotes, or a trailing \n.
function spells_boolean(line) {
  return line ~ /(^|[;&|(){]|[[:space:]](then|else|do))[[:space:]]*(printf|echo)[[:space:]]+(-n[[:space:]]+)?(['"]%s(\\n)?['"][[:space:]]+)?['"]?(true|false)(\\n)?['"]?([[:space:]]|[;&|)]|$)/
}

# LINE without leading and trailing whitespace.
function trimmed(line) {
  sub(/^[[:space:]]+/, "", line)
  sub(/[[:space:]]+$/, "", line)
  return line
}

# True when LINE opens a branch body: it ends in `then`, or is `then` or `else`
# on its own.
function opens_branch(line, __t) {
  __t = trimmed(line)
  return (__t ~ /(^|[;[:space:]])then$/ || __t == "else")
}

# True when LINE is a branch head: it starts with if, elif, then or else.
function heads_branch(line) {
  return line ~ /^[[:space:]]*(if|elif|then|else)([[:space:]]|$)/
}

# True when LINE starts with `if`, opening a new if of its own.
function heads_if(line) {
  return line ~ /^[[:space:]]*if[[:space:]]/
}

# True when LINE sits where a branch body starts: on a branch head, or right
# after a line that opened one. A boolean there belongs to the boolean_branch
# detector; any other belongs to boolean_literal.
function in_branch_body(line) {
  return (heads_branch(line) || opens_branch(prev))
}

# The `if` openers on LINE minus its `fi` closers: +1 for a head, -1 for a
# close, 0 for a line that does both or neither.
function if_delta(line, __n) {
  __n = 0
  if (line ~ /(^|[;&|(]|[[:space:]](then|else|do))[[:space:]]*if[[:space:]]/) {
    __n++
  }
  if (line ~ /(^|[;&|(]|[[:space:]])fi([[:space:]]*[;&|)]|[[:space:]]*$)/) {
    __n--
  }
  return __n
}

# Forgets the previous file's lines and nesting.
function reset_booleans() {
  prev = ""
  depth = 0
  flagged_head = 0
}

# Advances prev and the if nesting past LINE. A blank line leaves prev alone,
# so a body separated from its `then` by one still reads as a body.
function remember_line(line, __delta) {
  __delta = if_delta(line)
  if (__delta > 0) {
    depth++
    head_line[depth] = FNR
    head_text[depth] = line
  } else if (__delta < 0 && depth > 0) {
    depth--
  }
  if (trimmed(line) != "") {
    prev = line
  }
}
