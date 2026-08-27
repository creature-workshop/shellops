#!/usr/bin/env bats
# Covers the pieces behind "who is still waiting on this code review": the
# shared request-budget helper, GitLab's branch-filter encoding, and the
# flattener that turns GitLab's answer into the record shape callers read.
#
# Only GitLab implements this. The Forgejo arm is a deliberate stub, for the
# reason its own doc block gives, and the two cases at the bottom pin that gap
# open so it fails loudly rather than looking like an empty answer.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash
  import \
    "$SHELLOPS_DIR/lib/forge/base.sh" \
    "$SHELLOPS_DIR/lib/gitlab/api.sh" \
    "$SHELLOPS_DIR/lib/forgejo/api.sh"
}

# A GitLab merge-request node as the GraphQL query returns it.
gitlab_node() {
  jq -cn --arg iid "$1" --arg branch "$2" --argjson reviewers "$3" \
    '{iid: $iid, webUrl: ("https://forge/x/-/merge_requests/" + $iid), sourceBranch: $branch, draft: false, reviewers: {nodes: $reviewers}}'
}

# One GitLab reviewer node in the given review state.
gitlab_reviewer() {
  jq -cn --arg user "$1" --arg state "$2" \
    '{username: $user, mergeRequestInteraction: {reviewState: $state}}'
}

flatten_gitlab() {
  @jq "$SHELLOPS_DIR/lib/gitlab/flatten_mrs_awaiting_author.jq" "$1"
}

# ==========================================================================
# __forge_base__with_budget
# ==========================================================================

@test "__forge_base__with_budget: a caller's ceiling reaches the http options" {
  run __forge_base__with_budget '{"auth":"Bearer x"}' '{"max_time":3,"retries":1}'
  assert_success
  assert_equal "$(printf '%s' "$output" | jq -c '.')" '{"auth":"Bearer x","max_time":3,"retries":1}'
}

@test "__forge_base__with_budget: no ceiling asked for leaves the http defaults alone" {
  run __forge_base__with_budget '{"auth":"Bearer x"}' '{"max_time":"","retries":""}'
  assert_success
  assert_equal "$(printf '%s' "$output" | jq -c '.')" '{"auth":"Bearer x"}'
}

@test "__forge_base__with_budget: a ceiling with no retry count travels alone" {
  run __forge_base__with_budget '{"auth":"Bearer x"}' '{"max_time":5,"retries":""}'
  assert_success
  assert_equal "$(printf '%s' "$output" | jq -c '.')" '{"auth":"Bearer x","max_time":5}'
}

@test "__forge_base__with_budget: a retry count with no ceiling travels alone" {
  run __forge_base__with_budget '{"auth":"Bearer x"}' '{"max_time":"","retries":2}'
  assert_success
  assert_equal "$(printf '%s' "$output" | jq -c '.')" '{"auth":"Bearer x","retries":2}'
}

# ==========================================================================
# __gitlab_api__branches_var
# ==========================================================================

@test "__gitlab_api__branches_var: a named branch becomes a one-element list" {
  run __gitlab_api__branches_var "feat/x"
  assert_success
  assert_equal "$(printf '%s' "$output" | jq -c '.')" '["feat/x"]'
}

@test "__gitlab_api__branches_var: no branch is null, not a list holding nothing" {
  # An empty list would match no branch at all; null omits the filter and
  # matches every open merge request, which is the intended "no scope". Same
  # encoding __gitlab_api__since_var uses for an absent timestamp.
  run __gitlab_api__branches_var ""
  assert_success
  assert_output "null"
}

# ==========================================================================
# flatten_mrs_awaiting_author.jq (GitLab)
# ==========================================================================

@test "flatten (gitlab): a reviewer asking for changes is who is waiting on us" {
  nodes="[$(gitlab_node 128 "feat/x" "[$(gitlab_reviewer jerrod REQUESTED_CHANGES)]")]"

  run flatten_gitlab "$nodes"
  assert_success
  assert_equal "$(printf '%s' "$output" | jq -c '.[0] | {iid, branch, reviewers}')" \
    '{"iid":"128","branch":"feat/x","reviewers":["jerrod"]}'
}

@test "flatten (gitlab): a review nobody is waiting on drops out entirely" {
  # Rather than surviving with an empty reviewer list, which would read as "this
  # review is waiting" to every caller that only checks whether the array is
  # non-empty.
  nodes="[$(gitlab_node 170 "feat/y" "[$(gitlab_reviewer jerrod UNREVIEWED)]")]"

  run flatten_gitlab "$nodes"
  assert_success
  assert_output "[]"
}

@test "flatten (gitlab): an approval is not a request for changes" {
  nodes="[$(gitlab_node 171 "feat/z" "[$(gitlab_reviewer jerrod APPROVED)]")]"

  run flatten_gitlab "$nodes"
  assert_success
  assert_output "[]"
}

@test "flatten (gitlab): only the reviewers actually waiting are listed" {
  reviewers="[$(gitlab_reviewer jerrod REQUESTED_CHANGES),$(gitlab_reviewer blizz APPROVED)]"
  nodes="[$(gitlab_node 128 "feat/x" "$reviewers")]"

  run flatten_gitlab "$nodes"
  assert_success
  assert_equal "$(printf '%s' "$output" | jq -c '.[0].reviewers')" '["jerrod"]'
}

@test "flatten (gitlab): a review with no reviewers at all is not waiting" {
  nodes="[$(gitlab_node 172 "feat/w" "[]")]"

  run flatten_gitlab "$nodes"
  assert_success
  assert_output "[]"
}

# ==========================================================================
# The Forgejo arm is deliberately absent
# ==========================================================================

@test "forgejo_reviews_awaiting_author: refuses rather than answering emptily" {
  # An unverifiable implementation would read as working code. Failing is the
  # honest answer until there is a live instance to check it against.
  run forgejo_reviews_awaiting_author '{"token":"x"}'
  assert_failure
  assert_output --partial "not implemented"
}

@test "forgejo_request_review: refuses rather than silently doing nothing" {
  run forgejo_request_review '{"token":"x","pr_number":1,"reviewer":"jerrod"}'
  assert_failure
  assert_output --partial "not implemented"
}
