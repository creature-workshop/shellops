# Reads a unified diff and emits each added (+) line that introduces a raw
# jq/opx command-position call, indented two spaces. Added lines carrying a
# `# structs-lint: allow` marker are exempt. Pair with raw_backend.awk: `awk -f
# raw_backend.awk -f scan_diff.awk`.
/^\+\+\+/ { next }
/^\+/ {
  line = substr($0, 2)
  if (line ~ /structs-lint:[[:space:]]*allow/) next
  sub(/#.*/, "", line)
  if (lint_is_raw_backend(line)) print "  " line
}
