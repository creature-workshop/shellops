# Scans a whole source file and emits "<file>:<lineno>:<line>" for each raw
# jq/opx command-position call. A `# structs-lint: allow` marker exempts its own
# line and the next three. Pair with raw_backend.awk: `awk -f raw_backend.awk -f
# scan_file.awk <file>`.
/structs-lint:[[:space:]]*allow/ { allow_until = NR + 3 }
{
  stripped = $0
  sub(/#.*/, "", stripped)
  if (lint_is_raw_backend(stripped) && NR > allow_until) {
    printf "%s:%d:%s\n", FILENAME, NR, $0
  }
}
