#!/usr/bin/env bats
# shellcheck disable=SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/rust/api.sh"
}

# ==========================================================================
# rust_assert_cargo_tool
# ==========================================================================

@test "assert_cargo_tool: succeeds quietly when the tool is on PATH" {
  function command() { return 0; }
  export -f command

  run rust_assert_cargo_tool cargo-tarpaulin
  assert_success
  assert_output ""
}

@test "assert_cargo_tool: fails with an ops.lock hint when missing" {
  function command() { return 1; }
  export -f command

  run rust_assert_cargo_tool cargo-tarpaulin
  assert_failure
  assert_output --partial "cargo-tarpaulin is not installed"
  assert_output --partial "shell/ops install cargo-tarpaulin"
  assert_output --partial '"cargo-binstall"'
}

@test "assert_cargo_tool: names the crate it was asked about" {
  function command() { return 1; }
  export -f command

  run rust_assert_cargo_tool cargo-fuzz
  assert_failure
  assert_output --partial "cargo-fuzz is not installed"
  refute_output --partial "cargo-tarpaulin"
}

@test "assert_cargo_tool: requires a crate name" {
  run rust_assert_cargo_tool
  assert_failure
}

# ==========================================================================
# rust_coverage_workspace
# ==========================================================================

@test "coverage_workspace: refuses to run when tarpaulin is missing" {
  function rust_assert_cargo_tool() { return 1; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust_assert_cargo_tool cargo

  run rust_coverage_workspace 90
  assert_failure
  refute_output --partial "ran cargo"
}

@test "coverage_workspace: passes the threshold through to tarpaulin" {
  function rust_assert_cargo_tool() { return 0; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust_assert_cargo_tool cargo

  run rust_coverage_workspace 75
  assert_success
  assert_output --partial "--fail-under 75"
}

@test "coverage_workspace: defaults the threshold to 90" {
  function rust_assert_cargo_tool() { return 0; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust_assert_cargo_tool cargo

  run rust_coverage_workspace
  assert_success
  assert_output --partial "--fail-under 90"
}

# ==========================================================================
# rust_audit
# ==========================================================================

@test "audit: refuses to run when cargo-audit is missing" {
  function rust_assert_cargo_tool() { return 1; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust_assert_cargo_tool cargo

  run rust_audit
  assert_failure
  refute_output --partial "ran cargo"
}

@test "audit: runs cargo audit when present" {
  function rust_assert_cargo_tool() { return 0; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust_assert_cargo_tool cargo

  run rust_audit
  assert_success
  assert_output "ran cargo audit"
}

# ==========================================================================
# rust_fuzz_check
# ==========================================================================

@test "fuzz_check: refuses to run when cargo-fuzz is missing" {
  function rust_assert_cargo_tool() { return 1; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust_assert_cargo_tool cargo

  run rust_fuzz_check "$BATS_TEST_TMPDIR" lexer
  assert_failure
  refute_output --partial "ran cargo"
}

@test "nightly_host_tuple: asks nightly rustc for host-tuple" {
  function rustc() { echo "rustc $*"; }
  export -f rustc

  run rust_nightly_host_tuple
  assert_success
  assert_output "rustc +nightly --print host-tuple"
}

@test "fuzz_check: passes the nightly rustc host tuple as --target" {
  function rust_assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust_assert_cargo_tool rustc cargo

  run rust_fuzz_check "$BATS_TEST_TMPDIR" lexer
  assert_success
  assert_output --partial "+nightly fuzz check --target x86_64-unknown-linux-gnu lexer"
}

# ==========================================================================
# rust_fuzz_replay
# ==========================================================================

@test "fuzz_replay: passes the nightly rustc host tuple as --target" {
  function rust_assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust_assert_cargo_tool rustc cargo

  run rust_fuzz_replay "$BATS_TEST_TMPDIR" lexer
  assert_success
  assert_output --partial "+nightly fuzz run --target x86_64-unknown-linux-gnu lexer -- -runs=0"
}

# ==========================================================================
# rust_fuzz_explore
# ==========================================================================

@test "fuzz_explore: passes the nightly rustc host tuple as --target" {
  function rust_assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust_assert_cargo_tool rustc cargo

  run rust_fuzz_explore "$BATS_TEST_TMPDIR" lexer 5
  assert_success
  assert_output --partial "+nightly fuzz run --target x86_64-unknown-linux-gnu lexer -- -max_total_time=5"
}
