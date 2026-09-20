# Flags an awk program that exits with an answer while it still has input to
# read. A reader that exits early closes the pipe on a writer still writing;
# the writer dies on SIGPIPE, and under pipefail the pipeline fails with 141
# although the answer was right. Whether the writer had finished is scheduling,
# so the failure comes and goes. The remedy is to record the answer, skip the
# remaining lines, and exit from END.
#
#   { quoted = is_quoted($0); exit }        ->  finding
#   { quoted = is_quoted($0); decided = 1 } ->  clean, with `decided { next }` above
#
# Not findings:
#   - an exit inside END, where the input is already read, or inside BEGIN,
#     which runs before any of it is;
#   - an error exit, `exit` followed by a non-zero number: that pipeline fails
#     either way;
#   - an exit with `# early-exit-check: allow` within the three lines above it.
#
# Strings, regexes and `#` comments are blanked before a line is read. `/`
# starts a regex after an operator or delimiter and is division elsewhere; when
# that guess is wrong the detector misses a finding rather than inventing one.
#
# Load the shared emitter first: `awk -f scan.awk -f awk_early_exit.awk`.

function is_ident_char(c) {
  return (c ~ /[A-Za-z0-9_]/)
}

# True when a `/` that follows PREV, the last code character that was not a
# space, opens a regex rather than divides.
function opens_regex(prev) {
  return (prev == "" || prev ~ /[-(,{};!~&|=<>+*%?:]/)
}

# LINE with every string, regex and comment turned to spaces, so that a word or
# a brace found in what remains is code.
#
#   if (s == "exit") { n++ }  # exit here  ->  if (s ==       ) { n++ }
function code_of(line, __out, __i, __n, __c, __prev, __closer, __escaped) {
  __n = length(line)
  __closer = ""
  for (__i = 1; __i <= __n; __i++) {
    __c = substr(line, __i, 1)
    if (__closer != "") {
      __out = __out " "
      if (__escaped) {
        __escaped = 0
      } else if (__c == "\\") {
        __escaped = 1
      } else if (__c == __closer) {
        __closer = ""
      }
      continue
    }
    if (__c == "#") {
      break
    }
    if (__c == "\"" || (__c == "/" && opens_regex(__prev))) {
      __closer = __c
      __out = __out " "
      continue
    }
    __out = __out __c
    if (__c != " " && __c != "\t") {
      __prev = __c
    }
  }
  return __out
}

# The kind of top-level item CODE opens: "begin", "end", "function" or "rule".
function item_kind(code) {
  if (code ~ /^BEGIN([^A-Za-z0-9_]|$)/) {
    return "begin"
  }
  if (code ~ /^END([^A-Za-z0-9_]|$)/) {
    return "end"
  }
  if (code ~ /^function[ \t]/) {
    return "function"
  }
  return "rule"
}

# What follows the first `exit` word in CODE, trimmed, or "-" when CODE holds
# no such word.
#
#   found = 1; exit !found  ->  "!found"
function exit_operand(code, __rest, __at, __before, __after) {
  __rest = code
  while ((__at = index(__rest, "exit")) > 0) {
    __before = (__at == 1 ? "" : substr(__rest, __at - 1, 1))
    __after = substr(__rest, __at + 4, 1)
    __rest = substr(__rest, __at + 4)
    if (!is_ident_char(__before) && !is_ident_char(__after)) {
      sub(/^[ \t]+/, "", __rest)
      sub(/[ \t;}]+.*$/, "", __rest)
      return __rest
    }
  }
  return "-"
}

# True when OPERAND is a non-zero number, the spelling of an error exit.
function is_error_status(operand) {
  return (operand ~ /^[0-9]+$/ && operand + 0 != 0)
}

function is_allow_marker(line) {
  return (line ~ /early-exit-check:[ \t]*allow/)
}

function exit_allowed() {
  return (allow_at != 0 && allow_at >= FNR - 3 && allow_at < FNR)
}

function reset_file_state() {
  depth = 0
  kind = ""
  allow_at = 0
}

# Moves DEPTH by the braces CODE holds.
function track_braces(code, __opens, __closes, __copy) {
  __copy = code
  __opens = gsub(/\{/, "", __copy)
  __closes = gsub(/\}/, "", __copy)
  depth += __opens - __closes
  if (depth < 0) {
    depth = 0
  }
}

function reads_no_more_input() {
  return (kind == "begin" || kind == "end")
}

FNR == 1 { reset_file_state() }

is_allow_marker($0) { allow_at = FNR }

{
  code = code_of($0)
  if (depth == 0 && code ~ /[^ \t]/) {
    kind = item_kind(code)
  }

  operand = exit_operand(code)
  if (operand != "-" && !reads_no_more_input() && !is_error_status(operand) && !exit_allowed()) {
    note(FNR, "exit with input left to read; record the answer, skip the remaining lines, and exit from END")
  }

  track_braces(code)
}
