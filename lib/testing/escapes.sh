#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
Would-be escapes: the failing tests a narrowed selection would have skipped.

A full-suite failure whose test the record's selection did not include is a
mapping bug -- selection would have gone green while the suite went red. The
comparison is per pipeline and per suite: the record says what each suite's
run was allowed to select and how its runner spells a JUnit classname (its
escape_key), the suite's junit reports say what actually failed, and both come
from the same review's run.
DOC

__testing_escapes__DIR="$SHELLOPS_DIR/lib/testing"

:<<'DOC'
The classnames a directory of junit reports marks failed, as a struct array,
deduplicated across reports. A classname reads as the runner wrote it: a test
file for bats, a package with an optional ::binary suffix for nextest. An
absent directory or one holding no reports yields the empty array.

Usage: testing_escapes_failed_tests ".ops/cache/test-reports/unit"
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
The join keys a directory of junit reports marks failed, read under one
escape-key strategy: the classnames themselves under file-path, their package
half under package.

  testing_escapes_failed_keys reports/engine package  ->  ["cli","errors"]

  $1 reports directory   $2 escape key (file-path or package)
DOC
testing_escapes_failed_keys() {
  @jq "$__testing_escapes__DIR/escape_keys.jq" \
    "$(testing_escapes_failed_tests "$1")" \
    --arg key "$2"
}

:<<'DOC'
The failed join keys of every suite the record ran, read out of that suite's
own report directory (<reports>/<suite>) under the escape_key its row names,
as an object keyed by suite. A suite without a report directory has no
failures.

  testing_escapes_failed_by_suite .ops/cache/test-reports "$record"
  -> {"unit": ["test/a.bats"], "engine": ["errors"]}

  $1 reports directory   $2 record
DOC
testing_escapes_failed_by_suite() {
  __testing_escapes__by_suite__rows="$(@get "$2" '.suites' "$(@arr)")"
  __testing_escapes__by_suite__count="$(@len "$__testing_escapes__by_suite__rows")"
  __testing_escapes__by_suite__i=0
  __testing_escapes__by_suite__acc="$(@obj)"

  while [ "$__testing_escapes__by_suite__i" -lt "$__testing_escapes__by_suite__count" ]; do
    __testing_escapes__by_suite__row="$(@get "$__testing_escapes__by_suite__rows" ".[$__testing_escapes__by_suite__i]")"
    __testing_escapes__by_suite__i=$((__testing_escapes__by_suite__i + 1))
    __testing_escapes__by_suite__acc="$(__testing_escapes__absorb_suite \
      "$__testing_escapes__by_suite__acc" \
      "$1" \
      "$__testing_escapes__by_suite__row"
    )"
  done

  @compact "$__testing_escapes__by_suite__acc"
}

:<<'DOC'
Sets one suite's failed keys in the accumulating object, read from its report
directory under the key its row names.

  $1 accumulator   $2 reports directory   $3 suite row
DOC
__testing_escapes__absorb_suite() {
  __testing_escapes__absorb_suite__suite="$(@get "$3" '.suite')"
  __testing_escapes__absorb_suite__failed="$(testing_escapes_failed_keys \
    "$2/$__testing_escapes__absorb_suite__suite" \
    "$(@get "$3" '.escape_key' 'file-path')"
  )"
  @set "$1" ".\"$__testing_escapes__absorb_suite__suite\"" "$__testing_escapes__absorb_suite__failed"
}

:<<'DOC'
The would-be escapes for one run: per suite, the failed keys the row's
selection left out, sorted and deduplicated across suites. A record that did
not narrow has none.

  $1 record   $2 failed keys by suite (object)

Usage: testing_escapes "$record" "$failed"
DOC
testing_escapes() {
  @jq "$__testing_escapes__DIR/escapes.jq" "$1" --argjson failed "$2"
}
