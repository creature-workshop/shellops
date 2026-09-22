#!/usr/bin/env bats

# The argv ceiling: a jq argument past the kernel's per-argument limit
# takes the exec down with it, so no list that grows with the repo may
# ride there, and one that does must say so (lib/testing/resolver.sh).

setup() {
  load helpers/setup.bash
  load helpers/proj.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

# A string of $1 'a's, built by jq so the size costs one process rather than an
# argument list of its own.
argv_filler() {
  jq -rn --argjson n "$1" '"a" * $n'
}

# MAX_ARG_STRLEN is a Linux constant. Other kernels bound only the total size of
# argv, so the per-argument boundary these two pin does not exist to be found.
require_per_argument_limit() {
  [ "$(uname -s)" = "Linux" ] || skip "no per-argument argv limit on this kernel"
}

# The constant is the 4 KiB-page figure. A larger-page kernel puts the real
# boundary higher, so only the exact-fit half of the pin holds there.
require_4k_pages() {
  [ "$(getconf PAGE_SIZE)" = "4096" ] || skip "limit is conservative under this kernel's page size"
}

@test "argv limit: a value of exactly MAX_ARGV_BYTES execs" {
  require_per_argument_limit

  run jq -n --arg v "$(argv_filler "$__testing__resolver__MAX_ARGV_BYTES")" '$v | length'
  assert_success
  assert_output "$__testing__resolver__MAX_ARGV_BYTES"
}

@test "argv limit: one byte over MAX_ARGV_BYTES does not exec at all" {
  require_per_argument_limit
  require_4k_pages

  run jq -n --arg v "$(argv_filler $((__testing__resolver__MAX_ARGV_BYTES + 1)))" '$v | length'
  assert_failure
}

@test "attach_tests: an area with more source files than fit in a jq argument still derives" {
  setup_proj
  make_file "test/wide.bats"
  # Comfortably past MAX_ARG_STRLEN (128 KiB) once rendered as a JSON array.
  mkdir -p "$TEST_PROJ/lib/wide"
  ( cd "$TEST_PROJ/lib/wide" && seq 1 4000 | sed 's|^|padding-for-the-argument-limit-|;s|$|.sh|' | xargs touch )
  touch "$TEST_PROJ/lib/wide/wide.sh"

  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests.unit' <<< "$output")" '["test/wide.bats"]'
}

@test "areas_for_paths: a changed-file list too large for a jq argument fails loudly" {
  local areas='{"lib":{"paths":["lib"]}}'
  local changed
  # Sized off the limit rather than a fixed count, so this still overshoots on a
  # kernel whose pages (and so whose MAX_ARG_STRLEN) are larger than 4 KiB.
  changed="$(jq -cn --argjson n $((__testing__resolver__MAX_ARGV_BYTES / 40)) \
    '[range($n) | "lib/padding/for/the/argument/limit/file-\(.).sh"]')"

  run testing__areas_for_paths "$areas" "$changed"
  assert_failure
  assert_output --partial "over the"
}

@test "areas_for_paths: a non-ASCII list is measured in bytes, not characters" {
  local areas='{"lib":{"paths":["lib"]}}'
  local changed
  # Three-byte characters, so at roughly 59 characters and 149 bytes an entry
  # this lands under the limit counted as characters and over it counted the way
  # the kernel counts, on any page size.
  changed="$(jq -cn --argjson n $((__testing__resolver__MAX_ARGV_BYTES / 100)) \
    '[range($n) | "lib/" + ("\u2026" * 45) + "/file-\(.).sh"]')"

  run testing__areas_for_paths "$areas" "$changed"
  assert_failure
  assert_output --partial "over the"
}
