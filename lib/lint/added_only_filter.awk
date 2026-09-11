# Reads one check's report on stdin and prints the findings that sit on a line
# the staged diff added, then the report's verdict and hint lines when any
# finding survived. A finding is "<file>:<line>: <why>"; every other line is
# part of the verdict. `added` holds "<file>\t<line>" entries, one per line,
# under every spelling of the file the check might print.
BEGIN {
  entry_count = split(added, entries, "\n")
  for (i = 1; i <= entry_count; i++) {
    if (entries[i] != "") {
      keep[entries[i]] = 1
    }
  }
  found = 0
  verdict_count = 0
}

function is_finding(line) {
  return match(line, /^[^:]+:[0-9]+:/)
}

# The "<file>\t<line>" key of a finding line.
function finding_key(line, __file, __rest) {
  __file = substr(line, 1, index(line, ":") - 1)
  __rest = substr(line, length(__file) + 2)
  return __file "\t" substr(__rest, 1, index(__rest, ":") - 1)
}

is_finding($0) {
  if (finding_key($0) in keep) {
    print
    found = 1
  }
  next
}

{
  verdict[++verdict_count] = $0
}

END {
  if (found) {
    for (i = 1; i <= verdict_count; i++) {
      print verdict[i]
    }
  }
}
