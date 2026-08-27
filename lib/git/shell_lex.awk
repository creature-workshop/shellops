# Splits shell commands into words for the classifiers, reading them the way
# the shell itself would:
#
#   - text inside quotes joins one word and can never start a command
#   - ; & | ( ) begin a new sub-command (a "segment"), except inside quotes
#   - everything between a <<EOF and its closing EOF line is skipped whole
#
# So a classifier only judges real commands: `git push origin main` typed as
# a command matches, while the same text inside an echo argument, a quoted
# JSON payload, or a heredoc script is data and never will. Load this file
# first (awk -f shell_lex.awk -f <classifier>.awk); per record it fills
# words[1..nwords] with seg[1..nwords] segment ids, and its skip rule runs
# for every classifier loaded after it.

in_heredoc != "" {
  trimmed = $0
  gsub(/^[ \t]+|[ \t]+$/, "", trimmed)
  if (trimmed == in_heredoc) {
    in_heredoc = ""
  }
  next
}

{
  shell_lex($0)
  note_heredoc_open()
}

# Fill words[1..nwords] and their segment ids seg[1..nwords] from one record.
function shell_lex(line, __i, __n) {
  reset_lex()
  __n = length(line)
  for (__i = 1; __i <= __n; __i++) {
    __i += lex_char(line, __i)
  }
  flush_word()
}

function reset_lex() {
  nwords = 0
  nsegs = 1
  seg_open = 0
  lex_quote = ""
  lex_tok = ""
}

# Consume the character at position i; returns how many extra characters were
# taken (an escape takes its follower).
function lex_char(line, i, __c) {
  __c = substr(line, i, 1)
  if (lex_quote != "") {
    return quoted_char(line, i, __c)
  }
  if (__c == "'" || __c == "\"") {
    lex_quote = __c
    return 0
  }
  if (__c == "\\") {
    lex_tok = lex_tok substr(line, i + 1, 1)
    return 1
  }
  if (__c == " " || __c == "\t") {
    flush_word()
    return 0
  }
  if (is_operator(__c)) {
    cut_segment()
    return 0
  }
  lex_tok = lex_tok __c
  return 0
}

# A character inside quotes: the closer ends the quote, a double-quote
# backslash escapes, anything else joins the word.
function quoted_char(line, i, c) {
  if (c == lex_quote) {
    lex_quote = ""
    return 0
  }
  if (lex_quote == "\"" && c == "\\") {
    lex_tok = lex_tok substr(line, i + 1, 1)
    return 1
  }
  lex_tok = lex_tok c
  return 0
}

function is_operator(c) {
  return c == ";" || c == "&" || c == "|" || c == "(" || c == ")"
}

function cut_segment() {
  flush_word()
  if (seg_open) {
    nsegs++
    seg_open = 0
  }
}

function flush_word() {
  if (lex_tok != "") {
    nwords++
    words[nwords] = lex_tok
    seg[nwords] = nsegs
    seg_open = 1
  }
  lex_tok = ""
}

# Arm the heredoc skip when this record's words open one: <<WORD as one word
# (its quotes already bound away), or << followed by the delimiter word.
function note_heredoc_open(__i, __delim) {
  for (__i = 1; __i <= nwords; __i++) {
    if (words[__i] == "<<" || words[__i] == "<<-") {
      in_heredoc = words[__i + 1]
      return
    }
    if (words[__i] ~ /^<<-?./) {
      __delim = words[__i]
      sub(/^<<-?/, "", __delim)
      in_heredoc = __delim
      return
    }
  }
}

# The index of segment s's command word — the first word that is not an
# environment assignment or a command wrapper — or 0 when the segment is
# empty.
function command_index(s, __i) {
  for (__i = 1; __i <= nwords; __i++) {
    if (seg[__i] != s) {
      continue
    }
    if (words[__i] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) {
      continue
    }
    if (is_wrapper(words[__i])) {
      continue
    }
    return __i
  }
  return 0
}

function is_wrapper(word) {
  return word == "sudo" || word == "doas" || word == "env" || \
    word == "command" || word == "exec" || word == "nohup" || \
    word == "nice" || word == "time"
}

# True when the word names the given program, bare or path-qualified.
function is_program(word, name) {
  return word == name || word ~ ("/" name "$")
}
