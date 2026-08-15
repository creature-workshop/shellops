#!/usr/bin/env bats
# Covers the forge facade's reading of comments: whether one is a reply, and
# what its author actually wrote.
#
# The two backends answer the reply question from different evidence -- GitLab
# from the thread a note belongs to, Forgejo from the convention of quoting what
# you are answering -- so almost every case below is asserted against both.
#
# The facade resolves its backend once at import time from SHELLOPS_FORGE, so
# each case imports it in a child shell with that variable already set.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash
}

# Imports the facade with SHELLOPS_FORGE=$1 and runs $2 against it.
on_forge() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" SHELLOPS_FORGE="$1" bash -euo pipefail <<EOF
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
$2
EOF
}

# A comment whose body is the given lines, as the backends hand it to us.
comment() {
  jq -cn --arg body "$(printf '%s\n' "$@")" '{body: $body}'
}

# ======================================================================
# forge_comment_is_reply
# ======================================================================

@test "forge_comment_is_reply (gitlab): a note in a thread is a reply" {
  run on_forge gitlab "forge_comment_is_reply '{\"type\":\"DiscussionNote\",\"body\":\"ABC-1\"}'"

  assert_success
  assert_output "true"
}

@test "forge_comment_is_reply (gitlab): a standalone note is not" {
  run on_forge gitlab "forge_comment_is_reply '{\"type\":null,\"body\":\"ABC-1\"}'"

  assert_success
  assert_output "false"
}

@test "forge_comment_is_reply (gitlab): a quotation is just a quotation" {
  # The thread carries the relationship here, so quoting means nothing extra --
  # the mirror image of Forgejo, where it is the only evidence there is.
  run on_forge gitlab "forge_comment_is_reply '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "false"
}

@test "forge_comment_is_reply (forgejo): a quoted parent reads as a reply" {
  run on_forge forgejo "forge_comment_is_reply '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "true"
}

@test "forge_comment_is_reply (forgejo): an unquoted comment is not a reply" {
  run on_forge forgejo "forge_comment_is_reply '$(comment 'ABC-1')'"

  assert_success
  assert_output "false"
}

# ======================================================================
# forge_pushed_range
#
# Each backend reads its own runner's variables, so a case sets one pair and
# clears the other: a GitLab pipeline seeing GITHUB_SHA would be reading another
# forge's environment.
# ======================================================================

@test "forge_pushed_range (gitlab): both ends come from the CI variables" {
  run on_forge gitlab '
    export CI_COMMIT_BEFORE_SHA=abc123 CI_COMMIT_SHA=def456
    unset GITHUB_EVENT_BEFORE GITHUB_SHA
    forge_pushed_range'

  assert_success
  assert_output "abc123..def456"
}

@test "forge_pushed_range (gitlab): outside CI the range ends at HEAD" {
  run on_forge gitlab '
    export CI_COMMIT_BEFORE_SHA=abc123
    unset CI_COMMIT_SHA
    forge_pushed_range'

  assert_success
  assert_output "abc123..HEAD"
}

@test "forge_pushed_range (gitlab): a first push has no baseline" {
  run on_forge gitlab '
    export CI_COMMIT_BEFORE_SHA=0000000000000000000000000000000000000000
    export CI_COMMIT_SHA=def456
    forge_pushed_range'

  assert_success
  assert_output ""
}

@test "forge_pushed_range (gitlab): no variables at all is no baseline" {
  run on_forge gitlab '
    unset CI_COMMIT_BEFORE_SHA CI_COMMIT_SHA
    forge_pushed_range'

  assert_success
  assert_output ""
}

@test "forge_pushed_range (forgejo): both ends come from the Actions variables" {
  run on_forge forgejo '
    export GITHUB_EVENT_BEFORE=abc123 GITHUB_SHA=def456
    unset CI_COMMIT_BEFORE_SHA CI_COMMIT_SHA
    forge_pushed_range'

  assert_success
  assert_output "abc123..def456"
}

@test "forge_pushed_range (forgejo): the other forge's variables are not read" {
  run on_forge forgejo '
    export CI_COMMIT_BEFORE_SHA=abc123 CI_COMMIT_SHA=def456
    unset GITHUB_EVENT_BEFORE GITHUB_SHA
    forge_pushed_range'

  assert_success
  assert_output ""
}

# ======================================================================
# forge_comment_authored_body
# ======================================================================

@test "forge_comment_authored_body (forgejo): the quoted parent is not the author's" {
  run on_forge forgejo "forge_comment_authored_body '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "ABC-1"
}

@test "forge_comment_authored_body (forgejo): an unquoted comment is entirely the author's" {
  run on_forge forgejo "forge_comment_authored_body '$(comment 'ABC-1')'"

  assert_success
  assert_output "ABC-1"
}

@test "forge_comment_authored_body (gitlab): an unquoted reply is entirely the author's" {
  run on_forge gitlab "forge_comment_authored_body '{\"type\":\"DiscussionNote\",\"body\":\"ABC-1\"}'"

  assert_success
  assert_output "ABC-1"
}

@test "forge_comment_authored_body (gitlab): a threaded reply that also quotes drops the quotation" {
  # Threading makes the quotation redundant here, but people write it anyway.
  # What a quotation means does not change with the backend; only the evidence
  # that this is a reply at all does.
  run on_forge gitlab \
    "forge_comment_authored_body '$(jq -cn --arg b '> which issues?

ABC-1' '{type: "DiscussionNote", body: $b}')'"

  assert_success
  assert_output "ABC-1"
}

@test "forge_comment_authored_body (gitlab): a quotation outside a thread is left alone" {
  run on_forge gitlab "forge_comment_authored_body '$(comment '> which issues?' '' 'ABC-1')'"

  assert_success
  assert_output "$(printf '%s\n' '> which issues?' '' 'ABC-1')"
}

@test "forge_comment_authored_body: a body-less comment is empty rather than an error" {
  run on_forge gitlab "forge_comment_authored_body '{}'"

  assert_success
  assert_output ""
}

# ======================================================================
# forge_code_review_comments / forge_code_review_description
# ======================================================================

@test "forge_code_review_comments: an unreachable review yields no comments" {
  # A commit can name a review that has since been deleted. That is a gap in
  # what we can read, not a reason to fail the run.
  run on_forge gitlab "forge_code_review_comments \"\$(@obj '.token' 'x')\" 999"

  assert_success
  assert_output "[]"
}

@test "forge_code_review_description: an unreachable review yields no text" {
  run on_forge gitlab "forge_code_review_description \"\$(@obj '.token' 'x')\" 999"

  assert_success
  assert_output ""
}
