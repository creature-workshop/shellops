# Flags a call to base64, sha256sum or uuidgen, which POSIX does not
# define and which lib/bytes, lib/digest and lib/random stand in for.
# Loaded with the scanner runtime: `awk -f scan.awk -f posix_tool.awk`.
#
# Heredoc bodies and comments are skipped, so a doc that names a tool is
# not a call. A name counts only where a command starts: at the start of a
# line, or after a pipe, a semicolon, an ampersand, a parenthesis or `$(`.
# A `# posix-tools-check: allow` on the line, or within the three lines
# above it, keeps the call.

function main(line, __tool) {
  if (in_heredoc) {
    if (closes_heredoc(line)) {
      in_heredoc = 0
    }
    return
  }
  if (line ~ /posix-tools-check:[ \t]*allow/) {
    allow_until = FNR + 3
  }
  __tool = called_tool(without_comment(line))
  if (__tool != "" && FNR > allow_until) {
    printf "%s:%d: %s\n", shown_name(), FNR, advice(__tool)
  }
  if (opens_heredoc(line)) {
    in_heredoc = 1
  }
}

# The line up to its comment: a # at the start of the line or after a
# blank.
function without_comment(line) {
  sub(/(^|[ \t])#.*$/, "", line)
  return line
}

# The tool the line calls, or "" when it calls none of the three.
function called_tool(line) {
  if (!match(line, /(^|[;&|(])[ \t]*(base64|sha256sum|uuidgen)([ \t;|&)]|$)/)) {
    return ""
  }
  line = substr(line, RSTART, RLENGTH)
  gsub(/[^a-z0-9]/, "", line)
  return line
}

# What to call in place of the tool.
function advice(tool) {
  if (tool == "base64") {
    return "base64 is not a POSIX tool; bytes__base64 and bytes__of_base64 do its work"
  }
  if (tool == "uuidgen") {
    return "uuidgen is not a POSIX tool; random__uuid prints a UUID"
  }
  return "sha256sum is not a POSIX tool; digest__sha256 hashes a string or a small file"
}

# The name the finding carries: the one the caller gave with -v fname, or
# the file's own.
function shown_name() {
  if (fname != "") {
    return fname
  }
  return FILENAME
}

FNR == 1 {
  in_heredoc = 0
  allow_until = 0
}

{ main($0) }
