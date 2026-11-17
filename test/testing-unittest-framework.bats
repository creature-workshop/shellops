#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

# Covers the unittest runner: registration, the unittest command each run method
# builds, coverage.py around it when the suite names sources, the report
# coverage_summary normalizes from coverage.py's JSON, and the schema and
# defaults the suite config composes from.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/unittest/unittest.runner.op.sh"
  testing__load_runner unittest
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

# Creates a scoped project root and points $PROJ at it.
setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  export ARGV_LOG="$TEST_PROJ/argv"
}

# Installs a fake python3 first on PATH that logs its argv and working
# directory, writes a coverage.py report when asked for `coverage json`, and
# exits with $1 (default 0) for a unittest run.
write_unittest_stub() {
  local exit_code="${1:-0}"
  STUB_BIN="$TEST_PROJ/stub-bin"
  mkdir -p "$STUB_BIN"
  cat > "$STUB_BIN/python3" <<'STUB'
#!/bin/sh
echo "python3 $*" >> "$ARGV_LOG"
pwd >> "$ARGV_LOG"
case "$*" in
  "-m coverage json"*)
    out=""
    prev=""
    for arg in "$@"; do
      if [ "$prev" = "-o" ]; then out="$arg"; fi
      prev="$arg"
    done
    printf '%s\n' "$COVERAGE_JSON" > "$out"
    exit 0
    ;;
esac
exit "$UNITTEST_EXIT"
STUB
  chmod +x "$STUB_BIN/python3"
  export PATH="$STUB_BIN:$PATH"
  export UNITTEST_EXIT="$exit_code"
  export COVERAGE_JSON='{"files":{"workshop/plan.py":{"summary":{"covered_lines":8,"num_statements":10}},"workshop/ops.py":{"summary":{"covered_lines":2,"num_statements":2}}},"totals":{"covered_lines":10,"num_statements":12}}'
}

@test "register: the unittest plugin loads under its id, with no registration of its own" {
  assert_equal "$(testing__adapter_registered unittest)" true
}

@test "register: loading the plugin again does not double-register" {
  import "$SHELLOPS_DIR/lib/testing/frameworks/unittest/unittest.runner.op.sh"
  testing__load_runner unittest

  run testing__adapter_ids
  assert_success
  assert_struct '["unittest"]'
}

@test "run_selected: runs unittest over the given files, from the project dir, with no coverage by default" {
  setup_proj
  write_unittest_stub

  run unittest_run_selected "$(unittest_suite_defaults)" tests/test_plan.py tests/test_ops.py
  assert_success

  run cat "$ARGV_LOG"
  assert_line "python3 -m unittest tests/test_plan.py tests/test_ops.py"
  assert_line "$TEST_PROJ"
  refute_output --partial "coverage"
}

@test "run_selected: wraps unittest in coverage.py and writes the report when the suite names sources" {
  setup_proj
  write_unittest_stub
  @arr first workshop dashboard
  @set cfg "$(unittest_suite_defaults)" '.source' "$first"

  run unittest_run_selected "$cfg" tests/test_plan.py
  assert_success

  run cat "$ARGV_LOG"
  assert_line "python3 -m coverage run --source=workshop,dashboard -m unittest tests/test_plan.py"
  assert_line "python3 -m coverage json -q -o $TEST_PROJ/.ops/cache/coverage/unittest/coverage.json"
  assert [ -f "$TEST_PROJ/.ops/cache/coverage/unittest/coverage.json" ]
}

@test "run_selected: a failing run still writes the report and passes the failure through" {
  setup_proj
  write_unittest_stub 1
  @arr first workshop
  @set cfg "$(unittest_suite_defaults)" '.source' "$first"

  run unittest_run_selected "$cfg" tests/test_plan.py
  assert_failure
  assert [ -f "$TEST_PROJ/.ops/cache/coverage/unittest/coverage.json" ]
}

@test "run_selected: honors the suite's interpreter and project_dir" {
  setup_proj
  write_unittest_stub
  mkdir -p "$TEST_PROJ/app"
  @set cfg "$(unittest_suite_defaults)" '.interpreter' "python3 -X dev"
  @set cfg "$cfg" '.project_dir' "app"

  run unittest_run_selected "$cfg" tests/test_app.py
  assert_success

  run cat "$ARGV_LOG"
  assert_line "python3 -X dev -m unittest tests/test_app.py"
  assert_line "$TEST_PROJ/app"
}

@test "run_selected: fails when no test files are given" {
  setup_proj

  run unittest_run_selected "$(unittest_suite_defaults)"
  assert_failure
  assert_output --partial "no test files"
}

@test "run_all: discovers from the suite's root with the project dir as the top level" {
  setup_proj
  write_unittest_stub
  @set cfg "$(unittest_suite_defaults)" '.root' "spec"

  run unittest_run_all "$cfg"
  assert_success

  run cat "$ARGV_LOG"
  assert_line "python3 -m unittest discover -s spec -t . -p test_*.py"
}

@test "coverage_summary: normalizes coverage.py's report to lines, keyed by workspace path" {
  setup_proj
  write_unittest_stub
  @arr first workshop
  @set cfg "$(unittest_suite_defaults)" '.source' "$first"
  unittest_run_selected "$cfg" tests/test_plan.py

  run unittest_coverage_summary "$cfg"
  assert_success
  @get metric "$output" '.metric'
  assert_equal "$metric" "lines"
  @get covered "$output" '.totals.covered'
  assert_equal "$covered" "10"
  @get total "$output" '.totals.total'
  assert_equal "$total" "12"
  @get workshop_covered "$output" '.files."workshop/plan.py".covered'
  assert_equal "$workshop_covered" "8"
  @get runner "$output" '.files."workshop/plan.py".runner'
  assert_equal "$runner" "unittest"
  @get suite "$output" '.files."workshop/plan.py".suite'
  assert_equal "$suite" "unittest"
}

@test "coverage_summary: puts the files under a project_dir below the root" {
  setup_proj
  write_unittest_stub
  mkdir -p "$TEST_PROJ/app"
  @arr first workshop
  @set cfg "$(unittest_suite_defaults)" '.source' "$first"
  @set cfg "$cfg" '.project_dir' "app"
  @set cfg "$cfg" '.suite' "unit"
  unittest_run_selected "$cfg" tests/test_plan.py

  run unittest_coverage_summary "$cfg"
  assert_success
  @get total "$output" '.files."app/workshop/plan.py".total'
  assert_equal "$total" "10"
  @get suite "$output" '.files."app/workshop/plan.py".suite'
  assert_equal "$suite" "unit"
}

@test "coverage_summary: fails, saying so, before any run wrote a report" {
  setup_proj

  run unittest_coverage_summary "$(unittest_suite_defaults)"
  assert_failure
  assert_output --partial "no coverage report"
}

@test "suite_schema: pins the runner const and names the unittest fields" {
  local frag
  frag="$(unittest_suite_schema)"
  @get runner_const "$frag" '.properties.runner.const'
  assert_equal "$runner_const" "unittest"
  @get additional_properties "$frag" '.additionalProperties'
  assert_equal "$additional_properties" "false"
  @get type "$frag" '.properties.interpreter.type'
  assert_equal "$type" "string"
  @get source_type "$frag" '.properties.source.type'
  assert_equal "$source_type" "array"
  @get report_dir_type "$frag" '.properties.report_dir.type'
  assert_equal "$report_dir_type" "string"
}

@test "suite_defaults: tests under tests/ as test_<stem>.py, python3, nothing measured" {
  local d
  d="$(unittest_suite_defaults)"
  @get runner "$d" '.runner'
  assert_equal "$runner" "unittest"
  @get root "$d" '.root'
  assert_equal "$root" "tests"
  @get glob "$d" '.glob'
  assert_equal "$glob" "test_*.py"
  @get interpreter "$d" '.interpreter'
  assert_equal "$interpreter" "python3"
  assert_equal "$(json_at "$d" .source)" '[]'
  assert_equal "$(json_at "$d" .discovery)" '["sibling","filename"]'
}

@test "strategies: unittest opts into the resolver's sibling and filename strategies" {
  assert_equal "$(json_of "$(unittest_strategies)")" '["sibling","filename"]'
}
