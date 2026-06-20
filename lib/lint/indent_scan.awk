# Heredoc-aware, line-level indentation scanner. Prints one
#   <file>:<lineno>: <message>
# line per offending source line and nothing for clean input; the exit status
# is always 0 (the caller decides severity from the presence of output).
#
# Two rules apply to every line that carries indentation: the leading
# whitespace must contain no hard tabs (unless -v allow_tabs=1), and a leading
# run of spaces must be a multiple of -v width (default 2). Trailing whitespace
# is reported as well. Heredoc bodies are skipped, so doc-comments and embedded
# usage text -- which align prose freely -- are never policed.
#
# Heredoc handling tracks only the terminator word (delimiter matching). It
# never counts parentheses, tracks nesting, or reindents, so -- unlike a
# structural formatter -- it cannot be confused by $(...), inline case/esac,
# multi-line continuations, or quoted programs in a body.

# Emits a finding anchored to the current file and line.
function note(msg) {
  printf "%s:%d: %s\n", FILENAME, FNR, msg
}

# True when LINE closes the open heredoc. A plain heredoc closes on a line equal
# to the terminator word; the <<- form additionally allows leading tabs.
function closes_heredoc(line,   trimmed) {
  if (dashed) {
    trimmed = line
    sub(/^\t+/, "", trimmed)
    return (trimmed == term)
  }
  return (line == term)
}

# Records the heredoc opened on LINE, if any, and returns 1. Recognizes
# `<< WORD`, `<<-WORD`, and the quoted `<<'WORD'` / `<<"WORD"` forms; here-
# strings (<<<) and arithmetic shifts (`<< 2`) are not heredocs and return 0.
function opens_heredoc(line,   rest) {
  if (line ~ /<<</) return 0
  if (line !~ /<<-?[ \t]*["']?[A-Za-z_]/) return 0

  dashed = (line ~ /<<-/)
  rest = line
  sub(/^.*<<-?[ \t]*["']?/, "", rest)
  match(rest, /[A-Za-z_][A-Za-z0-9_]*/)
  term = substr(rest, 1, RLENGTH)
  return 1
}

# Default the indentation width when the caller leaves -v width unset (an empty
# or non-positive value), so the modulo rule below never divides by zero.
BEGIN {
  if (width + 0 <= 0) width = 2
}

# Reset per-file state so a single awk run can scan many files.
FNR == 1 { in_heredoc = 0 }

{
  if (in_heredoc) {
    if (closes_heredoc($0)) in_heredoc = 0
    next
  }

  # The opener line is real code: check its own indentation below, then skip
  # its body on the following lines.
  if (opens_heredoc($0)) in_heredoc = 1

  match($0, /^[ \t]*/)
  indent = substr($0, 1, RLENGTH)

  if (!allow_tabs && index(indent, "\t") > 0)
    note("tab in indentation (use spaces)")
  else if (index(indent, "\t") == 0 && RLENGTH < length($0) && (RLENGTH % width) != 0)
    note("indentation is not a multiple of " width " (" RLENGTH " spaces)")

  if (length($0) > 0 && $0 ~ /[ \t]$/)
    note("trailing whitespace")
}
