#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/api.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

# Creates a scoped project root and points $PROJ at it. Kept in a helper (not a
# @test body) so shellcheck does not flag the export/reads as lost-in-subshell.
setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

# Writes a one-test bats fixture at $TEST_PROJ/$1 whose test passes when $2 is
# "pass" and fails otherwise, then echoes the fixture's absolute path. Touching
# $TEST_PROJ here rather than in a @test body keeps shellcheck quiet (SC2031).
#
# The fixture is emitted with printf, not a heredoc: bats preprocesses this very
# file line by line, and a literal "@test ..." at the start of a heredoc line
# would be rewritten in place, corrupting the fixture. Keeping "@test" inside a
# printf format string (never at column zero) sidesteps that.
write_fixture() {
  local rel="$1" outcome="$2" body="false"
  [[ "$outcome" == "pass" ]] && body="true"

  mkdir -p "$TEST_PROJ/$(dirname "$rel")"
  printf '@test "%s" {\n  %s\n}\n' "$rel" "$body" > "$TEST_PROJ/$rel"
  printf '%s' "$TEST_PROJ/$rel"
}

# ==========================================================================
# registration
# ==========================================================================

@test "register: the bats adapter self-registers on import" {
  run testing_adapter_registered "bats"
  assert_success
}

@test "register: bats appears among the registered adapter ids" {
  run testing_adapter_ids
  assert_success
  assert_output --partial '"bats"'
}

@test "register: re-importing the adapter does not double-register" {
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/api.sh"

  run testing_adapter_ids
  assert_success
  assert_output '["bats"]'
}

# ==========================================================================
# bats_run_selected
# ==========================================================================

@test "run_selected: passes through success for a passing test file" {
  setup_proj

  run bats_run_selected "$(write_fixture pass.bats pass)"
  assert_success
  assert_output --partial "pass.bats"
}

@test "run_selected: passes through failure for a failing test file" {
  setup_proj

  run bats_run_selected "$(write_fixture fail.bats fail)"
  assert_failure
}

@test "run_selected: runs only the files it is given" {
  setup_proj
  local selected
  selected="$(write_fixture selected.bats pass)"
  write_fixture other.bats fail >/dev/null

  run bats_run_selected "$selected"
  assert_success
  assert_output --partial "selected.bats"
  refute_output --partial "other.bats"
}

@test "run_selected: fails when no test files are given" {
  run bats_run_selected
  assert_failure
  assert_output --partial "no test files"
}

# ==========================================================================
# bats_run_all
# ==========================================================================

@test "run_all: runs every .bats file under \$PROJ/test" {
  setup_proj
  write_fixture test/one.bats pass >/dev/null
  write_fixture test/two.bats pass >/dev/null

  run bats_run_all
  assert_success
  assert_output --partial "test/one.bats"
  assert_output --partial "test/two.bats"
}

@test "run_all: skips vendored test/lib bats files" {
  setup_proj
  write_fixture test/real.bats pass >/dev/null
  write_fixture test/lib/bats-core/vendored.bats fail >/dev/null

  run bats_run_all
  assert_success
  assert_output --partial "test/real.bats"
  refute_output --partial "test/lib/bats-core/vendored.bats"
}

@test "run_all: fails when there is no test directory" {
  setup_proj

  run bats_run_all
  assert_failure
  assert_output --partial "no test directory"
}
