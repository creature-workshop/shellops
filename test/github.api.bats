#!/usr/bin/env bats
# Covers the GitHub adaptor's reading of a commit's runs. The rest of this
# adaptor is exercised through the actions that drive it (actions/github).
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash

  # http_mock.bash must load after http/api.sh so its http_request overrides
  # the real curl-based one.
  source "$SHELLOPS_DIR/lib/manifest/api.sh"
  source "$SHELLOPS_DIR/lib/github/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
}

OPTS='{"owner":"a","repo":"b","sha":"abc","token":"t"}'

check() {
  printf '{"status":"%s","conclusion":%s,"html_url":"https://github.com/a/b/runs/%s"}' "$1" "$2" "$3"
}

@test "github_run_status: reads the commit's check runs" {
  http_mock_enqueue '{"total_count":0,"check_runs":[]}'

  run --separate-stderr github_run_status "$OPTS"
  assert_success

  run http_mock_request_log
  assert_output "GET https://api.github.com/repos/a/b/commits/abc/check-runs?per_page=100"
}

@test "github_run_status: a commit GitHub does not hold is not carried" {
  http_mock_enqueue_error 422 '{"message":"No commit found for SHA: abc"}'

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '{"carried":false,"state":"","url":""}'
}

@test "github_run_status: a refusal that is not absence fails" {
  http_mock_enqueue_error 401 '{"message":"Bad credentials"}'

  run --separate-stderr github_run_status "$OPTS"
  assert_failure
  grep -q "last status 401" <<< "$stderr"
}

@test "github_run_status: no check runs is no run" {
  http_mock_enqueue '{"total_count":0,"check_runs":[]}'

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '{"carried":true,"state":"none","url":""}'
}

@test "github_run_status: a check still going is pending" {
  http_mock_enqueue "{\"total_count\":2,\"check_runs\":[$(check completed '"success"' 1),$(check in_progress null 2)]}"

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '{"carried":true,"state":"pending","url":"https://github.com/a/b/runs/1"}'
}

@test "github_run_status: every check passed is success, with the first check's page" {
  http_mock_enqueue "{\"total_count\":2,\"check_runs\":[$(check completed '"success"' 1),$(check completed '"neutral"' 2)]}"

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '{"carried":true,"state":"success","url":"https://github.com/a/b/runs/1"}'
}

@test "github_run_status: one failed check is failure while others still run, with the failed check's page" {
  http_mock_enqueue "{\"total_count\":3,\"check_runs\":[$(check completed '"success"' 1),$(check in_progress null 2),$(check completed '"timed_out"' 3)]}"

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '{"carried":true,"state":"failure","url":"https://github.com/a/b/runs/3"}'
}

@test "github_run_status: skipped checks are no run at all" {
  http_mock_enqueue "{\"total_count\":1,\"check_runs\":[$(check completed '"skipped"' 1)]}"

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '{"carried":true,"state":"none","url":""}'
}
