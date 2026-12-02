#!/usr/bin/env bats
# Covers the Forgejo adaptor's update writers and its reading of the CI event
# payload. The rest of this adaptor is exercised indirectly through the actions
# that drive it (see test/linear-close-mentioned-issues.bats).
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash

  # http_mock.bash must load after http/api.sh so its http__request overrides
  # the real curl-based one.
  source "$SHELLOPS_DIR/lib/manifest/api.sh"
  source "$SHELLOPS_DIR/lib/forgejo/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
}

@test "forgejo_update_review_comment: PATCHes the repo-wide comment endpoint" {
  http_mock_enqueue '{"id":4070}'

  run forgejo_update_review_comment '{"owner":"a","repo":"b","comment_id":"4070","token":"x"}' 'rewritten'
  assert_success

  run http_mock_request_log
  assert_output --partial "PATCH"
  # A comment is addressed by its own id, not under its issue.
  assert_output --partial "/repos/a/b/issues/comments/4070"
}

@test "forgejo_update_review_comment: sends the body as a JSON body field" {
  http_mock_enqueue '{"id":4070}'

  run forgejo_update_review_comment '{"owner":"a","repo":"b","comment_id":"4070","token":"x"}' 'rewritten'
  assert_success

  run http_mock_body_log
  assert_struct '{"body":"rewritten"}'
}

@test "forgejo_update_review_comment: needs no review_number" {
  http_mock_enqueue '{}'

  run forgejo_update_review_comment '{"owner":"a","repo":"b","comment_id":"9","token":"x"}' 'x'
  assert_success
}

@test "forgejo_update_review_comment: refuses a missing comment_id" {
  run forgejo_update_review_comment '{"owner":"a","repo":"b","token":"x"}' 'x'
  assert_failure
  assert_output --partial "missing comment_id"
}

@test "forgejo_delete_review_comment: DELETEs the repo-wide comment endpoint" {
  http_mock_enqueue ''

  run forgejo_delete_review_comment '{"owner":"a","repo":"b","comment_id":"4070","token":"x"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "DELETE"
  assert_output --partial "/repos/a/b/issues/comments/4070"
}

@test "forgejo_delete_review_comment: refuses a missing comment_id" {
  run forgejo_delete_review_comment '{"owner":"a","repo":"b","token":"x"}'
  assert_failure
  assert_output --partial "missing comment_id"
}

@test "forgejo_list_review_thread_comments: gathers each review's line comments, oldest first" {
  # The reviews list, one short page; then each review's own comments.
  http_mock_enqueue '[{"id":11,"state":"REQUEST_CHANGES"},{"id":12,"state":"APPROVED"}]'
  http_mock_enqueue '[{"id":101,"body":"OPS-412","path":"a.sh","position":3,"created_at":"2026-01-02T00:00:00Z"}]'
  http_mock_enqueue '[{"id":102,"body":"earlier","path":"b.sh","position":9,"created_at":"2026-01-01T00:00:00Z"}]'

  run --separate-stderr forgejo_list_review_thread_comments '{"owner":"a","repo":"b","review_number":"7","token":"x"}'
  assert_success
  assert_equal "$(plucked "$output" .id)" '[102,101]'

  run http_mock_request_log
  assert_line --index 0 --partial "GET https://staging.creature-workshop.com/api/v1/repos/a/b/pulls/7/reviews?page=1"
  assert_line --index 1 "GET https://staging.creature-workshop.com/api/v1/repos/a/b/pulls/7/reviews/11/comments"
  assert_line --index 2 "GET https://staging.creature-workshop.com/api/v1/repos/a/b/pulls/7/reviews/12/comments"
}

@test "forgejo_list_review_thread_comments: a pull request nobody reviewed has no thread comments" {
  http_mock_enqueue '[]'

  run --separate-stderr forgejo_list_review_thread_comments '{"owner":"a","repo":"b","review_number":"7","token":"x"}'
  assert_success
  assert_struct "[]"
}

@test "forgejo_list_review_thread_comments: refuses a missing review_number" {
  run forgejo_list_review_thread_comments '{"owner":"a","repo":"b","token":"x"}'
  assert_failure
  assert_output --partial "Pull request number is undefined"
}

@test "forgejo_update_review: PATCHes the pull-request endpoint" {
  http_mock_enqueue '{"number":42}'

  run forgejo_update_review '{"owner":"a","repo":"b","review_number":"42","body":"new","token":"x"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "PATCH"
  assert_output --partial "/repos/a/b/pulls/42"
}

@test "forgejo_update_review: keeps Forgejo's own body field name" {
  http_mock_enqueue '{"number":42}'

  run forgejo_update_review '{"owner":"a","repo":"b","review_number":"42","body":"new","token":"x"}'
  assert_success

  run http_mock_body_log
  assert_struct '{"body":"new"}'
}

@test "forgejo_update_review: an empty title is left out, not cleared" {
  http_mock_enqueue '{"number":42}'

  # forge__new_create_review_options pre-fills title with "", so a
  # description-only update must not blank the real title.
  run forgejo_update_review '{"owner":"a","repo":"b","review_number":"42","title":"","body":"d","token":"x"}'
  assert_success

  run http_mock_body_log
  assert_struct '{"body":"d"}'
}

@test "forgejo_update_review: sends title and body together" {
  http_mock_enqueue '{"number":42}'

  run forgejo_update_review '{"owner":"a","repo":"b","review_number":"42","title":"t","body":"d","token":"x"}'
  assert_success

  run http_mock_body_log
  assert_struct '{"title":"t","body":"d"}'
}

@test "forgejo_update_review: refuses an update with no fields" {
  run forgejo_update_review '{"owner":"a","repo":"b","review_number":"42","title":"","body":"","token":"x"}'
  assert_failure
  assert_output --partial "nothing to update"
}

@test "forgejo_update_review: refuses a missing review_number" {
  run forgejo_update_review '{"owner":"a","repo":"b","body":"d","token":"x"}'
  assert_failure
  assert_output --partial "Pull request number is undefined"
}

@test "forgejo_current_review: reads the number from a pull_request payload" {
  echo '{"pull_request":{"number":42}}' > "$BATS_TEST_TMPDIR/event.json"

  GITHUB_EVENT_PATH="$BATS_TEST_TMPDIR/event.json" run forgejo_current_review
  assert_success
  assert_output "42"
}

@test "forgejo_current_review: falls back to a top-level number" {
  echo '{"number":7}' > "$BATS_TEST_TMPDIR/event.json"

  GITHUB_EVENT_PATH="$BATS_TEST_TMPDIR/event.json" run forgejo_current_review
  assert_success
  assert_output "7"
}

@test "forgejo_current_review: prints nothing for a payload naming no review" {
  echo '{"ref":"refs/heads/main"}' > "$BATS_TEST_TMPDIR/event.json"

  GITHUB_EVENT_PATH="$BATS_TEST_TMPDIR/event.json" run forgejo_current_review
  assert_success
  assert_output ""
}

@test "forgejo_current_review: prints nothing off a workflow run" {
  GITHUB_EVENT_PATH="" run forgejo_current_review
  assert_success
  assert_output ""
}

@test "forgejo_current_review: prints nothing when the payload is missing" {
  GITHUB_EVENT_PATH="$BATS_TEST_TMPDIR/absent.json" run forgejo_current_review
  assert_success
  assert_output ""
}

forgejo_run() {
  printf '{"id":%s,"status":"%s","html_url":"https://fj/a/b/actions/runs/%s"}' "$1" "$2" "$1"
}

@test "forgejo_run_status: a host in the options is the instance asked, in place of this run's own" {
  http_mock_enqueue_error 404 '{"message":"not found"}'

  run --separate-stderr forgejo_run_status '{"owner":"a","repo":"b","sha":"abc","token":"t","host":"https://forgejo.example"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "https://forgejo.example/api/v1/repos/a/b/git/commits/abc"
}

@test "forgejo_run_status: a commit Forgejo does not hold is not carried, after one request" {
  http_mock_enqueue_error 404 '{"message":"commit does not exist"}'

  run --separate-stderr forgejo_run_status '{"owner":"a","repo":"b","sha":"abc","token":"t"}'
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":false,"state":"","url":""}'

  run http_mock_request_log
  assert_output "GET https://staging.creature-workshop.com/api/v1/repos/a/b/git/commits/abc"
}

@test "forgejo_run_status: a commit it holds is followed by its runs, filtered to the commit" {
  http_mock_enqueue '{"sha":"abc"}'
  http_mock_enqueue '{"total_count":0,"workflow_runs":[]}'

  run --separate-stderr forgejo_run_status '{"owner":"a","repo":"b","sha":"abc","token":"t"}'
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":true,"state":"none","url":""}'

  run http_mock_request_log
  assert_line --index 1 "GET https://staging.creature-workshop.com/api/v1/repos/a/b/actions/runs?head_sha=abc&limit=100"
}

@test "forgejo_run_status: every run passed is success, with the first run's page" {
  http_mock_enqueue '{"sha":"abc"}'
  http_mock_enqueue "{\"total_count\":2,\"workflow_runs\":[$(forgejo_run 1 success),$(forgejo_run 2 success)]}"

  run --separate-stderr forgejo_run_status '{"owner":"a","repo":"b","sha":"abc","token":"t"}'
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":true,"state":"success","url":"https://fj/a/b/actions/runs/1"}'
}

@test "forgejo_run_status: a run still going is pending" {
  http_mock_enqueue '{"sha":"abc"}'
  http_mock_enqueue "{\"total_count\":2,\"workflow_runs\":[$(forgejo_run 1 success),$(forgejo_run 2 running)]}"

  run --separate-stderr forgejo_run_status '{"owner":"a","repo":"b","sha":"abc","token":"t"}'
  assert_success
  assert_equal "$(text_at "$output" .state)" pending
}

@test "forgejo_run_status: one cancelled run is failure while others still run, with that run's page" {
  http_mock_enqueue '{"sha":"abc"}'
  http_mock_enqueue "{\"total_count\":3,\"workflow_runs\":[$(forgejo_run 1 waiting),$(forgejo_run 2 cancelled),$(forgejo_run 3 skipped)]}"

  run --separate-stderr forgejo_run_status '{"owner":"a","repo":"b","sha":"abc","token":"t"}'
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":true,"state":"failure","url":"https://fj/a/b/actions/runs/2"}'
}

@test "forgejo_run_status: skipped runs alone are no run at all" {
  http_mock_enqueue '{"sha":"abc"}'
  http_mock_enqueue "{\"total_count\":1,\"workflow_runs\":[$(forgejo_run 1 skipped)]}"

  run --separate-stderr forgejo_run_status '{"owner":"a","repo":"b","sha":"abc","token":"t"}'
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":true,"state":"none","url":""}'
}

@test "forgejo_token_env: names the variable a token for Forgejo arrives in" {
  run forgejo_token_env
  assert_success
  assert_output "FORGEJO_TOKEN"
}

@test "forgejo_create_commit_status: POSTs the status to the commit, spelling a failed run its own way" {
  http_mock_enqueue '{"id":1,"context":"github/site","status":"failure"}'

  run forgejo_create_commit_status '{"owner":"a","repo":"b","sha":"abc","name":"github/site","state":"failure","url":"https://gh/runs/1","description":"github failed.","token":"t"}'
  assert_success

  run http_mock_request_log
  assert_output "POST https://staging.creature-workshop.com/api/v1/repos/a/b/statuses/abc"
}

@test "forgejo_create_commit_status: names the status under Forgejo's own key" {
  http_mock_enqueue '{"id":1}'

  run forgejo_create_commit_status '{"owner":"a","repo":"b","sha":"abc","name":"github/site","state":"failure","url":"https://gh/runs/1","description":"github failed.","token":"t"}'
  assert_success

  run http_mock_body_log
  assert_struct '{"state":"failure","context":"github/site","target_url":"https://gh/runs/1","description":"github failed."}'
}

@test "forgejo_create_commit_status: records a commit Forgejo ran nothing on as a warning" {
  http_mock_enqueue '{"id":1}'

  run forgejo_create_commit_status '{"owner":"a","repo":"b","sha":"abc","name":"github/site","state":"none","url":"","description":"github has no run.","token":"t"}'
  assert_success

  run http_mock_body_log
  assert_struct '{"state":"warning","context":"github/site","description":"github has no run."}'
}

@test "forgejo_create_commit_status: requires a sha" {
  run forgejo_create_commit_status '{"owner":"a","repo":"b","state":"success","token":"t"}'
  assert_failure
  assert_output --partial "Missing sha"
}

@test "forgejo_current_user: asks the instance who the token is, and answers the login" {
  http_mock_enqueue '{"id":4,"login":"blizz","full_name":"Blizz"}'

  run --separate-stderr forgejo_current_user '{"owner":"a","repo":"b","token":"t"}'
  assert_success
  assert_output "blizz"

  run http_mock_request_log
  assert_output --partial "/api/v1/user"
  refute_output --partial "repos"
}

@test "forgejo_release_url: the page of the release of a tag, under the owner and repo given" {
  run printing forgejo_release_url '{"owner":"org/sub","repo":"tool","tag":"1.2.0"}'
  assert_success
  assert_output --partial "/org/sub/tool/releases/tag/1.2.0"
}
