#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # a verb assigns in the test's own shell, and bats runs each test in a subshell

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/cargo/fixtures.sh"

  setup_cargo_stub
  setup_proj

  import "$SHELLOPS_DIR/lib/testing/frameworks/tarpaulin/tarpaulin.runner.op.sh"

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

# Writes a tarpaulin JSON report into the suite's report directory, as a run
# would leave it: two files under the workspace root, absolute paths split into
# components with a leading "/".
write_report() {
  mkdir -p "$TEST_PROJ/target/coverage/tarpaulin"
  cat > "$TEST_PROJ/target/coverage/tarpaulin/tarpaulin-report.json" <<EOF
{
  "files": [
    {"path": ["/", "${TEST_PROJ#/}", "src", "lib.rs"], "covered": 8, "coverable": 10},
    {"path": ["/", "${TEST_PROJ#/}", "src", "cli.rs"], "covered": 0, "coverable": 5}
  ],
  "covered": 8,
  "coverable": 15
}
EOF
}

defaults() {
  tarpaulin_suite_defaults
}

run_args_prefix() {
  echo "cargo tarpaulin --engine llvm --no-default-features --locked --out json --output-dir $TEST_PROJ/target/coverage/tarpaulin"
}

@test "tarpaulin: registers itself under the 'tarpaulin' id" {
  assert_equal "$(testing__adapter_registered tarpaulin)" true
}

@test "tarpaulin: defines the coverage_summary method" {
  run command -v tarpaulin_coverage_summary
  assert_success
}

@test "run_all: measures the whole workspace under tarpaulin, writing a JSON report" {
  run tarpaulin_run_all "$(defaults)"
  assert_success
  assert_output "$(run_args_prefix) --workspace"
}

@test "run_all: targets the workspace named by the suite manifest" {
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml'

  run tarpaulin_run_all "$cfg"
  assert_output "$(run_args_prefix) --workspace --manifest-path $TEST_PROJ/engine/Cargo.toml"
}

@test "run_all: passes the cargo exit code through" {
  CARGO_STUB_EXIT=3 run tarpaulin_run_all "$(defaults)"
  assert_failure 3
}

@test "run_all: hands each ignore pattern to tarpaulin as --exclude-files" {
  @arr ignore 'src/bin/*' 'src/main.rs'
  @set cfg "$(defaults)" '.ignore' "$ignore"

  run tarpaulin_run_all "$cfg"
  assert_output "$(run_args_prefix) --exclude-files src/bin/* --exclude-files src/main.rs --workspace"
}

@test "run_all: a single ignore string is one --exclude-files" {
  @set cfg "$(defaults)" '.ignore' 'src/bin/*'

  run tarpaulin_run_all "$cfg"
  assert_output "$(run_args_prefix) --exclude-files src/bin/* --workspace"
}

@test "run_all: cargo_args replaces the default instrumented-run arguments" {
  @arr cargo_args --features ml-features
  @set cfg "$(defaults)" '.cargo_args' "$cargo_args"

  run tarpaulin_run_all "$cfg"
  assert_output "cargo tarpaulin --engine llvm --features ml-features --out json --output-dir $TEST_PROJ/target/coverage/tarpaulin --workspace"
}

@test "run_all: report_dir moves the report" {
  @set cfg "$(defaults)" '.report_dir' 'reports/cov'

  run tarpaulin_run_all "$cfg"
  assert_output "cargo tarpaulin --engine llvm --no-default-features --locked --out json --output-dir $TEST_PROJ/reports/cov --workspace"
  [[ -d "$TEST_PROJ/reports/cov" ]]
}

@test "run_selected: maps a file to its owning package and measures -p" {
  make_crate foo foo

  run tarpaulin_run_selected "$(defaults)" foo/src/lib.rs
  assert_success
  assert_output "$(run_args_prefix) -p foo"
}

@test "run_selected: unions packages across crates, sorted" {
  make_crate zeta zeta
  make_crate alpha alpha

  run tarpaulin_run_selected "$(defaults)" zeta/src/lib.rs alpha/src/lib.rs
  assert_output "$(run_args_prefix) -p alpha -p zeta"
}

@test "run_selected: measures the whole workspace when no file maps to a package" {
  run tarpaulin_run_selected "$(defaults)" README.md
  assert_output "$(run_args_prefix) --workspace"
}

@test "run_selected: targets the suite manifest while selecting packages" {
  make_crate engine/opcache opcache
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml'
  cargo__workspace_member_names() { @arr __cargo__workspace_member_names__out opcache; println "$__cargo__workspace_member_names__out"; }

  run tarpaulin_run_selected "$cfg" engine/opcache/src/lib.rs
  assert_output "$(run_args_prefix) --manifest-path $TEST_PROJ/engine/Cargo.toml -p opcache"
}

@test "run_selected: passes the cargo exit code through" {
  make_crate foo foo

  CARGO_STUB_EXIT=2 run tarpaulin_run_selected "$(defaults)" foo/src/lib.rs
  assert_failure 2
}

@test "run: refuses to run when cargo-tarpaulin is not provisioned" {
  rust__assert_cargo_tool() { return 1; }

  run tarpaulin_run_all "$(defaults)"
  assert_failure
  refute_output --partial "cargo tarpaulin"
}

@test "suite_defaults: cargo's defaults under the tarpaulin id, with report dir and cargo args" {
  cfg="$(defaults)"

  @get runner "$cfg" '.runner'
  assert_equal "$runner" "tarpaulin"
  @get glob "$cfg" '.glob'
  assert_equal "$glob" "*.rs"
  @get report_dir "$cfg" '.report_dir'
  assert_equal "$report_dir" "target/coverage/tarpaulin"
  @get cargo_args "$cfg" '.cargo_args'
  @join joined "$cargo_args" ' '
  assert_equal "$joined" "--no-default-features --locked"
}

@test "suite_schema: pins the runner const and declares the coverage options" {
  schema="$(tarpaulin_suite_schema)"

  @get runner_const "$schema" '.properties.runner.const'
  assert_equal "$runner_const" "tarpaulin"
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
  run tarpaulin_strategies
  assert_output "$(cargo_strategies)"
}

@test "coverage_summary: normalizes the report to lines, workspace-relative, attributed" {
  write_report
  @set cfg "$(defaults)" '.suite' 'unit'

  report="$(tarpaulin_coverage_summary "$cfg")"

  @get metric "$report" '.metric'
  assert_equal "$metric" "lines"
  @get covered "$report" '.totals.covered'
  assert_equal "$covered" "8"
  @get total "$report" '.totals.total'
  assert_equal "$total" "15"
  @get src_covered "$report" '.files."src/lib.rs".covered'
  assert_equal "$src_covered" "8"
  @get src_total "$report" '.files."src/lib.rs".total'
  assert_equal "$src_total" "10"
  @get files_src_covered "$report" '.files."src/cli.rs".covered'
  assert_equal "$files_src_covered" "0"
  @get suite "$report" '.files."src/lib.rs".suite'
  assert_equal "$suite" "unit"
  @get runner "$report" '.files."src/lib.rs".runner'
  assert_equal "$runner" "tarpaulin"
}

@test "coverage_summary: attributes to the runner id when the config names no suite" {
  write_report

  report="$(tarpaulin_coverage_summary "$(defaults)")"
  @get suite "$report" '.files."src/lib.rs".suite'
  assert_equal "$suite" "tarpaulin"
}

@test "coverage_summary: fails when the suite has not been run" {
  run tarpaulin_coverage_summary "$(defaults)"
  assert_failure
  assert_output --partial "no report at"
}

@test "coverage_summary: reaches the report through testing__coverage_summary" {
  write_report

  run testing__coverage_summary tarpaulin "$(defaults)"
  assert_success
  assert_equal "$(text_at "$output" .metric)" lines
}

no_args_prefix() {
  echo "cargo tarpaulin --engine llvm --out json --output-dir $TEST_PROJ/target/coverage/tarpaulin"
}

# Writes a tarpaulin report with the given JSON body into a directory.
write_report_to() {
  mkdir -p "$1"
  printf '%s\n' "${2:-$(report_body)}" > "$1/tarpaulin-report.json"
}

report_body() {
  cat <<JSON
{"files": [{"path": ["/", "${TEST_PROJ#/}", "src", "lib.rs"], "covered": 8, "coverable": 10}], "covered": 8, "coverable": 10}
JSON
}

write_empty_report() {
  write_report_to "$TEST_PROJ/target/coverage/tarpaulin" '{"files": [], "covered": 0, "coverable": 0}'
}

write_outside_report() {
  write_report_to "$TEST_PROJ/target/coverage/tarpaulin" '{"files": [{"path": ["/", "opt", "dep", "src", "lib.rs"], "covered": 1, "coverable": 2}], "covered": 1, "coverable": 2}'
}

@test "coverage_summary: joins relative path components without inventing a slash" {
  write_report_to "$TEST_PROJ/target/coverage/tarpaulin" '{"files": [{"path": ["src", "lib.rs"], "covered": 1, "coverable": 2}], "covered": 1, "coverable": 2}'

  report="$(tarpaulin_coverage_summary "$(defaults)")"
  files="$(key_names "$report" .files)"
  assert_equal "$files" "src/lib.rs"
}

@test "run_all: an ignore glob with a space stays one argument" {
  @set cfg "$(defaults)" '.ignore' 'src/odd name/*'
  function cargo() { for a in "$@"; do printf '[%s]' "$a"; done; }
  export -f cargo

  run tarpaulin_run_all "$cfg"
  assert_output --partial "[--exclude-files][src/odd name/*]"
}

@test "run_all: an empty cargo_args list adds nothing" {
  @arr no_cargo_args
  @set cfg "$(defaults)" '.cargo_args' "$no_cargo_args"

  run tarpaulin_run_all "$cfg"
  assert_output "$(no_args_prefix) --workspace"
}

@test "run_all: an empty ignore adds no exclusion" {
  @set no_ignore "$(defaults)" '.ignore' ''
  run tarpaulin_run_all "$no_ignore"
  assert_output "$(run_args_prefix) --workspace"

  @arr no_ignore
  @set with_ignore "$(defaults)" '.ignore' "$no_ignore"
  run tarpaulin_run_all "$with_ignore"
  assert_output "$(run_args_prefix) --workspace"
}

@test "run_selected: manifest, ignore and packages compose in one argv" {
  make_crate engine/opcache opcache
  make_crate engine/parser parser
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml' '.ignore' 'src/bin/*'
  cargo__workspace_member_names() { @arr __cargo__workspace_member_names__out opcache parser; println "$__cargo__workspace_member_names__out"; }

  run tarpaulin_run_selected "$cfg" engine/parser/src/lib.rs engine/opcache/src/lib.rs
  assert_output "$(run_args_prefix) --exclude-files src/bin/* --manifest-path $TEST_PROJ/engine/Cargo.toml -p opcache -p parser"
}

@test "run_selected: a non-member package falls back to the whole workspace, manifest kept" {
  make_crate tools/gen gen
  @set cfg "$(defaults)" '.manifest' 'engine/Cargo.toml'
  cargo__workspace_member_names() { @arr __cargo__workspace_member_names__out opcache; println "$__cargo__workspace_member_names__out"; }

  run tarpaulin_run_selected "$cfg" tools/gen/src/lib.rs
  assert_output "$(run_args_prefix) --manifest-path $TEST_PROJ/engine/Cargo.toml --workspace"
}

@test "run: testing__run dispatches run_all and run_selected to this runner" {
  make_crate foo foo

  run testing__run tarpaulin "$(defaults)"
  assert_output "$(run_args_prefix) --workspace"

  run testing__run tarpaulin "$(defaults)" foo/src/lib.rs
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

  run tarpaulin_discover_all native '{"a":["crates"]}' '["*.rs"]' '[]'
  assert_output 'all: native {"a":["crates"]} ["*.rs"] []'

  run tarpaulin_discover native '["crates"]' '["*.rs"]' '[]'
  assert_output 'one: native ["crates"] ["*.rs"] []'
}

@test "coverage_summary: an empty run normalizes to no files and nothing to cover" {
  write_empty_report

  report="$(tarpaulin_coverage_summary "$(defaults)")"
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

  report="$(tarpaulin_coverage_summary "$(defaults)")"
  files="$(key_names "$report" .files)"
  assert_equal "$files" "/opt/dep/src/lib.rs"
}

@test "coverage_summary: attributes to the suite name an effective config carries" {
  write_report
  @obj first '.runner' tarpaulin
  @obj second '.cov' "$first"
  effective="$(testing__effective_suites "$second")"

  @get cov "$effective" '.cov'
  report="$(tarpaulin_coverage_summary "$cov")"
  @get suite "$report" '.files."src/lib.rs".suite'
  assert_equal "$suite" "cov"
  @get runner "$report" '.files."src/lib.rs".runner'
  assert_equal "$runner" "tarpaulin"
}

@test "coverage_summary: a report_dir override is where the summary reads from" {
  @set cfg "$(defaults)" '.report_dir' 'reports/cov'
  write_report_to "$TEST_PROJ/reports/cov"

  run tarpaulin_coverage_summary "$cfg"
  assert_success
  assert_output --partial '"metric":'
}

@test "run_all: an empty pattern inside the ignore list is dropped" {
  @arr ignore 'src/bin/*' ''
  @set cfg "$(defaults)" '.ignore' "$ignore"

  run tarpaulin_run_all "$cfg"
  assert_output "$(run_args_prefix) --exclude-files src/bin/* --workspace"
}
