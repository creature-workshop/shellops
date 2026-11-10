#!/usr/bin/env bats

# Ad-hoc derivation: "what tests does a runner claim for these files?" --
# the added-unmapped net-new path (lib/testing/resolver.sh,
# testing__derive_for_files).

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

@test "derive_for_files: a net-new source file claims its filename-matched test" {
  setup_proj
  make_file "lib/newmod/foo.sh"
  make_file "test/foo.bats"

  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing__derive_for_files '["lib/newmod/foo.sh"]' "$suites"
  assert_success
  assert_equal "$(jq -c '.unit' <<< "$output")" '["test/foo.bats"]'
}

@test "derive_for_files: a net-new test file claims itself (sibling)" {
  setup_proj
  make_file "test/feature.bats"

  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["sibling"]}}'

  run testing__derive_for_files '["test/feature.bats"]' "$suites"
  assert_success
  assert_equal "$(jq -c '.unit' <<< "$output")" '["test/feature.bats"]'
}

@test "derive_for_files: a fixture beside a module is never a test, whatever its extension says" {
  setup_proj
  make_file "lib/testing/frameworks/bats/failing_suite.fixture.bats"
  make_file "test/failing_suite.bats"

  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["sibling","filename"]}}'

  run testing__derive_for_files '["lib/testing/frameworks/bats/failing_suite.fixture.bats"]' "$suites"
  assert_success
  refute_output --partial "fixture.bats"
}

@test "derive_for_files: a file no strategy matches yields no suite (the floor signal)" {
  setup_proj
  make_file "docs/guide.md"
  make_file "test/foo.bats"

  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing__derive_for_files '["docs/guide.md"]' "$suites"
  assert_success
  assert_struct '{}'
}

@test "derive_for_files: unions the derived tests across several files" {
  setup_proj
  make_file "lib/a/one.sh"
  make_file "lib/b/two.sh"
  make_file "test/one.bats"
  make_file "test/two.bats"

  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing__derive_for_files '["lib/a/one.sh","lib/b/two.sh"]' "$suites"
  assert_success
  assert_equal "$(jq -c '.unit' <<< "$output")" '["test/one.bats","test/two.bats"]'
}
