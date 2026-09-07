#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

# The preview action's URL extraction and comment gates. The deploy itself
# is covered by test/vercel.api.bats; these cases stop before any network
# call.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN
  source "$SHELLOPS_DIR/actions/deployment/preview"
}

@test "sync_preview_comment: no review context is a skip" {
  run sync_preview_comment "https://site-abc123.vercel.app"
  assert_success
  assert_output --partial "No code review context"
}

@test "sync_preview_comment: no token is a skip" {
  export FORGE_REVIEW_IID=42

  run sync_preview_comment "https://site-abc123.vercel.app"
  assert_success
  assert_output --partial "No forge token"
}

@test "sync_preview_comment: syncs the marked comment with the URL" {
  export FORGE_REVIEW_IID=42
  export FORGE_PR_TOKEN=tok
  function forge_list_review_comments() { @arr; }
  function forge_sync_managed_comment() { echo "synced marker=$3 body=$4" >&2; echo "77"; }
  export -f forge_list_review_comments forge_sync_managed_comment

  run sync_preview_comment "https://site-abc123.vercel.app"
  assert_success
  assert_output --partial "synced marker=<!-- shellops:deployment-preview -->"
  assert_output --partial "https://site-abc123.vercel.app"
  assert_output --partial "Preview comment points at"
}

@test "comment_body: names the URL and the commit" {
  function git() { echo "abc1234"; }
  export -f git

  run comment_body "https://site-abc123.vercel.app"
  assert_success
  assert_output --partial "**Preview deployed:** https://site-abc123.vercel.app"
  assert_output --partial "abc1234"
}
