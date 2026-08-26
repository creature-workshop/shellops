#!/usr/bin/env bats
# Covers the request-review CLI's own decisions: what scope it asks about and
# how it words a reminder. The forge calls are covered where they live
# (test/review-handback.bats), token resolution with them (test/forge.api.bats).
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/cli/request-review"

  __request_review__FLAG_CHECK=false
  __request_review__FLAG_LIST=false
  __request_review__BRANCH=""

  unset GITLAB_TOKEN FORGEJO_TOKEN FORGE_PR_TOKEN FORGE_ADMIN_TOKEN
}

# A code-review record in the shape the forge layer hands back.
review() {
  jq -cn --arg iid "$1" --arg branch "$2" --argjson reviewers "$3" \
    '{iid: $iid, url: ("https://forge/x/-/merge_requests/" + $iid), branch: $branch, draft: false, reviewers: $reviewers}'
}

# ==========================================================================
# target_branch / scope_suffix
# ==========================================================================

@test "target_branch: an explicit branch is used as given" {
  __request_review__BRANCH="feat/explicit"

  run target_branch
  assert_success
  assert_output "feat/explicit"
}

@test "target_branch: list mode asks about no branch in particular" {
  # Empty is the filter that selects every open code review, so list mode must
  # produce nothing rather than the branch that happens to be checked out.
  __request_review__FLAG_LIST=true
  __request_review__BRANCH="feat/ignored"

  run target_branch
  assert_success
  assert_output ""
}

@test "scope_suffix: names the branch as a trailing clause" {
  __request_review__BRANCH="feat/explicit"

  run scope_suffix
  assert_success
  assert_output " on feat/explicit"
}

@test "scope_suffix: says nothing when the scope is everything" {
  __request_review__FLAG_LIST=true

  run scope_suffix
  assert_success
  assert_output ""
}

# ==========================================================================
# review_options
# ==========================================================================

@test "review_options: check mode caps the request budget" {
  export FORGE_PR_TOKEN="t"
  __request_review__FLAG_CHECK=true
  __request_review__BRANCH="feat/x"

  # The options blob is the stdout contract; the test fixture has no
  # manifest.json, so the owner/repo lookup's complaint on stderr is expected
  # noise rather than part of the answer.
  run --separate-stderr review_options
  assert_success
  assert_equal "$(printf '%s' "$output" | jq -r '.max_time')" "$__request_review__CHECK_MAX_TIME"
  assert_equal "$(printf '%s' "$output" | jq -r '.retries')" "$__request_review__CHECK_RETRIES"
}

@test "review_options: outside check mode the http defaults stand" {
  export FORGE_PR_TOKEN="t"
  __request_review__BRANCH="feat/x"

  run --separate-stderr review_options
  assert_success
  assert_equal "$(printf '%s' "$output" | jq -r '.max_time')" ""
  assert_equal "$(printf '%s' "$output" | jq -r '.branch')" "feat/x"
}

@test "review_options: no token is refused with the names that would fix it" {
  run review_options
  assert_failure
  assert_output --partial "FORGE_PR_TOKEN"
}

# ==========================================================================
# reminder wording
# ==========================================================================

@test "reviewer_mentions: one reviewer" {
  run reviewer_mentions "$(review 128 feat/x '["jerrod"]')"
  assert_success
  assert_output "@jerrod"
}

@test "reviewer_mentions: several reviewers read as a list" {
  run reviewer_mentions "$(review 128 feat/x '["jerrod","blizz"]')"
  assert_success
  assert_output "@jerrod, @blizz"
}

@test "print_reminder: names the review, the branch, who is waiting, and where" {
  run print_reminder "$(review 128 feat/x '["jerrod"]')"
  assert_success
  assert_output --partial "!128"
  assert_output --partial "feat/x"
  assert_output --partial "@jerrod"
  assert_output --partial "https://forge/x/-/merge_requests/128"
}

@test "print_reminders: the command that fixes it comes last" {
  run print_reminders "[$(review 128 feat/x '["jerrod"]')]"
  assert_success
  assert_equal "$(printf '%s\n' "$output" | tail -n1)" "  Hand it back once the fixes are pushed:  ops request-review"
}

@test "print_reminders: nothing waiting prints nothing at all" {
  # Check mode runs inside another tool's output, so silence has to be silent.
  run print_reminders "[]"
  assert_success
  assert_output ""
}

# ==========================================================================
# parse_args
# ==========================================================================

@test "parse_args: --branch takes the following value" {
  parse_args --branch feat/from-flag
  assert_equal "$__request_review__BRANCH" "feat/from-flag"
}

@test "parse_args: --branch without a value is refused" {
  run parse_args --branch
  assert_failure
  assert_output --partial "Missing value for --branch"
}

@test "parse_args: an unknown option is refused" {
  run parse_args --nope
  assert_failure
  assert_output --partial "Unknown option: --nope"
}

@test "parse_args: check and list are independent" {
  parse_args --check --list
  assert_equal "$__request_review__FLAG_CHECK" true
  assert_equal "$__request_review__FLAG_LIST" true
}
