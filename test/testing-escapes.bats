#!/usr/bin/env bats

# Would-be escapes (lib/testing/escapes.sh): failing tests read out of junit
# reports under each suite's escape key, joined against a record's selection.

setup() {
  load helpers/json_setup.bash

  import "$SHELLOPS_DIR/lib/testing/escapes.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  REPORTS="$TEST_TMP/reports"
  mkdir -p "$REPORTS/unit" "$REPORTS/engine"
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

# One junit report as nextest writes it: a passing case in the errors package
# and failures in the named binary ids (package, or package::binary).
write_nextest_report() {
  local out="$1"
  shift
  {
    printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<testsuites name="nextest-run" tests="2" failures="1">'
    printf '    <testsuite name="errors" tests="1" failures="0">\n'
    printf '        <testcase name="tests::passes" classname="errors" time="0.001"/>\n'
    printf '    </testsuite>\n'
    local id
    for id in "$@"; do
      printf '    <testsuite name="%s" tests="1" failures="1">\n' "$id"
      printf '        <testcase name="fails" classname="%s" time="0.001">\n' "$id"
      printf '            <failure type="test failure">assertion failed</failure>\n'
      printf '        </testcase>\n'
      printf '    </testsuite>\n'
    done
    printf '</testsuites>\n'
  } > "$out"
}

# One junit report as nextest writes it with retries on: a test that failed
# then passed (a <flakyFailure> child, no <failure>) and a test that failed
# every try (<failure> plus <rerunFailure> children).
write_retried_report() {
  cat > "$1" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<testsuites name="nextest-run" tests="3" failures="1">
    <testsuite name="errors" tests="3" failures="1">
        <testcase name="tests::steady" classname="errors" time="0.001"/>
        <testcase name="tests::wobbles" classname="errors" time="0.020">
            <flakyFailure message="assertion failed" type="test failure">TRY 1 FAIL</flakyFailure>
        </testcase>
        <testcase name="tests::broken" classname="errors::ops_cli" time="0.030">
            <failure message="assertion failed" type="test failure">TRY 2 FAIL</failure>
            <rerunFailure message="assertion failed" type="test failure">TRY 1 FAIL</rerunFailure>
        </testcase>
    </testsuite>
</testsuites>
XML
}

@test "flaky_tests: a test that failed then passed on retry is flaky, named classname::name" {
  write_retried_report "$REPORTS/engine/junit.xml"

  run testing__escapes_flaky_tests "$REPORTS/engine"
  assert_success
  assert_struct '["errors::tests::wobbles"]'
}

@test "flaky_tests: a test that failed every retry is a failure, not a flake" {
  write_retried_report "$REPORTS/engine/junit.xml"

  run testing__escapes_failed_keys "$REPORTS/engine" package
  assert_success
  assert_struct '["errors"]'
}

@test "flaky_tests: a report without retries, and an absent directory, have none" {
  write_report "$REPORTS/unit/report.xml" test/alpha.bats

  run testing__escapes_flaky_tests "$REPORTS/unit"
  assert_struct '[]'
  run testing__escapes_flaky_tests "$TEST_TMP/nowhere"
  assert_struct '[]'
}

@test "escapes: a flaky test the selection skipped is not an escape; a failed one is" {
  write_retried_report "$REPORTS/engine/junit.xml"
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"engine","selected":1,"escape_key":"package","packages":["cli"]}]}'

  failed="$(testing__escapes_failed_by_suite "$REPORTS" "$record")"
  run testing__escapes "$record" "$failed"
  assert_success
  assert_struct '["errors"]'
}

@test "failed_tests: reads the failing classnames out of a report, passing ones aside" {
  write_report "$REPORTS/unit/report.xml" test/beta.bats test/alpha.bats

  run testing__escapes_failed_tests "$REPORTS/unit"
  assert_success
  assert_struct '["test/beta.bats","test/alpha.bats"]'
}

@test "failed_tests: dedupes across several reports" {
  write_report "$REPORTS/unit/one.xml" test/alpha.bats
  write_report "$REPORTS/unit/two.xml" test/alpha.bats test/gamma.bats

  run testing__escapes_failed_tests "$REPORTS/unit"
  assert_success
  assert_struct '["test/alpha.bats","test/gamma.bats"]'
}

@test "failed_tests: a report with no failures yields the empty array" {
  write_report "$REPORTS/unit/report.xml"

  run testing__escapes_failed_tests "$REPORTS/unit"
  assert_success
  assert_struct '[]'
}

@test "failed_tests: an absent directory yields the empty array" {
  run testing__escapes_failed_tests "$TEST_TMP/nowhere"
  assert_success
  assert_struct '[]'
}

@test "failed_keys: under file-path the classnames are the keys, sorted" {
  write_report "$REPORTS/unit/report.xml" test/beta.bats test/alpha.bats

  run testing__escapes_failed_keys "$REPORTS/unit" file-path
  assert_success
  assert_struct '["test/alpha.bats","test/beta.bats"]'
}

@test "failed_keys: under package a classname's package half is the key" {
  write_nextest_report "$REPORTS/engine/junit.xml" cli::ops_cli parser cli

  run testing__escapes_failed_keys "$REPORTS/engine" package
  assert_success
  assert_struct '["cli","parser"]'
}

@test "failed_by_suite: reads each row's suite directory under its escape key" {
  write_report "$REPORTS/unit/report.xml" test/alpha.bats
  write_nextest_report "$REPORTS/engine/junit.xml" cli::ops_cli
  local record='{"suites":[{"suite":"unit","escape_key":"file-path"},{"suite":"engine","escape_key":"package"}]}'

  run testing__escapes_failed_by_suite "$REPORTS" "$record"
  assert_success
  assert_struct '{"unit":["test/alpha.bats"],"engine":["cli"]}'
}

@test "failed_by_suite: a row without an escape key reads as file-path" {
  write_report "$REPORTS/unit/report.xml" test/alpha.bats
  local record='{"suites":[{"suite":"unit"}]}'

  run testing__escapes_failed_by_suite "$REPORTS" "$record"
  assert_success
  assert_struct '{"unit":["test/alpha.bats"]}'
}

@test "failed_by_suite: a suite without a report directory has no failures" {
  local record='{"suites":[{"suite":"docs","escape_key":"file-path"}]}'

  run testing__escapes_failed_by_suite "$REPORTS" "$record"
  assert_success
  assert_struct '{"docs":[]}'
}

@test "missing_reports: names each narrowed suite whose directory holds no report" {
  write_report "$REPORTS/unit/report.xml"
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"unit"},{"suite":"engine"},{"suite":"docs"}]}'

  run testing__escapes_missing_reports "$REPORTS" "$record"
  assert_success
  assert_struct '["engine","docs"]'
}

@test "missing_reports: every suite reported is nothing missing" {
  write_report "$REPORTS/unit/report.xml"
  write_nextest_report "$REPORTS/engine/junit.xml"
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"unit"},{"suite":"engine"}]}'

  run testing__escapes_missing_reports "$REPORTS" "$record"
  assert_struct '[]'
}

@test "missing_reports: a run that ran nothing names each suite without a report, like a narrowed one" {
  write_report "$REPORTS/unit/report.xml"
  local record='{"selection":{"mode":"none"},"suites":[{"suite":"unit","selected":0},{"suite":"engine","selected":0}]}'

  run testing__escapes_missing_reports "$REPORTS" "$record"
  assert_success
  assert_struct '["engine"]'
}

@test "missing_reports: a run that ran everything needs no report" {
  local record='{"selection":{"mode":"full_suite"},"suites":[{"suite":"unit"}]}'

  run testing__escapes_missing_reports "$REPORTS" "$record"
  assert_struct '[]'
}

@test "escapes: a file the selection skipped is an escape" {
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"unit","selected":1,"escape_key":"file-path","tests":["test/a.bats"]}]}'

  run testing__escapes "$record" '{"unit":["test/c.bats","test/a.bats"]}'
  assert_success
  assert_struct '["test/c.bats"]'
}

@test "escapes: a file the selection ran is not an escape" {
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"unit","selected":1,"escape_key":"file-path","tests":["test/a.bats"]}]}'

  run testing__escapes "$record" '{"unit":["test/a.bats"]}'
  assert_success
  assert_struct '[]'
}

@test "escapes: a package the selection skipped is an escape" {
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"engine","selected":2,"escape_key":"package","tests":["engine/cli/src/main.rs"],"packages":["cli"]}]}'

  run testing__escapes "$record" '{"engine":["cli","errors"]}'
  assert_success
  assert_struct '["errors"]'
}

@test "escapes: a package the selection ran is not an escape" {
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"engine","selected":2,"escape_key":"package","packages":["cli"]}]}'

  run testing__escapes "$record" '{"engine":["cli"]}'
  assert_success
  assert_struct '[]'
}

@test "escapes: a package-keyed row that ran the whole workspace has none" {
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"engine","selected":1,"escape_key":"package","tests":["README.md"]}]}'

  run testing__escapes "$record" '{"engine":["errors"]}'
  assert_success
  assert_struct '[]'
}

@test "escapes: a suite that ran nothing escapes every failure it had" {
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"engine","selected":0,"escape_key":"package","tests":[]}]}'

  run testing__escapes "$record" '{"engine":["errors","cli"]}'
  assert_success
  assert_struct '["cli","errors"]'
}

@test "escapes: a row that ran its whole suite has none" {
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"unit","selected":null,"total":null}]}'

  run testing__escapes "$record" '{"unit":["test/z.bats"]}'
  assert_success
  assert_struct '[]'
}

@test "escapes: each suite is joined against its own selection" {
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"unit","selected":1,"escape_key":"file-path","tests":["test/a.bats"]},{"suite":"engine","selected":1,"escape_key":"package","packages":["cli"]}]}'

  run testing__escapes "$record" '{"unit":["test/b.bats"],"engine":["cli","parser"]}'
  assert_success
  assert_struct '["parser","test/b.bats"]'
}

@test "escapes: a failed suite the record has no row for contributes nothing" {
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"unit","selected":1,"escape_key":"file-path","tests":["test/a.bats"]}]}'

  run testing__escapes "$record" '{"unit":[],"engine":["cli"]}'
  assert_success
  assert_struct '[]'
}

@test "escapes: a widened run has none, whatever failed" {
  local record='{"selection":{"mode":"full_suite"},"suites":[{"suite":"unit"}]}'

  run testing__escapes "$record" '{"unit":["test/a.bats"]}'
  assert_success
  assert_struct '[]'
}

@test "escapes: a run that ran nothing escapes every failure its suites had" {
  local record='{"selection":{"mode":"none"},"suites":[{"suite":"unit","selected":0,"escape_key":"file-path","tests":[]},{"suite":"engine","selected":0,"escape_key":"package","tests":[]}]}'

  run testing__escapes "$record" '{"unit":["test/a.bats"],"engine":["cli"]}'
  assert_success
  assert_struct '["cli","test/a.bats"]'
}

@test "escapes: a run that ran nothing and recorded no suite rows has nothing to judge" {
  local record='{"selection":{"mode":"none"},"suites":[]}'

  run testing__escapes "$record" '{"unit":["test/a.bats"]}'
  assert_success
  assert_struct '[]'
}

@test "escapes_by_selector: each selector on the record is judged by its own tests over the file-keyed suites" {
  record='{"run":{"id":"1","started_at":"2026-01-01T00:00:00Z","duration_seconds":1,"status":"passed","dispatch":false},"selection":{"mode":"selected","reason":"impacted_areas","areas":["lib"],"selected":1,"total":3,"selectors":[{"id":"areas","confidence":"prior","mode":"active","claimed":["lib/a.sh"],"tests":{"unit":["test/a.bats","test/b.bats"]}},{"id":"trace","confidence":"ground_truth","mode":"shadow","claimed":["lib/a.sh"],"tests":{"unit":["test/a.bats"]}}]},"suites":[{"suite":"unit","runner":"bats","selected":2,"total":3,"duration_seconds":1,"status":"passed","escape_key":"file-path","tests":["test/a.bats","test/b.bats"]},{"suite":"engine","runner":"nextest","selected":null,"total":null,"duration_seconds":1,"status":"passed","escape_key":"package","packages":["one"]}]}'
  run testing__escapes_by_selector "$record" '{"unit":["test/b.bats","test/c.bats"],"engine":["two"]}'
  assert_success
  assert_struct '{"areas":["test/c.bats"],"trace":["test/b.bats","test/c.bats"]}'
}

@test "escapes_by_selector: a record naming no selectors has none to judge" {
  record='{"run":{"id":"1","started_at":"2026-01-01T00:00:00Z","duration_seconds":1,"status":"passed","dispatch":false},"selection":{"mode":"selected","reason":"impacted_areas","areas":["lib"],"selected":1,"total":3},"suites":[]}'
  run testing__escapes_by_selector "$record" '{"unit":["test/b.bats"]}'
  assert_struct '{}'
}

@test "escapes: reports and record join end to end across two suites" {
  write_report "$REPORTS/unit/report.xml" test/b.bats test/a.bats
  write_nextest_report "$REPORTS/engine/junit.xml" cli::ops_cli errors
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"unit","selected":1,"escape_key":"file-path","tests":["test/a.bats"]},{"suite":"engine","selected":1,"escape_key":"package","packages":["cli"]}]}'

  failed="$(testing__escapes_failed_by_suite "$REPORTS" "$record")"
  run testing__escapes "$record" "$failed"
  assert_success
  assert_struct '["errors","test/b.bats"]'
}

@test "own_failures: a failure already failing on the target branch is left out, per suite" {
  run testing__escapes_own_failures \
    '{"unit":["test/a.bats","test/b.bats"],"engine":["cli"]}' \
    '{"unit":["test/a.bats"],"docs":["docs/d.bats"]}'
  assert_success
  assert_struct '{"unit":["test/b.bats"],"engine":["cli"]}'
}

@test "own_failures: a target with no failures leaves every failure in place" {
  run testing__escapes_own_failures '{"unit":["test/a.bats"]}' '{}'
  assert_success
  assert_struct '{"unit":["test/a.bats"]}'
}

@test "own_failures: the target's failures then join -- an inherited failure is not an escape, this review's own is" {
  local record='{"selection":{"mode":"selected"},"suites":[{"suite":"unit","selected":1,"escape_key":"file-path","tests":["test/a.bats"]}]}'
  local own
  own="$(testing__escapes_own_failures '{"unit":["test/lower.bats","test/mine.bats"]}' '{"unit":["test/lower.bats"]}')"

  run testing__escapes "$record" "$own"
  assert_success
  assert_struct '["test/mine.bats"]'
}

# The full-suite job's bats invocation, run over a project holding one failing
# suite: the repo root leads the arguments, and the report lands in $REPORTS/unit.
run_bats_as_the_full_suite_job() {
  local proj="$TEST_TMP/proj"
  mkdir -p "$proj/test"
  cp "$SHELLOPS_DIR/lib/testing/frameworks/bats/failing_suite.fixture.bats" "$proj/test/failing.bats"
  (
    cd "$proj" \
    && "$SHELLOPS_DIR/test/lib/bats-core/bin/bats" \
      --report-formatter junit \
      --output "$REPORTS/unit" \
      . test/*.bats
  ) > /dev/null 2>&1 || true
}

@test "failed_tests: bats led by the repo root spells its classnames repo-relative" {
  run_bats_as_the_full_suite_job

  run testing__escapes_failed_tests "$REPORTS/unit"
  assert_success
  assert_struct '["test/failing.bats"]'
}
