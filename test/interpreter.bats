#!/usr/bin/env bats

# Contract test for the bash op interpreter (interpreter/api.sh): op
# dispatch, global primitive validation, and a byte-identical snapshot of the
# committed basic engine registry (the drift guard the engine builds against).

setup() {
  bats_require_minimum_version 1.5.0

  load helpers/interpreter.bash
  load "$INTERPRETER_ROOT/test/lib/bats-support/load.bash"
  load "$INTERPRETER_ROOT/test/lib/bats-assert/load.bash"

  interpreter_load_basic
}

# ==========================================================================
# dispatch
# ==========================================================================

@test "dispatch: condition.eq returns true for equal operands" {
  run interpreter_dispatch condition.eq 'do' "main" "main"
  assert_success
  assert_output '{"result":true}'
}

@test "dispatch: condition.eq returns false for unequal operands" {
  run interpreter_dispatch condition.eq 'do' "main" "release"
  assert_success
  assert_output '{"result":false}'
}

@test "dispatch: git.current-branch returns a branch field" {
  run interpreter_dispatch git.current-branch 'do'
  assert_success
  assert_output --partial '"branch"'
}

@test "dispatch: log.info logs to stderr and returns void on stdout" {
  run --separate-stderr interpreter_dispatch log.info 'do' "hello from the contract test"
  assert_success
  assert_output ""
  assert_equal "$stderr" "INFO: hello from the contract test"
}

# ==========================================================================
# global primitives: construction + validation
# ==========================================================================

@test "primitive int: accepts integers, rejects non-integers" {
  run @int "42"
  assert_success
  assert_output "42"

  run @int "-5"
  assert_success
  assert_output "-5"

  run @int "x12"
  assert_failure
}

@test "primitive bool: accepts true/false, rejects anything else" {
  run @bool true
  assert_success
  assert_output "true"

  run @bool maybe
  assert_failure
}

@test "primitive port: defaults to 80 and enforces the 1-65535 range" {
  run @port
  assert_success
  assert_output "80"

  run @port 8080
  assert_success
  assert_output "8080"

  run @port 99999
  assert_failure
  assert_output --partial "port must be 1-65535"
}

@test "primitive semver: accepts canonical versions incl. prerelease" {
  run @semver "1.2.3"
  assert_success
  assert_output '"1.2.3"'

  run @semver "1.2.3-rc.1"
  assert_success
  assert_output '"1.2.3-rc.1"'
}

@test "primitive semver: rejects incomplete or malformed versions" {
  run @semver "1.2"
  assert_failure

  run @semver "1.2.3-"
  assert_failure
}

# ==========================================================================
# load-time hygiene: inner contract functions must not leak globally
# ==========================================================================

@test "inner contract functions are renamed away, not left in the namespace" {
  local fn
  for fn in @do @undo @is-done @is @default; do
    refute declare -F "$fn"
  done
}

# ==========================================================================
# registry snapshot: the committed fixture is a verbatim, CI-enforced capture
# ==========================================================================

@test "basic registry fixture is byte-identical to a fresh capture" {
  local fixture="$INTERPRETER_ROOT/test/fixtures/engine/registry.basic.json"
  local regen="$INTERPRETER_ROOT/test/fixtures/engine/regenerate-registry.sh"
  local fresh="$BATS_TEST_TMPDIR/registry.basic.json"
  bash "$regen" > "$fresh"

  run diff -u "$fixture" "$fresh"
  assert_success
}
