#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

# Covers action testing coverage: the suite it picks out of the testing
# config, the floor it gates at, and whole runs through a stubbed python
# where the runner writes its report, the summary line prints, and the floor
# decides the exit.

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/actions/testing/coverage"

  TMP="$(mktemp -d)"
  export ARGV_LOG="$TMP/argv"
  write_project
  write_python_stub
}

teardown() {
  rm -rf "$TMP" "$STUB_BIN"
  return 0
}

# A project with a testmap naming two python suites that measure `pkg`, a
# playwright suite that measures nothing, and a coverage floor of 80 that the
# area pkg inherits; the area docs is inert.
write_project() {
  mkdir -p "$TMP/tests"
  cat > "$TMP/testmap.json" <<'MAP'
{
  "coverage": {"min": 80},
  "suites": {
    "unit": {"runner": "unittest", "source": ["pkg"]},
    "api": {"runner": "unittest", "root": "api_tests", "source": ["pkg"], "report_dir": ".ops/cache/coverage/api"},
    "pane": {"runner": "playwright"}
  },
  "areas": {"pkg": {"source": "pkg", "tests": {"unit": ["tests/test_pkg.py"]}}, "docs": {"source": "README.md", "tests": {}}}
}
MAP
}

# A testmap with suites and a floor, and no areas, so the whole report is gated.
write_project_without_areas() {
  cat > "$TMP/testmap.json" <<'MAP'
{
  "coverage": {"min": 80},
  "suites": {"unit": {"runner": "unittest", "source": ["pkg"]}}
}
MAP
}

# A fake python3 first on PATH: logs its argv and, asked for `coverage json`,
# writes a coverage.py report: 5 of 6 lines of pkg/a.py for the unit suite,
# and for the api suite (told apart by its report path) 2 of 6 of pkg/a.py
# with 2 of 2 of pkg/b.py, so the merge keeps a.py from unit and adds b.py.
write_python_stub() {
  STUB_BIN="$(mktemp -d)"
  cat > "$STUB_BIN/python3" <<'STUB'
#!/bin/sh
echo "python3 $*" >> "$ARGV_LOG"
case "$*" in
  "-m coverage json"*)
    prev=""
    for arg in "$@"; do
      if [ "$prev" = "-o" ]; then
        case "$arg" in
          */api/*) printf '%s\n' '{"files":{"pkg/a.py":{"summary":{"covered_lines":2,"num_statements":6}},"pkg/b.py":{"summary":{"covered_lines":2,"num_statements":2}}},"totals":{"covered_lines":4,"num_statements":8}}' > "$arg" ;;
          *) printf '%s\n' '{"files":{"pkg/a.py":{"summary":{"covered_lines":5,"num_statements":6}}},"totals":{"covered_lines":5,"num_statements":6}}' > "$arg" ;;
        esac
      fi
      prev="$arg"
    done
    ;;
esac
exit 0
STUB
  chmod +x "$STUB_BIN/python3"
  export PATH="$STUB_BIN:$PATH"
}

# Runs the action as a process against the scratch project, with the given flags.
coverage() {
  run env PROJ="$TMP" bash "$SHELLOPS_DIR/actions/testing/coverage" "$@"
}

@test "suite_config: the named suite's effective config, with its name under .suite" {
  export PROJ="$TMP"
  @wrap at1 unit
  cfg="$(suite_config "$at1" "$(cat "$TMP/testmap.json")")"

  @get at2 "$cfg" '.runner'
  assert_equal "$at2" "unittest"
  @get at3 "$cfg" '.suite'
  assert_equal "$at3" "unit"
  @get at4 "$cfg" '.root'
  assert_equal "$at4" "tests"
  assert_equal "$(printf '%s' "$cfg" | jq -c '.source')" '["pkg"]'
}

@test "suite_config: a name the config lacks exits naming the suites it has" {
  export PROJ="$TMP"
  @wrap at5 nope
  run suite_config "$at5" "$(cat "$TMP/testmap.json")"
  assert_failure
  assert_output --partial "no suite named 'nope'"
  assert_output --partial "api pane unit"
}

@test "measuring_suites: every suite whose runner measures coverage, named, and no other" {
  export PROJ="$TMP"
  suites="$(measuring_suites "$(cat "$TMP/testmap.json")")"

  @len at6 "$suites"
  assert_equal "$at6" "2"
  assert_equal "$(printf '%s' "$suites" | jq -c '[.[].suite]')" '["unit","api"]'
}

@test "threshold_of: the flag first, then the config's coverage.min, then 0" {
  assert_equal "$(threshold_of '{"coverage":{"min":80}}' 95)" "95"
  assert_equal "$(threshold_of '{"coverage":{"min":80}}' "")" "80"
  assert_equal "$(threshold_of '{}' "")" "0"
}

@test "run: one named suite runs whole, prints the summary, and its area is gated at the inherited floor" {
  coverage --suite unit
  assert_success
  assert_line "Total coverage: 83.33% (lines)"
  assert_line "pkg: 83.33% (lines), floor 80"
  refute_output --partial "docs:"

  run cat "$ARGV_LOG"
  assert_line "python3 -m coverage run --source=pkg -m unittest discover -s tests -t . -p test_*.py"
}

@test "run: without --suite every measuring suite runs and the reports merge, a file counted once at its best" {
  coverage
  assert_success
  assert_line "Total coverage: 87.50% (lines)"
  assert_line "pkg: 87.50% (lines), floor 80"

  run cat "$ARGV_LOG"
  assert_line "python3 -m coverage run --source=pkg -m unittest discover -s api_tests -t . -p test_*.py"
  assert_line "python3 -m coverage run --source=pkg -m unittest discover -s tests -t . -p test_*.py"
}

@test "run: a full run writes the gated report where the next run finds its baseline" {
  coverage
  assert_success
  assert [ -f "$TMP/.ops/cache/coverage/report.json" ]
  @get at7 "$(cat "$TMP/.ops/cache/coverage/report.json")" '.totals.covered'
  assert_equal "$at7" "7"
}

@test "run: named suites overlay the baseline, so the files they did not measure still count" {
  printf '%s\n' '{"metric":"lines","files":{"pkg/a.py":{"covered":5,"total":6,"suite":"unit","runner":"python"},"pkg/b.py":{"covered":0,"total":2,"suite":"api","runner":"python"}},"totals":{"covered":5,"total":8}}' > "$TMP/baseline.json"

  coverage --suite unit --baseline "$TMP/baseline.json"
  assert_failure
  assert_line "Total coverage: 62.50% (lines)"
  assert_line "pkg: 62.50% (lines), floor 80"
}

@test "run: named suites with no baseline gate on what they measured, and say so" {
  coverage --suite unit
  assert_success
  assert_output --partial "no --baseline; the suites named are gated on what they measured alone"
  assert_line "pkg: 83.33% (lines), floor 80"
}

@test "run: a baseline that is not there is an error" {
  coverage --suite unit --baseline "$TMP/missing.json"
  assert_failure
  assert_output --partial "no baseline report at"
}

@test "run: the flag gates the whole report at its percent instead of the areas" {
  coverage --suite unit --threshold 90
  assert_failure
  assert_line "Total coverage: 83.33% (lines)"
  assert_output --partial "Coverage 83.33% (lines) is below the 90% threshold"
  refute_output --partial "pkg:"
}

@test "run: with no areas the whole report is gated at the config's floor" {
  write_project_without_areas
  coverage
  assert_success
  assert_line "Total coverage: 83.33% (lines)"
  refute_output --partial "pkg:"
}

@test "run: an area below its floor fails the run, naming it" {
  cat > "$TMP/testmap.json" <<'MAP'
{
  "coverage": {"min": 80},
  "suites": {"api": {"runner": "unittest", "root": "api_tests", "source": ["pkg"], "report_dir": ".ops/cache/coverage/api"}},
  "areas": {"pkg": {"source": "pkg", "tests": {"unit": ["tests/test_pkg.py"]}, "areas": {"a": {"source": "pkg/a.py", "coverage": {"min": 50}}}}}
}
MAP
  coverage
  assert_failure
  assert_line "pkg: 50.00% (lines), floor 80"
  assert_line "pkg.a: 33.33% (lines), floor 50"
  assert_output --partial "Coverage below the floor in: pkg, pkg.a"
}

@test "run: a suite whose runner measures no coverage fails naming the runner" {
  mkdir -p "$TMP/node_modules/.bin"
  printf '#!/bin/sh\nexit 0\n' > "$TMP/node_modules/.bin/playwright"
  chmod +x "$TMP/node_modules/.bin/playwright"

  coverage --suite pane
  assert_failure
  assert_output --partial "runner 'playwright' measures no coverage"
}

@test "run: with no suite named and none measuring, it exits with the usage" {
  cat > "$TMP/testmap.json" <<'MAP'
{"suites": {"pane": {"runner": "playwright"}}}
MAP
  coverage
  assert_failure
  assert_output --partial "no suite measures coverage"
}
