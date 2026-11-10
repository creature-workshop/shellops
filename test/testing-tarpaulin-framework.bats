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

@test "tarpaulin: defines the coverage_summary role" {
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
  @arr at1 'src/bin/*' 'src/main.rs'
  @set cfg "$(defaults)" '.ignore' "$at1"

  run tarpaulin_run_all "$cfg"
  assert_output "$(run_args_prefix) --exclude-files src/bin/* --exclude-files src/main.rs --workspace"
}

@test "run_all: a single ignore string is one --exclude-files" {
  @set cfg "$(defaults)" '.ignore' 'src/bin/*'

  run tarpaulin_run_all "$cfg"
  assert_output "$(run_args_prefix) --exclude-files src/bin/* --workspace"
}

@test "run_all: cargo_args replaces the default instrumented-run arguments" {
  @arr at2 --features ml-features
  @set cfg "$(defaults)" '.cargo_args' "$at2"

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

  @get at3 "$cfg" '.runner'
  assert_equal "$at3" "tarpaulin"
  @get at4 "$cfg" '.glob'
  assert_equal "$at4" "*.rs"
  @get at5 "$cfg" '.report_dir'
  assert_equal "$at5" "target/coverage/tarpaulin"
  @get at6 "$cfg" '.cargo_args'
  @join at7 "$at6" ' '
  assert_equal "$at7" "--no-default-features --locked"
}

@test "suite_schema: pins the runner const and declares the coverage options" {
  schema="$(tarpaulin_suite_schema)"

  @get at8 "$schema" '.properties.runner.const'
  assert_equal "$at8" "tarpaulin"
  @get at9 "$schema" '.properties | has("ignore")'
  assert_equal "$at9" "true"
  @get at10 "$schema" '.properties | has("report_dir")'
  assert_equal "$at10" "true"
  @get at11 "$schema" '.properties | has("cargo_args")'
  assert_equal "$at11" "true"
  @get at12 "$schema" '.additionalProperties'
  assert_equal "$at12" "false"
}

@test "strategies: delegates to cargo's" {
  run tarpaulin_strategies
  assert_output "$(cargo_strategies)"
}

@test "coverage_summary: normalizes the report to lines, workspace-relative, attributed" {
  write_report
  @set cfg "$(defaults)" '.suite' 'unit'

  report="$(tarpaulin_coverage_summary "$cfg")"

  @get at13 "$report" '.metric'
  assert_equal "$at13" "lines"
  @get at14 "$report" '.totals.covered'
  assert_equal "$at14" "8"
  @get at15 "$report" '.totals.total'
  assert_equal "$at15" "15"
  @get at16 "$report" '.files."src/lib.rs".covered'
  assert_equal "$at16" "8"
  @get at17 "$report" '.files."src/lib.rs".total'
  assert_equal "$at17" "10"
  @get at18 "$report" '.files."src/cli.rs".covered'
  assert_equal "$at18" "0"
  @get at19 "$report" '.files."src/lib.rs".suite'
  assert_equal "$at19" "unit"
  @get at20 "$report" '.files."src/lib.rs".runner'
  assert_equal "$at20" "tarpaulin"
}

@test "coverage_summary: attributes to the runner id when the config names no suite" {
  write_report

  report="$(tarpaulin_coverage_summary "$(defaults)")"
  @get at21 "$report" '.files."src/lib.rs".suite'
  assert_equal "$at21" "tarpaulin"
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
  assert_output --partial '"metric":"lines"'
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
  @get at22 "$report" '.files | keys | .[0]'
  assert_equal "$at22" "src/lib.rs"
}

@test "run_all: an ignore glob with a space stays one argument" {
  @set cfg "$(defaults)" '.ignore' 'src/odd name/*'
  function cargo() { for a in "$@"; do printf '[%s]' "$a"; done; }
  export -f cargo

  run tarpaulin_run_all "$cfg"
  assert_output --partial "[--exclude-files][src/odd name/*]"
}

@test "run_all: an empty cargo_args list adds nothing" {
  @arr at23
  @set cfg "$(defaults)" '.cargo_args' "$at23"

  run tarpaulin_run_all "$cfg"
  assert_output "$(no_args_prefix) --workspace"
}

@test "run_all: an empty ignore adds no exclusion" {
  @set at24 "$(defaults)" '.ignore' ''
  run tarpaulin_run_all "$at24"
  assert_output "$(run_args_prefix) --workspace"

  @arr at25
  @set at26 "$(defaults)" '.ignore' "$at25"
  run tarpaulin_run_all "$at26"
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

  @get at27 "$cfg" '.discovery'
  @join at28 "$at27" ','
  assert_equal "$at28" "native"
  @get at29 "$cfg" '.glob'
  assert_equal "$at29" "*.rs"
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
  @get at30 "$report" '.files'
  @len at31 "$at30"
  assert_equal "$at31" "0"
  @get at32 "$report" '.totals.covered'
  assert_equal "$at32" "0"
  @get at33 "$report" '.totals.total'
  assert_equal "$at33" "0"
}

@test "coverage_summary: a file outside the workspace keeps its absolute path" {
  write_outside_report

  report="$(tarpaulin_coverage_summary "$(defaults)")"
  @get at34 "$report" '.files | keys | .[0]'
  assert_equal "$at34" "/opt/dep/src/lib.rs"
}

@test "coverage_summary: attributes to the suite name an effective config carries" {
  write_report
  @obj at35 '.runner' tarpaulin
  @obj at36 '.cov' "$at35"
  effective="$(testing__effective_suites "$at36")"

  @get at37 "$effective" '.cov'
  report="$(tarpaulin_coverage_summary "$at37")"
  @get at38 "$report" '.files."src/lib.rs".suite'
  assert_equal "$at38" "cov"
  @get at39 "$report" '.files."src/lib.rs".runner'
  assert_equal "$at39" "tarpaulin"
}

@test "coverage_summary: a report_dir override is where the summary reads from" {
  @set cfg "$(defaults)" '.report_dir' 'reports/cov'
  write_report_to "$TEST_PROJ/reports/cov"

  run tarpaulin_coverage_summary "$cfg"
  assert_success
  assert_output --partial '"metric":'
}

@test "run_all: an empty pattern inside the ignore list is dropped" {
  @arr at40 'src/bin/*' ''
  @set cfg "$(defaults)" '.ignore' "$at40"

  run tarpaulin_run_all "$cfg"
  assert_output "$(run_args_prefix) --exclude-files src/bin/* --workspace"
}
