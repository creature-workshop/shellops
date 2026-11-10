#!/usr/bin/env bats

# The changed files no area covers
# (lib/testing/resolver.sh, testing__unmapped_for_paths).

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

@test "unmapped_for_paths: a source file under an area path is mapped" {
  local areas='{"lib":{"paths":["lib"]}}'

  run testing__unmapped_for_paths "$areas" '["lib/foo.sh"]'
  assert_success
  assert_struct '[]'
}

@test "unmapped_for_paths: a test file an area lists is mapped" {
  local areas='{"lib.testing":{"paths":["lib/testing"],"tests":{"unit":["test/dispatch.bats"]}}}'

  run testing__unmapped_for_paths "$areas" '["test/dispatch.bats"]'
  assert_success
  assert_struct '[]'
}

@test "unmapped_for_paths: a file matching no path and no test is unmapped" {
  local areas='{"lib.testing":{"paths":["lib/testing"],"tests":{"unit":["test/dispatch.bats"]}}}'

  run testing__unmapped_for_paths "$areas" '["test/orphan.bats","docs/x.md"]'
  assert_success
  assert_struct '["test/orphan.bats","docs/x.md"]'
}
