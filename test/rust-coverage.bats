#!/usr/bin/env bats

# Covers action rust coverage: the engine flag's mapping onto a runner, the
# suite config the flags build, the thresholds struct keyed by the report's
# metric, and whole runs through stubbed cargo tooling, where the runner writes
# its report, the summary line prints, and the threshold decides the exit.

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/actions/rust/coverage"

  TMP="$(mktemp -d)"
  export ARGV_LOG="$TMP/argv"
  setup_tool_stubs
}

teardown() {
  rm -rf "$TMP" "$STUB_BIN"
  return 0
}

# Stubs on PATH for everything the runners reach for. cargo records its argv and
# writes the report the engine would have, from $LLVM_EXPORT or $TARP_REPORT;
# the two cargo tools exist so the asserts pass; rustup lists llvm-tools.
setup_tool_stubs() {
  STUB_BIN="$(mktemp -d)"
  cat > "$STUB_BIN/cargo" <<'STUB'
#!/bin/sh
echo "cargo $*" >> "$ARGV_LOG"
prev=""
for arg in "$@"; do
  case "$prev" in
    --output-path) mkdir -p "$(dirname "$arg")"; printf '%s\n' "$LLVM_EXPORT" > "$arg" ;;
    --output-dir) mkdir -p "$arg"; printf '%s\n' "$TARP_REPORT" > "$arg/tarpaulin-report.json" ;;
  esac
  prev="$arg"
done
exit "${CARGO_STUB_EXIT:-0}"
STUB
  printf '#!/bin/sh\nexit 0\n' > "$STUB_BIN/cargo-llvm-cov"
  printf '#!/bin/sh\nexit 0\n' > "$STUB_BIN/cargo-tarpaulin"
  printf '#!/bin/sh\nexit 0\n' > "$STUB_BIN/cargo-nextest"
  printf '#!/bin/sh\necho llvm-tools-x86_64-unknown-linux-gnu\n' > "$STUB_BIN/rustup"
  chmod +x "$STUB_BIN"/*
  export PATH="$STUB_BIN:$PATH"
  export LLVM_EXPORT='{"data":[{"files":[{"filename":"'"$TMP"'/src/lib.rs","summary":{"regions":{"count":9,"covered":8}}}],"totals":{"regions":{"count":9,"covered":8}}}]}'
  export TARP_REPORT='{"files":[{"path":["/","'"${TMP#/}"'","src","lib.rs"],"covered":1,"coverable":1}],"covered":1,"coverable":1}'
}

# Runs the action as a process against the scratch project, with the given flags.
coverage() {
  run bash "$SHELLOPS_DIR/actions/rust/coverage" "$@" "$TMP"
}

@test "runner_for_engine: llvm-cov names the llvm_cov runner" {
  run runner_for_engine llvm-cov
  assert_output "llvm_cov"
}

@test "runner_for_engine: tarpaulin names itself" {
  run runner_for_engine tarpaulin
  assert_output "tarpaulin"
}

@test "runner_for_engine: an unknown engine exits naming the two it knows" {
  run runner_for_engine kcov
  assert_failure
  assert_output --partial "Unknown coverage engine 'kcov'"
  assert_output --partial "tarpaulin or llvm-cov"
}

@test "suite_config: the runner's defaults, untouched without an ignore" {
  cfg="$(suite_config llvm_cov "")"

  @get runner "$cfg" '.runner'
  assert_equal "$runner" "llvm_cov"
  @get ignore "$cfg" '.ignore'
  assert_equal "$ignore" "null"
}

@test "suite_config: an ignore overlays the defaults and leaves the rest" {
  cfg="$(suite_config tarpaulin 'src/bin/*')"

  @get ignore "$cfg" '.ignore'
  assert_equal "$ignore" "src/bin/*"
  @get report_dir "$cfg" '.report_dir'
  assert_equal "$report_dir" "target/coverage/tarpaulin"
}

@test "thresholds_for: keys the threshold by the report's metric alone" {
  @obj report '.metric' regions
  thresholds="$(thresholds_for "$report" 75)"

  @get regions "$thresholds" '.regions'
  assert_equal "$regions" "75"
  @get thresholds_lines "$thresholds" '.lines'
  assert_equal "$thresholds_lines" "null"
}

@test "run: llvm-cov measures the workspace, prints the summary, passes at the threshold" {
  coverage -e llvm-cov -t 50
  assert_success
  assert_line "Total coverage: 88.89% (regions)"

  run cat "$ARGV_LOG"
  assert_output --partial "cargo llvm-cov --no-default-features --locked --json --output-path $TMP/target/coverage/llvm-cov/llvm-cov.json --workspace"
}

@test "run: fails below the threshold after printing the summary" {
  coverage -e llvm-cov -t 90
  assert_failure
  assert_line "Total coverage: 88.89% (regions)"
  assert_output --partial "Coverage 88.89% (regions) is below the 90% threshold"
}

@test "run: tarpaulin is the default engine and reports lines" {
  coverage -t 50
  assert_success
  assert_line "Total coverage: 100.00% (lines)"

  run cat "$ARGV_LOG"
  assert_output --partial "cargo tarpaulin --engine llvm --no-default-features --locked --out json --output-dir $TMP/target/coverage/tarpaulin --workspace"
}

@test "run: the harness flag drives llvm-cov through nextest under the tia profile" {
  coverage -e llvm-cov -H nextest -t 50
  assert_success
  assert_line "Total coverage: 88.89% (regions)"

  run cat "$ARGV_LOG"
  assert_output --partial "cargo llvm-cov nextest --no-default-features --locked --json --output-path $TMP/target/coverage/llvm-cov/llvm-cov.json --workspace --profile tia --tool-config-file shellops:$SHELLOPS_DIR/lib/testing/frameworks/nextest/nextest.toml --no-tests=warn"
}

@test "suite_config: a harness overlays the defaults" {
  cfg="$(suite_config llvm_cov "" nextest)"
  @get harness "$cfg" '.harness'
  assert_equal "$harness" "nextest"
  @get runner "$cfg" '.runner'
  assert_equal "$runner" "llvm_cov"
}

@test "run: the default threshold is 90" {
  coverage -e llvm-cov
  assert_failure
  assert_output --partial "below the 90% threshold"
}

@test "run: the ignore flag reaches each engine in its own form" {
  coverage -e llvm-cov -t 50 -i 'src/bin/'
  assert_success
  run cat "$ARGV_LOG"
  assert_output --partial "--ignore-filename-regex src/bin/"

  coverage -i 'src/bin/*' -t 50
  assert_success
  run cat "$ARGV_LOG"
  assert_output --partial "--exclude-files src/bin/*"
}

@test "run: a fractional threshold gates as a number" {
  coverage -e llvm-cov -t 88.5
  assert_success

  coverage -e llvm-cov -t 88.9
  assert_failure
}

@test "run: a failing test run stops before any summary" {
  CARGO_STUB_EXIT=101 coverage -e llvm-cov -t 50
  assert_failure
  refute_output --partial "Total coverage"
}

@test "run: an unknown engine fails before running anything" {
  coverage -e kcov
  assert_failure
  assert_output --partial "Unknown coverage engine 'kcov'"
  [ ! -f "$ARGV_LOG" ]
}

@test "run: an unknown option fails" {
  coverage --bogus
  assert_failure
  assert_output --partial "Unknown option: --bogus"
}

@test "run: a flag without its value fails" {
  run bash "$SHELLOPS_DIR/actions/rust/coverage" --threshold
  assert_failure
}

@test "run: a project directory that does not exist fails" {
  run bash "$SHELLOPS_DIR/actions/rust/coverage" -t 50 "$TMP/nowhere"
  assert_failure
}

@test "help: prints usage and exits 0" {
  run bash "$SHELLOPS_DIR/actions/rust/coverage" --help
  assert_success
  assert_output --partial "Usage: action rust coverage"
}
