#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031,SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/testing/frameworks/fuzz/commands.sh"
}

@test "check: refuses to run when cargo-fuzz is missing" {
  function rust__assert_cargo_tool() { return 1; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool cargo

  run testing__frameworks__fuzz__check "$BATS_TEST_TMPDIR" lexer
  assert_failure
  refute_output --partial "ran cargo"
}

@test "nightly_host_tuple: asks nightly rustc for host-tuple" {
  function rustc() { echo "rustc $*"; }
  export -f rustc

  run testing__frameworks__fuzz__nightly_host_tuple
  assert_success
  assert_output "rustc +nightly --print host-tuple"
}

@test "check: passes the nightly rustc host tuple as --target" {
  function rust__assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool rustc cargo

  run testing__frameworks__fuzz__check "$BATS_TEST_TMPDIR" lexer
  assert_success
  assert_output --partial "+nightly fuzz check --target x86_64-unknown-linux-gnu lexer"
}

@test "replay: passes the nightly rustc host tuple as --target" {
  function rust__assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool rustc cargo

  run testing__frameworks__fuzz__replay "$BATS_TEST_TMPDIR" lexer
  assert_success
  assert_output --partial "+nightly fuzz run --target x86_64-unknown-linux-gnu lexer -- -runs=0"
}

@test "explore: passes the nightly rustc host tuple as --target" {
  function rust__assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool rustc cargo

  run testing__frameworks__fuzz__explore "$BATS_TEST_TMPDIR" lexer 5
  assert_success
  assert_output --partial "+nightly fuzz run --target x86_64-unknown-linux-gnu lexer -- -max_total_time=5"
}

@test "explore_minutes: turns minutes into seconds for the run" {
  function rust__assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool rustc cargo

  run testing__frameworks__fuzz__explore_minutes "$BATS_TEST_TMPDIR" lexer 2
  assert_success
  assert_output --partial "-max_total_time=120"
}

@test "explore: rejects a duration that is not a positive integer" {
  function rust__assert_cargo_tool() { return 0; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool cargo

  run testing__frameworks__fuzz__explore "$BATS_TEST_TMPDIR" lexer 0
  assert_failure
  assert_output --partial "seconds must be a positive integer: 0"
  refute_output --partial "ran cargo"
}
