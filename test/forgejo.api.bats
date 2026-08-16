#!/usr/bin/env bats
# Covers the Forgejo adaptor's update writers and its reading of the CI event
# payload. The rest of this adaptor is exercised indirectly through the actions
# that drive it (see test/linear-close-mentioned-issues.bats).
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash

  # http_mock.bash must load after http/api.sh so its http_request overrides
  # the real curl-based one.
  source "$SHELLOPS_DIR/lib/manifest/api.sh"
  source "$SHELLOPS_DIR/lib/forgejo/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
}

# ==========================================================================
# forgejo_update_pr_comment
# ==========================================================================

@test "forgejo_update_pr_comment: PATCHes the repo-wide comment endpoint" {
  http_mock_enqueue '{"id":4070}'

  run forgejo_update_pr_comment '{"owner":"a","repo":"b","comment_id":"4070","token":"x"}' 'rewritten'
  assert_success

  run http_mock_request_log
  assert_output --partial "PATCH"
  # A comment is addressed by its own id, not under its issue.
  assert_output --partial "/repos/a/b/issues/comments/4070"
}

@test "forgejo_update_pr_comment: sends the body as a JSON body field" {
  http_mock_enqueue '{"id":4070}'

  run forgejo_update_pr_comment '{"owner":"a","repo":"b","comment_id":"4070","token":"x"}' 'rewritten'
  assert_success

  run http_mock_body_log
  assert_output '{"body":"rewritten"}'
}

@test "forgejo_update_pr_comment: needs no pr_number" {
  http_mock_enqueue '{}'

  run forgejo_update_pr_comment '{"owner":"a","repo":"b","comment_id":"9","token":"x"}' 'x'
  assert_success
}

@test "forgejo_update_pr_comment: refuses a missing comment_id" {
  run forgejo_update_pr_comment '{"owner":"a","repo":"b","token":"x"}' 'x'
  assert_failure
  assert_output --partial "missing comment_id"
}

# ==========================================================================
# forgejo_delete_pr_comment
# ==========================================================================

@test "forgejo_delete_pr_comment: DELETEs the repo-wide comment endpoint" {
  http_mock_enqueue ''

  run forgejo_delete_pr_comment '{"owner":"a","repo":"b","comment_id":"4070","token":"x"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "DELETE"
  assert_output --partial "/repos/a/b/issues/comments/4070"
}

@test "forgejo_delete_pr_comment: refuses a missing comment_id" {
  run forgejo_delete_pr_comment '{"owner":"a","repo":"b","token":"x"}'
  assert_failure
  assert_output --partial "missing comment_id"
}

# ==========================================================================
# forgejo_update_pull_request
# ==========================================================================

@test "forgejo_update_pull_request: PATCHes the pull-request endpoint" {
  http_mock_enqueue '{"number":42}'

  run forgejo_update_pull_request '{"owner":"a","repo":"b","pr_number":"42","body":"new","token":"x"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "PATCH"
  assert_output --partial "/repos/a/b/pulls/42"
}

@test "forgejo_update_pull_request: keeps Forgejo's own body field name" {
  http_mock_enqueue '{"number":42}'

  run forgejo_update_pull_request '{"owner":"a","repo":"b","pr_number":"42","body":"new","token":"x"}'
  assert_success

  run http_mock_body_log
  assert_output '{"body":"new"}'
}

@test "forgejo_update_pull_request: an empty title is left out, not cleared" {
  http_mock_enqueue '{"number":42}'

  # forge_new_pull_request_options pre-fills title with "", so a
  # description-only update must not blank the real title.
  run forgejo_update_pull_request '{"owner":"a","repo":"b","pr_number":"42","title":"","body":"d","token":"x"}'
  assert_success

  run http_mock_body_log
  assert_output '{"body":"d"}'
}

@test "forgejo_update_pull_request: sends title and body together" {
  http_mock_enqueue '{"number":42}'

  run forgejo_update_pull_request '{"owner":"a","repo":"b","pr_number":"42","title":"t","body":"d","token":"x"}'
  assert_success

  run http_mock_body_log
  assert_output '{"title":"t","body":"d"}'
}

@test "forgejo_update_pull_request: refuses an update with no fields" {
  run forgejo_update_pull_request '{"owner":"a","repo":"b","pr_number":"42","title":"","body":"","token":"x"}'
  assert_failure
  assert_output --partial "nothing to update"
}

@test "forgejo_update_pull_request: refuses a missing pr_number" {
  run forgejo_update_pull_request '{"owner":"a","repo":"b","body":"d","token":"x"}'
  assert_failure
  assert_output --partial "Pull request number is undefined"
}

# ==========================================================================
# forgejo_current_review
# ==========================================================================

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
