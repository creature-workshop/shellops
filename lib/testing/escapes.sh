#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
Would-be escapes: the failing tests a narrowed selection would have skipped.

A full-suite failure whose test the record's selection did not include is a
mapping bug -- selection would have gone green while the suite went red. The
comparison is per pipeline: the record says what the run was allowed to
select, the junit reports say what actually failed, and both come from the
same review's run.
DOC

__testing_escapes__DIR="$SHELLOPS_DIR/lib/testing"

:<<'DOC'
The test files a directory of junit reports marks failed, as a struct array,
deduplicated across reports. Paths read as the runner was invoked, so a suite
run from the repo root reports repo-relative files. An absent directory or one
holding no reports yields the empty array.

Usage: testing_escapes_failed_tests ".ops/cache/test-reports"
DOC
testing_escapes_failed_tests() {
  if [ ! -d "$1" ]; then
    @arr
    return 0
  fi

  __testing_escapes__failed_tests__lines="$(
    cat "$1"/*.xml 2>/dev/null \
    | awk -f "$__testing_escapes__DIR/junit_failures.awk" \
    || true
  )"
  @split "$__testing_escapes__failed_tests__lines"
}

:<<'DOC'
The would-be escapes for one run: the failed tests the record's selection did
not include, sorted. A record that did not narrow has none.

  $1 record   $2 failed tests (struct array)

Usage: testing_escapes "$record" "$failed"
DOC
testing_escapes() {
  @jq "$__testing_escapes__DIR/escapes.jq" "$1" --argjson failed "$2"
}
