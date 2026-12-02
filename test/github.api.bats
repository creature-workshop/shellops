#!/usr/bin/env bats
# Covers the GitHub adaptor's forge methods: the request each makes, the body it
# sends, and the shape it answers with. The workflow and tag functions beside
# the contract are exercised through the actions that drive them.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash

  # http_mock.bash must load after http/api.sh so its http__request overrides
  # the real curl-based one.
  source "$SHELLOPS_DIR/lib/manifest/api.sh"
  source "$SHELLOPS_DIR/lib/github/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
}

OPTS='{"owner":"a","repo":"b","sha":"abc","token":"t"}'

# One workflow run of the commit, as the runs list describes it.
workflow_run() {
  printf '{"status":"%s","conclusion":%s,"html_url":"https://github.com/a/b/actions/runs/%s"}' "$1" "$2" "$3"
}

# The commit GitHub holds, then the runs page listing the workflow runs given.
carries_runs() {
  local listed
  listed="$(IFS=,; printf '%s' "$*")"
  http_mock_enqueue '{"sha":"abc"}'
  http_mock_enqueue "$(printf '{"total_count":%s,"workflow_runs":[%s]}' "$#" "$listed")"
}

@test "github_run_status: a commit GitHub does not hold is not carried, after one request" {
  http_mock_enqueue_error 422 '{"message":"No commit found for SHA: abc"}'

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":false,"state":"","url":""}'

  run http_mock_request_log
  assert_output "GET https://api.github.com/repos/a/b/commits/abc"
}

@test "github_run_status: a commit it holds is followed by its workflow runs, filtered to the commit" {
  carries_runs

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":true,"state":"none","url":""}'

  run http_mock_request_log
  assert_line --index 1 "GET https://api.github.com/repos/a/b/actions/runs?head_sha=abc&per_page=100"
}

@test "github_run_status: a refusal that is not absence fails" {
  http_mock_enqueue_error 401 '{"message":"Bad credentials"}'

  run --separate-stderr github_run_status "$OPTS"
  assert_failure
  grep -q "last status 401" <<< "$stderr"
}

@test "github_run_status: a run still going is pending" {
  carries_runs "$(workflow_run completed '"success"' 1)" "$(workflow_run in_progress null 2)"

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":true,"state":"pending","url":"https://github.com/a/b/actions/runs/1"}'
}

@test "github_run_status: every run passed is success, with the first run's page" {
  carries_runs "$(workflow_run completed '"success"' 1)" "$(workflow_run completed '"neutral"' 2)"

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":true,"state":"success","url":"https://github.com/a/b/actions/runs/1"}'
}

@test "github_run_status: one failed run is failure while others still run, with the failed run's page" {
  carries_runs "$(workflow_run completed '"success"' 1)" "$(workflow_run in_progress null 2)" "$(workflow_run completed '"timed_out"' 3)"

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":true,"state":"failure","url":"https://github.com/a/b/actions/runs/3"}'
}

@test "github_run_status: skipped runs are no run at all" {
  carries_runs "$(workflow_run completed '"skipped"' 1)"

  run --separate-stderr github_run_status "$OPTS"
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":true,"state":"none","url":""}'
}

REVIEW='{"owner":"a","repo":"b","review_number":"7","token":"t"}'

# One page of $1 comments, so a page can be full or short.
page_of() {
  printf '[%s]\n' "$(seq 0 $(($1 - 1)) | sed 's/.*/{"id":&,"body":"c&"}/' | paste -sd, -)"
}

@test "github_get_review: reads the pull request" {
  http_mock_enqueue '{"number":7,"title":"x"}'
  run --separate-stderr github_get_review "$REVIEW"
  assert_success
  run http_mock_request_log
  assert_output "GET https://api.github.com/repos/a/b/pulls/7"
}

@test "github_create_review: opens the pull request with title, head, base and body" {
  http_mock_enqueue '{"number":9}'
  run --separate-stderr github_create_review '{"owner":"a","repo":"b","title":"T","head":"feat/x","base":"main","body":"B","assignees":[],"labels":[],"token":"t"}'
  assert_success
  run http_mock_request_log
  assert_output "POST https://api.github.com/repos/a/b/pulls"
  run http_mock_body_log
  assert_struct '{"title":"T","head":"feat/x","base":"main","body":"B"}'
}

@test "github_create_review: assignees and labels go to the issue afterwards" {
  http_mock_enqueue '{"number":9}'
  http_mock_enqueue '{"number":9}'
  run --separate-stderr github_create_review '{"owner":"a","repo":"b","title":"T","head":"h","base":"main","body":"","assignees":["jerrod"],"labels":["type/fix"],"token":"t"}'
  assert_success
  assert_equal "$(text_at "$output" .number)" 9
  run http_mock_request_log
  assert_line --index 1 "PATCH https://api.github.com/repos/a/b/issues/9"
  run http_mock_body_log
  assert_line --index 1 '{"assignees":["jerrod"],"labels":["type/fix"]}'
}

@test "github_update_review: patches only what it was given, and refuses nothing at all" {
  http_mock_enqueue '{"number":7}'
  run --separate-stderr github_update_review "$(struct_with "$REVIEW" .title '"New"' .body '""')"
  assert_success
  run http_mock_body_log
  assert_struct '{"title":"New"}'

  run --separate-stderr github_update_review "$REVIEW"
  assert_failure
  grep -q "nothing to update" <<< "$stderr"
}

@test "github_list_comments: pages through the issue's comments, oldest first" {
  http_mock_enqueue "$(page_of 100)"
  http_mock_enqueue "$(page_of 3)"
  run --separate-stderr github_list_comments "$REVIEW"
  assert_success
  assert_equal "$(count_at "$output")" 103
  run http_mock_request_log
  assert_line --index 0 "GET https://api.github.com/repos/a/b/issues/7/comments?per_page=100&page=1"
  assert_line --index 1 "GET https://api.github.com/repos/a/b/issues/7/comments?per_page=100&page=2"
}

@test "github_list_review_thread_comments: pages through the pull request's line comments, oldest first" {
  http_mock_enqueue "$(page_of 100)"
  http_mock_enqueue "$(page_of 2)"
  run --separate-stderr github_list_review_thread_comments "$REVIEW"
  assert_success
  assert_equal "$(count_at "$output")" 102
  run http_mock_request_log
  assert_line --index 0 "GET https://api.github.com/repos/a/b/pulls/7/comments?per_page=100&page=1&sort=created&direction=asc"
  assert_line --index 1 "GET https://api.github.com/repos/a/b/pulls/7/comments?per_page=100&page=2&sort=created&direction=asc"
}

@test "github_create_comment: posts the body on the issue" {
  http_mock_enqueue '{"id":1}'
  run --separate-stderr github_create_comment "$REVIEW" "hello"
  assert_success
  run http_mock_request_log
  assert_output "POST https://api.github.com/repos/a/b/issues/7/comments"
  run http_mock_body_log
  assert_struct '{"body":"hello"}'
}

@test "github_update_review_comment and github_delete_review_comment: address the comment by its own id" {
  http_mock_enqueue '{"id":4070}'
  http_mock_enqueue '{}'
  run --separate-stderr github_update_review_comment '{"owner":"a","repo":"b","comment_id":"4070","token":"t"}' "rewritten"
  assert_success
  run --separate-stderr github_delete_review_comment '{"owner":"a","repo":"b","comment_id":"4070","token":"t"}'
  assert_success
  run http_mock_request_log
  assert_line --index 0 "PATCH https://api.github.com/repos/a/b/issues/comments/4070"
  assert_line --index 1 "DELETE https://api.github.com/repos/a/b/issues/comments/4070"
}

@test "github_create_label: sends the color without its hash" {
  http_mock_enqueue '{"id":1}'
  run --separate-stderr github_create_label '{"owner":"a","repo":"b","token":"t"}' '{"name":"type/fix","color":"#447755","description":"Bug fix"}'
  assert_success
  run http_mock_request_log
  assert_output "POST https://api.github.com/repos/a/b/labels"
  run http_mock_body_log
  assert_struct '{"name":"type/fix","color":"447755","description":"Bug fix"}'
}

@test "github_edit_label: finds the label's name by its id and patches it under that name" {
  http_mock_enqueue '[{"id":11,"name":"type/fix"},{"id":12,"name":"type/feature"}]'
  http_mock_enqueue '{"id":12}'
  run --separate-stderr github_edit_label '{"owner":"a","repo":"b","label_id":"12","token":"t"}' '{"name":"type/feature","color":"#447755","description":"New"}'
  assert_success
  run http_mock_request_log
  assert_line --index 1 "PATCH https://api.github.com/repos/a/b/labels/type%2Ffeature"
  # The GET's empty body line is dropped by run, so the PATCH body is the one line.
  run http_mock_body_log
  assert_line '{"new_name":"type/feature","color":"447755","description":"New"}'
}

@test "github_edit_label: an archive is a delete, since GitHub has no archived label" {
  http_mock_enqueue '[{"id":12,"name":"type/feature"}]'
  http_mock_enqueue '{}'
  run --separate-stderr github_edit_label '{"owner":"a","repo":"b","label_id":"12","token":"t"}' '{"is_archived":true}'
  assert_success
  run http_mock_request_log
  assert_line --index 1 "DELETE https://api.github.com/repos/a/b/labels/type%2Ffeature"
}

@test "github_edit_label: an id no label carries fails naming it" {
  http_mock_enqueue '[{"id":11,"name":"type/fix"}]'
  run --separate-stderr github_edit_label '{"owner":"a","repo":"b","label_id":"99","token":"t"}' '{"name":"x"}'
  assert_failure
  grep -q "No label with id 99" <<< "$stderr"
}

@test "github_list_org_repos: lists the organization's repositories, archived ones left out" {
  http_mock_enqueue '[{"name":"one","archived":false},{"name":"old","archived":true}]'
  run --separate-stderr github_list_org_repos '{"org":"creature-workshop","token":"t"}'
  assert_success
  assert_equal "$(plucked "$output" .name)" '["one"]'
  run http_mock_request_log
  assert_output "GET https://api.github.com/orgs/creature-workshop/repos?per_page=100&page=1"
}

@test "github_get_raw_file: asks the contents endpoint for the file, on .ref when given" {
  http_mock_enqueue '{"org":"x"}'
  http_mock_enqueue '{"org":"y"}'
  run --separate-stderr github_get_raw_file '{"owner":"a","repo":"b","token":"t"}' "manifest.json"
  assert_success
  run --separate-stderr github_get_raw_file '{"owner":"a","repo":"b","ref":"feat/x","token":"t"}' "docs/a b.md"
  assert_success
  run http_mock_request_log
  assert_line --index 0 "GET https://api.github.com/repos/a/b/contents/manifest.json"
  assert_line --index 1 "GET https://api.github.com/repos/a/b/contents/docs%2Fa%20b.md?ref=feat%2Fx"
}

@test "github_current_user: asks who the token is, and answers the login" {
  http_mock_enqueue '{"login":"blizz","id":4}'

  run --separate-stderr github_current_user '{"owner":"a","repo":"b","token":"t"}'
  assert_success
  assert_output "blizz"

  run http_mock_request_log
  assert_line --index 0 "GET https://api.github.com/user"
}

@test "github_merged_reviews_since: the closed pulls merged since the date, with their label names" {
  export FORGE_ADMIN_TOKEN=t
  manifest__get() { case "$1" in org) echo a ;; repo) echo b ;; esac; }
  http_mock_enqueue '[{"number":3,"merged_at":"2026-09-10T00:00:00Z","updated_at":"2026-09-10T00:00:00Z","labels":[{"name":"type/fix"}]},{"number":2,"merged_at":null,"updated_at":"2026-09-09T00:00:00Z","labels":[]},{"number":1,"merged_at":"2026-08-01T00:00:00Z","updated_at":"2026-08-01T00:00:00Z","labels":[{"name":"type/feature"}]}]'
  run --separate-stderr github_merged_reviews_since "2026-09-01T00:00:00Z" main
  assert_success
  assert_equal "$(json_of "$output")" '[{"iid":3,"merged_at":"2026-09-10T00:00:00Z","labels":["type/fix"]}]'
  run http_mock_request_log
  assert_output "GET https://api.github.com/repos/a/b/pulls?state=closed&base=main&sort=updated&direction=desc&per_page=100&page=1"
}

@test "github_code_review_refs: the squash suffix and the merge commit's opening" {
  run github_code_review_refs "$(printf 'Merge pull request #12 from a/b\n\nfeat: y (#34)\nno ref here')"
  assert_success
  assert_output $'12\n34'
}

@test "github_current_review, github_review_labels, github_pushed_range: read the event payload" {
  export GITHUB_EVENT_PATH="$BATS_TEST_TMPDIR/event.json"
  export GITHUB_SHA=def456
  echo '{"before":"abc123","pull_request":{"number":42,"labels":[{"name":"type/fix"},{"name":"role/platform"}]}}' > "$GITHUB_EVENT_PATH"

  run github_current_review
  assert_success
  assert_output "42"

  run github_review_labels
  assert_success
  assert_equal "$(json_of "$output")" '["type/fix","role/platform"]'

  run github_pushed_range
  assert_success
  assert_output "abc123..def456"
}

@test "github_current_review and github_review_labels: nothing outside a pull request's run" {
  unset GITHUB_EVENT_PATH
  run github_current_review
  assert_success
  assert_output ""
  run github_review_labels
  assert_success
  assert_equal "$(json_of "$output")" '[]'
}

@test "github_reconcile_review_labels: adds in one call and removes one by one, encoded" {
  http_mock_enqueue '[]'
  http_mock_enqueue '[]'
  run --separate-stderr github_reconcile_review_labels "$REVIEW" '["role/platform"]' '["role/ktlo"]'
  assert_success
  run http_mock_request_log
  assert_line --index 0 "POST https://api.github.com/repos/a/b/issues/7/labels"
  assert_line --index 1 "DELETE https://api.github.com/repos/a/b/issues/7/labels/role%2Fktlo"
  run http_mock_body_log
  assert_line --index 0 '{"labels":["role/platform"]}'
}

@test "github_reconcile_review_labels: nothing to change makes no request" {
  run --separate-stderr github_reconcile_review_labels "$REVIEW" '[]' '[]'
  assert_success
  run http_mock_request_log
  assert_output ""
}

@test "github_request_review: asks the reviewer again" {
  http_mock_enqueue '{}'
  run --separate-stderr github_request_review "$(struct_with "$REVIEW" .reviewer '"jerrod"')"
  assert_success
  run http_mock_request_log
  assert_output "POST https://api.github.com/repos/a/b/pulls/7/requested_reviewers"
  run http_mock_body_log
  assert_struct '{"reviewers":["jerrod"]}'
}

@test "github_reviews_awaiting_author: the reviewers whose latest word asked for changes and were not asked again" {
  http_mock_enqueue '[{"number":7,"html_url":"https://github.com/a/b/pull/7","head":{"ref":"feat/x"},"draft":false,"requested_reviewers":[{"login":"asked-again"}]}]'
  http_mock_enqueue '[{"user":{"login":"jerrod"},"state":"CHANGES_REQUESTED","submitted_at":"2026-09-10T01:00:00Z"},{"user":{"login":"settled"},"state":"CHANGES_REQUESTED","submitted_at":"2026-09-10T01:00:00Z"},{"user":{"login":"settled"},"state":"APPROVED","submitted_at":"2026-09-10T02:00:00Z"},{"user":{"login":"asked-again"},"state":"CHANGES_REQUESTED","submitted_at":"2026-09-10T03:00:00Z"}]'
  run --separate-stderr github_reviews_awaiting_author '{"owner":"a","repo":"b","branch":"","token":"t"}'
  assert_success
  assert_equal "$(json_of "$output")" '[{"iid":7,"url":"https://github.com/a/b/pull/7","branch":"feat/x","draft":false,"reviewers":["jerrod"]}]'
  run http_mock_request_log
  assert_line --index 0 "GET https://api.github.com/repos/a/b/pulls?per_page=100&page=1&state=open"
  assert_line --index 1 "GET https://api.github.com/repos/a/b/pulls/7/reviews?per_page=100&page=1"
}

@test "github_reviews_awaiting_author: a branch narrows the list to that head, and a settled pull drops out" {
  http_mock_enqueue '[{"number":8,"html_url":"u","head":{"ref":"feat/y"},"draft":true,"requested_reviewers":[]}]'
  http_mock_enqueue '[{"user":{"login":"jerrod"},"state":"APPROVED","submitted_at":"2026-09-10T01:00:00Z"}]'
  run --separate-stderr github_reviews_awaiting_author '{"owner":"a","repo":"b","branch":"feat/y","token":"t"}'
  assert_success
  assert_equal "$(json_of "$output")" '[]'
  run http_mock_request_log
  assert_line --index 0 "GET https://api.github.com/repos/a/b/pulls?per_page=100&page=1&state=open&head=a%3Afeat%2Fy"
}

@test "github_comment_is_reply: a quoted parent reads as a reply, plain text does not" {
  run github_comment_is_reply '{"body":"> what you said\n\nyes"}'
  assert_success
  assert_output "true"
  run github_comment_is_reply '{"body":"plain"}'
  assert_success
  assert_output "false"
}

@test "github_mention and github_review_ref: GitHub's spellings" {
  run github_mention jerrod
  assert_output "@jerrod"
  run github_review_ref 12
  assert_output "#12"
}

@test "github_review_noun: GitHub calls a review a pull request" {
  run printing github_review_noun
  assert_output "pull request"
}

@test "github_no_run_push_options: GitHub has no push option that holds a workflow back" {
  run github_no_run_push_options
  assert_success
  assert_struct '[]'
}

@test "github_token_env: names the variable a token for GitHub arrives in" {
  run github_token_env
  assert_success
  assert_output "GITHUB_TOKEN"
}

@test "github_default_branch: the host's own answer, read off the repository" {
  http_mock_enqueue '{"default_branch":"candidate"}'

  run --separate-stderr github_default_branch '{"owner":"a","repo":"b","token":"t"}'
  assert_success
  assert_output "candidate"

  run http_mock_request_log
  assert_output "GET https://api.github.com/repos/a/b"
}

@test "github_default_branch: options naming no repository fail rather than guess" {
  run --separate-stderr github_default_branch '{"token":"t"}'
  assert_failure
}

@test "github_create_commit_status: POSTs the status to the commit's statuses endpoint" {
  http_mock_enqueue '{"id":1,"context":"forgejo/site","state":"failure"}'

  run github_create_commit_status '{"owner":"a","repo":"b","sha":"abc","name":"forgejo/site","state":"failure","url":"https://fj/runs/469","description":"forgejo failed.","token":"t"}'
  assert_success

  run http_mock_request_log
  assert_output "POST https://api.github.com/repos/a/b/statuses/abc"
}

@test "github_create_commit_status: names the status under GitHub's own key" {
  http_mock_enqueue '{"id":1}'

  run github_create_commit_status '{"owner":"a","repo":"b","sha":"abc","name":"forgejo/site","state":"success","url":"https://fj/runs/468","description":"forgejo passed.","token":"t"}'
  assert_success

  run http_mock_body_log
  assert_struct '{"state":"success","context":"forgejo/site","target_url":"https://fj/runs/468","description":"forgejo passed."}'
}

@test "github_create_commit_status: records a commit GitHub ran nothing on as error" {
  http_mock_enqueue '{"id":1}'

  run github_create_commit_status '{"owner":"a","repo":"b","sha":"abc","name":"forgejo/site","state":"none","url":"","description":"forgejo has no run.","token":"t"}'
  assert_success

  run http_mock_body_log
  assert_struct '{"state":"error","context":"forgejo/site","description":"forgejo has no run."}'
}

@test "github_create_commit_status: requires a sha" {
  run github_create_commit_status '{"owner":"a","repo":"b","state":"success","token":"t"}'
  assert_failure
  assert_output --partial "Missing sha"
}

@test "github_release_url: the page of the release of a tag, under the owner and repo given" {
  run printing github_release_url '{"owner":"org/sub","repo":"tool","tag":"1.2.0"}'
  assert_success
  assert_output --partial "https://github.com/org/sub/tool/releases/tag/1.2.0"
}
