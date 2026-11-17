#!/usr/bin/env bats

# The rust_doctest runner (lib/testing/frameworks/rust_doctest): every run is the whole
# workspace's doctests, the JUnit it leaves keys each doctest by its
# repo-relative file, and discovery is cargo's package walk. cargo is a stub
# that replays recorded rustdoc output, so nothing here needs a toolchain.

setup() {
  load helpers/setup.bash
  load helpers/proj.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/escapes.sh"
  import "$SHELLOPS_DIR/lib/cargo/fixtures.sh"

  setup_git_proj
  setup_cargo_stub
  make_crates

  import "$SHELLOPS_DIR/lib/testing/frameworks/rust_doctest/rust_doctest.runner.op.sh"
  testing__load_runner rust_doctest
}

teardown() {
  rm -rf "${TEST_PROJ:-}" "${STUB_BIN:-}"
  return 0
}

# A `cargo` stub on PATH that records its argv, replays the recorded run and
# exits with $CARGO_STUB_EXIT (default 0).
setup_cargo_stub() {
  FIXTURES="$SHELLOPS_DIR/lib/testing/frameworks/rust_doctest"
  STUB_BIN="$(mktemp -d)"
  export ARGV_LOG="$STUB_BIN/argv"
  cat > "$STUB_BIN/cargo" <<STUB
#!/bin/sh
echo "cargo \$*" >> "$ARGV_LOG"
cat "$FIXTURES/run.fixture.txt"
exit "\${CARGO_STUB_EXIT:-0}"
STUB
  chmod +x "$STUB_BIN/cargo"
  export PATH="$STUB_BIN:$PATH"
}

# The two packages the recorded output names, tracked so the package walk
# finds them.
make_crates() {
  cargo__fixture_package "$TEST_PROJ/crates/foo" foo
  cargo__fixture_package "$TEST_PROJ/vendor/bar" bar
  track_files .
}

defaults() {
  rust_doctest_suite_defaults
}

argv() {
  cat "$ARGV_LOG"
}

@test "doctest: registers itself under the 'rust_doctest' id" {
  assert_equal "$(testing__adapter_registered rust_doctest)" true
}

@test "run_all: runs the whole workspace's doctests" {
  run rust_doctest_run_all "$(defaults)"
  assert_success
  run argv
  assert_output "cargo test --doc --workspace"
}

@test "run_all: targets the suite manifest and passes cargo_args" {
  @arr cargo_args --locked
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml' '.cargo_args' "$cargo_args"

  run rust_doctest_run_all "$cfg"
  run argv
  assert_output "cargo test --doc --workspace --manifest-path $TEST_PROJ/engine/Cargo.toml --locked"
}

@test "run_selected: runs every doctest whatever files were selected" {
  run rust_doctest_run_selected "$(defaults)" crates/foo/src/lib.rs
  assert_success
  run argv
  assert_output "cargo test --doc --workspace"
}

@test "run: passes the cargo exit code through" {
  CARGO_STUB_EXIT=101 run rust_doctest_run_all "$(defaults)"
  assert_failure 101
}

@test "run: streams the run's output and keeps it as run.log" {
  run rust_doctest_run_all "$(defaults)"
  assert_output --partial "test src/lib.rs - add (line 5) ... ok"
  [ -f "$TEST_PROJ/target/rust_doctest/run.log" ]
}

@test "run: leaves a JUnit report keyed by each doctest's repo-relative file" {
  run rust_doctest_run_all "$(defaults)"

  report="$TEST_PROJ/target/rust_doctest/junit.xml"
  [ -f "$report" ]
  run command grep -c -e 'classname="crates/foo/src/lib.rs"' "$report"
  assert_output "4"
  run command grep -c -e 'classname="crates/foo/README.md" name="(line 3)"' "$report"
  assert_output "1"
  run command grep -c -e 'classname="vendor/bar/src/lib.rs" name="greet (line 4)"' "$report"
  assert_output "1"
}

@test "run: a failed doctest carries a failure, an ignored one a skipped" {
  run rust_doctest_run_all "$(defaults)"

  report="$TEST_PROJ/target/rust_doctest/junit.xml"
  run command grep -c -e '<failure' "$report"
  assert_output "1"
  run command grep -c -e '<skipped/>' "$report"
  assert_output "1"
}

@test "run: the escape join reads the failed doctest's file out of the report" {
  run rust_doctest_run_all "$(defaults)"

  run testing__escapes_failed_keys "$TEST_PROJ/target/rust_doctest" file-path
  assert_success
  assert_struct '["crates/foo/src/lib.rs"]'
}

@test "junit_path: junit.xml under the workspace's target, following the manifest" {
  run rust_doctest_junit_path "$(defaults)"
  assert_output "$TEST_PROJ/target/rust_doctest/junit.xml"

  @set with_manifest "$(defaults)" '.manifest' 'engine/Cargo.toml'
  run rust_doctest_junit_path "$with_manifest"
  assert_output "$TEST_PROJ/engine/target/rust_doctest/junit.xml"
}

@test "escape_key: the join reads the report under its default, file-path" {
  run testing__runner_escape_key rust_doctest "$(defaults)"
  assert_output "file-path"
}

@test "discover_all and discover: cargo's package walk, so planning compiles nothing" {
  run rust_doctest_discover_all native '{"a":["crates"],"b":["vendor"]}' '["*.rs"]' '[]'
  assert_success
  assert_struct '{"a":["crates/foo/src/lib.rs"],"b":["vendor/bar/src/lib.rs"]}'

  run rust_doctest_discover native '["vendor"]' '["*.rs"]' '[]'
  assert_struct '["vendor/bar/src/lib.rs"]'

  [ ! -f "$ARGV_LOG" ]
}

@test "suite_defaults: cargo's defaults under the doctest id" {
  cfg="$(defaults)"
  @get runner "$cfg" '.runner'
  assert_equal "$runner" "rust_doctest"
  @get glob "$cfg" '.glob'
  assert_equal "$glob" "*.rs"
  @get discovery "$cfg" '.discovery'
  @join joined "$discovery" ','
  assert_equal "$joined" "native"
}

@test "suite_schema: pins the runner const and declares manifest and cargo_args only" {
  schema="$(rust_doctest_suite_schema)"
  @get runner_const "$schema" '.properties.runner.const'
  assert_equal "$runner_const" "rust_doctest"
  keys="$(sorted_join "$(keys_at "$schema" .properties)" ,)"
  assert_equal "$keys" "cargo_args,manifest,runner"
  @get additional_properties "$schema" '.additionalProperties'
  assert_equal "$additional_properties" "false"
}

@test "strategies: delegates to cargo's" {
  run rust_doctest_strategies
  assert_output "$(cargo_strategies)"
}
