#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # a verb assigns in the test's own shell, and bats runs each test in a subshell

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/cargo/fixtures.sh"

  setup_cargo_stub
  setup_proj

  import "$SHELLOPS_DIR/lib/testing/frameworks/llvm_cov/llvm_cov.runner.op.sh"
  testing__load_runner llvm_cov

  # The runner asserts its tooling before running; the stubbed cargo needs none.
  rust__assert_cargo_tool() { :; }
  rust__assert_rustup_component() { :; }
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

# Writes a cargo-llvm-cov JSON export at the suite's report path, as a run would
# leave it: two files under the workspace root with absolute filenames.
write_export() {
  mkdir -p "$TEST_PROJ/target/coverage/llvm-cov"
  cat > "$TEST_PROJ/target/coverage/llvm-cov/llvm-cov.json" <<EOF
{
  "data": [{
    "files": [
      {"filename": "$TEST_PROJ/src/lib.rs", "summary": {"regions": {"count": 9, "covered": 8, "percent": 88.9}, "lines": {"count": 2, "covered": 2}}},
      {"filename": "$TEST_PROJ/src/cli.rs", "summary": {"regions": {"count": 4, "covered": 0, "percent": 0}, "lines": {"count": 3, "covered": 0}}}
    ],
    "totals": {"regions": {"count": 13, "covered": 8, "percent": 61.5}, "lines": {"count": 5, "covered": 2}}
  }]
}
EOF
}

defaults() {
  llvm_cov_suite_defaults
}

run_args_prefix() {
  echo "cargo llvm-cov --no-default-features --locked --json --output-path $TEST_PROJ/target/coverage/llvm-cov/llvm-cov.json"
}

# The suite defaults with nextest as the harness.
nextest_defaults() {
  @set __nextest_defaults__out "$(defaults)" '.harness' 'nextest'
  println "$__nextest_defaults__out"
}

nextest_prefix() {
  echo "cargo llvm-cov nextest --no-default-features --locked --json --output-path $TEST_PROJ/target/coverage/llvm-cov/llvm-cov.json"
}

nextest_run_args() {
  echo "--workspace --profile tia --tool-config-file shellops:$SHELLOPS_DIR/lib/testing/frameworks/nextest/nextest.toml --no-tests=warn"
}

@test "harness nextest: run_all measures the whole workspace through cargo llvm-cov nextest under the tia profile" {
  run llvm_cov_run_all "$(nextest_defaults)"
  assert_success
  assert_output "$(nextest_prefix) $(nextest_run_args)"
}

@test "harness nextest: run_all targets the suite manifest" {
  @set cfg "$(nextest_defaults)" '.manifest' 'engine/Cargo.toml'

  run llvm_cov_run_all "$cfg"
  assert_output "$(nextest_prefix) $(nextest_run_args) --manifest-path $TEST_PROJ/engine/Cargo.toml"
}

@test "harness nextest: run_selected filters the run to the owning packages" {
  make_crate zeta zeta
  make_crate alpha alpha

  run llvm_cov_run_selected "$(nextest_defaults)" zeta/src/lib.rs alpha/src/lib.rs
  assert_success
  assert_output "$(nextest_prefix) $(nextest_run_args) -E package(alpha) | package(zeta)"
}

@test "harness nextest: run_selected measures the whole workspace when no file maps to a package" {
  run llvm_cov_run_selected "$(nextest_defaults)" README.md
  assert_output "$(nextest_prefix) $(nextest_run_args)"
}

@test "harness nextest: the ignore regex sits with llvm-cov's options, ahead of nextest's" {
  @set cfg "$(nextest_defaults)" '.ignore' 'src/bin/'

  run llvm_cov_run_all "$cfg"
  assert_output "$(nextest_prefix) --ignore-filename-regex src/bin/ $(nextest_run_args)"
}

@test "harness nextest: the profile follows the suite config" {
  @set cfg "$(nextest_defaults)" '.profile' 'ci'

  run llvm_cov_run_all "$cfg"
  assert_output --partial "--profile ci"
}

@test "harness nextest: refuses to run when cargo-nextest is not provisioned" {
  rust__assert_cargo_tool() { [ "$1" != cargo-nextest ]; }

  run llvm_cov_run_all "$(nextest_defaults)"
  assert_failure
  refute_output --partial "cargo llvm-cov"

  run llvm_cov_run_all "$(defaults)"
  assert_success
}

@test "harness nextest: passes the exit code through" {
  CARGO_STUB_EXIT=5 run llvm_cov_run_all "$(nextest_defaults)"
  assert_failure 5
}

@test "escape_key: package under nextest, the file-path default under cargo test" {
  run llvm_cov_escape_key "$(nextest_defaults)"
  assert_output "package"

  run llvm_cov_escape_key "$(defaults)"
  assert_output "file-path"
}

@test "selected_packages: the owning packages under nextest, none under cargo test" {
  make_crate foo foo

  run llvm_cov_selected_packages "$(nextest_defaults)" foo/src/lib.rs
  assert_struct '["foo"]'

  run llvm_cov_selected_packages "$(defaults)" foo/src/lib.rs
  assert_struct '[]'
}

@test "junit_path: nextest's report under nextest, none under cargo test" {
  @set cfg "$(nextest_defaults)" '.manifest' 'engine/Cargo.toml'

  run llvm_cov_junit_path "$cfg"
  assert_output "$TEST_PROJ/engine/target/nextest/tia/junit.xml"

  run llvm_cov_junit_path "$(defaults)"
  assert_output ""
}

@test "suite_defaults: the harness is cargo test" {
  @get harness "$(defaults)" '.harness'
  assert_equal "$harness" "cargo"
}

@test "suite_schema: declares the harness with its two values" {
  schema="$(llvm_cov_suite_schema)"

  @get enum "$schema" '.properties.harness.enum'
  assert_equal "$(json_of "$enum")" '["cargo","nextest"]'
}

@test "llvm_cov: registers itself under the 'llvm_cov' id" {
  assert_equal "$(testing__adapter_registered llvm_cov)" true
}

@test "llvm_cov: defines the coverage_summary method" {
  run command -v llvm_cov_coverage_summary
  assert_success
}

@test "run_all: measures the whole workspace under cargo-llvm-cov, writing a JSON export" {
  run llvm_cov_run_all "$(defaults)"
  assert_success
  assert_output "$(run_args_prefix) --workspace"
}

@test "run_all: targets the workspace named by the suite manifest" {
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml'

  run llvm_cov_run_all "$cfg"
  assert_output "$(run_args_prefix) --workspace --manifest-path $TEST_PROJ/engine/Cargo.toml"
}

@test "run_all: passes the cargo exit code through" {
  CARGO_STUB_EXIT=3 run llvm_cov_run_all "$(defaults)"
  assert_failure 3
}

@test "run_all: joins the ignore patterns into one --ignore-filename-regex" {
  @arr ignore 'src/bin/' 'main\.rs$'
  @set cfg "$(defaults)" '.ignore' "$ignore"

  run llvm_cov_run_all "$cfg"
  assert_output "$(run_args_prefix) --ignore-filename-regex src/bin/|main\\.rs$ --workspace"
}

@test "run_all: a single ignore string is the whole regex" {
  @set cfg "$(defaults)" '.ignore' 'src/bin/'

  run llvm_cov_run_all "$cfg"
  assert_output "$(run_args_prefix) --ignore-filename-regex src/bin/ --workspace"
}

@test "run_all: cargo_args replaces the default instrumented-run arguments" {
  @arr cargo_args --features ml-features
  @set cfg "$(defaults)" '.cargo_args' "$cargo_args"

  run llvm_cov_run_all "$cfg"
  assert_output "cargo llvm-cov --features ml-features --json --output-path $TEST_PROJ/target/coverage/llvm-cov/llvm-cov.json --workspace"
}

@test "run_all: report_dir moves the export" {
  @set cfg "$(defaults)" '.report_dir' 'reports/cov'

  run llvm_cov_run_all "$cfg"
  assert_output "cargo llvm-cov --no-default-features --locked --json --output-path $TEST_PROJ/reports/cov/llvm-cov.json --workspace"
  [[ -d "$TEST_PROJ/reports/cov" ]]
}

@test "run_selected: maps a file to its owning package and measures -p" {
  make_crate foo foo

  run llvm_cov_run_selected "$(defaults)" foo/src/lib.rs
  assert_success
  assert_output "$(run_args_prefix) -p foo"
}

@test "run_selected: unions packages across crates, sorted" {
  make_crate zeta zeta
  make_crate alpha alpha

  run llvm_cov_run_selected "$(defaults)" zeta/src/lib.rs alpha/src/lib.rs
  assert_output "$(run_args_prefix) -p alpha -p zeta"
}

@test "run_selected: measures the whole workspace when no file maps to a package" {
  run llvm_cov_run_selected "$(defaults)" README.md
  assert_output "$(run_args_prefix) --workspace"
}

@test "run_selected: targets the suite manifest while selecting packages" {
  make_crate engine/opcache opcache
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml'
  cargo__workspace_member_names() { @arr __cargo__workspace_member_names__out opcache; println "$__cargo__workspace_member_names__out"; }

  run llvm_cov_run_selected "$cfg" engine/opcache/src/lib.rs
  assert_output "$(run_args_prefix) --manifest-path $TEST_PROJ/engine/Cargo.toml -p opcache"
}

@test "run: refuses to run when cargo-llvm-cov is not provisioned" {
  rust__assert_cargo_tool() { return 1; }

  run llvm_cov_run_all "$(defaults)"
  assert_failure
  refute_output --partial "cargo llvm-cov"
}

@test "run: refuses to run when the llvm-tools component is not provisioned" {
  rust__assert_rustup_component() { return 1; }

  run llvm_cov_run_all "$(defaults)"
  assert_failure
  refute_output --partial "cargo llvm-cov"
}

@test "suite_defaults: cargo's defaults under the llvm_cov id, with report dir and cargo args" {
  cfg="$(defaults)"

  @get runner "$cfg" '.runner'
  assert_equal "$runner" "llvm_cov"
  @get glob "$cfg" '.glob'
  assert_equal "$glob" "*.rs"
  @get report_dir "$cfg" '.report_dir'
  assert_equal "$report_dir" "target/coverage/llvm-cov"
  @get cargo_args "$cfg" '.cargo_args'
  @join joined "$cargo_args" ' '
  assert_equal "$joined" "--no-default-features --locked"
}

@test "suite_schema: pins the runner const and declares the coverage options" {
  schema="$(llvm_cov_suite_schema)"

  @get runner_const "$schema" '.properties.runner.const'
  assert_equal "$runner_const" "llvm_cov"
  has_ignore="$(has_member "$schema" .properties ignore)"
  assert_equal "$has_ignore" "true"
  has_report_dir="$(has_member "$schema" .properties report_dir)"
  assert_equal "$has_report_dir" "true"
  has_cargo_args="$(has_member "$schema" .properties cargo_args)"
  assert_equal "$has_cargo_args" "true"
  @get additional_properties "$schema" '.additionalProperties'
  assert_equal "$additional_properties" "false"
}

@test "strategies: delegates to cargo's" {
  run llvm_cov_strategies
  assert_output "$(cargo_strategies)"
}

@test "coverage_summary: normalizes the export to regions, workspace-relative, attributed" {
  write_export
  @set cfg "$(defaults)" '.suite' 'unit'

  report="$(llvm_cov_coverage_summary "$cfg")"

  @get metric "$report" '.metric'
  assert_equal "$metric" "regions"
  @get covered "$report" '.totals.covered'
  assert_equal "$covered" "8"
  @get total "$report" '.totals.total'
  assert_equal "$total" "13"
  @get src_covered "$report" '.files."src/lib.rs".covered'
  assert_equal "$src_covered" "8"
  @get src_total "$report" '.files."src/lib.rs".total'
  assert_equal "$src_total" "9"
  @get files_src_covered "$report" '.files."src/cli.rs".covered'
  assert_equal "$files_src_covered" "0"
  @get suite "$report" '.files."src/lib.rs".suite'
  assert_equal "$suite" "unit"
  @get runner "$report" '.files."src/lib.rs".runner'
  assert_equal "$runner" "llvm_cov"
}

@test "coverage_summary: attributes to the runner id when the config names no suite" {
  write_export

  report="$(llvm_cov_coverage_summary "$(defaults)")"
  @get suite "$report" '.files."src/lib.rs".suite'
  assert_equal "$suite" "llvm_cov"
}

@test "coverage_summary: fails when the suite has not been run" {
  run llvm_cov_coverage_summary "$(defaults)"
  assert_failure
  assert_output --partial "no export at"
}

@test "coverage_summary: reaches the export through testing__coverage_summary" {
  write_export

  run testing__coverage_summary llvm_cov "$(defaults)"
  assert_success
  assert_equal "$(text_at "$output" .metric)" regions
}

no_args_prefix() {
  echo "cargo llvm-cov --json --output-path $TEST_PROJ/target/coverage/llvm-cov/llvm-cov.json"
}

# Writes an llvm-cov export with the given JSON body into a directory.
write_report_to() {
  mkdir -p "$1"
  printf '%s\n' "${2:-$(export_body)}" > "$1/llvm-cov.json"
}

export_body() {
  cat <<JSON
{"data": [{"files": [{"filename": "$TEST_PROJ/src/lib.rs", "summary": {"regions": {"count": 9, "covered": 8}}}], "totals": {"regions": {"count": 9, "covered": 8}}}]}
JSON
}

write_report() {
  write_export
}

write_empty_report() {
  write_report_to "$TEST_PROJ/target/coverage/llvm-cov" '{"data": [{"files": [], "totals": {"regions": {"count": 0, "covered": 0}}}]}'
}

write_outside_report() {
  write_report_to "$TEST_PROJ/target/coverage/llvm-cov" '{"data": [{"files": [{"filename": "/opt/dep/src/lib.rs", "summary": {"regions": {"count": 2, "covered": 1}}}], "totals": {"regions": {"count": 2, "covered": 1}}}]}'
}

@test "run_selected: passes the cargo exit code through" {
  make_crate foo foo

  CARGO_STUB_EXIT=2 run llvm_cov_run_selected "$(defaults)" foo/src/lib.rs
  assert_failure 2
}

@test "run_all: an ignore list of one is the regex itself, no separator" {
  @arr ignore 'src/bin/'
  @set cfg "$(defaults)" '.ignore' "$ignore"

  run llvm_cov_run_all "$cfg"
  assert_output "$(run_args_prefix) --ignore-filename-regex src/bin/ --workspace"
}

@test "run_all: an empty cargo_args list adds nothing" {
  @arr no_cargo_args
  @set cfg "$(defaults)" '.cargo_args' "$no_cargo_args"

  run llvm_cov_run_all "$cfg"
  assert_output "$(no_args_prefix) --workspace"
}

@test "run_all: an empty ignore adds no exclusion" {
  @set no_ignore "$(defaults)" '.ignore' ''
  run llvm_cov_run_all "$no_ignore"
  assert_output "$(run_args_prefix) --workspace"

  @arr no_ignore
  @set with_ignore "$(defaults)" '.ignore' "$no_ignore"
  run llvm_cov_run_all "$with_ignore"
  assert_output "$(run_args_prefix) --workspace"
}

@test "run_selected: manifest, ignore and packages compose in one argv" {
  make_crate engine/opcache opcache
  make_crate engine/parser parser
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml' '.ignore' 'src/bin/'
  cargo__workspace_member_names() { @arr __cargo__workspace_member_names__out opcache parser; println "$__cargo__workspace_member_names__out"; }

  run llvm_cov_run_selected "$cfg" engine/parser/src/lib.rs engine/opcache/src/lib.rs
  assert_output "$(run_args_prefix) --ignore-filename-regex src/bin/ --manifest-path $TEST_PROJ/engine/Cargo.toml -p opcache -p parser"
}

@test "run_selected: a non-member package falls back to the whole workspace, manifest kept" {
  make_crate tools/gen gen
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml'
  cargo__workspace_member_names() { @arr __cargo__workspace_member_names__out opcache; println "$__cargo__workspace_member_names__out"; }

  run llvm_cov_run_selected "$cfg" tools/gen/src/lib.rs
  assert_output "$(run_args_prefix) --manifest-path $TEST_PROJ/engine/Cargo.toml --workspace"
}

@test "run: testing__run dispatches run_all and run_selected to this runner" {
  make_crate foo foo

  run testing__run llvm_cov "$(defaults)"
  assert_output "$(run_args_prefix) --workspace"

  run testing__run llvm_cov "$(defaults)" foo/src/lib.rs
  assert_output "$(run_args_prefix) -p foo"
}

@test "suite_defaults: keeps cargo's discovery and glob" {
  cfg="$(defaults)"

  @get discovery "$cfg" '.discovery'
  @join joined "$discovery" ','
  assert_equal "$joined" "native"
  @get glob "$cfg" '.glob'
  assert_equal "$glob" "*.rs"
}

@test "discover_all and discover: delegate to cargo's, arguments intact" {
  cargo_discover_all() { echo "all: $*"; }
  cargo_discover() { echo "one: $*"; }

  run llvm_cov_discover_all native '{"a":["crates"]}' '["*.rs"]' '[]'
  assert_output 'all: native {"a":["crates"]} ["*.rs"] []'

  run llvm_cov_discover native '["crates"]' '["*.rs"]' '[]'
  assert_output 'one: native ["crates"] ["*.rs"] []'
}

@test "coverage_summary: an empty run normalizes to no files and nothing to cover" {
  write_empty_report

  report="$(llvm_cov_coverage_summary "$(defaults)")"
  @get files "$report" '.files'
  @len count "$files"
  assert_equal "$count" "0"
  @get covered "$report" '.totals.covered'
  assert_equal "$covered" "0"
  @get total "$report" '.totals.total'
  assert_equal "$total" "0"
}

@test "coverage_summary: a file outside the workspace keeps its absolute path" {
  write_outside_report

  report="$(llvm_cov_coverage_summary "$(defaults)")"
  files="$(key_names "$report" .files)"
  assert_equal "$files" "/opt/dep/src/lib.rs"
}

@test "coverage_summary: attributes to the suite name an effective config carries" {
  write_report
  @obj first '.runner' llvm_cov
  @obj second '.cov' "$first"
  effective="$(testing__effective_suites "$second")"

  @get cov "$effective" '.cov'
  report="$(llvm_cov_coverage_summary "$cov")"
  @get suite "$report" '.files."src/lib.rs".suite'
  assert_equal "$suite" "cov"
  @get runner "$report" '.files."src/lib.rs".runner'
  assert_equal "$runner" "llvm_cov"
}

@test "coverage_summary: a report_dir override is where the summary reads from" {
  @set cfg "$(defaults)" '.report_dir' 'reports/cov'
  write_report_to "$TEST_PROJ/reports/cov"

  run llvm_cov_coverage_summary "$cfg"
  assert_success
  assert_output --partial '"metric":'
}

@test "run_all: an empty pattern inside the ignore list is dropped, not joined" {
  @arr ignore 'src/bin/' ''
  @set cfg "$(defaults)" '.ignore' "$ignore"

  run llvm_cov_run_all "$cfg"
  assert_output "$(run_args_prefix) --ignore-filename-regex src/bin/ --workspace"
}
