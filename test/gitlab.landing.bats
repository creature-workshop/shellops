#!/usr/bin/env bats
# Covers the landing queue's reads and writes on GitLab (lib/gitlab/_landing.sh,
# with its jq programs): the open merge requests targeting a branch, whether
# one's approval rules are met and since when, which of its pipelines is its
# landing run, the run the tick starts, and the merge that lands it. The forge
# is the http stub throughout.
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash

  source "$SHELLOPS_DIR/lib/manifest/api.sh"
  source "$SHELLOPS_DIR/lib/graphql/api.sh"
  source "$SHELLOPS_DIR/lib/gitlab/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  OPTIONS='{"owner":"ksoft","repo":"shellops","token":"gl-xxx"}'
  REVIEW='{"owner":"ksoft","repo":"shellops","review_number":"555","token":"gl-xxx"}'
}

# The merge-requests endpoint's answer: one open merge request.
open_merge_request() {
  printf '%s\n' '[{"iid":555,"sha":"b3d27cf9","source_branch":"feat/tick","target_branch":"main","labels":["type/feature","scheduler/next-merge"],"squash":false}]'
}

# The approvals endpoint's answer: approved by one person at one time.
approved_at() {
  printf '{"approved":true,"approved_by":[{"approved_at":"%s"}]}\n' "$1"
}

# The merge request's pipelines, newest first as GitLab lists them.
pipelines() {
  printf '%s\n' '[{"id":7012,"sha":"b3d27cf9","status":"running","source":"merge_request_event","created_at":"2026-09-24T23:35:40.315Z"},
                  {"id":6984,"sha":"b49186a3","status":"canceled","source":"merge_request_event","created_at":"2026-09-24T21:26:15.915Z"}]'
}

# The label events: the mark went on between the two pipelines above.
marked_between() {
  printf '%s\n' '[{"action":"add","created_at":"2026-09-24T21:26:26.000Z","label":{"name":"type/feature"}},
                  {"action":"add","created_at":"2026-09-24T23:35:39.000Z","label":{"name":"scheduler/next-merge"}}]'
}

@test "gitlab_open_reviews: the open merge requests targeting the branch, each as its iid, head, target and labels" {
  http_mock_enqueue "$(open_merge_request)"

  run gitlab_open_reviews "$OPTIONS" main
  assert_success
  @len count "$output"
  assert_equal "$count" 1
  @get iid "$output" '.[0].iid'
  assert_equal "$iid" 555
  @get head "$output" '.[0].head'
  assert_equal "$head" b3d27cf9
  @get target "$output" '.[0].target'
  assert_equal "$target" main
  @get labels "$output" '.[0].labels'
  assert_equal "$(json_of "$labels")" '["type/feature","scheduler/next-merge"]'

  run http_mock_request_log
  assert_output --partial "/api/v4/projects/ksoft%2Fshellops/merge_requests?"
  assert_output --partial "state=opened"
  assert_output --partial "target_branch=main"
}

@test "gitlab_open_reviews: no open merge request is an empty queue, not a failure" {
  http_mock_enqueue '[]'

  run gitlab_open_reviews "$OPTIONS" main
  assert_success
  @len count "$output"
  assert_equal "$count" 0
}

@test "gitlab_open_reviews: a forge that refuses the list fails the read" {
  http_mock_enqueue_fail

  run gitlab_open_reviews "$OPTIONS" main
  assert_failure
}

@test "gitlab_review_approval: the rules' own verdict and when the merge request became ready" {
  http_mock_enqueue "$(approved_at 2026-09-24T23:36:37.454Z)"

  run gitlab_review_approval "$REVIEW"
  assert_success
  @get approved "$output" '.approved'
  assert_equal "$approved" true
  @get approved_at "$output" '.approved_at'
  assert_equal "$approved_at" "$(time__epoch_of 2026-09-24T23:36:37.454Z)"

  run http_mock_request_log
  assert_output --partial "/merge_requests/555/approvals"
}

@test "gitlab_review_approval: a merge request nobody has approved is ready at no time at all" {
  http_mock_enqueue '{"approved":false,"approved_by":[]}'

  run gitlab_review_approval "$REVIEW"
  assert_success
  @get approved "$output" '.approved'
  assert_equal "$approved" false
  @get approved_at "$output" '.approved_at'
  assert_equal "$approved_at" 0
}

@test "gitlab_review_approval: the readiness is the earliest approval standing, not the latest" {
  http_mock_enqueue '{"approved":true,"approved_by":[{"approved_at":"2026-09-24T23:36:37.454Z"},{"approved_at":"2026-09-20T10:00:00.000Z"}]}'

  run gitlab_review_approval "$REVIEW"
  assert_success
  @get approved_at "$output" '.approved_at'
  assert_equal "$approved_at" "$(time__epoch_of 2026-09-20T10:00:00.000Z)"
}

@test "gitlab_landing_run: the newest pipeline created while the mark was on, and not the one before it" {
  http_mock_enqueue "$(pipelines)"
  http_mock_enqueue "$(marked_between)"

  run gitlab_landing_run "$REVIEW"
  assert_success
  @get id "$output" '.id'
  assert_equal "$id" 7012
  @get output_status "$output" '.status'
  assert_equal "$output_status" running
}

@test "gitlab_landing_run: a governance run still going when the mark went on is not the landing run" {
  http_mock_enqueue '[{"id":7012,"sha":"b3d27cf9","status":"running","source":"merge_request_event","created_at":"2026-09-24T23:35:40.315Z"},
                      {"id":6984,"sha":"b3d27cf9","status":"running","source":"merge_request_event","created_at":"2026-09-24T21:26:15.915Z"}]'
  http_mock_enqueue "$(marked_between)"

  run gitlab_landing_run "$REVIEW"
  assert_success
  @get id "$output" '.id'
  assert_equal "$id" 7012
}

@test "gitlab_landing_run: a merge request that never carried the mark has no landing run" {
  http_mock_enqueue "$(pipelines)"
  http_mock_enqueue '[{"action":"add","created_at":"2026-09-24T21:26:26.000Z","label":{"name":"type/feature"}}]'

  run gitlab_landing_run "$REVIEW"
  assert_success
  assert_output null
}

@test "gitlab_landing_run: a pipeline created after the mark came off is a governance run, not this" {
  http_mock_enqueue "$(pipelines)"
  http_mock_enqueue '[{"action":"add","created_at":"2026-09-24T21:00:00.000Z","label":{"name":"scheduler/next-merge"}},
                      {"action":"remove","created_at":"2026-09-24T21:30:00.000Z","label":{"name":"scheduler/next-merge"}}]'

  run gitlab_landing_run "$REVIEW"
  assert_success
  @get id "$output" '.id'
  assert_equal "$id" 6984
  @get output_status "$output" '.status'
  assert_equal "$output_status" canceled
}

@test "gitlab_landing_run: every word for a run that has started and not finished reads as running" {
  local status
  for status in created waiting_for_resource preparing pending running scheduled; do
    http_mock_reset
    http_mock_enqueue "$(printf '[{"id":1,"sha":"h1","status":"%s","source":"merge_request_event","created_at":"2026-09-24T23:35:40.315Z"}]' "$status")"
    http_mock_enqueue "$(marked_between)"

    run gitlab_landing_run "$REVIEW"
    assert_success
    @get output_status "$output" '.status'
    assert_equal "$output_status" running
  done
}

@test "gitlab_landing_run: a run in a status the adaptor does not know fails, naming the status" {
  http_mock_enqueue '[{"id":1,"sha":"h1","status":"manual","source":"merge_request_event","created_at":"2026-09-24T23:35:40.315Z"}]'
  http_mock_enqueue "$(marked_between)"

  run gitlab_landing_run "$REVIEW"
  assert_failure
  assert_output --partial "a run status the adaptor does not know: manual"
}

@test "gitlab_landing_run: a branch pipeline created while the mark was on is not a landing run" {
  http_mock_enqueue '[{"id":1,"sha":"h1","status":"success","source":"push","created_at":"2026-09-24T23:35:40.315Z"}]'
  http_mock_enqueue "$(marked_between)"

  run gitlab_landing_run "$REVIEW"
  assert_success
  assert_output null
}

@test "gitlab_start_landing_run: posts to the merge request's pipelines endpoint and prints the run" {
  http_mock_enqueue '{"id":7036,"sha":"b3d27cf9","status":"created"}'

  run gitlab_start_landing_run "$REVIEW"
  assert_success
  @get id "$output" '.id'
  assert_equal "$id" 7036
  @get sha "$output" '.sha'
  assert_equal "$sha" b3d27cf9
  @get output_status "$output" '.status'
  assert_equal "$output_status" running

  run http_mock_request_log
  assert_output --partial "POST"
  assert_output --partial "/merge_requests/555/pipelines"
}

@test "gitlab_merge_review: takes squash off the merge request, then merges at the head that was tested" {
  http_mock_enqueue '{"iid":555,"squash":false}'
  http_mock_enqueue '{"iid":555,"state":"merged","merge_commit_sha":"7d681d79"}'

  run gitlab_merge_review "$REVIEW" b3d27cf9
  assert_success
  assert_output 7d681d79

  run http_mock_request_log
  assert_line --index 0 --partial "PUT https://"
  assert_line --index 0 --partial "/merge_requests/555"
  assert_line --index 1 --partial "/merge_requests/555/merge"

  run http_mock_body_log
  assert_line --index 0 '{"squash":false}'
  assert_line --index 1 '{"sha":"b3d27cf9","squash":false}'
}

@test "gitlab_merge_review: a forge that refuses the merge fails, and says nothing landed" {
  http_mock_enqueue '{"iid":555,"squash":false}'
  http_mock_enqueue_error 405 '{"message":"Method Not Allowed"}'

  run gitlab_merge_review "$REVIEW" b3d27cf9
  assert_failure
  refute_output --partial "7d681d79"
}

@test "the landing reads and writes refuse a merge request the options do not name" {
  run gitlab_review_approval "$OPTIONS"
  assert_failure
  assert_output --partial "missing review_number"

  run gitlab_landing_run "$OPTIONS"
  assert_failure
  assert_output --partial "missing review_number"

  run gitlab_start_landing_run "$OPTIONS"
  assert_failure
  assert_output --partial "missing review_number"

  run gitlab_merge_review "$OPTIONS" b3d27cf9
  assert_failure
  assert_output --partial "missing review_number"
}
