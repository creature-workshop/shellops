#!/usr/bin/env bats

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
  @set "$(defaults)" '.harness' 'nextest'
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
  cfg="$(@set "$(nextest_defaults)" '.manifest' 'engine/Cargo.toml')"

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
  cfg="$(@set "$(nextest_defaults)" '.ignore' 'src/bin/')"

  run llvm_cov_run_all "$cfg"
  assert_output "$(nextest_prefix) --ignore-filename-regex src/bin/ $(nextest_run_args)"
}

@test "harness nextest: the profile follows the suite config" {
  cfg="$(@set "$(nextest_defaults)" '.profile' 'ci')"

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
  cfg="$(@set "$(nextest_defaults)" '.manifest' 'engine/Cargo.toml')"

  run llvm_cov_junit_path "$cfg"
  assert_output "$TEST_PROJ/engine/target/nextest/tia/junit.xml"

  run llvm_cov_junit_path "$(defaults)"
  assert_output ""
}

@test "suite_defaults: the harness is cargo test" {
  assert_equal "$(@get "$(defaults)" '.harness')" "cargo"
}

@test "suite_schema: declares the harness with its two values" {
  schema="$(llvm_cov_suite_schema)"

  assert_equal "$(@get "$schema" '.properties.harness.enum' | jq -c .)" '["cargo","nextest"]'
}

@test "llvm_cov: registers itself under the 'llvm_cov' id" {
  assert_equal "$(testing__adapter_registered llvm_cov)" true
}

@test "llvm_cov: defines the coverage_summary role" {
  run command -v llvm_cov_coverage_summary
  assert_success
}

@test "run_all: measures the whole workspace under cargo-llvm-cov, writing a JSON export" {
  run llvm_cov_run_all "$(defaults)"
  assert_success
  assert_output "$(run_args_prefix) --workspace"
}

@test "run_all: targets the workspace named by the suite manifest" {
  cfg="$(@set "$(defaults)" '.manifest' 'engine/Cargo.toml')"

  run llvm_cov_run_all "$cfg"
  assert_output "$(run_args_prefix) --workspace --manifest-path $TEST_PROJ/engine/Cargo.toml"
}

@test "run_all: passes the cargo exit code through" {
  CARGO_STUB_EXIT=3 run llvm_cov_run_all "$(defaults)"
  assert_failure 3
}

@test "run_all: joins the ignore patterns into one --ignore-filename-regex" {
  cfg="$(@set "$(defaults)" '.ignore' "$(@arr 'src/bin/' 'main\.rs$')")"

  run llvm_cov_run_all "$cfg"
  assert_output "$(run_args_prefix) --ignore-filename-regex src/bin/|main\\.rs$ --workspace"
}

@test "run_all: a single ignore string is the whole regex" {
  cfg="$(@set "$(defaults)" '.ignore' 'src/bin/')"

  run llvm_cov_run_all "$cfg"
  assert_output "$(run_args_prefix) --ignore-filename-regex src/bin/ --workspace"
}

@test "run_all: cargo_args replaces the default instrumented-run arguments" {
  cfg="$(@set "$(defaults)" '.cargo_args' "$(@arr --features ml-features)")"

  run llvm_cov_run_all "$cfg"
  assert_output "cargo llvm-cov --features ml-features --json --output-path $TEST_PROJ/target/coverage/llvm-cov/llvm-cov.json --workspace"
}

@test "run_all: report_dir moves the export" {
  cfg="$(@set "$(defaults)" '.report_dir' 'reports/cov')"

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
  cfg="$(@set "$(defaults)" '.manifest' 'engine/Cargo.toml')"
  cargo__workspace_member_names() { @arr opcache; }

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

  assert_equal "$(@get "$cfg" '.runner')" "llvm_cov"
  assert_equal "$(@get "$cfg" '.glob')" "*.rs"
  assert_equal "$(@get "$cfg" '.report_dir')" "target/coverage/llvm-cov"
  assert_equal "$(@join "$(@get "$cfg" '.cargo_args')" ' ')" "--no-default-features --locked"
}

@test "suite_schema: pins the runner const and declares the coverage options" {
  schema="$(llvm_cov_suite_schema)"

  assert_equal "$(@get "$schema" '.properties.runner.const')" "llvm_cov"
  assert_equal "$(@get "$schema" '.properties | has("ignore")')" "true"
  assert_equal "$(@get "$schema" '.properties | has("report_dir")')" "true"
  assert_equal "$(@get "$schema" '.properties | has("cargo_args")')" "true"
  assert_equal "$(@get "$schema" '.additionalProperties')" "false"
}

@test "strategies: delegates to cargo's" {
  run llvm_cov_strategies
  assert_output "$(cargo_strategies)"
}

@test "coverage_summary: normalizes the export to regions, workspace-relative, attributed" {
  write_export
  cfg="$(@set "$(defaults)" '.suite' 'unit')"

  report="$(llvm_cov_coverage_summary "$cfg")"

  assert_equal "$(@get "$report" '.metric')" "regions"
  assert_equal "$(@get "$report" '.totals.covered')" "8"
  assert_equal "$(@get "$report" '.totals.total')" "13"
  assert_equal "$(@get "$report" '.files."src/lib.rs".covered')" "8"
  assert_equal "$(@get "$report" '.files."src/lib.rs".total')" "9"
  assert_equal "$(@get "$report" '.files."src/cli.rs".covered')" "0"
  assert_equal "$(@get "$report" '.files."src/lib.rs".suite')" "unit"
  assert_equal "$(@get "$report" '.files."src/lib.rs".runner')" "llvm_cov"
}

@test "coverage_summary: attributes to the runner id when the config names no suite" {
  write_export

  report="$(llvm_cov_coverage_summary "$(defaults)")"
  assert_equal "$(@get "$report" '.files."src/lib.rs".suite')" "llvm_cov"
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
  assert_output --partial '"metric":"regions"'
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
  cfg="$(@set "$(defaults)" '.ignore' "$(@arr 'src/bin/')")"

  run llvm_cov_run_all "$cfg"
  assert_output "$(run_args_prefix) --ignore-filename-regex src/bin/ --workspace"
}

@test "run_all: an empty cargo_args list adds nothing" {
  cfg="$(@set "$(defaults)" '.cargo_args' "$(@arr)")"

  run llvm_cov_run_all "$cfg"
  assert_output "$(no_args_prefix) --workspace"
}

@test "run_all: an empty ignore adds no exclusion" {
  run llvm_cov_run_all "$(@set "$(defaults)" '.ignore' '')"
  assert_output "$(run_args_prefix) --workspace"

  run llvm_cov_run_all "$(@set "$(defaults)" '.ignore' "$(@arr)")"
  assert_output "$(run_args_prefix) --workspace"
}

@test "run_selected: manifest, ignore and packages compose in one argv" {
  make_crate engine/opcache opcache
  make_crate engine/parser parser
  cfg="$(@set "$(defaults)" '.manifest' 'engine/Cargo.toml' '.ignore' 'src/bin/')"
  cargo__workspace_member_names() { @arr opcache parser; }

  run llvm_cov_run_selected "$cfg" engine/parser/src/lib.rs engine/opcache/src/lib.rs
  assert_output "$(run_args_prefix) --ignore-filename-regex src/bin/ --manifest-path $TEST_PROJ/engine/Cargo.toml -p opcache -p parser"
}

@test "run_selected: a non-member package falls back to the whole workspace, manifest kept" {
  make_crate tools/gen gen
  cfg="$(@set "$(defaults)" '.manifest' 'engine/Cargo.toml')"
  cargo__workspace_member_names() { @arr opcache; }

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

  assert_equal "$(@join "$(@get "$cfg" '.discovery')" ',')" "native"
  assert_equal "$(@get "$cfg" '.glob')" "*.rs"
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
  assert_equal "$(@len "$(@get "$report" '.files')")" "0"
  assert_equal "$(@get "$report" '.totals.covered')" "0"
  assert_equal "$(@get "$report" '.totals.total')" "0"
}

@test "coverage_summary: a file outside the workspace keeps its absolute path" {
  write_outside_report

  report="$(llvm_cov_coverage_summary "$(defaults)")"
  assert_equal "$(@get "$report" '.files | keys | .[0]')" "/opt/dep/src/lib.rs"
}

@test "coverage_summary: attributes to the suite name an effective config carries" {
  write_report
  effective="$(testing__effective_suites "$(@obj '.cov' "$(@obj '.runner' llvm_cov)")")"

  report="$(llvm_cov_coverage_summary "$(@get "$effective" '.cov')")"
  assert_equal "$(@get "$report" '.files."src/lib.rs".suite')" "cov"
  assert_equal "$(@get "$report" '.files."src/lib.rs".runner')" "llvm_cov"
}

@test "coverage_summary: a report_dir override is where the summary reads from" {
  cfg="$(@set "$(defaults)" '.report_dir' 'reports/cov')"
  write_report_to "$TEST_PROJ/reports/cov"

  run llvm_cov_coverage_summary "$cfg"
  assert_success
  assert_output --partial '"metric":'
}

@test "run_all: an empty pattern inside the ignore list is dropped, not joined" {
  cfg="$(@set "$(defaults)" '.ignore' "$(@arr 'src/bin/' '')")"

  run llvm_cov_run_all "$cfg"
  assert_output "$(run_args_prefix) --ignore-filename-regex src/bin/ --workspace"
}
