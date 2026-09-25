#!/usr/bin/env bats
# Covers the landing queue's reads on GitLab (lib/gitlab/_landing.sh, with its
# jq programs): the open merge requests targeting a branch, and whether one's
# approval rules are met and since when. The forge is the http stub throughout.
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

@test "gitlab_open_reviews: the open merge requests targeting the branch, each as its iid, head, target and labels" {
  http_mock_enqueue "$(open_merge_request)"

  run gitlab_open_reviews "$OPTIONS" main
  assert_success
  assert_equal "$(@len "$output")" 1
  assert_equal "$(@get "$output" '.[0].iid')" 555
  assert_equal "$(@get "$output" '.[0].head')" b3d27cf9
  assert_equal "$(@get "$output" '.[0].target')" main
  assert_equal "$(@dump "$(@get "$output" '.[0].labels')" -c)" '["type/feature","scheduler/next-merge"]'

  run http_mock_request_log
  assert_output --partial "/api/v4/projects/ksoft%2Fshellops/merge_requests?"
  assert_output --partial "state=opened"
  assert_output --partial "target_branch=main"
}

@test "gitlab_open_reviews: no open merge request is an empty queue, not a failure" {
  http_mock_enqueue '[]'

  run gitlab_open_reviews "$OPTIONS" main
  assert_success
  assert_equal "$(@len "$output")" 0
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
  assert_equal "$(@get "$output" '.approved')" true
  assert_equal "$(@get "$output" '.approved_at')" "$(time__epoch_of 2026-09-24T23:36:37.454Z)"

  run http_mock_request_log
  assert_output --partial "/merge_requests/555/approvals"
}

@test "gitlab_review_approval: a merge request nobody has approved is ready at no time at all" {
  http_mock_enqueue '{"approved":false,"approved_by":[]}'

  run gitlab_review_approval "$REVIEW"
  assert_success
  assert_equal "$(@get "$output" '.approved')" false
  assert_equal "$(@get "$output" '.approved_at')" 0
}

@test "gitlab_review_approval: the readiness is the earliest approval standing, not the latest" {
  http_mock_enqueue '{"approved":true,"approved_by":[{"approved_at":"2026-09-24T23:36:37.454Z"},{"approved_at":"2026-09-20T10:00:00.000Z"}]}'

  run gitlab_review_approval "$REVIEW"
  assert_success
  assert_equal "$(@get "$output" '.approved_at')" "$(time__epoch_of 2026-09-20T10:00:00.000Z)"
}

@test "the landing reads and writes refuse a merge request the options do not name" {
  run gitlab_review_approval "$OPTIONS"
  assert_failure
  assert_output --partial "missing review_number"
}
