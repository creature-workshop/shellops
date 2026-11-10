#!/usr/bin/env bats

# Contract test for the bash op interpreter (interpreter/api.sh): op
# dispatch, global primitive validation, and a byte-identical snapshot of the
# committed basic engine registry (the drift guard the engine builds against).

setup() {
  bats_require_minimum_version 1.5.0

  load helpers/interpreter.bash
  load "$INTERPRETER_ROOT/test/lib/bats-support/load.bash"
  load "$INTERPRETER_ROOT/test/lib/bats-assert/load.bash"
  load "$INTERPRETER_ROOT/test/helpers/structs.bash"

  interpreter_load_basic
}

@test "dispatch: condition.eq returns true for equal operands" {
  run interpreter__dispatch condition.eq 'do' "main" "main"
  assert_success
  assert_struct '{"result":true}'
}

@test "dispatch: condition.eq returns false for unequal operands" {
  run interpreter__dispatch condition.eq 'do' "main" "release"
  assert_success
  assert_struct '{"result":false}'
}

@test "dispatch: git.current-branch returns a branch field" {
  run interpreter__dispatch git.current-branch 'do'
  assert_success
  assert_output --partial '"branch"'
}

@test "dispatch: log.info logs to stderr and returns void on stdout" {
  run --separate-stderr interpreter__dispatch log.info 'do' "hello from the contract test"
  assert_success
  assert_output ""
  assert_equal "$stderr" "INFO: hello from the contract test"
}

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

@test "inner contract functions are renamed away, not left in the namespace" {
  local fn
  for fn in @do @undo @is-done @is @default; do
    refute declare -F "$fn"
  done
}

@test "load_runner: desugars a @runner contract to the flat <id>_<role> functions runners are called by" {
  @runner.demo() {
    @run_selected() { printf 'selected: %s\n' "$*"; }
    @run_all() { printf 'all\n'; }
    @suite_schema() { printf '{"const":"demo"}\n'; }
    @suite_defaults() { printf '{"runner":"demo"}\n'; }
    @strategies() { printf '["sibling"]\n'; }
  }
  interpreter__load_runner demo @runner.demo

  local role
  for role in run_selected run_all suite_schema suite_defaults strategies; do
    assert declare -F "demo_$role"
  done

  run demo_run_selected a.bats b.bats
  assert_success
  assert_output 'selected: a.bats b.bats'
}

@test "load_runner: re-homes the inner @-roles away, leaving no @-named functions behind" {
  @runner.demo() {
    @run_selected() { :; }
    @run_all() { :; }
    @suite_schema() { :; }
    @suite_defaults() { :; }
  }
  interpreter__load_runner demo @runner.demo

  local fn
  for fn in @run_selected @run_all @suite_schema @suite_defaults; do
    refute declare -F "$fn"
  done
}

@test "load_runner: a runner missing a required role fails loudly, naming the gap" {
  @runner.broken() {
    @run_selected() { :; }
  }
  run interpreter__load_runner broken @runner.broken
  assert_failure
  assert_output --partial "missing required role"
  assert_output --partial "run_all"
  assert_output --partial "suite_schema"
  assert_output --partial "suite_defaults"
}

@test "load_forge: re-homes the inner @-roles to <id>_<role>" {
  @forge.demo() {
    @api_base() { echo "https://demo.test"; }
    @run_status() { echo "{\"carried\":true,\"state\":\"success\",\"url\":\"\"}"; }
    @create_release() { echo "released $1"; }
  }
  interpreter__load_forge demo @forge.demo

  local role
  for role in api_base run_status create_release; do
    assert declare -F "demo_$role"
  done

  run demo_create_release v1
  assert_success
  assert_output 'released v1'
}

@test "load_forge: leaves no @-named roles behind" {
  @forge.demo() {
    @api_base() { :; }
    @run_status() { :; }
  }
  interpreter__load_forge demo @forge.demo

  refute declare -F @api_base
  refute declare -F @run_status
}

@test "load_forge: a forge missing a required role fails loudly, naming the gap" {
  @forge.broken() {
    @create_release() { :; }
  }
  run interpreter__load_forge broken @forge.broken
  assert_failure
  assert_output --partial "missing required role"
  assert_output --partial "api_base"
  assert_output --partial "run_status"
}

@test "load_forge: an inner function outside the contract is left as it was" {
  @forge.demo() {
    @api_base() { :; }
    @run_status() { :; }
    @not_a_role() { :; }
  }
  interpreter__load_forge demo @forge.demo

  refute declare -F demo_not_a_role
  assert declare -F @not_a_role
}

@test "basic registry fixture is byte-identical to a fresh capture" {
  local fixture="$INTERPRETER_ROOT/test/fixtures/engine/registry.basic.json"
  local regen="$INTERPRETER_ROOT/test/fixtures/engine/regenerate-registry.sh"
  local fresh="$BATS_TEST_TMPDIR/registry.basic.json"
  bash "$regen" > "$fresh"

  run diff -u "$fixture" "$fresh"
  assert_success
}
