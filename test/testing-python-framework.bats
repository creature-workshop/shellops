#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

# Covers the python runner: registration, the unittest command each run role
# builds, coverage.py around it when the suite names sources, the report
# coverage_summary normalizes from coverage.py's JSON, and the schema and
# defaults the suite config composes from.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/python/python.runner.op.sh"
  testing__load_runner python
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
write_python_stub() {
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

@test "register: the python plugin loads under its id, with no registration of its own" {
  assert_equal "$(testing__adapter_registered python)" true
}

@test "register: loading the plugin again does not double-register" {
  import "$SHELLOPS_DIR/lib/testing/frameworks/python/python.runner.op.sh"
  testing__load_runner python

  run testing__adapter_ids
  assert_success
  assert_output '["python"]'
}

@test "run_selected: runs unittest over the given files, from the project dir, with no coverage by default" {
  setup_proj
  write_python_stub

  run python_run_selected "$(python_suite_defaults)" tests/test_plan.py tests/test_ops.py
  assert_success

  run cat "$ARGV_LOG"
  assert_line "python3 -m unittest tests/test_plan.py tests/test_ops.py"
  assert_line "$TEST_PROJ"
  refute_output --partial "coverage"
}

@test "run_selected: wraps unittest in coverage.py and writes the report when the suite names sources" {
  setup_proj
  write_python_stub
  cfg="$(@set "$(python_suite_defaults)" '.source' "$(@arr workshop dashboard)")"

  run python_run_selected "$cfg" tests/test_plan.py
  assert_success

  run cat "$ARGV_LOG"
  assert_line "python3 -m coverage run --source=workshop,dashboard -m unittest tests/test_plan.py"
  assert_line "python3 -m coverage json -q -o $TEST_PROJ/.ops/cache/coverage/python/coverage.json"
  assert [ -f "$TEST_PROJ/.ops/cache/coverage/python/coverage.json" ]
}

@test "run_selected: a failing run still writes the report and passes the failure through" {
  setup_proj
  write_python_stub 1
  cfg="$(@set "$(python_suite_defaults)" '.source' "$(@arr workshop)")"

  run python_run_selected "$cfg" tests/test_plan.py
  assert_failure
  assert [ -f "$TEST_PROJ/.ops/cache/coverage/python/coverage.json" ]
}

@test "run_selected: honors the suite's interpreter and project_dir" {
  setup_proj
  write_python_stub
  mkdir -p "$TEST_PROJ/app"
  cfg="$(@set "$(python_suite_defaults)" '.interpreter' "python3 -X dev")"
  cfg="$(@set "$cfg" '.project_dir' "app")"

  run python_run_selected "$cfg" tests/test_app.py
  assert_success

  run cat "$ARGV_LOG"
  assert_line "python3 -X dev -m unittest tests/test_app.py"
  assert_line "$TEST_PROJ/app"
}

@test "run_selected: runs the files through pytest when the suite names it, under coverage too" {
  setup_proj
  write_python_stub
  cfg="$(@set "$(python_suite_defaults)" '.framework' "pytest")"
  cfg="$(@set "$cfg" '.source' "$(@arr workshop)")"

  run python_run_selected "$cfg" tests/test_plan.py
  assert_success

  run cat "$ARGV_LOG"
  assert_line "python3 -m coverage run --source=workshop -m pytest tests/test_plan.py"
}

@test "run_selected: a framework that is neither unittest nor pytest is refused, naming it" {
  setup_proj
  write_python_stub
  cfg="$(@set "$(python_suite_defaults)" '.framework' "nose")"

  run python_run_selected "$cfg" tests/test_plan.py
  assert_failure
  assert_output --partial "framework must be unittest or pytest, not 'nose'"
}

@test "run_selected: fails when no test files are given" {
  setup_proj

  run python_run_selected "$(python_suite_defaults)"
  assert_failure
  assert_output --partial "no test files"
}

@test "run_all: discovers from the suite's root with the project dir as the top level" {
  setup_proj
  write_python_stub
  cfg="$(@set "$(python_suite_defaults)" '.root' "spec")"

  run python_run_all "$cfg"
  assert_success

  run cat "$ARGV_LOG"
  assert_line "python3 -m unittest discover -s spec -t . -p test_*.py"
}

@test "run_all: pytest collects the whole suite from the root by its own rules" {
  setup_proj
  write_python_stub
  cfg="$(@set "$(python_suite_defaults)" '.framework' "pytest")"

  run python_run_all "$cfg"
  assert_success

  run cat "$ARGV_LOG"
  assert_line "python3 -m pytest tests"
}

@test "coverage_summary: normalizes coverage.py's report to lines, keyed by workspace path" {
  setup_proj
  write_python_stub
  cfg="$(@set "$(python_suite_defaults)" '.source' "$(@arr workshop)")"
  python_run_selected "$cfg" tests/test_plan.py

  run python_coverage_summary "$cfg"
  assert_success
  assert_equal "$(@get "$output" '.metric')" "lines"
  assert_equal "$(@get "$output" '.totals.covered')" "10"
  assert_equal "$(@get "$output" '.totals.total')" "12"
  assert_equal "$(@get "$output" '.files."workshop/plan.py".covered')" "8"
  assert_equal "$(@get "$output" '.files."workshop/plan.py".runner')" "python"
  assert_equal "$(@get "$output" '.files."workshop/plan.py".suite')" "python"
}

@test "coverage_summary: puts the files under a project_dir below the root" {
  setup_proj
  write_python_stub
  mkdir -p "$TEST_PROJ/app"
  cfg="$(@set "$(python_suite_defaults)" '.source' "$(@arr workshop)")"
  cfg="$(@set "$cfg" '.project_dir' "app")"
  cfg="$(@set "$cfg" '.suite' "unit")"
  python_run_selected "$cfg" tests/test_plan.py

  run python_coverage_summary "$cfg"
  assert_success
  assert_equal "$(@get "$output" '.files."app/workshop/plan.py".total')" "10"
  assert_equal "$(@get "$output" '.files."app/workshop/plan.py".suite')" "unit"
}

@test "coverage_summary: fails, saying so, before any run wrote a report" {
  setup_proj

  run python_coverage_summary "$(python_suite_defaults)"
  assert_failure
  assert_output --partial "no coverage report"
}

@test "suite_schema: pins the runner const and names the python fields" {
  local frag
  frag="$(python_suite_schema)"
  assert_equal "$(@get "$frag" '.properties.runner.const')" "python"
  assert_equal "$(@get "$frag" '.additionalProperties')" "false"
  assert_equal "$(@get "$frag" '.properties.interpreter.type')" "string"
  assert_equal "$(printf '%s' "$frag" | jq -c '.properties.framework.enum')" '["unittest","pytest"]'
  assert_equal "$(@get "$frag" '.properties.source.type')" "array"
  assert_equal "$(@get "$frag" '.properties.report_dir.type')" "string"
}

@test "suite_defaults: tests under tests/ as test_<stem>.py, python3 through unittest, nothing measured" {
  local d
  d="$(python_suite_defaults)"
  assert_equal "$(@get "$d" '.runner')" "python"
  assert_equal "$(@get "$d" '.framework')" "unittest"
  assert_equal "$(@get "$d" '.root')" "tests"
  assert_equal "$(@get "$d" '.glob')" "test_*.py"
  assert_equal "$(@get "$d" '.interpreter')" "python3"
  assert_equal "$(printf '%s' "$d" | jq -c '.source')" '[]'
  assert_equal "$(printf '%s' "$d" | jq -c '.discovery')" '["sibling","filename"]'
}

@test "strategies: python opts into the resolver's sibling and filename strategies" {
  assert_equal "$(printf '%s' "$(python_strategies)" | jq -c '.')" '["sibling","filename"]'
}
