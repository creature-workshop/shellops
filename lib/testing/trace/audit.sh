#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/testing/resolver.sh"

: <<'DOC'
Auditing the static selection against the trace map: every file a test was
seen to read is a file whose change must select that test, and a pair the
static selection does not answer for is a dependency no scanner saw.

  testing__trace__audit   the findings, grouped by file
DOC

__testing__trace__AUDIT="$SHELLOPS_DIR/lib/testing/trace/audit.jq"

: <<'DOC'
The findings of a map against the attached areas: per file, the area it
falls under and the tests that read it and that a change to it would not
select. Empty when the static selection answers for every read.

  testing__trace__audit "$map" "$attached"
  ->  [{"file": ".envrc", "area": "repo.envrc", "tests": ["test/a.bats"]}]

args:
  $1  The trace map (from testing__trace__latest_map)
  $2  The attached areas (from testing_attach_tests)
DOC
testing__trace__audit() {
  __testing_resolver__fits_argv "the attached areas" "$2" || return 1
  @jq "$__testing__trace__AUDIT" "$1" \
    -L "$SHELLOPS_DIR/lib/testing/jq" \
    --argjson areas "$2"
}
