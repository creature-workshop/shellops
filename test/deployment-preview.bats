#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

# The preview action's comment gates and body. The deploy itself
# is covered by test/vercel.api.bats; these cases stop before any network
# call.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN
  source "$SHELLOPS_DIR/actions/deployment/preview"
}

@test "post_preview_comment: no review context is a skip" {
  function forge__current_review() { printf ''; }
  export -f forge__current_review

  run post_preview_comment "https://site-abc123.vercel.app"
  assert_success
  assert_output --partial "No code review context"
}

@test "post_preview_comment: names the review the forge is building when FORGE_REVIEW_IID is unset" {
  function forge__current_review() { echo 42; }
  export -f forge__current_review
  export FORGE_PR_TOKEN=tok
  function forge__create_review_comment() { @get review_number "$1" .review_number; echo "posted review=$review_number" >&2; @obj __forge__create_review_comment__out .id 77; println "$__forge__create_review_comment__out"; }
  export -f forge__create_review_comment

  run post_preview_comment "https://site-abc123.vercel.app"
  assert_success
  assert_output --partial "posted review=42"
}

@test "post_preview_comment: FORGE_REVIEW_IID overrides the forge's answer" {
  export FORGE_REVIEW_IID=7
  function forge__current_review() { echo 42; }
  export -f forge__current_review
  export FORGE_PR_TOKEN=tok
  function forge__create_review_comment() { @get review_number "$1" .review_number; echo "posted review=$review_number" >&2; @obj __forge__create_review_comment__out .id 77; println "$__forge__create_review_comment__out"; }
  export -f forge__create_review_comment

  run post_preview_comment "https://site-abc123.vercel.app"
  assert_success
  assert_output --partial "posted review=7"
}

@test "post_preview_comment: no token is a skip" {
  export FORGE_REVIEW_IID=42

  run post_preview_comment "https://site-abc123.vercel.app"
  assert_success
  assert_output --partial "No forge token"
}

@test "post_preview_comment: posts a new comment, the marker on its first line" {
  export FORGE_REVIEW_IID=42
  export FORGE_PR_TOKEN=tok
  function forge__create_review_comment() { @get review_number "$1" .review_number; echo "posted review=$review_number body=$2" >&2; @obj __forge__create_review_comment__out .id 77; println "$__forge__create_review_comment__out"; }
  export -f forge__create_review_comment

  run post_preview_comment "https://site-abc123.vercel.app"
  assert_success
  assert_output --partial "posted review=42 body=<!-- shellops:deployment-preview -->"
  assert_output --partial "**Preview deployed:** https://site-abc123.vercel.app"
  assert_output --partial "Preview comment posted for"
}

@test "post_preview_comment: a refused post fails the call" {
  export FORGE_REVIEW_IID=42
  export FORGE_PR_TOKEN=tok
  function forge__create_review_comment() { return 1; }
  export -f forge__create_review_comment

  run post_preview_comment "https://site-abc123.vercel.app"
  assert_failure
}

@test "comment_body: names the URL and the commit" {
  function git() { echo "abc1234"; }
  export -f git

  run comment_body "https://site-abc123.vercel.app"
  assert_success
  assert_output --partial "**Preview deployed:** https://site-abc123.vercel.app"
  assert_output --partial "abc1234"
}

@test "comment_body: names the target when one is given" {
  function git() { echo "abc1234"; }
  export -f git

  run comment_body "https://site-abc123.vercel.app" vercel
  assert_success
  assert_output --partial "Serving \`abc1234\` on vercel."
}
