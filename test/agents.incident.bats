#!/usr/bin/env bats
# Covers the incident procedure against the HTTP mock: one ticket per streak
# (a second failure reuses the open one), the ticket created on the team
# found by key, the refusal when the key matches no team, and the close that
# comments the span and moves the ticket to Done only when one is open.
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/agents/incident.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
  @set OPTS "$(linear__new_linear_options)" '.token' 'lin-key'
}

none='{"data":{"issues":{"nodes":[]}}}'
open_one='{"data":{"issues":{"nodes":[{"id":"iss-1","identifier":"OPS-9","url":"https://linear/OPS-9","title":"janitor: cannot run","createdAt":"2026-09-10T02:00:00.000Z","team":{"id":"team-1","key":"OPS"}}]}}}'
teams='{"data":{"teams":{"nodes":[{"id":"team-1","name":"Ops","key":"OPS","states":{"nodes":[{"id":"st-todo","name":"Todo","type":"unstarted"},{"id":"st-done","name":"Done","type":"completed"}]}}]}}}'

# The variables the Nth request (1-based) sent, as JSON.
variables_of() {
  json_at "$(http_mock_body_log | sed -n "${1}p")" .variables
}

@test "agents__incident_open: with none open, creates the ticket on the team keyed and prints it" {
  http_mock_enqueue "$none"
  http_mock_enqueue "$teams"
  http_mock_enqueue '{"data":{"issueCreate":{"success":true,"issue":{"id":"iss-2","identifier":"OPS-10","url":"https://linear/OPS-10","title":"janitor: cannot run"}}}}'
  run --separate-stderr agents__incident_open OPS "janitor: cannot run" "the provider refused" "$OPTS"
  assert_success
  assert_equal "$(text_at "$output" .identifier)" "OPS-10"
  [ "$(http_mock_request_log | wc -l)" -eq 3 ]
  assert_equal "$(json_of "$(variables_of 1)")" '{"title":"janitor: cannot run","teamKey":"OPS"}'
  assert_equal "$(text_at "$(variables_of 3)" .teamId)" "team-1"
  assert_equal "$(text_at "$(variables_of 3)" .description)" "the provider refused"
}

@test "agents__incident_open: with one open, prints it and creates nothing" {
  http_mock_enqueue "$open_one"
  run --separate-stderr agents__incident_open OPS "janitor: cannot run" "again" "$OPTS"
  assert_success
  assert_equal "$(text_at "$output" .identifier)" "OPS-9"
  [ "$(http_mock_request_log | wc -l)" -eq 1 ]
}

@test "agents__incident_open: a team key nobody has is refused by name" {
  http_mock_enqueue "$none"
  http_mock_enqueue "$teams"
  run agents__incident_open NOPE "janitor: cannot run" "why" "$OPTS"
  assert_failure
  assert_output --partial "no Linear team with key 'NOPE'"
}

@test "agents__incident_close: with none open, prints nothing and writes nothing" {
  http_mock_enqueue "$none"
  run --separate-stderr agents__incident_close OPS "janitor: cannot run" "$OPTS"
  assert_success
  assert_output ""
  [ "$(http_mock_request_log | wc -l)" -eq 1 ]
}

@test "agents__incident_close: with one open, comments the span, moves it to Done and prints it" {
  http_mock_enqueue "$open_one"
  http_mock_enqueue "$teams"
  http_mock_enqueue '{"data":{"commentCreate":{"success":true}}}'
  http_mock_enqueue '{"data":{"issueUpdate":{"success":true}}}'
  run --separate-stderr agents__incident_close OPS "janitor: cannot run" "$OPTS"
  assert_success
  assert_equal "$(text_at "$output" .identifier)" "OPS-9"
  [ "$(http_mock_request_log | wc -l)" -eq 4 ]
  assert_equal "$(text_at "$(variables_of 3)" .issueId)" "iss-1"
  comment="$(text_at "$(variables_of 3)" .body)"
  [[ "$comment" == Resolved:*"the first since the failure of 2026-09-10T02:00:00.000Z." ]]
  assert_equal "$(json_of "$(variables_of 4)")" '{"id":"iss-1","stateId":"st-done"}'
}

@test "agents__incident_close: a team with no Done state is refused, and the ticket stays as it is" {
  http_mock_enqueue "$open_one"
  http_mock_enqueue '{"data":{"teams":{"nodes":[{"id":"team-1","name":"Ops","key":"OPS","states":{"nodes":[{"id":"st-todo","name":"Todo","type":"unstarted"}]}}]}}}'
  run agents__incident_close OPS "janitor: cannot run" "$OPTS"
  assert_failure
  assert_output --partial "no Done state"
  [ "$(http_mock_request_log | wc -l)" -eq 2 ]
}
