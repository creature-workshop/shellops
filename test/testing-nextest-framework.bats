#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # a verb assigns in the test's own shell, and bats runs each test in a subshell

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/cargo/fixtures.sh"

  setup_cargo_stub
  setup_proj

  import "$SHELLOPS_DIR/lib/testing/frameworks/nextest/nextest.runner.op.sh"
  testing__load_runner nextest

  # The runner asserts its tooling before running; the stubbed cargo needs none.
  rust__assert_cargo_tool() { :; }
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  if [[ -n "${STUB_BIN:-}" ]]; then
    rm -rf "$STUB_BIN"
  fi
  return 0
}

setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

# A `cargo` stub on PATH that records the args it was invoked with and exits
# with $CARGO_STUB_EXIT (default 0), so the runner's argument mapping and
# exit-code passthrough can be asserted without a Rust toolchain.
setup_cargo_stub() {
  STUB_BIN="$(mktemp -d)"
  cat > "$STUB_BIN/cargo" <<'STUB'
#!/bin/sh
echo "cargo $*"
exit "${CARGO_STUB_EXIT:-0}"
STUB
  chmod +x "$STUB_BIN/cargo"
  export PATH="$STUB_BIN:$PATH"
}

make_crate() {
  cargo__fixture_package "$TEST_PROJ/$1" "$2"
}

defaults() {
  nextest_suite_defaults
}

tool_config() {
  echo "$SHELLOPS_DIR/lib/testing/frameworks/nextest/nextest.toml"
}

run_args_prefix() {
  echo "cargo nextest run --workspace --profile tia --tool-config-file shellops:$(tool_config) --no-tests=warn"
}

@test "nextest: registers itself under the 'nextest' id" {
  assert_equal "$(testing__adapter_registered nextest)" true
}

@test "nextest: loading the runner again registers it once" {
  testing__load_runner nextest

  run testing__adapter_ids
  assert_struct '["cargo","nextest"]'
}

@test "nextest: measures no coverage, so it defines no coverage_summary method" {
  run command -v nextest_coverage_summary
  assert_failure

  run testing__coverage_summary nextest "$(defaults)"
  assert_failure
}

@test "nextest: the tool config defines the tia profile with the JUnit report enabled" {
  [[ -f "$(tool_config)" ]]
  run command grep -c -e '^\[profile.tia.junit\]$' -e '^path = "junit.xml"$' "$(tool_config)"
  assert_output "2"
}

@test "run_all: runs the whole workspace under the tia profile with the tool config" {
  run nextest_run_all "$(defaults)"
  assert_success
  assert_output "$(run_args_prefix)"
}

@test "run_all: targets the workspace named by the suite manifest" {
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml'

  run nextest_run_all "$cfg"
  assert_output "$(run_args_prefix) --manifest-path $TEST_PROJ/engine/Cargo.toml"
}

@test "run_all: passes the nextest exit code through" {
  CARGO_STUB_EXIT=100 run nextest_run_all "$(defaults)"
  assert_failure 100
}

@test "run_all: cargo_args reach the build and run" {
  @arr cargo_args --no-default-features --locked
  @set cfg "$(defaults)" '.cargo_args' "$cargo_args"

  run nextest_run_all "$cfg"
  assert_output "$(run_args_prefix) --no-default-features --locked"
}

@test "run_all: profile names the nextest profile the run uses" {
  @set cfg "$(defaults)" '.profile' 'ci'

  run nextest_run_all "$cfg"
  assert_output "cargo nextest run --workspace --profile ci --tool-config-file shellops:$(tool_config) --no-tests=warn"
}

@test "run_selected: maps a file to its owning package and filters the run to it" {
  make_crate foo foo

  run nextest_run_selected "$(defaults)" foo/src/lib.rs
  assert_success
  assert_output "$(run_args_prefix) -E package(foo)"
}

@test "run_selected: unions packages across crates, sorted, into one filterset" {
  make_crate zeta zeta
  make_crate alpha alpha

  run nextest_run_selected "$(defaults)" zeta/src/lib.rs alpha/src/lib.rs
  assert_output "$(run_args_prefix) -E package(alpha) | package(zeta)"
}

@test "run_selected: de-duplicates files in the same package" {
  make_crate foo foo
  mkdir -p "$TEST_PROJ/foo/src"
  touch "$TEST_PROJ/foo/src/a.rs" "$TEST_PROJ/foo/src/b.rs"

  run nextest_run_selected "$(defaults)" foo/src/a.rs foo/src/b.rs
  assert_output "$(run_args_prefix) -E package(foo)"
}

@test "run_selected: runs the whole workspace when no file maps to a package" {
  run nextest_run_selected "$(defaults)" README.md
  assert_output "$(run_args_prefix)"
}

@test "run_selected: targets the suite manifest while selecting packages" {
  make_crate engine/opcache opcache
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml'
  cargo__workspace_member_names() { @arr __cargo__workspace_member_names__out opcache; println "$__cargo__workspace_member_names__out"; }

  run nextest_run_selected "$cfg" engine/opcache/src/lib.rs
  assert_output "$(run_args_prefix) --manifest-path $TEST_PROJ/engine/Cargo.toml -E package(opcache)"
}

@test "run_selected: a non-member package falls back to the whole workspace, manifest kept" {
  make_crate tools/gen gen
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml'
  cargo__workspace_member_names() { @arr __cargo__workspace_member_names__out opcache; println "$__cargo__workspace_member_names__out"; }

  run nextest_run_selected "$cfg" tools/gen/src/lib.rs
  assert_output "$(run_args_prefix) --manifest-path $TEST_PROJ/engine/Cargo.toml"
}

@test "run_selected: manifest, cargo_args and the filterset compose in one argv" {
  make_crate engine/opcache opcache
  make_crate engine/parser parser
  @arr cargo_args --locked
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml' '.cargo_args' "$cargo_args"
  cargo__workspace_member_names() { @arr __cargo__workspace_member_names__out opcache parser; println "$__cargo__workspace_member_names__out"; }

  run nextest_run_selected "$cfg" engine/parser/src/lib.rs engine/opcache/src/lib.rs
  assert_output "$(run_args_prefix) --manifest-path $TEST_PROJ/engine/Cargo.toml --locked -E package(opcache) | package(parser)"
}

@test "run_selected: passes the nextest exit code through" {
  make_crate foo foo

  CARGO_STUB_EXIT=4 run nextest_run_selected "$(defaults)" foo/src/lib.rs
  assert_failure 4
}

@test "run: refuses to run when cargo-nextest is not provisioned" {
  rust__assert_cargo_tool() { return 1; }

  run nextest_run_all "$(defaults)"
  assert_failure
  refute_output --partial "cargo nextest"
}

@test "run: testing__run dispatches run_all and run_selected to this runner" {
  make_crate foo foo

  run testing__run nextest "$(defaults)"
  assert_output "$(run_args_prefix)"

  run testing__run nextest "$(defaults)" foo/src/lib.rs
  assert_output "$(run_args_prefix) -E package(foo)"
}

@test "junit_path: junit.xml under the workspace's nextest store for the profile" {
  run testing__frameworks__nextest__junit_path "$(defaults)"
  assert_output "$TEST_PROJ/target/nextest/tia/junit.xml"
}

@test "junit_path: follows the suite manifest's workspace and the profile" {
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml' '.profile' 'ci'

  run testing__frameworks__nextest__junit_path "$cfg"
  assert_output "$TEST_PROJ/engine/target/nextest/ci/junit.xml"
}

@test "junit_path: follows CARGO_TARGET_DIR when the build is relocated" {
  CARGO_TARGET_DIR=/build/out run testing__frameworks__nextest__junit_path "$(defaults)"
  assert_output "/build/out/nextest/tia/junit.xml"
}

@test "suite_defaults: cargo's defaults under the nextest id, run under the tia profile" {
  cfg="$(defaults)"

  @get runner "$cfg" '.runner'
  assert_equal "$runner" "nextest"
  @get profile "$cfg" '.profile'
  assert_equal "$profile" "tia"
  @get glob "$cfg" '.glob'
  assert_equal "$glob" "*.rs"
  @get discovery "$cfg" '.discovery'
  @join joined "$discovery" ','
  assert_equal "$joined" "native"
}

@test "suite_schema: pins the runner const and declares manifest, profile and cargo_args" {
  schema="$(nextest_suite_schema)"

  @get runner_const "$schema" '.properties.runner.const'
  assert_equal "$runner_const" "nextest"
  has_manifest="$(has_member "$schema" .properties manifest)"
  assert_equal "$has_manifest" "true"
  has_profile="$(has_member "$schema" .properties profile)"
  assert_equal "$has_profile" "true"
  has_cargo_args="$(has_member "$schema" .properties cargo_args)"
  assert_equal "$has_cargo_args" "true"
  has_report_dir="$(has_member "$schema" .properties report_dir)"
  assert_equal "$has_report_dir" "false"
  @get additional_properties "$schema" '.additionalProperties'
  assert_equal "$additional_properties" "false"
}

@test "escape_key: a nextest classname joins as a package" {
  run nextest_escape_key
  assert_output "package"
}

@test "selected_packages: the packages the files narrow the run to, members only, sorted" {
  make_crate engine/zeta zeta
  make_crate engine/alpha alpha
  make_crate tools/gen gen
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml'
  cargo__workspace_member_names() { @arr __cargo__workspace_member_names__out alpha zeta; println "$__cargo__workspace_member_names__out"; }

  run nextest_selected_packages "$cfg" engine/zeta/src/lib.rs engine/alpha/src/lib.rs tools/gen/src/lib.rs
  assert_success
  assert_struct '["alpha","zeta"]'
}

@test "selected_packages: empty when no file maps to a package, as run_selected runs everything" {
  run nextest_selected_packages "$(defaults)" README.md
  assert_success
  assert_struct '[]'
}

@test "junit_path: the method names the report the run leaves" {
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml'

  run nextest_junit_path "$cfg"
  assert_output "$TEST_PROJ/engine/target/nextest/tia/junit.xml"
}

@test "strategies: delegates to cargo's" {
  run nextest_strategies
  assert_output "$(cargo_strategies)"
}

@test "discover_all and discover: delegate to cargo's, arguments intact" {
  cargo_discover_all() { echo "all: $*"; }
  cargo_discover() { echo "one: $*"; }

  run nextest_discover_all native '{"a":["crates"]}' '["*.rs"]' '[]'
  assert_output 'all: native {"a":["crates"]} ["*.rs"] []'

  run nextest_discover native '["crates"]' '["*.rs"]' '[]'
  assert_output 'one: native ["crates"] ["*.rs"] []'
}
