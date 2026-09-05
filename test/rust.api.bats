#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031,SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/rust/api.sh"
}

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

@test "assert_rustup_component: succeeds quietly when rustup lists the component" {
  function rustup() { echo "llvm-tools-x86_64-unknown-linux-gnu"; }
  export -f rustup

  run rust_assert_rustup_component llvm-tools
  assert_success
  assert_output ""
}

@test "assert_rustup_component: fails with an ops.lock hint when missing" {
  function rustup() { echo "clippy-x86_64-unknown-linux-gnu"; }
  export -f rustup

  run rust_assert_rustup_component llvm-tools
  assert_failure
  assert_output --partial "rustup component llvm-tools is not installed"
  assert_output --partial "shell/ops install rustup"
  assert_output --partial '"components"'
}

@test "assert_rustup_component: requires a component name" {
  run rust_assert_rustup_component
  assert_failure
}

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

@test "fuzz_replay: passes the nightly rustc host tuple as --target" {
  function rust_assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust_assert_cargo_tool rustc cargo

  run rust_fuzz_replay "$BATS_TEST_TMPDIR" lexer
  assert_success
  assert_output --partial "+nightly fuzz run --target x86_64-unknown-linux-gnu lexer -- -runs=0"
}

@test "fuzz_explore: passes the nightly rustc host tuple as --target" {
  function rust_assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust_assert_cargo_tool rustc cargo

  run rust_fuzz_explore "$BATS_TEST_TMPDIR" lexer 5
  assert_success
  assert_output --partial "+nightly fuzz run --target x86_64-unknown-linux-gnu lexer -- -max_total_time=5"
}

@test "cargo_home: is ~/.cargo when neither an override nor a tools root is set" {
  unset CARGO_HOME SHELLOPS_TOOLS_HOME
  HOME="$BATS_TEST_TMPDIR/home"

  run rust_cargo_home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/home/.cargo"
}

@test "cargo_home: is the cargo dir under SHELLOPS_TOOLS_HOME" {
  unset CARGO_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"

  run rust_cargo_home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/tools/cargo"
}

@test "cargo_home: an explicitly set CARGO_HOME wins over the tools root" {
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export CARGO_HOME="$BATS_TEST_TMPDIR/mine/cargo"

  run rust_cargo_home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/mine/cargo"
}

@test "rustup_home: is ~/.rustup when neither an override nor a tools root is set" {
  unset RUSTUP_HOME SHELLOPS_TOOLS_HOME
  HOME="$BATS_TEST_TMPDIR/home"

  run rust_rustup_home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/home/.rustup"
}

@test "rustup_home: is the rustup dir under SHELLOPS_TOOLS_HOME" {
  unset RUSTUP_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"

  run rust_rustup_home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/tools/rustup"
}

@test "rustup_home: an explicitly set RUSTUP_HOME wins over the tools root" {
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export RUSTUP_HOME="$BATS_TEST_TMPDIR/mine/rustup"

  run rust_rustup_home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/mine/rustup"
}

@test "install_rustup: runs the upstream installer with both homes under the tools root" {
  unset CARGO_HOME RUSTUP_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  function curl() { echo ":"; }
  function sh() { echo "installer CARGO_HOME=$CARGO_HOME RUSTUP_HOME=$RUSTUP_HOME"; }
  export -f curl sh

  run rust_install_rustup "" -y
  assert_success
  assert_output --partial "installer CARGO_HOME=$BATS_TEST_TMPDIR/tools/cargo RUSTUP_HOME=$BATS_TEST_TMPDIR/tools/rustup"
}

@test "install_rustup: records both homes for later job steps" {
  unset CARGO_HOME RUSTUP_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  function curl() { echo ":"; }
  function sh() { :; }
  export -f curl sh

  rust_install_rustup "" -y

  run cat "$PROJ/.opcache/env.sh"
  assert_line "export CARGO_HOME=\"$BATS_TEST_TMPDIR/tools/cargo\""
  assert_line "export RUSTUP_HOME=\"$BATS_TEST_TMPDIR/tools/rustup\""
}

@test "install_rustup: leaves an explicitly set CARGO_HOME alone" {
  unset RUSTUP_HOME
  export CARGO_HOME="$BATS_TEST_TMPDIR/mine/cargo"
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  function curl() { echo ":"; }
  function sh() { echo "installer CARGO_HOME=$CARGO_HOME"; }
  export -f curl sh

  run rust_install_rustup "" -y
  assert_success
  assert_output --partial "installer CARGO_HOME=$BATS_TEST_TMPDIR/mine/cargo"
}

@test "install_toolchain: adds the toolchain with both homes under the tools root" {
  unset CARGO_HOME RUSTUP_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  function rustup() { echo "rustup $* CARGO_HOME=$CARGO_HOME RUSTUP_HOME=$RUSTUP_HOME"; }
  export -f rustup

  run __rust__install_toolchain stable
  assert_success
  assert_output --partial "rustup toolchain install stable --profile minimal CARGO_HOME=$BATS_TEST_TMPDIR/tools/cargo RUSTUP_HOME=$BATS_TEST_TMPDIR/tools/rustup"
}

@test "uninstall_rustup: asks the rustup in the tool home to remove itself" {
  unset CARGO_HOME RUSTUP_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  function command() { return 0; }
  function rustup() { echo "rustup $* CARGO_HOME=$CARGO_HOME RUSTUP_HOME=$RUSTUP_HOME"; }
  export -f command rustup

  run rust_uninstall_rustup
  assert_success
  assert_output "rustup self uninstall -y CARGO_HOME=$BATS_TEST_TMPDIR/tools/cargo RUSTUP_HOME=$BATS_TEST_TMPDIR/tools/rustup"
}
