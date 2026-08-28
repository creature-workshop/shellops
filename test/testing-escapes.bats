#!/usr/bin/env bats

# Would-be escapes (lib/testing/escapes.sh): failing tests read out of junit
# reports, joined against a record's selection.

setup() {
  load helpers/json_setup.bash

  import "$SHELLOPS_DIR/lib/testing/escapes.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  REPORTS="$TEST_TMP/reports"
  mkdir -p "$REPORTS"
}

teardown() {
  rm -rf "${TEST_TMP:-}"
  return 0
}

# One junit report with a passing case in test/ok.bats and failures in the
# named files. The shape mirrors what bats --report-formatter junit writes.
write_report() {
  local out="$1"
  shift
  {
    printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<testsuites time="1">'
    printf '<testsuite name="test/ok.bats" tests="1" failures="0">\n'
    printf '    <testcase classname="test/ok.bats" name="passes" time="0.1" />\n'
    printf '</testsuite>\n'
    local file
    for file in "$@"; do
      printf '<testsuite name="%s" tests="1" failures="1">\n' "$file"
      printf '    <testcase classname="%s" name="fails" time="0.1">\n' "$file"
      printf '        <failure type="failure">(in test file %s, line 1)</failure>\n' "$file"
      printf '    </testcase>\n'
      printf '</testsuite>\n'
    done
    printf '</testsuites>\n'
  } > "$out"
}

@test "failed_tests: reads the failing files out of a report, passing ones aside" {
  write_report "$REPORTS/report.xml" test/beta.bats test/alpha.bats

  run testing_escapes_failed_tests "$REPORTS"
  assert_success
  assert_output '["test/beta.bats","test/alpha.bats"]'
}

@test "failed_tests: dedupes across several reports" {
  write_report "$REPORTS/one.xml" test/alpha.bats
  write_report "$REPORTS/two.xml" test/alpha.bats test/gamma.bats

  run testing_escapes_failed_tests "$REPORTS"
  assert_success
  assert_output '["test/alpha.bats","test/gamma.bats"]'
}

@test "failed_tests: a report with no failures yields the empty array" {
  write_report "$REPORTS/report.xml"

  run testing_escapes_failed_tests "$REPORTS"
  assert_success
  assert_output '[]'
}

@test "failed_tests: an absent directory yields the empty array" {
  run testing_escapes_failed_tests "$TEST_TMP/nowhere"
  assert_success
  assert_output '[]'
}

@test "escapes: a failure the selection skipped is an escape" {
  local record='{"selection":{"mode":"selected"},"suites":[{"tests":["test/a.bats"]}]}'

  run testing_escapes "$record" '["test/c.bats","test/a.bats"]'
  assert_success
  assert_output '["test/c.bats"]'
}

@test "escapes: a failure the selection ran is not an escape" {
  local record='{"selection":{"mode":"selected"},"suites":[{"tests":["test/a.bats"]}]}'

  run testing_escapes "$record" '["test/a.bats"]'
  assert_success
  assert_output '[]'
}

@test "escapes: selection is the union across suites" {
  local record='{"selection":{"mode":"selected"},"suites":[{"tests":["test/a.bats"]},{"tests":["test/b.bats"]}]}'

  run testing_escapes "$record" '["test/b.bats","test/a.bats"]'
  assert_success
  assert_output '[]'
}

@test "escapes: a widened run has none, whatever failed" {
  local record='{"selection":{"mode":"full_suite"},"suites":[]}'

  run testing_escapes "$record" '["test/a.bats"]'
  assert_success
  assert_output '[]'
}

@test "escapes: a run that selected nothing has none" {
  local record='{"selection":{"mode":"none"},"suites":[]}'

  run testing_escapes "$record" '["test/a.bats"]'
  assert_success
  assert_output '[]'
}

@test "escapes: a suite row without a file list contributes nothing" {
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"engine"},{"tests":["test/a.bats"]}]}'

  run testing_escapes "$record" '["test/z.bats"]'
  assert_success
  assert_output '["test/z.bats"]'
}
