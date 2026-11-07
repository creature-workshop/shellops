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

# A project with a testmap naming a python suite that measures `pkg`, and a
# coverage floor of 80.
write_project() {
  mkdir -p "$TMP/tests"
  cat > "$TMP/testmap.json" <<'MAP'
{
  "coverage": {"min": 80},
  "suites": {"unit": {"runner": "unittest", "source": ["pkg"]}, "pane": {"runner": "playwright"}},
  "areas": {"pkg": {"source": "pkg", "tests": {"unit": ["tests/test_pkg.py"]}}}
}
MAP
}

# A fake python3 first on PATH: logs its argv and writes a coverage.py report
# at 83.33 percent when asked for `coverage json`.
write_python_stub() {
  STUB_BIN="$(mktemp -d)"
  cat > "$STUB_BIN/python3" <<'STUB'
#!/bin/sh
echo "python3 $*" >> "$ARGV_LOG"
case "$*" in
  "-m coverage json"*)
    prev=""
    for arg in "$@"; do
      if [ "$prev" = "-o" ]; then printf '%s\n' '{"files":{"pkg/a.py":{"summary":{"covered_lines":5,"num_statements":6}}},"totals":{"covered_lines":5,"num_statements":6}}' > "$arg"; fi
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
  cfg="$(suite_config "$(cat "$TMP/testmap.json")" unit)"

  assert_equal "$(@get "$cfg" '.runner')" "unittest"
  assert_equal "$(@get "$cfg" '.suite')" "unit"
  assert_equal "$(@get "$cfg" '.root')" "tests"
  assert_equal "$(printf '%s' "$cfg" | jq -c '.source')" '["pkg"]'
}

@test "suite_config: a name the config lacks exits naming the suites it has" {
  export PROJ="$TMP"
  run suite_config "$(cat "$TMP/testmap.json")" nope
  assert_failure
  assert_output --partial "no suite named 'nope'"
  assert_output --partial "pane unit"
}

@test "threshold_of: the flag first, then the config's coverage.min, then 0" {
  assert_equal "$(threshold_of '{"coverage":{"min":80}}' 95)" "95"
  assert_equal "$(threshold_of '{"coverage":{"min":80}}' "")" "80"
  assert_equal "$(threshold_of '{}' "")" "0"
}

@test "run: runs the suite whole, prints the summary, passes at the config's floor" {
  coverage --suite unit
  assert_success
  assert_line "Total coverage: 83.33% (lines)"

  run cat "$ARGV_LOG"
  assert_line "python3 -m coverage run --source=pkg -m unittest discover -s tests -t . -p test_*.py"
}

@test "run: fails below a floor the flag raises, after printing the summary" {
  coverage --suite unit --threshold 90
  assert_failure
  assert_line "Total coverage: 83.33% (lines)"
  assert_output --partial "Coverage 83.33% (lines) is below the 90% threshold"
}

@test "run: a suite whose runner measures no coverage fails naming the runner" {
  mkdir -p "$TMP/node_modules/.bin"
  printf '#!/bin/sh\nexit 0\n' > "$TMP/node_modules/.bin/playwright"
  chmod +x "$TMP/node_modules/.bin/playwright"

  coverage --suite pane
  assert_failure
  assert_output --partial "runner 'playwright' measures no coverage"
}

@test "run: without --suite it exits with the usage" {
  coverage
  assert_failure
  assert_output --partial "--suite is required"
}
