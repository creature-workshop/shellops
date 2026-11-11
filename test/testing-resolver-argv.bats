#!/usr/bin/env bats

# Lists that grow with the repository: the changed files, the tracked tree
# and the attached areas can each be wider than the kernel lets one argument
# be. The resolver, the scorecard and the trace audit give such a list to
# their programs on standard input, and the cases here hold them to it with
# lists past that width.

setup() {
  load helpers/setup.bash
  load helpers/proj.bash

  import \
    "$SHELLOPS_DIR/lib/testing/api.sh" \
    "$SHELLOPS_DIR/lib/testing/scorecard/api.sh" \
    "$SHELLOPS_DIR/lib/testing/trace/audit.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

# CONST: The most bytes Linux lets one argument be, with 4 KiB pages.
ONE_ARGUMENT_BYTES=131072

# Prints a struct array of 3300 paths under the directory $1 that end with
# the suffix $2, which is wider than one argument may be.
wide_list() {
  @split __wide_list__out "$(seq 1 3300 | sed "s|.*|$1/padding/for/the/argument/limit/file-&$2|")"
  println "$__wide_list__out"
}

@test "attach_tests: an area with more source files than fit in one argument still derives" {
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
  assert_equal "$(json_at "$output" .lib.tests.unit)" '["test/wide.bats"]'
}

@test "areas_for_paths: a changed-file list wider than one argument still resolves" {
  local areas='{"lib":{"paths":["lib"]}}'
  local changed
  changed="$(wide_list lib .sh)"
  [ "${#changed}" -gt "$ONE_ARGUMENT_BYTES" ]

  run testing__areas_for_paths "$areas" "$changed"
  assert_success
  assert_struct '["lib"]'
}

@test "trace audit: attached areas wider than one argument audit as the narrow ones do" {
  local map areas wide
  map="$(cat "$SHELLOPS_DIR/lib/testing/trace/map.fixture.json")"
  areas="$(cat "$SHELLOPS_DIR/lib/testing/trace/areas.fixture.json")"
  @obj padding_tests .unit "$(wide_list test .bats)"
  @arr padding_paths lib/padding
  @obj padding .paths "$padding_paths" .tests "$padding_tests"
  wide="$(struct_with "$areas" '."lib.padding"' "$padding")"
  [ "${#wide}" -gt "$ONE_ARGUMENT_BYTES" ]

  run testing__trace__audit "$map" "$wide"
  assert_success
  assert_equal "$output" "$(testing__trace__audit "$map" "$areas")"
}

@test "scorecard: a tracked tree wider than one argument still names the unmapped files" {
  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'
  local files
  files="$(wide_list src .sh)"
  [ "${#files}" -gt "$ONE_ARGUMENT_BYTES" ]

  run __testing__scorecard__unmapped "$areas" "$suites" "$files"
  assert_success
  assert_equal "$(count_at "$output" .files)" "$(count_at "$files")"
}

@test "scorecard: a tracked tree wider than one argument still judges the dead tests" {
  local areas='{"lib":{"paths":["lib"],"tests":{"unit":["test/gone.bats"]}}}'
  local files
  files="$(wide_list src .sh)"

  run __testing__scorecard__dead_tests "$areas" "$files"
  assert_success
  assert_struct '[{"area":"lib","suite":"unit","entry":"test/gone.bats"}]'
}

@test "scorecard: a tracked tree wider than one argument still finds the orphans" {
  local areas='{"lib":{"paths":["lib"],"tests":{"unit":[]}}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'
  local files
  files="$(wide_list test .bats)"

  run __testing__scorecard__orphans "$areas" "$suites" "$files"
  assert_success
  assert_equal "$(count_at "$output" .unit)" "$(count_at "$files")"
}
