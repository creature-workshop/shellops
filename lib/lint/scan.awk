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

# Emits a finding as "<name>:<line>: <message>" anchored to <line>. The display
# name is -v fname when set, else the current FILENAME.
function note(line, msg) {
  printf "%s:%d: %s\n", (fname == "" ? FILENAME : fname), line, msg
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
