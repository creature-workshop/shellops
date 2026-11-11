#!/usr/bin/env bats

# The per-suite test files a set of areas runs
# (lib/testing/resolver.sh, testing__tests_for_areas).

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

@test "tests_for_areas: unions test files per suite across areas" {
  local areas='{"a":{"tests":{"bats":["test/a.bats"]}},"b":{"tests":{"bats":["test/b.bats"]}}}'
  local names='["a","b"]'

  run testing__tests_for_areas "$areas" "$names"
  assert_success
  assert_equal "$(json_at "$output" .bats)" '["test/a.bats","test/b.bats"]'
}

@test "tests_for_areas: selects by dotted area name" {
  local areas='{"engine":{"tests":{"bats":["test/engine.bats"]}},"engine.parser":{"tests":{"bats":["test/parser.bats"]}}}'
  local names='["engine.parser"]'

  run testing__tests_for_areas "$areas" "$names"
  assert_success
  assert_struct '{"bats":["test/parser.bats"]}'
}

@test "tests_for_areas: groups files by suite" {
  local areas='{"a":{"tests":{"bats":["test/a.bats"],"go":["pkg/a_test.go"]}}}'
  local names='["a"]'

  run testing__tests_for_areas "$areas" "$names"
  assert_success
  assert_equal "$(text_at "$output" '.bats[0]')" "test/a.bats"
  assert_equal "$(text_at "$output" '.go[0]')" "pkg/a_test.go"
}

@test "tests_for_areas: dedupes files shared within a suite" {
  local areas='{"a":{"tests":{"bats":["test/shared.bats"]}},"b":{"tests":{"bats":["test/shared.bats"]}}}'
  local names='["a","b"]'

  run testing__tests_for_areas "$areas" "$names"
  assert_success
  assert_equal "$(json_at "$output" .bats)" '["test/shared.bats"]'
}

@test "tests_for_areas: areas without tests contribute nothing" {
  local areas='{"a":{"tests":{"bats":["test/a.bats"]}},"b":{"paths":["b"]}}'
  local names='["a","b"]'

  run testing__tests_for_areas "$areas" "$names"
  assert_success
  assert_struct '{"bats":["test/a.bats"]}'
}

@test "tests_for_areas: omits suites whose union is empty" {
  local areas='{"a":{"tests":{"bats":["test/a.bats"],"go":[]}}}'
  local names='["a"]'

  run testing__tests_for_areas "$areas" "$names"
  assert_success
  assert_struct '{"bats":["test/a.bats"]}'
}
