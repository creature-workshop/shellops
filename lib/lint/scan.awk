# Shared runtime for the lib/lint scanners, loaded alongside a detector:
# `awk -f scan.awk -f <detector>.awk`. Provides heredoc-body tracking (so a
# detector skips heredoc bodies, where aligned prose, literal #, and embedded
# code are never policed) and the finding emitter shared by every detector.
#
# Heredoc tracking is by terminator word only (delimiter matching): it never
# counts parentheses, tracks nesting, or reindents, so -- unlike a structural
# formatter -- it cannot be confused by $(...), inline case/esac, multi-line
# continuations, or quoted programs in a body. The detector drives the `dashed`
# and `term` state: set in_heredoc=1 after opens_heredoc returns 1, and clear it
# once closes_heredoc returns 1.

# The display name for findings: -v fname when set, else the current FILENAME.
function display_name() {
  return (fname == "" ? FILENAME : fname)
}

# Emits a finding as "<name>:<line>: <message>" anchored to <line>.
function note(line, msg) {
  printf "%s:%d: %s\n", display_name(), line, msg
}

# True when LINE is a `#` comment and nothing else. Shared so every detector
# draws the line between a comment and code in the same place.
function is_comment(line) {
  return (line ~ /^[ \t]*#/)
}

# A function-definition opener: `name() ...` or `function name ...`. The name
# class is permissive enough to cover the @-sigil structs verbs (@get(), ...).
# Shared so every detector draws the line between preamble and body in the same
# place -- two spellings would let one detector see a function where another
# sees none, and nothing in the output would show the disagreement.
function is_func_def(line, __name_then_parens, __function_keyword) {
  __name_then_parens = "^[ \t]*[A-Za-z_@][A-Za-z0-9_@]*[ \t]*\\(\\)"
  __function_keyword = "^[ \t]*function[ \t]+[A-Za-z_@]"
  return (line ~ __name_then_parens || line ~ __function_keyword)
}

# True when LINE closes the open heredoc. A plain heredoc closes on a line equal
# to the terminator word; the <<- form additionally allows leading tabs.
function closes_heredoc(line, __trimmed) {
  if (dashed) {
    __trimmed = line
    sub(/^\t+/, "", __trimmed)
    return (__trimmed == term)
  }
  return (line == term)
}

# Records the heredoc opened on LINE, if any, and returns 1. Recognizes
# `<< WORD`, `<<-WORD`, and the quoted `<<'WORD'` / `<<"WORD"` forms; here-
# strings (<<<) and arithmetic shifts (`<< 2`) are not heredocs and return 0.
function opens_heredoc(line, __rest) {
  if (line ~ /<<</) {
    return 0
  }
  if (line !~ /<<-?[ \t]*["']?[A-Za-z_]/) {
    return 0
  }

  dashed = (line ~ /<<-/)
  __rest = line
  sub(/^.*<<-?[ \t]*["']?/, "", __rest)
  match(__rest, /[A-Za-z_][A-Za-z0-9_]*/)
  term = substr(__rest, 1, RLENGTH)
  return 1
}
