#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031,SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/rust/api.sh"
}

@test "assert_cargo_tool: succeeds quietly when the tool is on PATH" {
  function command() { return 0; }
  export -f command

  run rust__assert_cargo_tool cargo-tarpaulin
  assert_success
  assert_output ""
}

@test "assert_cargo_tool: fails with an ops.lock hint when missing" {
  function command() { return 1; }
  export -f command

  run rust__assert_cargo_tool cargo-tarpaulin
  assert_failure
  assert_output --partial "cargo-tarpaulin is not installed"
  assert_output --partial "shell/ops install cargo-tarpaulin"
  assert_output --partial '"cargo-binstall"'
}

@test "assert_cargo_tool: names the crate it was asked about" {
  function command() { return 1; }
  export -f command

  run rust__assert_cargo_tool cargo-fuzz
  assert_failure
  assert_output --partial "cargo-fuzz is not installed"
  refute_output --partial "cargo-tarpaulin"
}

@test "assert_cargo_tool: requires a crate name" {
  run rust__assert_cargo_tool
  assert_failure
}

@test "assert_rustup_component: succeeds quietly when rustup lists the component" {
  function rustup() { echo "llvm-tools-x86_64-unknown-linux-gnu"; }
  export -f rustup

  run rust__assert_rustup_component llvm-tools
  assert_success
  assert_output ""
}

@test "assert_rustup_component: fails with an ops.lock hint when missing" {
  function rustup() { echo "clippy-x86_64-unknown-linux-gnu"; }
  export -f rustup

  run rust__assert_rustup_component llvm-tools
  assert_failure
  assert_output --partial "rustup component llvm-tools is not installed"
  assert_output --partial "shell/ops install rustup"
  assert_output --partial '"components"'
}

@test "assert_rustup_component: requires a component name" {
  run rust__assert_rustup_component
  assert_failure
}

@test "audit: refuses to run when cargo-audit is missing" {
  function rust__assert_cargo_tool() { return 1; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool cargo

  run rust__audit
  assert_failure
  refute_output --partial "ran cargo"
}

@test "audit: runs cargo audit when present" {
  function rust__assert_cargo_tool() { return 0; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool cargo

  run rust__audit
  assert_success
  assert_output "ran cargo audit"
}

@test "fuzz_check: refuses to run when cargo-fuzz is missing" {
  function rust__assert_cargo_tool() { return 1; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool cargo

  run rust__fuzz_check "$BATS_TEST_TMPDIR" lexer
  assert_failure
  refute_output --partial "ran cargo"
}

@test "nightly_host_tuple: asks nightly rustc for host-tuple" {
  function rustc() { echo "rustc $*"; }
  export -f rustc

  run rust__nightly_host_tuple
  assert_success
  assert_output "rustc +nightly --print host-tuple"
}

@test "fuzz_check: passes the nightly rustc host tuple as --target" {
  function rust__assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool rustc cargo

  run rust__fuzz_check "$BATS_TEST_TMPDIR" lexer
  assert_success
  assert_output --partial "+nightly fuzz check --target x86_64-unknown-linux-gnu lexer"
}

@test "fuzz_replay: passes the nightly rustc host tuple as --target" {
  function rust__assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool rustc cargo

  run rust__fuzz_replay "$BATS_TEST_TMPDIR" lexer
  assert_success
  assert_output --partial "+nightly fuzz run --target x86_64-unknown-linux-gnu lexer -- -runs=0"
}

@test "fuzz_explore: passes the nightly rustc host tuple as --target" {
  function rust__assert_cargo_tool() { return 0; }
  function rustc() { echo "x86_64-unknown-linux-gnu"; }
  function cargo() { echo "ran cargo $*"; }
  export -f rust__assert_cargo_tool rustc cargo

  run rust__fuzz_explore "$BATS_TEST_TMPDIR" lexer 5
  assert_success
  assert_output --partial "+nightly fuzz run --target x86_64-unknown-linux-gnu lexer -- -max_total_time=5"
}

@test "cargo_home: is ~/.cargo when neither an override nor a tools root is set" {
  unset CARGO_HOME SHELLOPS_TOOLS_HOME
  HOME="$BATS_TEST_TMPDIR/home"

  run rustup__cargo_home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/home/.cargo"
}

@test "cargo_home: is the cargo dir under SHELLOPS_TOOLS_HOME" {
  unset CARGO_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"

  run rustup__cargo_home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/tools/cargo"
}

@test "cargo_home: an explicitly set CARGO_HOME wins over the tools root" {
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export CARGO_HOME="$BATS_TEST_TMPDIR/mine/cargo"

  run rustup__cargo_home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/mine/cargo"
}

@test "rustup__home: is ~/.rustup when neither an override nor a tools root is set" {
  unset RUSTUP_HOME SHELLOPS_TOOLS_HOME
  HOME="$BATS_TEST_TMPDIR/home"

  run rustup__home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/home/.rustup"
}

@test "rustup__home: is the rustup dir under SHELLOPS_TOOLS_HOME" {
  unset RUSTUP_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"

  run rustup__home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/tools/rustup"
}

@test "rustup__home: an explicitly set RUSTUP_HOME wins over the tools root" {
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export RUSTUP_HOME="$BATS_TEST_TMPDIR/mine/rustup"

  run rustup__home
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

  run rustup__install "" -y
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

  rustup__install "" -y

  run cat "$PROJ/.ops/cache/env.sh"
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

  run rustup__install "" -y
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

  run __rustup__install_toolchain stable
  assert_success
  assert_output --partial "rustup toolchain install stable --profile minimal CARGO_HOME=$BATS_TEST_TMPDIR/tools/cargo RUSTUP_HOME=$BATS_TEST_TMPDIR/tools/rustup"
}

@test "uninstall_rustup: asks the rustup in the tool home to remove itself" {
  unset CARGO_HOME RUSTUP_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  function command() { return 0; }
  function rustup() { echo "rustup $* CARGO_HOME=$CARGO_HOME RUSTUP_HOME=$RUSTUP_HOME"; }
  export -f command rustup

  run rustup__uninstall
  assert_success
  assert_output "rustup self uninstall -y CARGO_HOME=$BATS_TEST_TMPDIR/tools/cargo RUSTUP_HOME=$BATS_TEST_TMPDIR/tools/rustup"
}

@test "rustup__installed: false when no rustup is on PATH" {
  function command() { return 1; }
  export -f command

  run rustup__installed 1.28.2 "$(@obj '.toolchain' 1.95.0)"
  assert_success
  assert_output "false"
}

@test "rustup__installed: false when the toolchain's rustc cannot run" {
  unset CARGO_HOME RUSTUP_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  function command() { return 0; }
  function rustup() { [ "$1" = run ] && return 1; echo "rustup $*"; }
  export -f command rustup

  run rustup__installed 1.28.2 "$(@obj '.toolchain' 1.95.0)"
  assert_success
  assert_output "false"
}

@test "rustup__installed: false while a component is missing, true once every one is on the toolchain" {
  unset CARGO_HOME RUSTUP_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  function command() { return 0; }
  function rustup() {
    case "$1 $2" in
      "run 1.95.0") return 0 ;;
      "component list") printf 'clippy-x86_64-unknown-linux-gnu\nrustfmt-x86_64-unknown-linux-gnu\n' ;;
    esac
  }
  export -f command rustup

  run rustup__installed 1.28.2 "$(@obj '.toolchain' 1.95.0 '.components' "$(@arr rustfmt clippy llvm-tools)")"
  assert_success
  assert_output "false"

  run rustup__installed 1.28.2 "$(@obj '.toolchain' 1.95.0 '.components' "$(@arr rustfmt clippy)")"
  assert_success
  assert_output "true"
}

@test "install_toolchain: removes a half-installed toolchain before installing it again" {
  unset CARGO_HOME RUSTUP_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  function rustup() {
    case "$1 $2" in
      "run 1.95.0") return 1 ;;
      "toolchain list") echo "1.95.0-x86_64-unknown-linux-gnu (default)" ;;
      *) echo "rustup $*" ;;
    esac
  }
  export -f rustup

  run __rustup__install_toolchain 1.95.0 rustfmt
  assert_success
  assert_line --index 0 --partial "half-installed"
  assert_line --index 1 "rustup toolchain uninstall 1.95.0"
  assert_line --index 2 "rustup toolchain install 1.95.0 --profile minimal"
  assert_line --index 3 "rustup component add rustfmt --toolchain 1.95.0"
}

@test "install_toolchain: an absent toolchain is installed, with nothing removed first" {
  unset CARGO_HOME RUSTUP_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  function rustup() {
    case "$1 $2" in
      "run 1.95.0") return 1 ;;
      "toolchain list") : ;;
      *) echo "rustup $*" ;;
    esac
  }
  export -f rustup

  run __rustup__install_toolchain 1.95.0
  assert_success
  assert_output "rustup toolchain install 1.95.0 --profile minimal"
}
