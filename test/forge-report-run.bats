#!/usr/bin/env bats
# Covers `action forge report-run`: the options it waits with, the commit
# status it records for each outcome, and the red-run ticket -- one per forge
# and workflow, so a second red run on the same pair files none.
# forge__wait_for_run and forge__create_commit_status are stubbed; the Linear
# half runs against the HTTP mock.
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/actions/forge/report-run"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  # The repository identity the defaults come from.
  function manifest__get() {
    case "$1" in
      org) echo ksoft ;;
      repo) echo docs ;;
    esac
  }
  export -f manifest__get

  export SHELLOPS_FORGE=gitlab
  export FORGE_ADMIN_TOKEN=admin
  export FORGEJO_TOKEN=fj
  export LINEAR_API_KEY=lin-key

  OUTCOME='{"state":"success","url":"https://forgejo/runs/468"}'
  STATUS_LOG="$BATS_TEST_TMPDIR/statuses"
  : > "$STATUS_LOG"

  function forge__wait_for_run() {
    @dump __wait_out "$1"
    println "$__wait_out" >> "$BATS_TEST_TMPDIR/waits"
    printf '%s\n' "$OUTCOME"
  }
  export -f forge__wait_for_run

  function forge__create_commit_status() {
    { @to_json __logged "$1"; println "$__logged"; } >> "$STATUS_LOG"
  }
  export -f forge__create_commit_status
}

# The options the wait was made with.
wait_options() {
  json_of "$(cat "$BATS_TEST_TMPDIR/waits")"
}

# The commit status recorded, without the token.
recorded_status() {
  struct_without "$(cat "$STATUS_LOG")" . token
}

none='{"data":{"issues":{"nodes":[]}}}'
open_one='{"data":{"issues":{"nodes":[{"id":"iss-1","identifier":"OPS-9","url":"https://linear/OPS-9","title":"Red run on forgejo/site","createdAt":"2026-09-15T02:00:00.000Z","team":{"id":"team-1","key":"OPS"}}]}}}'
teams='{"data":{"teams":{"nodes":[{"id":"team-1","name":"Ops","key":"OPS","states":{"nodes":[{"id":"st-todo","name":"Todo","type":"unstarted"},{"id":"st-done","name":"Done","type":"completed"}]}}]}}}'
created='{"data":{"issueCreate":{"success":true,"issue":{"id":"iss-2","identifier":"OPS-10","url":"https://linear/OPS-10","title":"Red run on forgejo/site"}}}}'

# The variables the Nth request (1-based) sent, as JSON.
variables_of() {
  json_at "$(http_mock_body_log | sed -n "${1}p")" .variables
}

# The ticket the action filed, as the {title, body} the template describes.
filed_ticket() {
  shaped "$(variables_of 3)" title .title body .description
}

# The template beside the action, rendered for one run: the ticket the action
# is expected to file.
#
#   $1 forge   $2 workflow   $3 sha   $4 run url
expected_ticket() {
  @run_awk __expected_ticket__out \
    "$SHELLOPS_DIR/actions/forge/report-run.ticket.awk" \
    "$(cat "$SHELLOPS_DIR/actions/forge/report-run.ticket.json")" \
    --arg names 'forge sha url status_name' \
    --arg forge "$1" \
    --arg sha "$3" \
    --arg url "$4" \
    --arg status_name "$1/$2"
  json_of "$__expected_ticket__out"
}

@test "report-run: waits on the named forge for the commit, with that forge's token" {
  run --separate-stderr main --forge forgejo --workflow site --sha abc
  assert_success
  assert_equal "$(wait_options)" '{"forge":"forgejo","host":"","owner":"ksoft","repo":"docs","sha":"abc","timeout_seconds":1800,"interval_seconds":15,"grace_seconds":120,"token":"fj"}'
}

@test "report-run: every wait flag reaches the options" {
  run --separate-stderr main --forge github --workflow site --sha abc \
    --owner o --repo r --host https://gitlab.com --timeout 60 --interval 5 --grace 10 --token-env FORGEJO_TOKEN
  assert_success
  assert_equal "$(wait_options)" '{"forge":"github","host":"https://gitlab.com","owner":"o","repo":"r","sha":"abc","timeout_seconds":60,"interval_seconds":5,"grace_seconds":10,"token":"fj"}'
}

@test "report-run: an empty --owner, --repo, --host or --token-env is the default" {
  run --separate-stderr main --forge forgejo --sha abc --owner "" --repo "" --host "" --token-env ""
  assert_success
  assert_equal "$(wait_options)" '{"forge":"forgejo","host":"","owner":"ksoft","repo":"docs","sha":"abc","timeout_seconds":1800,"interval_seconds":15,"grace_seconds":120,"token":"fj"}'
}

@test "report-run: a run at a site is recorded under the site and the forge" {
  run --separate-stderr main --site staging --forge github --sha abc --owner o --repo r
  assert_success
  assert_equal "$(text_at "$(cat "$STATUS_LOG")" .name)" "staging/github"
  assert_equal "$(text_at "$(cat "$STATUS_LOG")" .description)" "github passed."
}

@test "report-run: a red run at a site files its ticket under the site's name" {
  OUTCOME='{"state":"failure","url":"https://github/runs/9"}'
  http_mock_enqueue "$none"
  http_mock_enqueue "$teams"
  http_mock_enqueue "$created"

  run --separate-stderr main --site staging --forge github --sha abc --ticket-team OPS
  assert_success
  assert_equal "$(text_at "$(filed_ticket)" .title)" "Red run on staging/github"
}

@test "report-run: a run that passed is recorded green under <forge>/<workflow>, linking the run" {
  run --separate-stderr main --forge forgejo --workflow site --sha abc
  assert_success
  assert_equal "$(json_of "$(recorded_status)")" '{"forge":"","owner":"ksoft","repo":"docs","sha":"abc","name":"forgejo/site","state":"success","url":"https://forgejo/runs/468","description":"forgejo passed."}'
}

@test "report-run: the status is written with the active forge's token, not the reported forge's" {
  run --separate-stderr main --forge forgejo --workflow site --sha abc
  assert_success
  assert_equal "$(text_at "$(cat "$STATUS_LOG")" .token)" "admin"
}

@test "report-run: a run that failed is recorded red" {
  OUTCOME='{"state":"failure","url":"https://forgejo/runs/469"}'
  run --separate-stderr main --forge forgejo --workflow site --sha abc
  assert_success
  assert_equal "$(text_at "$(cat "$STATUS_LOG")" .state)" "failure"
  assert_equal "$(text_at "$(cat "$STATUS_LOG")" .description)" "forgejo failed."
}

@test "report-run: a commit the forge ran nothing on is recorded as no run, and files no ticket" {
  OUTCOME='{"state":"none","url":""}'
  run --separate-stderr main --forge forgejo --workflow site --sha abc --ticket-team OPS
  assert_success
  assert_equal "$(json_of "$(recorded_status)")" '{"forge":"","owner":"ksoft","repo":"docs","sha":"abc","name":"forgejo/site","state":"none","url":"","description":"forgejo has no run."}'
  [ "$(http_mock_request_log | wc -l)" -eq 0 ]
}

@test "report-run: the outcome is printed for the caller" {
  run --separate-stderr main --forge forgejo --workflow site --sha abc
  assert_success
  assert_equal "$(text_at "$output" .url)" "https://forgejo/runs/468"
}

@test "report-run: a red run opens one ticket, titled for the forge and the workflow" {
  OUTCOME='{"state":"failure","url":"https://forgejo/runs/469"}'
  http_mock_enqueue "$none"
  http_mock_enqueue "$teams"
  http_mock_enqueue "$created"

  run --separate-stderr main --forge forgejo --workflow site --sha abc --ticket-team OPS
  assert_success
  assert_equal "$(json_of "$(variables_of 1)")" '{"title":"Red run on forgejo/site","teamKey":"OPS"}'
  assert_equal "$(text_at "$(variables_of 3)" .title)" "Red run on forgejo/site"
  assert_equal "$(text_at "$(variables_of 3)" .teamId)" "team-1"
  assert_equal "$(text_at "$(variables_of 3)" .description | head -1)" "forgejo failed its run on commit abc: https://forgejo/runs/469"
}

@test "report-run: the ticket's title and body are the template's prose, filled with this run's values" {
  OUTCOME='{"state":"failure","url":"https://forgejo/runs/469"}'
  http_mock_enqueue "$none"
  http_mock_enqueue "$teams"
  http_mock_enqueue "$created"

  run --separate-stderr main --forge forgejo --workflow site --sha abc --ticket-team OPS
  assert_success
  assert_equal "$(filed_ticket)" "$(expected_ticket forgejo site abc https://forgejo/runs/469)"
}

@test "report-run: a red run the forge gave no run page for says so where the link would be" {
  OUTCOME='{"state":"failure","url":""}'
  http_mock_enqueue "$none"
  http_mock_enqueue "$teams"
  http_mock_enqueue "$created"

  run --separate-stderr main --forge forgejo --workflow site --sha abc --ticket-team OPS
  assert_success
  assert_equal "$(text_at "$(variables_of 3)" .description | head -1)" \
    "forgejo failed its run on commit abc: (the forge reported no run page)"
}

@test "report-run: a second red run on the same pair files nothing" {
  OUTCOME='{"state":"failure","url":"https://forgejo/runs/469"}'
  http_mock_enqueue "$none"
  http_mock_enqueue "$teams"
  http_mock_enqueue "$created"
  http_mock_enqueue "$open_one"

  run --separate-stderr main --forge forgejo --workflow site --sha abc --ticket-team OPS
  assert_success
  run --separate-stderr main --forge forgejo --workflow site --sha def --ticket-team OPS
  assert_success
  # Four requests: the first run looked, read the team and created, the
  # second looked and stopped there.
  [ "$(http_mock_request_log | wc -l)" -eq 4 ]
  assert_equal "$(json_of "$(variables_of 4)")" '{"title":"Red run on forgejo/site","teamKey":"OPS"}'
}

@test "report-run: a run that passed files no ticket" {
  run --separate-stderr main --forge forgejo --workflow site --sha abc --ticket-team OPS
  assert_success
  [ "$(http_mock_request_log | wc -l)" -eq 0 ]
}

@test "report-run: without a ticket team a red run is recorded and says why none was filed" {
  OUTCOME='{"state":"failure","url":"https://forgejo/runs/469"}'
  run --separate-stderr main --forge forgejo --workflow site --sha abc
  assert_success
  [ "$(http_mock_request_log | wc -l)" -eq 0 ]
  grep -q "no ticket is filed" <<< "$stderr"
}

@test "report-run: the ticket carries the label named, found by its name" {
  OUTCOME='{"state":"failure","url":"https://forgejo/runs/469"}'
  http_mock_enqueue "$none"
  http_mock_enqueue "$teams"
  http_mock_enqueue "$created"
  http_mock_enqueue '{"data":{"issueLabels":{"nodes":[{"id":"lab-1","name":"type/fix"},{"id":"lab-2","name":"ktlo"}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}'
  http_mock_enqueue '{"data":{"issue":{"labels":{"nodes":[]}}}}'
  http_mock_enqueue '{"data":{"issueUpdate":{"success":true}}}'

  run --separate-stderr main --forge forgejo --workflow site --sha abc --ticket-team OPS --ticket-label ktlo
  assert_success
  assert_equal "$(json_of "$(variables_of 6)")" '{"id":"iss-2","labelIds":["lab-2"]}'
}

@test "report-run: a label the workspace does not have leaves the ticket filed and unlabelled" {
  OUTCOME='{"state":"failure","url":"https://forgejo/runs/469"}'
  http_mock_enqueue "$none"
  http_mock_enqueue "$teams"
  http_mock_enqueue "$created"
  http_mock_enqueue '{"data":{"issueLabels":{"nodes":[{"id":"lab-1","name":"type/fix"}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}'

  run --separate-stderr main --forge forgejo --workflow site --sha abc --ticket-team OPS --ticket-label ktlo
  assert_success
  grep -q "Linear has no label 'ktlo'" <<< "$stderr"
  [ "$(http_mock_request_log | wc -l)" -eq 4 ]
}

@test "report-run: a ticket team with no Linear key set is refused before anything is waited on" {
  unset LINEAR_API_KEY
  run --separate-stderr main --forge forgejo --workflow site --sha abc --ticket-team OPS
  assert_failure
  grep -q "needs LINEAR_API_KEY" <<< "$stderr"
}

@test "report-run: without --forge it fails" {
  run --separate-stderr main --workflow site --sha abc
  assert_failure
  grep -q -- "--forge is required" <<< "$stderr"
}

@test "report-run: without --workflow the forge's name ends the status" {
  run --separate-stderr main --forge forgejo --sha abc
  assert_success
  assert_equal "$(text_at "$(cat "$STATUS_LOG")" .name)" "forgejo"
}

@test "report-run: --site and --workflow together give three segments" {
  run --separate-stderr main --site staging --forge github --workflow checks --sha abc
  assert_success
  assert_equal "$(text_at "$(cat "$STATUS_LOG")" .name)" "staging/github/checks"
}

@test "report-run: without --sha it fails" {
  run --separate-stderr main --forge forgejo --workflow site
  assert_failure
  grep -q -- "--sha is required" <<< "$stderr"
}

@test "report-run: an unknown flag fails" {
  run --separate-stderr main --forge forgejo --workflow site --sha abc --bogus
  assert_failure
  grep -q -- "Unknown option: --bogus" <<< "$stderr"
}
